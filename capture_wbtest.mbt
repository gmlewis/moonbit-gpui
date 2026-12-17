// White-box tests for capture response parsing.

///|
test "capture_info_from_json parses success and error responses" {
  let ok_text =
    #|{"ok":true,"width":1600,"height":1200,"scale":2.0,"contentOriginX":0.0,"contentOriginY":28.5}
  let ok_json = @json.parse(ok_text) catch {
    _ => fail("test fixture is invalid JSON")
  }
  match capture_info_from_json(ok_json) {
    Ok(info) => {
      assert_eq(info.width, 1600)
      assert_eq(info.height, 1200)
      assert_eq(info.scale, 2.0)
      assert_eq(info.content_origin_x, 0.0)
      assert_eq(info.content_origin_y, 28.5)
    }
    Err(message) => fail(message)
  }
  //
  let err_text =
    #|{"ok":false,"error":"no active window"}
  let err_json = @json.parse(err_text) catch {
    _ => fail("test fixture is invalid JSON")
  }
  match capture_info_from_json(err_json) {
    Err(message) => assert_eq(message, "no active window")
    Ok(_) => fail("expected an error result")
  }
}
