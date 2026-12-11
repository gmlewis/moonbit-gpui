// Reusable widgets built from primitives: checkbox, slider, progress,
// divider, scrollbar, tooltip, data table and tree.

///|
/// A checkbox with a label. The whole row toggles.
pub fn checkbox(
  p : Palette,
  label : String,
  checked : Bool,
  on_toggle : () -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .items_center()
  .gap(8)
  .cursor_pointer()
  .on_click(fn(_) { on_toggle() })
  .child(
    @gpui.div()
    .w(16)
    .h(16)
    .rounded(4)
    .border(1, if checked { p.accent } else { p.line })
    .bg(if checked { p.accent } else { p.sunken })
    .flex_row()
    .items_center()
    .justify_center()
    .child(
      @gpui.text_view(if checked { "✓" } else { "" })
      .text_size(11)
      .text_color(p.accent_ink),
    ),
  )
  .child(@gpui.text_view(label).text_size(12).text_color(p.ink))
}

///|
/// A segmented progress bar. `value` is 0..100.
pub fn progress_bar(p : Palette, value : Int32) -> @gpui.Node {
  let clamped = if value < 0 { 0 } else if value > 100 { 100 } else { value }
  @gpui.div()
  .w_full()
  .h(8)
  .rounded(999)
  .bg(p.line)
  .overflow_hidden()
  .child(
    @gpui.div()
    .h_full()
    .w_percent(clamped.to_double())
    .rounded(999)
    .bg(p.accent),
  )
}

///|
/// A one-pixel horizontal rule.
pub fn divider(p : Palette) -> @gpui.Node {
  @gpui.div().h(1).w_full().bg(p.line)
}

///|
/// A draggable slider driven by window-level mouse events, so the drag keeps
/// working when the pointer leaves the track. `value` is 0..100.
pub fn slider(
  p : Palette,
  value : Int32,
  is_dragging : () -> Bool,
  set_dragging : (Bool) -> Unit,
  on_change : (Int32) -> Unit,
) -> @gpui.Node {
  let clamped = if value < 0 { 0 } else if value > 100 { 100 } else { value }
  let track = @gpui.div()
    .h(24)
    .w_full()
    .relative()
    .on_mouse_window("mouseDown,mouseMove,mouseUp")
    .on("mouseWindow", fn(event) {
      let percent = if event.box_w <= 0.0 {
        clamped
      } else {
        (event.x / event.box_w * 100.0).to_int()
      }
      let percent = if percent < 0 {
        0
      } else if percent > 100 {
        100
      } else {
        percent
      }
      match event.mouse_event {
        "mouseDown" =>
          if event.x >= 0.0 &&
            event.x <= event.box_w &&
            event.y >= 0.0 &&
            event.y <= event.box_h {
            set_dragging(true)
            on_change(percent)
          }
        "mouseMove" => if is_dragging() { on_change(percent) }
        "mouseUp" => set_dragging(false)
        _ => ()
      }
    })
    .child(
      @gpui.div().absolute().top(10).left(0).w_full().h(4).rounded(2).bg(p.line),
    )
    .child(
      @gpui.div()
      .absolute()
      .top(10)
      .left(0)
      .w_percent(clamped.to_double())
      .h(4)
      .rounded(2)
      .bg(p.accent),
    )
  @gpui.div()
  .flex_row()
  .items_center()
  .gap(10)
  .child(track.grow(1.0))
  .child(
    @gpui.text_view(clamped.to_string() + "%").text_size(11).text_color(p.dim),
  )
}

///|
/// A custom scrollbar for a `scroll_to`-able node. Drag (or click) the track
/// to scroll; the thumb reflects the current offset.
pub fn custom_scrollbar(
  p : Palette,
  scroll_id : String,
  content_height : Double,
  view_height : Double,
  offset : Double,
  is_dragging : () -> Bool,
  set_dragging : (Bool) -> Unit,
) -> @gpui.Node {
  let ratio = if content_height <= 0.0 {
    1.0
  } else if view_height / content_height > 1.0 {
    1.0
  } else {
    view_height / content_height
  }
  let thumb_height = (ratio * 100.0).to_int()
  let max_offset = if content_height - view_height < 1.0 {
    1.0
  } else {
    content_height - view_height
  }
  let position = (offset / max_offset * (100.0 - ratio * 100.0)).to_int()
  let position = if position < 0 { 0 } else { position }
  @gpui.div()
  .w(8)
  .h_full()
  .relative()
  .rounded(4)
  .bg(p.line)
  .cursor_pointer()
  .on_mouse_window("mouseDown,mouseMove,mouseUp")
  .on("mouseWindow", fn(event) {
    let fraction = if event.box_h <= 0.0 { 0.0 } else { event.y / event.box_h }
    let fraction = if fraction < 0.0 {
      0.0
    } else if fraction > 1.0 {
      1.0
    } else {
      fraction
    }
    match event.mouse_event {
      "mouseDown" =>
        if event.x >= 0.0 && event.x <= event.box_w {
          set_dragging(true)
          @gpui.scroll_to(scroll_id, 0.0, fraction * max_offset)
        }
      "mouseMove" =>
        if is_dragging() {
          @gpui.scroll_to(scroll_id, 0.0, fraction * max_offset)
        }
      "mouseUp" => set_dragging(false)
      _ => ()
    }
  })
  .child(
    @gpui.div()
    .absolute()
    .left(0)
    .top(position)
    .w_full()
    .h(thumb_height)
    .rounded(4)
    .bg(p.faint),
  )
}

