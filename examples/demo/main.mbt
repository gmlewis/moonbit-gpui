// Native GPUI demo entry point.

///|
fn main {
  let app = App::new()
  app.install_menus()
  @gpui.bind_keys("cmd-k=palette; cmd-shift-i=inspector")

  //
  // The same stroke resolves differently depending on the focused node's
  // key context.
  @gpui.bind_keys_scoped("AlphaKeys", "cmd-shift-k=alpha-context")
  @gpui.bind_keys_scoped("BetaKeys", "cmd-shift-k=beta-context")
  @gpui.run_with_options(
    fn() { app.window_view() },
    fn(event) { handle(app, event) },
    @gpui.RunOptions::new()
    .title("MoonBit × gpui")
    .size(1180, 820)
    .min_size(860, 620)
    .app_id("gmlewis.gpui.demo"),
  )
}

///|
fn handle(app : App, event : @gpui.Event) -> Unit {
  match event.kind() {
    "timer" => app.note_timer(event)
    "keyDown" => key_down(app, event)
    "resize" => app.note_resize(event)
    "menu" => menu_choice(app, event)
    "keyAction" => app.note_action(event)
    "prompt" => prompt_answer(app, event)
    "paths" => app.note_paths(event)
    "newPath" => app.note_new_path(event)
    "clipboard" => app.note_clipboard(event)
    "drop" => app.dropped_payload(event)
    "focus" =>
      if event.target() != "" {
        app.last_focus = event.target()
        app.log("focus → " + event.target())
      }
    "blur" => if event.target() != "" { app.log("blur → " + event.target()) }
    "close" => app.log("close requested")
    "moved" =>
      app.resize_note = event.x.to_int().to_string() +
        ", " +
        event.y.to_int().to_string()
    _ => ()
  }
}

///|
fn menu_choice(app : App, event : @gpui.Event) -> Unit {
  app.menu_note = "menu item " + event.menu_id.to_string()
  match event.menu_id {
    0 => {
      app.tab = 5
      app.log("menu → About")
    }
    1 => {
      app.show_activity = !app.show_activity
      app.install_menus()
      app.log(
        "menu → activity " +
        (if app.show_activity { "shown" } else { "hidden" }),
      )
    }
    2 => @gpui.quit()
    3 => app.set_theme("dark")
    4 => app.set_theme("light")
    5 => app.set_theme("nord")
    10 => @gpui.open_paths(request_id=1L, prompt="Choose a file")
    11 => {
      app.toast = "Saved"
      app.log("menu → Save")
    }
    12 => @gpui.new_path(request_id=10L, suggested_name="notes.txt")
    13 => @gpui.quit()
    _ => ()
  }
}

///|
fn prompt_answer(app : App, event : @gpui.Event) -> Unit {
  if event.prompt_id == 1L && event.answer == 0 {
    @gpui.quit()
    return
  }
  let answer = match event.answer {
    0 => {
      app.prompt_answer = "confirmed"
      app.log("prompt confirmed")
      "confirmed"
    }
    _ => {
      app.prompt_answer = "cancelled"
      app.log("prompt cancelled")
      "cancelled"
    }
  }
  app.toast = "Prompt " + answer
  app.note_prompt(event)
}

///|
fn key_down(app : App, event : @gpui.Event) -> Unit {
  let key = event.key
  let command = event.command()
  app.key_log = key + (if command { " (⌘)" } else { "" })
  if command {
    match key {
      "1" => app.tab = 0
      "2" => app.tab = 1
      "3" => app.tab = 2
      "4" => app.tab = 3
      "5" => app.tab = 4
      "6" => app.tab = 5
      "7" => app.tab = 6
      "t" => app.cycle_theme()
      _ => ()
    }
  }
  if key == "escape" {
    app.modal = false
  }
}
