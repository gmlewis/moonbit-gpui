///|
test "event parses the shim payload" {
  let source = "{\"type\":\"click\",\"id\":\"0.1\",\"key\":\"a\",\"keyChar\":\"a\",\"value\":\"hi\",\"button\":0,\"x\":12.5,\"y\":3.0,\"deltaX\":0.0,\"deltaY\":-4.0,\"hovered\":true,\"timerId\":7,\"menuId\":3,\"promptId\":2,\"answer\":1,\"width\":800.0,\"height\":600.0,\"focusedId\":\"card\",\"payload\":{\"item\":\"Gem\"},\"modifiers\":{\"shift\":true,\"ctrl\":false,\"alt\":false,\"cmd\":true}}"
  let event = @gpui.Event::from_json(source)

  //
  assert_eq(event.kind(), "click")
  assert_eq(event.target(), "0.1")
  assert_true(event.command())
  assert_eq(event.payload_text(), "{\"item\":\"Gem\"}")
  assert_eq(event.payload_json().stringify(), "{\"item\":\"Gem\"}")
}

///|
test "event tolerates malformed json" {
  let event = @gpui.Event::from_json("not json")

  //
  assert_eq(event.kind(), "")
  assert_eq(event.target(), "")
  assert_eq(event.payload_text(), "")
  assert_eq(event.payload_json().stringify(), "null")
}

///|
test "event carries window id, action and timer kind" {
  let action = @gpui.Event::from_json(
    "{\"type\":\"keyAction\",\"name\":\"save\",\"windowId\":2}",
  )
  assert_eq(action.window_id(), 2L)
  assert_eq(action.action_name(), "save")

  //
  let timer = @gpui.Event::from_json(
    "{\"type\":\"timer\",\"timerId\":9,\"timerKind\":\"animation\",\"windowId\":1}",
  )
  assert_eq(timer.timer_id, 9L)
  assert_eq(timer.timer_kind, "animation")
}

///|
test "paths and newPath events parse" {
  let paths = @gpui.Event::from_json(
    "{\"type\":\"paths\",\"requestId\":4,\"paths\":[\"/a\",\"/b\"],\"cancelled\":false,\"windowId\":1}",
  )
  assert_eq(paths.request_id(), 4L)
  assert_false(paths.cancelled())
  assert_eq(paths.paths().length(), 2)
  assert_eq(paths.paths()[1], "/b")

  //
  let cancelled = @gpui.Event::from_json(
    "{\"type\":\"paths\",\"requestId\":5,\"paths\":[],\"cancelled\":true}",
  )
  assert_true(cancelled.cancelled())
  assert_eq(cancelled.paths().length(), 0)

  //
  let saved = @gpui.Event::from_json(
    "{\"type\":\"newPath\",\"requestId\":10,\"path\":\"/tmp/x.txt\",\"cancelled\":false}",
  )
  assert_eq(saved.path(), "/tmp/x.txt")
}

///|
test "editor and clipboard fields parse" {
  let change = @gpui.Event::from_json(
    "{\"type\":\"change\",\"value\":\"hi\",\"cursor\":2,\"anchor\":0,\"selected\":\"hi\",\"lines\":2}",
  )
  assert_eq(change.cursor, 2)
  assert_eq(change.selected, "hi")
  assert_eq(change.lines, 2)

  //
  let clipboard = @gpui.Event::from_json(
    "{\"type\":\"clipboard\",\"text\":\"copied\"}",
  )
  assert_eq(clipboard.clipboard, "copied")
}

///|
test "mouseWindow events carry relative position and box size" {
  let event = @gpui.Event::from_json(
    "{\"type\":\"mouseWindow\",\"event\":\"mouseMove\",\"x\":12.0,\"y\":4.0,\"w\":200.0,\"h\":20.0}",
  )
  assert_eq(event.mouse_event, "mouseMove")
  assert_eq(event.box_w, 200.0)
  assert_eq(event.box_h, 20.0)
  assert_eq(event.x, 12.0)
}

///|
test "event parses clickCount and isHeld" {
  let event = @gpui.Event::from_json(
    "{\"type\":\"click\",\"clickCount\":2,\"isHeld\":true}",
  )
  assert_eq(event.click_count(), 2)
  assert_true(event.is_held())
}

///|
test "event click_count defaults to 1" {
  let event = @gpui.Event::from_json("{\"type\":\"click\"}")
  assert_eq(event.click_count(), 1)
  assert_false(event.is_held())
}
