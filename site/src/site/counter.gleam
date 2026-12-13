//// A live counter, the sample Lustre server component. Its state and
//// `update` run on the server; the browser only renders patches and sends
//// clicks back over the WebSocket at `/ws/counter`.

import gleam/int
import lustre
import lustre/effect
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

pub type Msg {
  Increment
  Decrement
}

pub fn component() -> lustre.App(Nil, Int, Msg) {
  lustre.component(
    init: fn(_) { #(0, effect.none()) },
    update:,
    view:,
    options: [],
  )
}

fn update(count: Int, msg: Msg) -> #(Int, effect.Effect(Msg)) {
  case msg {
    Increment -> #(count + 1, effect.none())
    Decrement -> #(count - 1, effect.none())
  }
}

fn view(count: Int) -> Element(Msg) {
  html.div([], [
    html.button([event.on_click(Decrement)], [html.text("-")]),
    html.span([], [html.text(" " <> int.to_string(count) <> " ")]),
    html.button([event.on_click(Increment)], [html.text("+")]),
  ])
}
