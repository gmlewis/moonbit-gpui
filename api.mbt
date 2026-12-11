// Native GPUI application API.

///|
/// Runs a native GPUI window. `view` is called once per frame and returns the
/// element tree; `on_event` receives input events.
pub fn run(
  view : () -> Node,
  on_event : (Event) -> Unit,
  title~ : String = "MoonBit GPUI",
  width~ : Int32 = 1100,
  height~ : Int32 = 760,
) -> Unit {
  let handlers : Map[String, (Event) -> Unit] = Map([])
  let view_bytes = fn() {
    handlers.clear()
    @utf8.encode(view().to_json(handlers, "0").stringify())
  }
  let event_bytes = fn(bytes : Bytes) {
    let event = Event::from_json(@utf8.decode_lossy(bytes))
    match handlers.get(event.id + "|" + event.type_) {
      Some(handler) => handler(event)
      None => ()
    }
    on_event(event)
  }
  let _ = gpui_run_ffi(
    @utf8.encode(title),
    width.to_double(),
    height.to_double(),
    fn(f) { f() },
    view_bytes,
    fn(f, bytes) { f(bytes) },
    event_bytes,
  )
}

///|
/// Sets the window title.
pub fn set_title(title : String) -> Unit {
  gpui_set_title_ffi(@utf8.encode(title))
}

///|
/// Minimizes the window.
pub fn minimize() -> Unit {
  gpui_minimize_ffi()
}

///|
/// Toggles fullscreen.
pub fn toggle_fullscreen() -> Unit {
  gpui_toggle_fullscreen_ffi()
}

///|
/// Closes the window.
pub fn close_window() -> Unit {
  gpui_close_window_ffi()
}

///|
/// Quits the application.
pub fn quit() -> Unit {
  gpui_quit_ffi()
}

///|
/// Schedules a `timer` event after `ms` milliseconds.
pub fn after(ms : UInt64, timer_id : Int64) -> Unit {
  gpui_after_ffi(ms, timer_id)
}
