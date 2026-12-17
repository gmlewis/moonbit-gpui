// Tests for the pure-MoonBit 2D canvas path rasterizer.

///|
fn pixel_at(
  img : @gpui.RasterImage,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let i = (y * img.width + x) * 4
  (
    img.rgba[i].to_int(),
    img.rgba[i + 1].to_int(),
    img.rgba[i + 2].to_int(),
    img.rgba[i + 3].to_int(),
  )
}

///|
fn rect_commands(
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
) -> Array[@json.Json] {
  [
    @gpui.path_move(x0, y0),
    @gpui.path_line(x1, y0),
    @gpui.path_line(x1, y1),
    @gpui.path_line(x0, y1),
    @gpui.path_close(),
  ]
}

///|
fn full_rect_path(fill : String) -> @gpui.CanvasPath {
  @gpui.canvas_path(rect_commands(0.0, 0.0, 1.0, 1.0), fill~)
}

///|
test "parse_hex_color parses CSS hex forms" {
  assert_eq(@gpui.parse_hex_color("#f0a"), Some((255, 0, 170, 255)))
  assert_eq(@gpui.parse_hex_color("#f0a8"), Some((255, 0, 170, 136)))
  assert_eq(@gpui.parse_hex_color("#1e293b"), Some((30, 41, 59, 255)))
  assert_eq(@gpui.parse_hex_color("#1e293b55"), Some((30, 41, 59, 85)))
  assert_eq(@gpui.parse_hex_color("#00000000"), Some((0, 0, 0, 0)))
  //
  assert_true(@gpui.parse_hex_color("") is None)
  assert_true(@gpui.parse_hex_color("invalid") is None)
  assert_true(@gpui.parse_hex_color("#12") is None)
  assert_true(@gpui.parse_hex_color("#12345") is None)
  assert_true(@gpui.parse_hex_color("123456") is None)
  assert_true(@gpui.parse_hex_color("#gggggg") is None)
}

///|
test "rounded_rect_coverage handles center, corners, arcs and zero radius" {
  assert_eq(@gpui.rounded_rect_coverage(50, 50, 100, 100, 20.0), 1.0)
  assert_eq(@gpui.rounded_rect_coverage(0, 0, 100, 100, 10.0), 0.0)
  //
  let arc = @gpui.rounded_rect_coverage(3, 2, 100, 100, 10.0)
  assert_true(arc > 0.0 && arc < 1.0)
  //
  assert_eq(@gpui.rounded_rect_coverage(10, 10, 100, 100, 0.0), 1.0)
  assert_eq(@gpui.rounded_rect_coverage(0, 0, 100, 100, 0.0), 1.0)
  assert_eq(@gpui.rounded_rect_coverage(-2, 10, 100, 100, 0.0), 0.0)
}

///|
test "empty paths render the background color" {
  let img = @gpui.rasterize_paths([], 3, 2, bg="#102030")
  assert_eq(img.width, 3)
  assert_eq(img.height, 2)
  assert_eq(img.rgba.length(), 3 * 2 * 4)
  for y in 0..<2 {
    for x in 0..<3 {
      assert_eq(pixel_at(img, x, y), (16, 32, 48, 255))
    }
  }
  //
  let default_img = @gpui.rasterize_paths([], 2, 2)
  assert_eq(pixel_at(default_img, 0, 0), (0, 0, 0, 255))
}

///|
test "axis-aligned rectangle fill covers exactly its interior" {
  let path = @gpui.canvas_path(
    rect_commands(0.25, 0.25, 0.75, 0.75),
    fill="#ff0000",
  )
  let img = @gpui.rasterize_paths([path], 16, 16, supersample=1)
  assert_eq(pixel_at(img, 8, 8), (255, 0, 0, 255))
  assert_eq(pixel_at(img, 5, 5), (255, 0, 0, 255))
  assert_eq(pixel_at(img, 1, 1), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 3, 8), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 12, 8), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 8, 3), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 8, 12), (0, 0, 0, 255))
}