///|
/// A hover overlay. The tip is absolutely positioned under the label.
pub fn tooltip(
  p : Palette,
  label : String,
  tip : String,
  open : Bool,
  set_open : (Bool) -> Unit,
) -> @gpui.Node {
  let node = @gpui.div()
    .relative()
    .on_hover(fn(event) { set_open(event.hovered) })
    .child(
      @gpui.div()
      .px(10)
      .py(6)
      .rounded(7)
      .bg(p.sunken)
      .border(1, p.line)
      .child(@gpui.text_view(label).text_size(12).text_color(p.ink)),
    )
  if open {
    node.child(
      @gpui.div()
      .absolute()
      .top(34)
      .left(0)
      .px(9)
      .py(6)
      .rounded(7)
      .bg(p.ink)
      .child(@gpui.text_view(tip).text_size(11).text_color(p.surface)),
    )
  } else {
    node
  }
}

///|
/// A data table with a clickable, sortable header. Cells size equally.
pub fn data_table(
  p : Palette,
  columns : Array[String],
  rows : Array[Array[String]],
  active_column : Int32,
  on_sort : (Int32) -> Unit,
) -> @gpui.Node {
  let header = @gpui.div()
    .flex_row()
    .w_full()
    .gap(8)
    .px(8)
    .py(6)
    .bg(p.sunken)
    .rounded(6)
  for index in 0..<columns.length() {
    let active = index == active_column
    header.child(
      @gpui.div()
      .grow(1.0)
      .basis(0)
      .cursor_pointer()
      .on_click(fn(_) { on_sort(index) })
      .child(
        @gpui.text_view(columns[index] + (if active { " ▾" } else { "" }))
        .text_size(10)
        .font_weight(700)
        .text_color(if active { p.accent } else { p.faint }),
      ),
    )
    |> ignore
  }
  let body = @gpui.div().flex_col().w_full().gap(2)
  for row in rows {
    let line = @gpui.div()
      .flex_row()
      .w_full()
      .gap(8)
      .px(8)
      .py(6)
      .rounded(6)
      .hover_bg(p.sunken)
    for cell in row {
      line.child(
        @gpui.div()
        .grow(1.0)
        .basis(0)
        .child(@gpui.text_view(cell).text_size(11).text_color(p.ink)),
      )
      |> ignore
    }
    body.child(line) |> ignore
  }
  @gpui.div().flex_col().w_full().gap(4).child(header).child(body)
}

///|
/// A two-level expandable tree. Each row is a plain div with a toggle.
pub fn tree_view(
  p : Palette,
  parents : Array[String],
  children : Array[String],
  open : Array[Bool],
  on_toggle : (Int32) -> Unit,
) -> @gpui.Node {
  let rows = @gpui.div().flex_col().w_full().gap(2)
  for index in 0..<parents.length() {
    let expanded = index < open.length() && open[index]
    rows.child(
      @gpui.div()
      .flex_row()
      .items_center()
      .gap(8)
      .px(8)
      .py(5)
      .rounded(6)
      .cursor_pointer()
      .hover_bg(p.sunken)
      .on_click(fn(_) { on_toggle(index) })
      .child(
        @gpui.text_view(if expanded { "▾" } else { "▸" })
        .text_size(11)
        .text_color(p.dim),
      )
      .child(@gpui.text_view(parents[index]).text_size(12).text_color(p.ink)),
    )
    |> ignore
    if expanded {
      rows.child(
        @gpui.div()
        .flex_row()
        .gap(8)
        .px(8)
        .py(4)
        .child(@gpui.div().w(16))
        .child(@gpui.text_view(children[index]).text_size(11).text_color(p.dim)),
      )
      |> ignore
    }
  }
  rows
}

///|
/// A virtual list in a focusable wrapper with Home/End/PgUp/PgDn support.
pub fn key_list(
  p : Palette,
  key : String,
  count : Int32,
  view_height : Int32,
  row_height : Int32,
  rows : (Int32) -> @gpui.Node,
) -> @gpui.Node {
  let page = if row_height > 0 { view_height / row_height } else { 8 }
  @gpui.div()
  .named(key + "-wrap")
  .focusable()
  .focus_ring(p.accent, width=2)
  .rounded(8)
  .on_click(fn(_) { @gpui.focus(key + "-wrap") })
  .on_key_down(fn(event) {
    let top = @gpui.list_offset(key).0
    match event.key {
      "home" => @gpui.scroll_to_index(key, 0)
      "end" => @gpui.scroll_to_index(key, count - 1)
      "pageup" => {
        let target = if top - page < 0 { 0 } else { top - page }
        @gpui.scroll_to_index(key, target)
      }
      "pagedown" => {
        let target = top + page
        @gpui.scroll_to_index(
          key,
          if target > count - 1 {
            count - 1
          } else {
            target
          },
        )
      }
      _ => ()
    }
  })
  .child(@gpui.list(key, count, rows).h(view_height).w_full())
}
