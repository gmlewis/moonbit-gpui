// Native GPUI demo entry point.

///|
fn main {
  let app = App::new()
  @gpui.run(
    fn() { app.view() },
    fn(event) { handle(app, event) },
    title="MoonBit × gpui",
    width=1180,
    height=820,
  )
}

///|
fn handle(app : App, event : @gpui.Event) -> Unit {
  match event.kind() {
    "timer" => app.tick()
    "keyDown" => key_down(app, event)
    _ => ()
  }
}

///|
fn key_down(app : App, event : @gpui.Event) -> Unit {
  let key = event.key
  let command = event.command()
  app.key_log = key + (if command { " (⌘)" } else { "" })
  if app.editing {
    match key {
      "backspace" => app.backspace()
      "enter" | "return" => app.add_todo()
      "escape" => app.editing = false
      _ => if !command && event.key_char != "" { app.type_char(event.key_char) }
    }
    if key == "escape" {
      return
    }
  }
  if command {
    match key {
      "1" => app.tab = 0
      "2" => app.tab = 1
      "3" => app.tab = 2
      "4" => app.tab = 3
      "5" => app.tab = 4
      "t" => app.cycle_theme()
      _ => ()
    }
  }
  if key == "escape" {
    if app.modal {
      app.modal = false
    } else {
      app.editing = false
    }
  }
}
