///|
test "style serializes new properties" {
  let style = @gpui.Style::new()
  style.focusable(true)
  style.tab_index(2)
  style.focus_ring("#7c9cff", 2)
  style.italic()
  style.line_clamp(2)
  style.border_top(3)
  style.bg_gradient(135.0, "#111111", "#222222")

  //
  let json = style.to_json().stringify()
  assert_true(json.contains("\"focusable\":true"))
  assert_true(json.contains("\"tabIndex\":2"))
  assert_true(json.contains("\"focusRingColor\":\"#7c9cff\""))
  assert_true(json.contains("\"italic\":true"))
  assert_true(json.contains("\"lineClamp\":2"))
  assert_true(json.contains("\"borderTopWidth\":3"))
  assert_true(json.contains("\"backgroundGradient\""))
}

///|
test "named node ids are honored and handlers registered" {
  let handlers : Map[String, (@gpui.Event) -> Unit] = Map([])
  let node = @gpui.div()
    .named("card")
    .child(@gpui.text("hello"))
    .on_click(fn(_) { () })
  let json = node.to_json(handlers, "0").stringify()

  //
  assert_true(json.contains("\"id\":\"card\""))
  assert_true(json.contains("\"events\":[\"click\"]"))
  assert_true(handlers.contains("card|click"))
}
