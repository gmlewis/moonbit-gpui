// C ABI into native/gpui_shim.

///|
#borrow(title)
extern "C" fn gpui_run_ffi(
  title : Bytes,
  width : Double,
  height : Double,
  view : FuncRef[(() -> Bytes) -> Bytes],
  view_closure : () -> Bytes,
  event : FuncRef[((Bytes) -> Unit, Bytes) -> Unit],
  event_closure : (Bytes) -> Unit,
) -> Int32 = "gpui_run"

///|
#borrow(title)
extern "C" fn gpui_set_title_ffi(title : Bytes) = "gpui_set_title"

///|
extern "C" fn gpui_minimize_ffi() = "gpui_minimize"

///|
extern "C" fn gpui_toggle_fullscreen_ffi() = "gpui_toggle_fullscreen"

///|
extern "C" fn gpui_close_window_ffi() = "gpui_close_window"

///|
extern "C" fn gpui_quit_ffi() = "gpui_quit"

///|
extern "C" fn gpui_after_ffi(ms : UInt64, timer_id : Int64) = "gpui_after"
