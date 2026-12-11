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
