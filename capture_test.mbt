// Tests for native window snapshot capture.

///|
test "capture_window_png reports an error when no window is open" {
  let result = @gpui.capture_window_png("gpui-capture-no-window.png")
  assert_true(result is Err(_))
  match result {
    Err(message) => assert_true(message.length() > 0)
    Ok(_) => fail("expected capture_window_png to fail without an open window")
  }
}
