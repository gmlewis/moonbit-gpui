///|
test "text nodes serialize style and id" {
  let node = @gpui.text("hello").text_size(20).named("greeting")
  let json = node.to_json(Map([]), "0").stringify()
  assert_true(json.contains("\"kind\":\"text\""))
  assert_true(json.contains("\"id\":\"greeting\""))
  assert_true(json.contains("\"fontSize\":20"))
}

///|
test "capture_bounds does not clobber image data" {
  let img = @gpui.image("assets/logo.png").capture_bounds()
  let json = img.to_json(Map([]), "3").stringify()
  assert_true(json.contains("\"captureBounds\":true"))
  assert_true(json.contains("\"data\":\"assets/logo.png\""))
}

///|
test "capture_bounds does not clobber canvas ops" {
  let canvas = @gpui.canvas(
    [@gpui.canvas_rect(0.0, 0.0, 1.0, 1.0, "#ff0000")],
    100,
    100,
  ).capture_bounds()
  let json = canvas.to_json(Map([]), "0").stringify()
  assert_true(json.contains("\"captureBounds\":true"))
  assert_true(json.contains("\"type\":\"rect\""))
}

///|
test "on_mouse_window serializes at the top level" {
  let node = @gpui.div().on_mouse_window([
    @gpui.MouseWindowKind::MouseDown,
    @gpui.MouseWindowKind::MouseMove,
  ])
  let json = node.to_json(Map([]), "0").stringify()
  assert_true(json.contains("\"mouseWindow\":[\"mouseDown\",\"mouseMove\"]"))
}

///|
test "built-in builders only emit keys the shim understands" {
  let node = @gpui.div()
    .flex_row()
    .flex_wrap_reverse()
    .flex_row_reverse()
    .flex_col_reverse()
    .items_center()
    .items_baseline()
    .justify_evenly()
    .justify_around()
    .justify_content(@gpui.AlignContent::SpaceEvenly)
    .align_items(@gpui.AlignItems::Baseline)
    .align_content(@gpui.AlignContent::SpaceAround)
    .align_self(@gpui.AlignItems::FlexEnd)
    .margin_right(1)
    .margin_left(2)
    .display_block()
    .display_flex()
    .display_grid()
    .visibility_hidden()
    .overflow_clip()
    .scrollbar_width(12)
    .restrict_scroll_to_axis()
    .allow_concurrent_scroll()
    .col_start(2)
    .row_start(3)
    .aspect_square()
    .text_background("#223344")
    .object_fit(@gpui.ObjectFit::Cover)
    .grayscale(true)
    .text_align(@gpui.TextAlign::Center)
    .ellipsis_start()
    .ellipsis_middle()
    .shadow(@gpui.Shadow::Lg)
    .cursor(@gpui.Cursor::PointingHand)
    .white_space(@gpui.WhiteSpace::Nowrap)
    .focus_visible_style("opacity", @json.Json::number(0.5))
    .grid_rows(2)
    .col_span(2)
    .row_span(3)
  let expected : Array[String] = []
  assert_eq(node.style.unknown_keys(), expected)
}

///|
test "text node style serializes for the shim" {
  let json = @gpui.paragraph("hello")
    .text_size(18)
    .to_json(Map([]), "0")
    .stringify()
  assert_true(json.contains("\"fontSize\":18"))
}
