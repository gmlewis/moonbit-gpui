// C ABI into native/gpui_shim.

///|
#borrow(options)
extern "C" fn gpui_run_with_options_ffi(
  options : Bytes,
  view : FuncRef[(() -> Bytes) -> Bytes],
  view_closure : () -> Bytes,
  event : FuncRef[((Bytes) -> Unit, Bytes) -> Unit],
  event_closure : (Bytes) -> Unit,
) -> Int32 = "gpui_run_with_options"

///|
extern "C" fn gpui_register_rows_ffi(
  cb : FuncRef[((Bytes, Int32, Int32) -> Bytes, Bytes, Int32, Int32) -> Bytes],
  closure : (Bytes, Int32, Int32) -> Bytes,
) = "gpui_register_rows"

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

///|
#borrow(value)
extern "C" fn gpui_set_menus_ffi(value : Bytes) = "gpui_set_menus"

///|
#borrow(value)
extern "C" fn gpui_prompt_ffi(value : Bytes) = "gpui_prompt"

///|
#borrow(id)
extern "C" fn gpui_focus_ffi(id : Bytes) = "gpui_focus"

///|
extern "C" fn gpui_focus_next_ffi() = "gpui_focus_next"

///|
extern "C" fn gpui_focus_previous_ffi() = "gpui_focus_previous"

///|
extern "C" fn gpui_blur_ffi() = "gpui_blur"

///|
extern "C" fn gpui_focused_id_ffi() -> Bytes = "gpui_focused_id"

///|
#borrow(id)
extern "C" fn gpui_scroll_to_ffi(id : Bytes, x : Double, y : Double) = "gpui_scroll_to"

///|
#borrow(id)
extern "C" fn gpui_scroll_index_ffi(id : Bytes, index : Int32) = "gpui_scroll_index"

///|
#borrow(id)
extern "C" fn gpui_scroll_offset_ffi(id : Bytes) -> Bytes = "gpui_scroll_offset"

///|
#borrow(id)
extern "C" fn gpui_list_offset_ffi(id : Bytes) -> Bytes = "gpui_list_offset"
