//// Runs one controller pass with the inputs from the environment:
//// `gleam dev` with SITE_REPO, SITE_REF, SITE_WORK_DIRECTORY, SITE_DIRECTORY.

import gleam/io
import gleam/string
import site_controller

pub fn main() -> Nil {
  case site_controller.new() {
    Error(message) -> io.println_error(message)
    Ok(pass) ->
      case pass() {
        Ok(Nil) -> io.println("pass ok")
        Error(lines) -> io.println_error(string.join(lines, "\n"))
      }
  }
}
