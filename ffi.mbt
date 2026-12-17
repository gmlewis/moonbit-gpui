// C ABI into native/gpui_shim.
//
// See ABI.md for the ownership rules, the JSON wire format and the
// stability policy for these symbols.

///|
extern "C" fn gpui_abi_version_ffi() -> Int32 = "gpui_abi_version"

///|
extern "C" fn gpui_gpui_version_ffi() -> Bytes = "gpui_gpui_version"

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
  cb : FuncRef[
    ((Int64, Bytes, Int32, Int32) -> Bytes, Int64, Bytes, Int32, Int32) -> Bytes,
  ],
  closure : (Int64, Bytes, Int32, Int32) -> Bytes,
) = "gpui_register_rows"

///|
#borrow(value)
extern "C" fn gpui_open_window_ffi(value : Bytes) = "gpui_open_window"

///|
extern "C" fn gpui_window_id_ffi() -> Int64 = "gpui_window_id"

///|
extern "C" fn gpui_window_tag_ffi() -> Bytes = "gpui_window_tag"

///|
extern "C" fn gpui_window_state_ffi() -> Bytes = "gpui_window_state"

///|
extern "C" fn gpui_set_fullscreen_ffi(value : Int32) = "gpui_set_fullscreen"

///|
extern "C" fn gpui_set_minimized_ffi(value : Int32) = "gpui_set_minimized"

///|
extern "C" fn gpui_set_maximized_ffi(value : Int32) = "gpui_set_maximized"

///|
extern "C" fn gpui_resize_ffi(width : Double, height : Double) = "gpui_resize"

///|
extern "C" fn gpui_set_bounds_ffi(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) = "gpui_set_bounds"

///|
extern "C" fn gpui_close_window_id_ffi(id : Int64) = "gpui_close_window_id"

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
extern "C" fn gpui_activate_ffi() = "gpui_activate"

///|
extern "C" fn gpui_zoom_window_ffi() = "gpui_zoom_window"

///|
extern "C" fn gpui_set_close_veto_ffi(value : Int32) = "gpui_set_close_veto"

///|
extern "C" fn gpui_start_window_move_ffi() = "gpui_start_window_move"

///|
extern "C" fn gpui_start_window_resize_ffi(edge : Int32) = "gpui_start_window_resize"

///|
extern "C" fn gpui_set_window_edited_ffi(value : Int32) = "gpui_set_window_edited"

///|
extern "C" fn gpui_after_ffi(ms : UInt64, timer_id : Int64) = "gpui_after"

///|
extern "C" fn gpui_tick_ffi(id : Int64, ms : Double) = "gpui_tick"

///|
extern "C" fn gpui_tick_stop_ffi(id : Int64) = "gpui_tick_stop"

///|
extern "C" fn gpui_delay_ffi(id : Int64, ms : Double) = "gpui_delay"

///|
extern "C" fn gpui_delay_cancel_ffi(id : Int64) = "gpui_delay_cancel"

///|
#borrow(easing)
extern "C" fn gpui_animation_ffi(id : Int64, ms : Double, easing : Bytes) = "gpui_animation"

///|
extern "C" fn gpui_animation_pause_ffi(id : Int64) = "gpui_animation_pause"

///|
extern "C" fn gpui_animation_resume_ffi(id : Int64) = "gpui_animation_resume"

///|
extern "C" fn gpui_animation_stop_ffi(id : Int64) = "gpui_animation_stop"

///|
extern "C" fn gpui_animation_phase_ffi(id : Int64) -> Double = "gpui_animation_phase"

///|
extern "C" fn gpui_animation_state_ffi(id : Int64) -> Bytes = "gpui_animation_state"

///|
#borrow(name)
extern "C" fn gpui_easing_at_ffi(name : Bytes, t : Double) -> Double = "gpui_easing_at"

///|
extern "C" fn gpui_read_clipboard_ffi() -> Bytes = "gpui_read_clipboard"

///|
extern "C" fn gpui_request_clipboard_ffi() = "gpui_request_clipboard"

///|
#borrow(value)
extern "C" fn gpui_write_clipboard_ffi(value : Bytes) = "gpui_write_clipboard"

///|
extern "C" fn gpui_displays_ffi() -> Bytes = "gpui_displays"

///|
extern "C" fn gpui_primary_display_ffi() -> Bytes = "gpui_primary_display"

///|
#borrow(value)
extern "C" fn gpui_set_menus_ffi(value : Bytes) = "gpui_set_menus"

///|
#borrow(value)
extern "C" fn gpui_bind_keys_ffi(value : Bytes) = "gpui_bind_keys"

///|
#borrow(value, context)
extern "C" fn gpui_bind_keys_scoped_ffi(value : Bytes, context : Bytes) = "gpui_bind_keys_scoped"

///|
#borrow(value)
extern "C" fn gpui_prompt_ffi(value : Bytes) = "gpui_prompt"

///|
#borrow(value)
extern "C" fn gpui_prompt_for_paths_ffi(value : Bytes) = "gpui_prompt_for_paths"

///|
#borrow(value)
extern "C" fn gpui_prompt_for_new_path_ffi(value : Bytes) = "gpui_prompt_for_new_path"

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

///|
#borrow(id)
extern "C" fn gpui_scroll_extent_ffi(id : Bytes) -> Bytes = "gpui_scroll_extent"

///|
#borrow(id)
extern "C" fn gpui_node_bounds_ffi(id : Bytes) -> Bytes = "gpui_node_bounds"

///|
#borrow(id)
extern "C" fn gpui_editor_undo_ffi(id : Bytes) = "gpui_editor_undo"

///|
#borrow(id)
extern "C" fn gpui_editor_redo_ffi(id : Bytes) = "gpui_editor_redo"

///|
#borrow(path)
extern "C" fn gpui_capture_window_png_ffi(path : Bytes) -> Bytes = "gpui_capture_window_png"