///|
test "even-odd fill punches a hole in concentric subpaths" {
  let commands = []
  for c in rect_commands(0.05, 0.05, 0.95, 0.95) {
    commands.push(c)
  }
  for c in rect_commands(0.35, 0.35, 0.65, 0.65) {
    commands.push(c)
  }
  let path = @gpui.canvas_path(commands, fill="#00ff00")
  let img = @gpui.rasterize_paths([path], 20, 20, supersample=1)
  //
  assert_eq(pixel_at(img, 10, 10), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 2, 10), (0, 255, 0, 255))
  assert_eq(pixel_at(img, 17, 10), (0, 255, 0, 255))
  assert_eq(pixel_at(img, 10, 2), (0, 255, 0, 255))
  assert_eq(pixel_at(img, 10, 17), (0, 255, 0, 255))
}

///|
test "semi-transparent fill blends over background" {
  let path = full_rect_path("#ff000080")
  let img = @gpui.rasterize_paths([path], 4, 4, bg="#0000ff", supersample=1)
  assert_eq(pixel_at(img, 2, 2), (128, 0, 127, 255))
}

///|
test "quadratic and cubic curves fill inside their convex hull" {
  let quad = @gpui.canvas_path(
    [
      @gpui.path_move(0.1, 0.5),
      @gpui.path_quad(0.5, 0.1, 0.9, 0.5),
      @gpui.path_close(),
    ],
    fill="#ffffff",
  )
  let quad_img = @gpui.rasterize_paths([quad], 32, 32, supersample=2)
  assert_eq(pixel_at(quad_img, 16, 13), (255, 255, 255, 255))
  assert_eq(pixel_at(quad_img, 16, 19), (0, 0, 0, 255))
  assert_eq(pixel_at(quad_img, 16, 3), (0, 0, 0, 255))
  //
  let cubic = @gpui.canvas_path(
    [
      @gpui.path_move(0.1, 0.5),
      @gpui.path_cubic(0.25, 0.1, 0.75, 0.1, 0.9, 0.5),
      @gpui.path_close(),
    ],
    fill="#ffffff",
  )
  let cubic_img = @gpui.rasterize_paths([cubic], 32, 32, supersample=2)
  assert_eq(pixel_at(cubic_img, 16, 13), (255, 255, 255, 255))
  assert_eq(pixel_at(cubic_img, 16, 19), (0, 0, 0, 255))
  assert_eq(pixel_at(cubic_img, 16, 3), (0, 0, 0, 255))
}

///|
test "horizontal, vertical and diagonal strokes have consistent width" {
  let make_img = fn(cmds : Array[@json.Json], width : Double) {
    let path = @gpui.canvas_path(cmds, stroke="#ffffff", width~)
    @gpui.rasterize_paths([path], 64, 64, supersample=1)
  }
  //
  let h2 = make_img([@gpui.path_move(0.1, 0.5), @gpui.path_line(0.9, 0.5)], 2.0)
  assert_eq(pixel_at(h2, 32, 31), (255, 255, 255, 255))
  assert_eq(pixel_at(h2, 32, 32), (255, 255, 255, 255))
  assert_eq(pixel_at(h2, 32, 30), (0, 0, 0, 255))
  assert_eq(pixel_at(h2, 32, 33), (0, 0, 0, 255))
  //
  let h6 = make_img([@gpui.path_move(0.1, 0.5), @gpui.path_line(0.9, 0.5)], 6.0)
  assert_eq(pixel_at(h6, 32, 29), (255, 255, 255, 255))
  assert_eq(pixel_at(h6, 32, 34), (255, 255, 255, 255))
  assert_eq(pixel_at(h6, 32, 28), (0, 0, 0, 255))
  assert_eq(pixel_at(h6, 32, 35), (0, 0, 0, 255))
  //
  let v2 = make_img([@gpui.path_move(0.5, 0.1), @gpui.path_line(0.5, 0.9)], 2.0)
  assert_eq(pixel_at(v2, 31, 32), (255, 255, 255, 255))
  assert_eq(pixel_at(v2, 32, 32), (255, 255, 255, 255))
  assert_eq(pixel_at(v2, 30, 32), (0, 0, 0, 255))
  assert_eq(pixel_at(v2, 33, 32), (0, 0, 0, 255))
  //
  let d2 = make_img([@gpui.path_move(0.1, 0.1), @gpui.path_line(0.9, 0.9)], 2.0)
  assert_eq(pixel_at(d2, 32, 32), (255, 255, 255, 255))
  assert_eq(pixel_at(d2, 16, 16), (255, 255, 255, 255))
  assert_eq(pixel_at(d2, 32, 40), (0, 0, 0, 255))
  //
  let d6 = make_img([@gpui.path_move(0.1, 0.1), @gpui.path_line(0.9, 0.9)], 6.0)
  assert_eq(pixel_at(d6, 32, 35), (255, 255, 255, 255))
  assert_eq(pixel_at(d6, 32, 40), (0, 0, 0, 255))
}

