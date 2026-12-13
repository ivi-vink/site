//// The site server, started by the Erlang shipment's `entrypoint.sh run`.
//// One mist listener on 127.0.0.1:$PORT serves:
////
//// - `/ws/counter`: the counter server component over a WebSocket
//// - `/lustre/...`: Lustre's client runtime from its own priv dir, so it
////   always matches the server's Lustre version
//// - everything else: files from $DIST_DIRECTORY, with `index.html` for
////   directories

import filepath
import gleam/bytes_tree
import gleam/erlang/application
import gleam/erlang/charlist.{type Charlist}
import gleam/erlang/process.{type Subject}
import gleam/http/request.{type Request}
import gleam/http/response.{type Response}
import gleam/int
import gleam/json
import gleam/list
import gleam/option.{None, Some}
import gleam/result
import gleam/string
import gleam/uri
import lustre
import lustre/server_component
import marceau
import mist.{type Connection, type ResponseData}
import simplifile
import site/counter

pub fn main() -> Nil {
  let assert Ok(port) = int.parse(getenv("PORT"))
  let dist = getenv("DIST_DIRECTORY")
  let assert Ok(lustre_priv) = application.priv_directory("lustre")
  let runtime_dir = lustre_priv <> "/static"

  let assert Ok(_) =
    mist.new(fn(req) {
      case request.path_segments(req) {
        ["ws", "counter"] -> counter_socket(req)
        ["lustre", ..path] -> serve_file(runtime_dir, path)
        path -> serve_file(dist, path)
      }
    })
    |> mist.bind("127.0.0.1")
    |> mist.port(port)
    |> mist.start
  process.sleep_forever()
}

fn getenv(name: String) -> String {
  charlist.to_string(os_getenv(
    charlist.from_string(name),
    charlist.from_string(""),
  ))
}

@external(erlang, "os", "getenv")
fn os_getenv(name: Charlist, default: Charlist) -> Charlist

// FILES -----------------------------------------------------------------------

fn serve_file(root: String, segments: List(String)) -> Response(ResponseData) {
  let file = {
    use segments <- result.try(list.try_map(segments, safe_segment))
    let path = string.join([root, ..segments], "/")
    let path = case simplifile.is_directory(path) {
      Ok(True) -> path <> "/index.html"
      _ -> path
    }
    mist.send_file(path, offset: 0, limit: None)
    |> result.replace_error(Nil)
    |> result.map(fn(body) { #(path, body) })
  }
  case file {
    Ok(#(path, body)) ->
      response.new(200)
      |> response.set_header("content-type", content_type(path))
      |> response.set_body(body)
    Error(Nil) ->
      response.new(404)
      |> response.set_body(mist.Bytes(bytes_tree.from_string("Not found")))
  }
}

/// A decoded path segment that cannot leave the root it is joined to.
fn safe_segment(segment: String) -> Result(String, Nil) {
  use decoded <- result.try(uri.percent_decode(segment))
  case
    decoded == "."
    || decoded == ".."
    || string.contains(decoded, "/")
    || string.contains(decoded, "\u{0}")
  {
    True -> Error(Nil)
    False -> Ok(decoded)
  }
}

fn content_type(path: String) -> String {
  case filepath.extension(path) {
    Ok("mjs") -> "text/javascript"
    Ok(ext) -> marceau.extension_to_mime_type(ext)
    Error(Nil) -> "application/octet-stream"
  }
}

// COUNTER SOCKET --------------------------------------------------------------

type Socket {
  Socket(
    component: lustre.Runtime(counter.Msg),
    self: Subject(server_component.ClientMessage(counter.Msg)),
  )
}

/// One counter runtime per connection; it stops when the socket closes.
fn counter_socket(req: Request(Connection)) -> Response(ResponseData) {
  mist.websocket(
    request: req,
    on_init: fn(_) {
      let assert Ok(component) =
        lustre.start_server_component(counter.component(), Nil)
      let self = process.new_subject()
      lustre.send(component, server_component.register_subject(self))
      #(
        Socket(component:, self:),
        Some(process.new_selector() |> process.select(self)),
      )
    },
    handler: fn(state: Socket, message, conn) {
      case message {
        mist.Text(text) -> {
          case json.parse(text, server_component.runtime_message_decoder()) {
            Ok(msg) -> lustre.send(state.component, msg)
            Error(_) -> Nil
          }
          mist.continue(state)
        }
        mist.Custom(client_message) -> {
          let text =
            server_component.client_message_to_json(client_message)
            |> json.to_string
          case mist.send_text_frame(conn, text) {
            Ok(Nil) -> mist.continue(state)
            Error(_) -> mist.stop()
          }
        }
        mist.Binary(_) -> mist.continue(state)
        mist.Closed | mist.Shutdown -> mist.stop()
      }
    },
    on_close: fn(state) { lustre.send(state.component, lustre.shutdown()) },
  )
}
