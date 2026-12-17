// Pure-MoonBit 2D `CanvasPath` software rasterizer.
//
// Coordinates in `CanvasPath.commands` are normalized fractions of the
// canvas, matching the wire format produced by `canvas_paths`.

///|
/// Straight (non-premultiplied) RGBA pixel buffer, row-major (4 bytes per pixel).
pub(all) struct RasterImage {
  width : Int32
  height : Int32
  rgba : FixedArray[Byte]
}

///|
priv struct RasterSubpath {
  points : Array[(Double, Double)]
  closed : Bool
}

///|
priv struct RasterEdge {
  x0 : Double
  y0 : Double
  x1 : Double
  y1 : Double
}

///|
fn dmin(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn dmax(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn i_min(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn i_max(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn hex_digit(c : Char) -> Int32? {
  let code = c.to_int()
  if code >= 48 && code <= 57 {
    Some(code - 48)
  } else if code >= 65 && code <= 70 {
    Some(code - 55)
  } else if code >= 97 && code <= 102 {
    Some(code - 87)
  } else {
    None
  }
}

///|
/// Parse a CSS hex color (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`) into
/// `(r, g, b, a)` in `0..=255`. Returns `None` for empty or invalid strings.
pub fn parse_hex_color(hex : String) -> (Int32, Int32, Int32, Int32)? {
  let chars = []
  for c in hex {
    chars.push(c)
  }
  if chars.length() < 4 || chars[0] != '#' {
    return None
  }
  let count = chars.length() - 1
  if count != 3 && count != 4 && count != 6 && count != 8 {
    return None
  }
  let digits : Array[Int32] = []
  for i in 1..<chars.length() {
    match hex_digit(chars[i]) {
      Some(value) => digits.push(value)
      None => return None
    }
  }
  match count {
    3 => Some((digits[0] * 17, digits[1] * 17, digits[2] * 17, 255))
    4 => Some((digits[0] * 17, digits[1] * 17, digits[2] * 17, digits[3] * 17))
    6 =>
      Some(
        (
          digits[0] * 16 + digits[1],
          digits[2] * 16 + digits[3],
          digits[4] * 16 + digits[5],
          255,
        ),
      )
    _ =>
      Some(
        (
          digits[0] * 16 + digits[1],
          digits[2] * 16 + digits[3],
          digits[4] * 16 + digits[5],
          digits[6] * 16 + digits[7],
        ),
      )
  }
}

///|
/// Compute anti-aliased alpha coverage `[0.0, 1.0]` for pixel `(x, y)` inside a
/// `width × height` rounded rectangle of corner `radius` (in pixels).
/// Useful for compositing a rasterized canvas cleanly into a rounded GPUI container.
pub fn rounded_rect_coverage(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
  radius : Double,
) -> Double {
  if width <= 0 || height <= 0 {
    return 0.0
  }
  let w = width.to_double()
  let h = height.to_double()
  let limit = dmin(w, h) / 2.0
  let r = dmin(dmax(radius, 0.0), limit)
  let px = x.to_double() + 0.5 - w / 2.0
  let py = y.to_double() + 0.5 - h / 2.0
  let qx = px.abs() - w / 2.0 + r
  let qy = py.abs() - h / 2.0 + r
  let mx = dmax(qx, 0.0)
  let my = dmax(qy, 0.0)
  let outside = (mx * mx + my * my).sqrt()
  let inside = dmin(dmax(qx, qy), 0.0)
  let dist = outside + inside - r
  (0.5 - dist).clamp(min=0.0, max=1.0)
}

///|
fn json_number_at(items : Array[@json.Json], index : Int32) -> Double {
  match items[index] {
    @json.Json::Number(value, ..) => value
    _ => 0.0
  }
}

///|
fn distance(x0 : Double, y0 : Double, x1 : Double, y1 : Double) -> Double {
  let dx = x1 - x0
  let dy = y1 - y0
  (dx * dx + dy * dy).sqrt()
}

///|
fn curve_segments(
  x0 : Double,
  y0 : Double,
  cx : Double,
  cy : Double,
  x1 : Double,
  y1 : Double,
) -> Int32 {
  let length = distance(x0, y0, cx, cy) + distance(cx, cy, x1, y1)
  let n = (length / 8.0).ceil().to_int()
  if n < 8 {
    8
  } else if n > 64 {
    64
  } else {
    n
  }
}

///|
fn cubic_segments(
  x0 : Double,
  y0 : Double,
  c1x : Double,
  c1y : Double,
  c2x : Double,
  c2y : Double,
  x1 : Double,
  y1 : Double,
) -> Int32 {
  let length = distance(x0, y0, c1x, c1y) +
    distance(c1x, c1y, c2x, c2y) +
    distance(c2x, c2y, x1, y1)
  let n = (length / 8.0).ceil().to_int()
  if n < 8 {
    8
  } else if n > 64 {
    64
  } else {
    n
  }
}

///|
fn parse_subpaths(
  commands : Array[@json.Json],
  ss_w : Double,
  ss_h : Double,
) -> Array[RasterSubpath] {
  let subpaths : Array[RasterSubpath] = []
  let mut current : Array[(Double, Double)] = []
  let mut closed = false
  let mut has_current = false
  let mut cur_x = 0.0
  let mut cur_y = 0.0
  for command in commands {
    guard command is @json.Json::Array(items) && items.length() > 0 else {
      continue
    }
    guard items[0] is @json.Json::String(kind) else { continue }
    match kind {
      "move" => {
        if has_current && current.length() > 0 {
          subpaths.push({ points: current, closed, })
        }
        let x = if items.length() >= 3 {
          json_number_at(items, 1) * ss_w
        } else {
          0.0
        }
        let y = if items.length() >= 3 {
          json_number_at(items, 2) * ss_h
        } else {
          0.0
        }
        cur_x = x
        cur_y = y
        current = [(x, y)]
        closed = false
        has_current = true
      }
      "line" => {
        if !has_current {
          cur_x = 0.0
          cur_y = 0.0
          current = [(cur_x, cur_y)]
          closed = false
          has_current = true
        } else if closed {
          let start = (cur_x, cur_y)
          subpaths.push({ points: current, closed: true, })
          current = [start]
          closed = false
        }
        if items.length() >= 3 {
          let x = json_number_at(items, 1) * ss_w
          let y = json_number_at(items, 2) * ss_h
          current.push((x, y))
          cur_x = x
          cur_y = y
        }
      }
      "quad" => {
        if !has_current {
          cur_x = 0.0
          cur_y = 0.0
          current = [(cur_x, cur_y)]
          closed = false
          has_current = true
        } else if closed {
          let start = (cur_x, cur_y)
          subpaths.push({ points: current, closed: true, })
          current = [start]
          closed = false
        }
        if items.length() >= 5 {
          let x0 = cur_x
          let y0 = cur_y
          let cx = json_number_at(items, 1) * ss_w
          let cy = json_number_at(items, 2) * ss_h
          let x1 = json_number_at(items, 3) * ss_w
          let y1 = json_number_at(items, 4) * ss_h
          let n = curve_segments(x0, y0, cx, cy, x1, y1)
          for i in 1..<n {
            let t = i.to_double() / n.to_double()
            let mt = 1.0 - t
            let x = mt * mt * x0 + 2.0 * mt * t * cx + t * t * x1
            let y = mt * mt * y0 + 2.0 * mt * t * cy + t * t * y1
            current.push((x, y))
          }
          current.push((x1, y1))
          cur_x = x1
          cur_y = y1
        }
      }
      "cubic" => {
        if !has_current {
          cur_x = 0.0
          cur_y = 0.0
          current = [(cur_x, cur_y)]
          closed = false
          has_current = true
        } else if closed {
          let start = (cur_x, cur_y)
          subpaths.push({ points: current, closed: true, })
          current = [start]
          closed = false
        }
        if items.length() >= 7 {
          let x0 = cur_x
          let y0 = cur_y
          let c1x = json_number_at(items, 1) * ss_w
          let c1y = json_number_at(items, 2) * ss_h
          let c2x = json_number_at(items, 3) * ss_w
          let c2y = json_number_at(items, 4) * ss_h
          let x1 = json_number_at(items, 5) * ss_w
          let y1 = json_number_at(items, 6) * ss_h
          let n = cubic_segments(x0, y0, c1x, c1y, c2x, c2y, x1, y1)
          for i in 1..<n {
            let t = i.to_double() / n.to_double()
            let mt = 1.0 - t
            let mt2 = mt * mt
            let t2 = t * t
            let x = mt2 * mt * x0 +
              3.0 * mt2 * t * c1x +
              3.0 * mt * t2 * c2x +
              t2 * t * x1
            let y = mt2 * mt * y0 +
              3.0 * mt2 * t * c1y +
              3.0 * mt * t2 * c2y +
              t2 * t * y1
            current.push((x, y))
          }
          current.push((x1, y1))
          cur_x = x1
          cur_y = y1
        }
      }
      "close" =>
        if has_current && current.length() > 0 {
          closed = true
          cur_x = current[0].0
          cur_y = current[0].1
        }
      _ => ()
    }
  }
  if has_current && current.length() > 0 {
    subpaths.push({ points: current, closed, })
  }
  subpaths
}

///|
fn to_byte_clamped(value : Double) -> Byte {
  let n = (value + 0.5).floor().to_int()
  if n < 0 {
    (0).to_byte()
  } else if n > 255 {
    (255).to_byte()
  } else {
    n.to_byte()
  }
}

///|
fn blend_pixel(
  buf : FixedArray[Byte],
  offset : Int32,
  color : (Int32, Int32, Int32, Int32),
) -> Unit {
  let (sr, sg, sb, sa) = color
  if sa <= 0 {
    return
  }
  if sa >= 255 {
    buf[offset] = sr.to_byte()
    buf[offset + 1] = sg.to_byte()
    buf[offset + 2] = sb.to_byte()
    buf[offset + 3] = (255).to_byte()
    return
  }
  let da = buf[offset + 3].to_int()
  if da <= 0 {
    buf[offset] = sr.to_byte()
    buf[offset + 1] = sg.to_byte()
    buf[offset + 2] = sb.to_byte()
    buf[offset + 3] = sa.to_byte()
    return
  }
  let sa_f = sa.to_double() / 255.0
  let da_f = da.to_double() / 255.0
  let inv = 1.0 - sa_f
  let out_a = sa_f + da_f * inv
  let dr = buf[offset].to_int().to_double()
  let dg = buf[offset + 1].to_int().to_double()
  let db = buf[offset + 2].to_int().to_double()
  let out_r = (sr.to_double() * sa_f + dr * da_f * inv) / out_a
  let out_g = (sg.to_double() * sa_f + dg * da_f * inv) / out_a
  let out_b = (sb.to_double() * sa_f + db * da_f * inv) / out_a
  buf[offset] = to_byte_clamped(out_r)
  buf[offset + 1] = to_byte_clamped(out_g)
  buf[offset + 2] = to_byte_clamped(out_b)
  buf[offset + 3] = to_byte_clamped(out_a * 255.0)
}

///|
fn fill_subpaths(
  subpaths : Array[RasterSubpath],
  color : (Int32, Int32, Int32, Int32),
  ss_w : Int32,
  ss_h : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let edges : Array[RasterEdge] = []
  let mut min_y = 1.0e30
  let mut max_y = -1.0e30
  for subpath in subpaths {
    let pts = subpath.points
    let n = pts.length()
    if n < 2 {
      continue
    }
    for i in 0..<n {
      let a = pts[i]
      let b = pts[(i + 1) % n]
      if a.1 < min_y {
        min_y = a.1
      }
      if a.1 > max_y {
        max_y = a.1
      }
      if b.1 < min_y {
        min_y = b.1
      }
      if b.1 > max_y {
        max_y = b.1
      }
      if a.1 != b.1 {
        edges.push({ x0: a.0, y0: a.1, x1: b.0, y1: b.1, })
      }
    }
  }
  if edges.is_empty() {
    return
  }
  let y_start = i_max(0, (min_y - 0.5).floor().to_int())
  let y_end = i_min(ss_h, (max_y + 0.5).ceil().to_int() + 1)
  let xs : Array[Double] = []
  for row in y_start..<y_end {
    let y = row.to_double() + 0.5
    xs.clear()
    for edge in edges {
      let y0 = edge.y0
      let y1 = edge.y1
      if (y0 <= y && y < y1) || (y1 <= y && y < y0) {
        let t = (y - y0) / (y1 - y0)
        xs.push(edge.x0 + t * (edge.x1 - edge.x0))
      }
    }
    if xs.length() < 2 {
      continue
    }
    xs.sort()
    let row_offset = row * ss_w
    let mut k = 0
    while k + 1 < xs.length() {
      let left = xs[k]
      let right = xs[k + 1]
      let start = i_max(0, (left - 0.5).ceil().to_int())
      let end = i_min(ss_w, (right - 0.5).ceil().to_int())
      if end > start {
        for x in start..<end {
          blend_pixel(buf, (row_offset + x) * 4, color)
        }
      }
      k += 2
    }
  }
}

///|
fn draw_capsule(
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  half_w : Double,
  ss_w : Int32,
  ss_h : Int32,
  mask : FixedArray[Byte],
  covered : Array[Int32],
) -> Unit {
  let min_x = dmin(x0, x1) - half_w
  let max_x = dmax(x0, x1) + half_w
  let min_y = dmin(y0, y1) - half_w
  let max_y = dmax(y0, y1) + half_w
  let start_x = i_max(0, (min_x - 0.5).ceil().to_int())
  let end_x = i_min(ss_w, (max_x - 0.5).floor().to_int() + 1)
  let start_y = i_max(0, (min_y - 0.5).ceil().to_int())
  let end_y = i_min(ss_h, (max_y - 0.5).floor().to_int() + 1)
  if start_x >= end_x || start_y >= end_y {
    return
  }
  let vx = x1 - x0
  let vy = y1 - y0
  let len2 = vx * vx + vy * vy
  let r2 = half_w * half_w
  for py_i in start_y..<end_y {
    let py = py_i.to_double() + 0.5
    let wy = py - y0
    let row = py_i * ss_w
    for px_i in start_x..<end_x {
      let px = px_i.to_double() + 0.5
      let wx = px - x0
      let t = if len2 > 1.0e-12 {
        ((wx * vx + wy * vy) / len2).clamp(min=0.0, max=1.0)
      } else {
        0.0
      }
      let dx = px - (x0 + t * vx)
      let dy = py - (y0 + t * vy)
      if dx * dx + dy * dy <= r2 {
        let idx = row + px_i
        if mask[idx] == 0 {
          mask[idx] = 1
          covered.push(idx)
        }
      }
    }
  }
}

///|
fn stroke_dashed_subpath(
  pts : Array[(Double, Double)],
  closed : Bool,
  pattern : Array[Double],
  half_w : Double,
  ss_w : Int32,
  ss_h : Int32,
  mask : FixedArray[Byte],
  covered : Array[Int32],
) -> Unit {
  let n = pts.length()
  let seg_count = if closed { n } else { n - 1 }
  let pat_n = pattern.length()
  let mut dash_idx = 0
  let mut pen_down = true
  let mut remaining = pattern[0]
  for s in 0..<seg_count {
    let a = pts[s]
    let b = pts[(s + 1) % n]
    let sx = a.0
    let sy = a.1
    let dx = b.0 - sx
    let dy = b.1 - sy
    let seg_len = (dx * dx + dy * dy).sqrt()
    if seg_len <= 1.0e-9 {
      continue
    }
    let mut pos = 0.0
    while pos < seg_len - 1.0e-9 {
      let mut spins = 0
      while remaining <= 1.0e-9 && spins <= pat_n {
        dash_idx = (dash_idx + 1) % pat_n
        pen_down = !pen_down
        remaining = pattern[dash_idx]
        spins += 1
      }
      if remaining <= 1.0e-9 {
        break
      }
      let left_len = seg_len - pos
      let step = dmin(remaining, left_len)
      if pen_down && step > 1.0e-9 {
        let t0 = pos / seg_len
        let t1 = (pos + step) / seg_len
        draw_capsule(
          sx + dx * t0,
          sy + dy * t0,
          sx + dx * t1,
          sy + dy * t1,
          half_w,
          ss_w,
          ss_h,
          mask,
          covered,
        )
      }
      pos += step
      remaining -= step
    }
  }
}

///|
fn stroke_subpaths(
  subpaths : Array[RasterSubpath],
  color : (Int32, Int32, Int32, Int32),
  width : Double,
  dash : Array[Double],
  stroke_scale : Double,
  ss : Int32,
  ss_w : Int32,
  ss_h : Int32,
  buf : FixedArray[Byte],
  mask : FixedArray[Byte],
  covered : Array[Int32],
) -> Unit {
  let ss_f = ss.to_double()
  let sw = width * stroke_scale * ss_f
  if sw <= 0.0 || color.3 <= 0 {
    return
  }
  let half_w = sw / 2.0
  let pattern : Array[Double] = []
  if dash.length() > 0 {
    for d in dash {
      let value = d * stroke_scale * ss_f
      pattern.push(if value > 0.0 { value } else { 0.0 })
    }
    if pattern.length() % 2 == 1 {
      let original = pattern.length()
      for i in 0..<original {
        pattern.push(pattern[i])
      }
    }
    let mut total = 0.0
    for d in pattern {
      total += d
    }
    if total <= 1.0e-9 {
      pattern.clear()
    }
  }
  for subpath in subpaths {
    let pts = subpath.points
    let n = pts.length()
    if n == 0 {
      continue
    }
    if n == 1 {
      if pattern.is_empty() {
        draw_capsule(
          pts[0].0,
          pts[0].1,
          pts[0].0,
          pts[0].1,
          half_w,
          ss_w,
          ss_h,
          mask,
          covered,
        )
      }
      continue
    }
    if pattern.is_empty() {
      for i in 0..<(n - 1) {
        draw_capsule(
          pts[i].0,
          pts[i].1,
          pts[i + 1].0,
          pts[i + 1].1,
          half_w,
          ss_w,
          ss_h,
          mask,
          covered,
        )
      }
      if subpath.closed {
        draw_capsule(
          pts[n - 1].0,
          pts[n - 1].1,
          pts[0].0,
          pts[0].1,
          half_w,
          ss_w,
          ss_h,
          mask,
          covered,
        )
      }
    } else {
      stroke_dashed_subpath(
        pts,
        subpath.closed,
        pattern,
        half_w,
        ss_w,
        ss_h,
        mask,
        covered,
      )
    }
  }
  for idx in covered {
    blend_pixel(buf, idx * 4, color)
    mask[idx] = 0
  }
  covered.clear()
}

///|
/// Rasterize `paths` (normalized [0, 1] coordinates, matching `canvas_paths`)
/// into a `width × height` RGBA buffer.
/// - `bg`: background hex color (`#rgb`, `#rrggbb`, `#rrggbbaa`, default
///   `"#000000ff"`). Invalid colors fall back to opaque black.
/// - `supersample`: AA supersampling factor `1..=4` (default `2`); values
///   outside the range clamp to it.
/// - `stroke_scale`: multiplier applied to `path.width` and `path.dash`
///   (default `1.0`). Callers whose path widths are authored for a 560px
///   reference canvas pass `stroke_scale=width.to_double() / 560.0`.
/// Non-positive `width`/`height` produce an empty `RasterImage` (0 pixels).
pub fn rasterize_paths(
  paths : Array[CanvasPath],
  width : Int32,
  height : Int32,
  bg? : String,
  supersample? : Int32,
  stroke_scale? : Double,
) -> RasterImage {
  let w = if width < 0 { 0 } else { width }
  let h = if height < 0 { 0 } else { height }
  let bg_color = match bg {
    Some(hex) =>
      match parse_hex_color(hex) {
        Some(color) => color
        None => (0, 0, 0, 255)
      }
    None => (0, 0, 0, 255)
  }
  let ss = match supersample {
    Some(value) => if value < 1 { 1 } else if value > 4 { 4 } else { value }
    None => 2
  }
  let scale = match stroke_scale {
    Some(value) => if value < 0.0 { 0.0 } else { value }
    None => 1.0
  }
  let ss_w = w * ss
  let ss_h = h * ss
  let buf : FixedArray[Byte] = FixedArray::make(ss_w * ss_h * 4, 0)
  let (br, bgc, bb, ba) = bg_color
  let br_b = br.to_byte()
  let bg_b = bgc.to_byte()
  let bb_b = bb.to_byte()
  let ba_b = ba.to_byte()
  for i in 0..<(ss_w * ss_h) {
    let offset = i * 4
    buf[offset] = br_b
    buf[offset + 1] = bg_b
    buf[offset + 2] = bb_b
    buf[offset + 3] = ba_b
  }
  let mask : FixedArray[Byte] = FixedArray::make(ss_w * ss_h, 0)
  let covered : Array[Int32] = []
  for path in paths {
    let subpaths = parse_subpaths(
      path.commands,
      ss_w.to_double(),
      ss_h.to_double(),
    )
    if path.fill != "" {
      match parse_hex_color(path.fill) {
        Some(color) =>
          if color.3 > 0 {
            fill_subpaths(subpaths, color, ss_w, ss_h, buf)
          }
        None => ()
      }
    }
    if path.stroke != "" && path.width > 0.0 {
      match parse_hex_color(path.stroke) {
        Some(color) =>
          if color.3 > 0 {
            stroke_subpaths(
              subpaths,
              color,
              path.width,
              path.dash,
              scale,
              ss,
              ss_w,
              ss_h,
              buf,
              mask,
              covered,
            )
          }
        None => ()
      }
    }
  }
  if ss == 1 {
    return { width: w, height: h, rgba: buf, }
  }
  let rgba : FixedArray[Byte] = FixedArray::make(w * h * 4, 0)
  let inv_count = 1.0 / (ss * ss).to_double()
  for y in 0..<h {
    for x in 0..<w {
      let mut sum_a = 0.0
      let mut sum_r = 0.0
      let mut sum_g = 0.0
      let mut sum_b = 0.0
      for sy in 0..<ss {
        let base = (y * ss + sy) * ss_w + x * ss
        for sx in 0..<ss {
          let offset = (base + sx) * 4
          let a = buf[offset + 3].to_int().to_double()
          sum_a += a
          sum_r += buf[offset].to_int().to_double() * a
          sum_g += buf[offset + 1].to_int().to_double() * a
          sum_b += buf[offset + 2].to_int().to_double() * a
        }
      }
      let out_offset = (y * w + x) * 4
      if sum_a > 0.0 {
        rgba[out_offset] = to_byte_clamped(sum_r / sum_a)
        rgba[out_offset + 1] = to_byte_clamped(sum_g / sum_a)
        rgba[out_offset + 2] = to_byte_clamped(sum_b / sum_a)
        rgba[out_offset + 3] = to_byte_clamped(sum_a * inv_count)
      }
    }
  }
  { width: w, height: h, rgba, }
}