///|
test "dashed strokes alternate painted and unpainted spans" {
  let path = @gpui.canvas_path(
    [@gpui.path_move(0.0, 0.5), @gpui.path_line(1.0, 0.5)],
    stroke="#ffffff",
    width=2.0,
    dash=[6.0, 6.0],
  )
  let img = @gpui.rasterize_paths([path], 128, 8, supersample=1)
  for x in [3, 15, 27, 39, 51] {
    assert_eq(pixel_at(img, x, 4), (255, 255, 255, 255))
  }
  for x in [9, 21, 33, 45, 57] {
    assert_eq(pixel_at(img, x, 4), (0, 0, 0, 255))
  }
  //
  let mut runs = 0
  let mut painted = false
  for x in 0..<128 {
    let p = pixel_at(img, x, 4)
    let is_painted = p == (255, 255, 255, 255)
    if is_painted && !painted {
      runs += 1
    }
    painted = is_painted
  }
  assert_true(runs >= 8)
}

///|
test "stroke_scale scales stroke width and dashes together" {
  let path = @gpui.canvas_path(
    [@gpui.path_move(0.0, 0.5), @gpui.path_line(1.0, 0.5)],
    stroke="#ffffff",
    width=2.0,
    dash=[6.0, 6.0],
  )
  let img = @gpui.rasterize_paths(
    [path],
    128,
    16,
    supersample=1,
    stroke_scale=2.0,
  )
  // Width 4 → rows 6..9 on a 16px canvas centered at y=8.
  assert_eq(pixel_at(img, 6, 6), (255, 255, 255, 255))
  assert_eq(pixel_at(img, 6, 9), (255, 255, 255, 255))
  assert_eq(pixel_at(img, 6, 5), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 6, 10), (0, 0, 0, 255))
  // Dash 12 on / 12 off at x=6 is painted, x=18 is in a gap.
  assert_eq(pixel_at(img, 6, 8), (255, 255, 255, 255))
  assert_eq(pixel_at(img, 18, 8), (0, 0, 0, 255))
  assert_eq(pixel_at(img, 24, 8), (255, 255, 255, 255))
}

///|
test "semi-transparent polyline has uniform alpha at shared vertices" {
  let path = @gpui.canvas_path(
    [
      @gpui.path_move(0.1, 0.5),
      @gpui.path_line(0.5, 0.5),
      @gpui.path_line(0.9, 0.5),
    ],
    stroke="#ff000080",
    width=6.0,
  )
  let img = @gpui.rasterize_paths([path], 32, 32, bg="#0000ff", supersample=1)
  let a = pixel_at(img, 8, 16)
  let b = pixel_at(img, 16, 16)
  let c = pixel_at(img, 24, 16)
  assert_eq(a, b)
  assert_eq(b, c)
  assert_true(a != (0, 0, 255, 255))
}

///|
test "supersampling adds anti-aliased edge pixels" {
  let path = @gpui.canvas_path(
    [
      @gpui.path_move(0.1, 0.1),
      @gpui.path_line(0.9, 0.2),
      @gpui.path_line(0.2, 0.9),
      @gpui.path_close(),
    ],
    fill="#ffffff",
  )
  let crisp = @gpui.rasterize_paths([path], 32, 32, supersample=1)
  for y in 0..<32 {
    for x in 0..<32 {
      let r = pixel_at(crisp, x, y).0
      assert_true(r == 0 || r == 255)
    }
  }
  //
  let smooth = @gpui.rasterize_paths([path], 32, 32, supersample=2)
  let mut intermediate = false
  for y in 0..<32 {
    for x in 0..<32 {
      let r = pixel_at(smooth, x, y).0
      if r > 0 && r < 255 {
        intermediate = true
      }
    }
  }
  assert_true(intermediate)
}
