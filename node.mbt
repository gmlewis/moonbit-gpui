// The element tree a MoonBit app builds each frame.

///|
/// The kind of a node.
pub enum NodeKind {
  Element
  Text
  Input
  Editor
}

///|
/// One node: a styled element or a plain text run.
pub struct Node {
  kind : NodeKind
  tag : String
  value : String
  placeholder : String
  mut named : String
  mut data : @json.Json
  mut style : Style
  mut drag : @json.Json
  mut capture_bounds : Bool
  mut mouse_window : Array[String]
  events : Array[(String, (Event) -> Unit)]
  children : Array[Node]
}

///|
/// An element.
pub fn el(tag : String) -> Node {
  {
    kind: Element,
    tag,
    value: "",
    placeholder: "",
    named: "",
    data: @json.Json::null(),
    style: Style::new(),
    drag: @json.Json::null(),
    capture_bounds: false,
    mouse_window: [],
    events: [],
    children: [],
  }
}

///|
/// A plain text run.
pub fn text(value : String) -> Node {
  {
    kind: Text,
    tag: "",
    value,
    placeholder: "",
    named: "",
    data: @json.Json::null(),
    style: Style::new(),
    drag: @json.Json::null(),
    capture_bounds: false,
    mouse_window: [],
    events: [],
    children: [],
  }
}

///|
/// A `div`.
pub fn div() -> Node {
  el("div")
}

///|
/// A styled text element. Use its style methods for size and color.
pub fn text_view(value : String) -> Node {
  div().child(text(value))
}

///|
/// A full-width text paragraph that wraps and can shrink inside a column.
/// Use this instead of `text_view` for long prose; short labels should keep
/// their intrinsic width.
pub fn paragraph(value : String) -> Node {
  div().w_full().min_w(0).child(text(value))
}

///|
/// A single-line text field with a real GPUI focus handle and cursor.
pub fn input(
  value : String,
  placeholder : String,
  on_change~ : ((Event) -> Unit)? = None,
  on_submit~ : ((Event) -> Unit)? = None,
) -> Node {
  let node = {
    kind: Input,
    tag: "",
    value,
    placeholder,
    named: "",
    data: @json.Json::null(),
    style: Style::new(),
    drag: @json.Json::null(),
    capture_bounds: false,
    mouse_window: [],
    events: [],
    children: [],
  }
  match on_change {
    Some(handler) => node.on("change", handler) |> ignore
    None => ()
  }
  match on_submit {
    Some(handler) => node.on("submit", handler) |> ignore
    None => ()
  }
  node
}

///|
/// A multi-line text editor: selection, clipboard, undo/redo, line-oriented
/// caret movement. Every edit emits `change` with the full value; ⌘Enter emits
/// `submit`.
pub fn editor(
  value : String,
  placeholder : String,
  on_change~ : ((Event) -> Unit)? = None,
  on_submit~ : ((Event) -> Unit)? = None,
) -> Node {
  let node = {
    kind: Editor,
    tag: "",
    value,
    placeholder,
    named: "",
    data: @json.Json::null(),
    style: Style::new(),
    drag: @json.Json::null(),
    capture_bounds: false,
    mouse_window: [],
    events: [],
    children: [],
  }
  match on_change {
    Some(handler) => node.on("change", handler) |> ignore
    None => ()
  }
  match on_submit {
    Some(handler) => node.on("submit", handler) |> ignore
    None => ()
  }
  node
}

///|
/// An image from a local path.
pub fn image(src : String, width~ : Int32 = 0, height~ : Int32 = 0) -> Node {
  let node = el("img")
  node.data = @json.Json::string(src)
  if width > 0 {
    node.w(width) |> ignore
  }
  if height > 0 {
    node.h(height) |> ignore
  }
  node
}

///|
/// An image that shows `loading` while the asset resolves and `fallback` when
/// it cannot be found. The loading subtree appears after a short delay so a
/// fast local load does not flash it.
pub fn image_with(src : String, loading : Node, fallback : Node) -> Node {
  let node = el("img_request")
  node.data = @json.Json::string(src)
  node.child(loading) |> ignore
  node.child(fallback) |> ignore
  node
}

///|
/// A tinted SVG image from a local path.
pub fn svg(
  src : String,
  color~ : String = "#ededed",
  width~ : Int32 = 0,
  height~ : Int32 = 0,
) -> Node {
  let node = el("svg")
  node.data = @json.Json::string(src)
  node.text_color(color) |> ignore
  if width > 0 {
    node.w(width) |> ignore
  }
  if height > 0 {
    node.h(height) |> ignore
  }
  node
}

///|
/// A virtualized fixed-height list. Only visible rows are built, by calling
/// `rows(index)` for each visible index. The key must stay stable across
/// frames; `scroll_to_index` and `list_offset` use it.
pub fn list(key : String, count : Int32, rows : (Int32) -> Node) -> Node {
  list_builders.set(window_id().to_string() + "|" + key, rows)
  let node = el("list")
  node.data = @json.Json::object(
    [
      ("key", @json.Json::string(key)),
      ("count", @json.Json::number(count.to_double())),
    ]
    |> Map::from_array,
  )
  node
}

///|
/// One styled run inside `text_runs`.
pub struct TextSpan {
  text : String
  color : String
  bold : Bool
  italic : Bool
  underline : Bool
  strikethrough : Bool
  background : String
}

///|
pub fn span(
  text : String,
  color~ : String = "",
  bold~ : Bool = false,
  italic~ : Bool = false,
  underline~ : Bool = false,
  strikethrough~ : Bool = false,
  background~ : String = "",
) -> TextSpan {
  { text, color, bold, italic, underline, strikethrough, background, }
}

///|
/// A line of text made of differently styled runs. Use the node's style
/// methods for the base size, family and color.
pub fn text_runs(runs : Array[TextSpan]) -> Node {
  let items = []
  for run in runs {
    items.push(
      @json.Json::object(
        [
          ("text", @json.Json::string(run.text)),
          ("color", @json.Json::string(run.color)),
          ("backgroundColor", @json.Json::string(run.background)),
          ("bold", @json.Json::boolean(run.bold)),
          ("italic", @json.Json::boolean(run.italic)),
          ("underline", @json.Json::boolean(run.underline)),
          ("strikethrough", @json.Json::boolean(run.strikethrough)),
        ]
        |> Map::from_array,
      ),
    )
  }
  let node = el("runs")
  node.data = @json.Json::array(items)
  node
}

///|
/// Tracks the mouse on the whole window while the pointer is over this node.
/// Each event is a `mouseWindow` event whose `x`/`y` are relative to the node
/// and whose `w`/`h` are its measured size, so drags keep working when the
/// pointer leaves the node.
pub fn Node::on_mouse_window(
  self : Node,
  kinds : Array[MouseWindowKind],
) -> Node {
  self.mouse_window = kinds.map(fn(kind) { kind.as_str() })
  self
}

///|
/// Records this node's measured bounds each frame. Read them with
/// `node_bounds` to anchor tooltips and popovers to real geometry.
pub fn Node::capture_bounds(self : Node) -> Node {
  self.capture_bounds = true
  self
}

///|
/// Gives the node a key context. Scoped shortcuts installed with
/// `bind_keys_scoped` fire only while a node with that context has focus.
pub fn Node::key_context(self : Node, context : String) -> Node {
  self.style.set("keyContext", @json.Json::string(context))
  self
}

///|
/// Places a child next to `(x, y)` in window coordinates, avoiding the window
/// edges. Use it for popovers, dropdowns and tooltips. `priority` above zero
/// also defers painting above later siblings.
pub fn anchored(
  child : Node,
  x : Double,
  y : Double,
  corner~ : Anchor = Anchor::TopLeft,
  offset_x~ : Double = 0.0,
  offset_y~ : Double = 0.0,
  snap~ : Bool = true,
  priority~ : Int32 = 0,
) -> Node {
  let node = el("anchored").child(child)
  node.data = @json.Json::object(
    [
      ("x", @json.Json::number(x)),
      ("y", @json.Json::number(y)),
      ("corner", @json.Json::string(corner.as_str())),
      ("offsetX", @json.Json::number(offset_x)),
      ("offsetY", @json.Json::number(offset_y)),
      ("snap", @json.Json::boolean(snap)),
      ("priority", @json.Json::number(priority.to_double())),
    ]
    |> Map::from_array,
  )
  node
}

///|
/// Paints the child after its ancestors and later siblings, at the given
/// priority. Layout still happens in place.
pub fn deferred(child : Node, priority~ : Int32 = 1) -> Node {
  let node = el("deferred").child(child)
  node.data = @json.Json::object(
    [("priority", @json.Json::number(priority.to_double()))] |> Map::from_array,
  )
  node
}

///|
/// One vector path for `canvas_paths`. Coordinates are canvas fractions.
pub struct CanvasPath {
  commands : Array[@json.Json]
  fill : String
  stroke : String
  width : Double
  dash : Array[Double]
}

///|
pub fn path_move(x : Double, y : Double) -> @json.Json {
  @json.Json::array([
    @json.Json::string("move"),
    @json.Json::number(x),
    @json.Json::number(y),
  ])
}

///|
pub fn path_line(x : Double, y : Double) -> @json.Json {
  @json.Json::array([
    @json.Json::string("line"),
    @json.Json::number(x),
    @json.Json::number(y),
  ])
}

///|
pub fn path_quad(
  cx : Double,
  cy : Double,
  x : Double,
  y : Double,
) -> @json.Json {
  @json.Json::array([
    @json.Json::string("quad"),
    @json.Json::number(cx),
    @json.Json::number(cy),
    @json.Json::number(x),
    @json.Json::number(y),
  ])
}

///|
pub fn path_cubic(
  c1x : Double,
  c1y : Double,
  c2x : Double,
  c2y : Double,
  x : Double,
  y : Double,
) -> @json.Json {
  @json.Json::array([
    @json.Json::string("cubic"),
    @json.Json::number(c1x),
    @json.Json::number(c1y),
    @json.Json::number(c2x),
    @json.Json::number(c2y),
    @json.Json::number(x),
    @json.Json::number(y),
  ])
}

///|
pub fn path_arc(
  rx : Double,
  ry : Double,
  rotation : Double,
  large_arc : Bool,
  sweep : Bool,
  x : Double,
  y : Double,
) -> @json.Json {
  @json.Json::array([
    @json.Json::string("arc"),
    @json.Json::number(rx),
    @json.Json::number(ry),
    @json.Json::number(rotation),
    @json.Json::boolean(large_arc),
    @json.Json::boolean(sweep),
    @json.Json::number(x),
    @json.Json::number(y),
  ])
}

///|
pub fn path_close() -> @json.Json {
  @json.Json::array([@json.Json::string("close")])
}

///|
/// A path painted with a fill, a stroke, or both. `width` is in pixels.
pub fn canvas_path(
  commands : Array[@json.Json],
  fill~ : String = "",
  stroke~ : String = "",
  width~ : Double = 2.0,
  dash~ : Array[Double] = [],
) -> CanvasPath {
  { commands, fill, stroke, width, dash, }
}

///|
/// A canvas made only of vector paths.
pub fn canvas_paths(
  paths : Array[CanvasPath],
  width : Int32,
  height : Int32,
) -> Node {
  let items = []
  for path in paths {
    let dashes = []
    for dash in path.dash {
      dashes.push(@json.Json::number(dash))
    }
    items.push(
      @json.Json::object(
        [
          ("type", @json.Json::string("path")),
          ("commands", @json.Json::array(path.commands)),
          ("fill", @json.Json::string(path.fill)),
          ("stroke", @json.Json::string(path.stroke)),
          ("width", @json.Json::number(path.width)),
          ("dash", @json.Json::array(dashes)),
        ]
        |> Map::from_array,
      ),
    )
  }
  let node = el("canvas").w(width).h(height)
  node.data = @json.Json::array(items)
  node
}

///|
/// A single custom-paint instruction. Coordinates are fractions of the canvas.
pub struct CanvasOp {
  kind : String
  x : Double
  y : Double
  w : Double
  h : Double
  color : String
  radius : Double
  text : String
  size : Double
}

///|
pub fn canvas_rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  color : String,
  radius~ : Double = 0.0,
) -> CanvasOp {
  { kind: "rect", x, y, w, h, color, radius, text: "", size: 0.0, }
}

///|
pub fn canvas_circle(
  cx : Double,
  cy : Double,
  r : Double,
  color : String,
) -> CanvasOp {
  {
    kind: "circle",
    x: cx - r,
    y: cy - r,
    w: r * 2.0,
    h: r * 2.0,
    color,
    radius: r,
    text: "",
    size: 0.0,
  }
}

///|
/// A line from `(x1, y1)` to `(x2, y2)`, in fractions of the canvas box.
/// `thickness` is a fraction of the canvas height.
pub fn canvas_line(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  color : String,
  thickness~ : Double = 0.002,
) -> CanvasOp {
  {
    kind: "line",
    x: x1,
    y: y1,
    w: x2,
    h: y2,
    color,
    radius: thickness,
    text: "",
    size: 0.0,
  }
}

///|
/// A single line of text at `(x, y)` in fractions of the canvas box.
/// `size` is an absolute pixel font size.
pub fn canvas_text(
  x : Double,
  y : Double,
  text : String,
  color : String,
  size~ : Double = 12.0,
) -> CanvasOp {
  { kind: "text", x, y, w: 0.0, h: 0.0, color, radius: 0.0, text, size, }
}

///|
fn CanvasOp::to_json(self : CanvasOp) -> @json.Json {
  @json.Json::object(
    [
      ("type", @json.Json::string(self.kind)),
      ("x", @json.Json::number(self.x)),
      ("y", @json.Json::number(self.y)),
      ("w", @json.Json::number(self.w)),
      ("h", @json.Json::number(self.h)),
      ("color", @json.Json::string(self.color)),
      ("radius", @json.Json::number(self.radius)),
      ("text", @json.Json::string(self.text)),
      ("size", @json.Json::number(self.size)),
    ]
    |> Map::from_array,
  )
}

///|
/// A custom-painted canvas.
pub fn canvas(ops : Array[CanvasOp], width : Int32, height : Int32) -> Node {
  let node = el("canvas").w(width).h(height)
  let items = []
  for op in ops {
    items.push(op.to_json())
  }
  node.data = @json.Json::array(items)
  node
}

///|
/// A flexible spacer.
pub fn spacer() -> Node {
  div().grow(1.0).basis(0)
}

///|
/// A vertical stack.
pub fn column(children : Array[Node]) -> Node {
  div().flex_col().children(children)
}

///|
/// A horizontal row.
pub fn row(children : Array[Node]) -> Node {
  div().flex_row().children(children)
}

///|
/// Appends one child.
pub fn Node::child(self : Node, child : Node) -> Node {
  self.children.push(child)
  self
}

///|
/// Appends several children.
pub fn Node::children(self : Node, children : Array[Node]) -> Node {
  for child in children {
    self.children.push(child)
  }
  self
}

///|
/// Gives the node a stable, app-chosen id. Use it with `focus`, `scroll_to`,
/// and to keep event ids readable. Ids must be unique in the tree.
pub fn Node::named(self : Node, id : String) -> Node {
  self.named = id
  self
}

///|
/// Registers an event handler.
pub fn Node::on(self : Node, event : String, handler : (Event) -> Unit) -> Node {
  self.events.push((event, handler))
  self
}

///|
/// A click handler.
pub fn Node::on_click(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("click", handler)
}

///|
/// A mouse-down handler.
pub fn Node::on_mouse_down(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("mouseDown", handler)
}

///|
/// A mouse-up handler.
pub fn Node::on_mouse_up(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("mouseUp", handler)
}

///|
/// Handle a mouse press that lands outside this node (e.g. click-away to
/// dismiss a popover). Fires for any button.
pub fn Node::on_mouse_down_out(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("mouseDownOut", handler)
}

///|
/// Handle a mouse release that lands outside this node (any button), for
/// example to end a drag that started inside the node.
pub fn Node::on_mouse_up_out(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("mouseUpOut", handler)
}

///|
/// Handle the pointer leaving the node's bounds.
pub fn Node::on_mouse_exit(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("mouseExit", handler)
}

///|
/// Handle a click with a non-primary button (middle or right).
pub fn Node::on_aux_click(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("auxClick", handler)
}

///|
/// A mouse-move handler.
pub fn Node::on_mouse_move(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("mouseMove", handler)
}

///|
/// A hover enter/leave handler.
pub fn Node::on_hover(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("hover", handler)
}

///|
/// A scroll-wheel handler.
pub fn Node::on_scroll(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("scroll", handler)
}

///|
/// A key-down handler; the element must be focusable.
pub fn Node::on_key_down(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("keyDown", handler)
}

///|
/// A key-up handler.
pub fn Node::on_key_up(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("keyUp", handler)
}

///|
/// A drop handler; the dragged payload is in `event.payload_json()`.
pub fn Node::on_drop(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("drop", handler)
}

///|
/// Called when this node receives keyboard focus.
pub fn Node::on_focus(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("focus", handler)
}

///|
/// Called when this node loses keyboard focus.
pub fn Node::on_blur(self : Node, handler : (Event) -> Unit) -> Node {
  self.on("blur", handler)
}

///|
/// A JSON string payload for `drag_with`.
pub fn drag_payload(value : String) -> @json.Json {
  @json.Json::string(value)
}

///|
/// Makes this node a drag source with a JSON payload.
pub fn Node::drag_with(
  self : Node,
  payload : @json.Json,
  ghost_color~ : String = "#7c9cff",
  ghost_label~ : String = "drag",
) -> Node {
  self.drag = @json.Json::object(
    [
      ("payload", payload),
      ("ghostColor", @json.Json::string(ghost_color)),
      ("ghostLabel", @json.Json::string(ghost_label)),
    ]
    |> Map::from_array,
  )
  self
}

// ---------------------------------------------------------------------------
// Style shortcuts
// ---------------------------------------------------------------------------

///|
/// Applies a whole style object.
pub fn Node::style(self : Node, style : Style) -> Node {
  self.style = style
  self
}

///|
/// Sets one arbitrary style property.
pub fn Node::style_key(self : Node, key : String, value : @json.Json) -> Node {
  self.style.set(key, value)
  self
}

///|
/// Pads every side.
pub fn Node::p(self : Node, value : Int32) -> Node {
  self.style.padding(value)
  self
}

///|
/// Pads the horizontal axis.
pub fn Node::px(self : Node, value : Int32) -> Node {
  self.style.padding_x(value)
  self
}

///|
/// Pads the vertical axis.
pub fn Node::py(self : Node, value : Int32) -> Node {
  self.style.padding_y(value)
  self
}

///|
/// Pads the top.
pub fn Node::pt(self : Node, value : Int32) -> Node {
  self.style.padding_top(value)
  self
}

///|
/// Pads the right.
pub fn Node::pr(self : Node, value : Int32) -> Node {
  self.style.padding_right(value)
  self
}

///|
/// Pads the bottom.
pub fn Node::pb(self : Node, value : Int32) -> Node {
  self.style.padding_bottom(value)
  self
}

///|
/// Pads the left.
pub fn Node::pl(self : Node, value : Int32) -> Node {
  self.style.padding_left(value)
  self
}

///|
/// Margins every side.
pub fn Node::m(self : Node, value : Int32) -> Node {
  self.style.margin(value)
  self
}

///|
/// Margins the horizontal axis.
pub fn Node::mx(self : Node, value : Int32) -> Node {
  self.style.margin_x(value)
  self
}

///|
/// Margins the vertical axis.
pub fn Node::my(self : Node, value : Int32) -> Node {
  self.style.margin_y(value)
  self
}

///|
/// Margins the top.
pub fn Node::mt(self : Node, value : Int32) -> Node {
  self.style.margin_top(value)
  self
}

///|
/// Margins the bottom.
pub fn Node::mb(self : Node, value : Int32) -> Node {
  self.style.margin_bottom(value)
  self
}

///|
/// Right margin.
pub fn Node::margin_right(self : Node, value : Int32) -> Node {
  self.style.margin_right(value)
  self
}

///|
/// Left margin.
pub fn Node::margin_left(self : Node, value : Int32) -> Node {
  self.style.margin_left(value)
  self
}

///|
/// Sets the child gap.
pub fn Node::gap(self : Node, value : Int32) -> Node {
  self.style.gap(value)
  self
}

///|
/// Sets the row gap.
pub fn Node::row_gap(self : Node, value : Int32) -> Node {
  self.style.row_gap(value)
  self
}

///|
/// Sets the column gap.
pub fn Node::column_gap(self : Node, value : Int32) -> Node {
  self.style.column_gap(value)
  self
}

///|
/// A pixel width.
pub fn Node::w(self : Node, value : Int32) -> Node {
  self.style.width(value)
  self
}

///|
/// A pixel height.
pub fn Node::h(self : Node, value : Int32) -> Node {
  self.style.height(value)
  self
}

///|
/// Full width.
pub fn Node::w_full(self : Node) -> Node {
  self.style.width_full()
  self
}

///|
/// Full height.
pub fn Node::h_full(self : Node) -> Node {
  self.style.height_full()
  self
}

///|
/// A percentage width.
pub fn Node::w_percent(self : Node, value : Double) -> Node {
  self.style.width_percent(value)
  self
}

///|
/// A percentage height.
pub fn Node::h_percent(self : Node, value : Double) -> Node {
  self.style.height_percent(value)
  self
}

///|
/// A minimum width.
pub fn Node::min_w(self : Node, value : Int32) -> Node {
  self.style.min_width(value)
  self
}

///|
/// A minimum height.
pub fn Node::min_h(self : Node, value : Int32) -> Node {
  self.style.min_height(value)
  self
}

///|
/// A maximum width.
pub fn Node::max_w(self : Node, value : Int32) -> Node {
  self.style.max_width(value)
  self
}

///|
/// A maximum height.
pub fn Node::max_h(self : Node, value : Int32) -> Node {
  self.style.max_height(value)
  self
}

///|
/// Flex grow.
pub fn Node::grow(self : Node, value : Double) -> Node {
  self.style.flex_grow(value)
  self
}

///|
/// Flex shrink.
pub fn Node::shrink(self : Node, value : Double) -> Node {
  self.style.flex_shrink(value)
  self
}

///|
/// Flex basis in pixels.
pub fn Node::basis(self : Node, value : Int32) -> Node {
  self.style.flex_basis(value)
  self
}

///|
/// A horizontal flex row.
pub fn Node::flex_row(self : Node) -> Node {
  self.style.flex_row()
  self
}

///|
/// A vertical flex column.
pub fn Node::flex_col(self : Node) -> Node {
  self.style.flex_col()
  self
}

///|
/// Wraps flex children onto new lines.
pub fn Node::flex_wrap(self : Node) -> Node {
  self.style.flex_wrap()
  self
}

///|
/// Wraps flex children in reverse order.
pub fn Node::flex_wrap_reverse(self : Node) -> Node {
  self.style.flex_wrap_reverse()
  self
}

///|
/// Lays children out in a row, right to left.
pub fn Node::flex_row_reverse(self : Node) -> Node {
  self.style.flex_row_reverse()
  self
}

///|
/// Lays children out in a column, bottom to top.
pub fn Node::flex_col_reverse(self : Node) -> Node {
  self.style.flex_col_reverse()
  self
}

///|
/// A CSS grid with this many columns.
pub fn Node::grid(self : Node, columns : Int32) -> Node {
  self.style.grid(columns)
  self
}

///|
/// Aligns this element inside its parent on the cross axis.
pub fn Node::align_self(self : Node, value : AlignItems) -> Node {
  self.style.align_self(value)
  self
}

///|
/// Aligns all children on the cross axis.
pub fn Node::align_items(self : Node, value : AlignItems) -> Node {
  self.style.align_items(value)
  self
}

///|
/// Distributes children along the cross axis of a multi-line container.
pub fn Node::align_content(self : Node, value : AlignContent) -> Node {
  self.style.align_content(value)
  self
}

///|
/// Preferred aspect ratio (width / height).
pub fn Node::aspect_ratio(self : Node, value : Double) -> Node {
  self.style.aspect_ratio(value)
  self
}

///|
/// A square aspect ratio (1:1).
pub fn Node::aspect_square(self : Node) -> Node {
  self.style.aspect_ratio(1.0)
  self
}

///|
/// Places the item starting at this 1-based column line.
pub fn Node::col_start(self : Node, line : Int32) -> Node {
  self.style.col_start(line)
  self
}

///|
/// Places the item starting at this 1-based row line.
pub fn Node::row_start(self : Node, line : Int32) -> Node {
  self.style.row_start(line)
  self
}

///|
/// Centers children on the cross axis.
pub fn Node::items_center(self : Node) -> Node {
  self.style.items_center()
  self
}

///|
/// Aligns children to the start.
pub fn Node::items_start(self : Node) -> Node {
  self.style.items_start()
  self
}

///|
/// Aligns children to the end.
pub fn Node::items_end(self : Node) -> Node {
  self.style.items_end()
  self
}

///|
/// Stretches children across the cross axis.
pub fn Node::items_stretch(self : Node) -> Node {
  self.style.items_stretch()
  self
}

///|
/// Aligns children on their text baseline.
pub fn Node::items_baseline(self : Node) -> Node {
  self.style.items_baseline()
  self
}

///|
/// Centers children on the main axis.
pub fn Node::justify_center(self : Node) -> Node {
  self.style.justify_center()
  self
}

///|
/// Packs children at the start.
pub fn Node::justify_start(self : Node) -> Node {
  self.style.justify_start()
  self
}

///|
/// Packs children at the end.
pub fn Node::justify_end(self : Node) -> Node {
  self.style.justify_end()
  self
}

///|
/// Spreads children between the ends.
pub fn Node::justify_between(self : Node) -> Node {
  self.style.justify_between()
  self
}

///|
/// Centers children along the main axis with equal space around them.
pub fn Node::justify_around(self : Node) -> Node {
  self.style.justify_around()
  self
}

///|
/// Distributes children along the main axis with strictly equal spacing.
pub fn Node::justify_evenly(self : Node) -> Node {
  self.style.justify_evenly()
  self
}

///|
/// Sets how space is distributed along the main axis.
pub fn Node::justify_content(self : Node, value : AlignContent) -> Node {
  self.style.justify_content(value)
  self
}

///|
/// Background color.
pub fn Node::bg(self : Node, color : String) -> Node {
  self.style.bg(color)
  self
}

///|
/// Text color.
pub fn Node::text_color(self : Node, color : String) -> Node {
  self.style.color(color)
  self
}

///|
/// Border width and color.
pub fn Node::border(self : Node, width : Int32, color : String) -> Node {
  self.style.border(width, color)
  self
}

///|
/// A dashed border.
pub fn Node::border_dashed(self : Node) -> Node {
  self.style.border_dashed()
  self
}

///|
/// Sets the border color alone.
pub fn Node::border_color(self : Node, color : String) -> Node {
  self.style.border_color(color)
  self
}

///|
/// Corner radius.
pub fn Node::rounded(self : Node, radius : Int32) -> Node {
  self.style.rounded(radius)
  self
}

///|
/// A shadow preset.
pub fn Node::shadow(self : Node, preset : Shadow) -> Node {
  self.style.shadow(preset)
  self
}

///|
/// Opacity.
pub fn Node::opacity(self : Node, value : Double) -> Node {
  self.style.opacity(value)
  self
}

///|
/// Vertical scrolling.
pub fn Node::overflow_y_scroll(self : Node) -> Node {
  self.style.overflow_y_scroll()
  self
}

///|
/// Horizontal scrolling.
pub fn Node::overflow_x_scroll(self : Node) -> Node {
  self.style.overflow_x_scroll()
  self
}

///|
/// Clips overflow.
pub fn Node::overflow_hidden(self : Node) -> Node {
  self.style.overflow_hidden()
  self
}

///|
/// Clips overflow without a scroll container.
pub fn Node::overflow_clip(self : Node) -> Node {
  self.style.overflow_clip()
  self
}

///|
/// Hides the node entirely, including its layout space.
pub fn Node::display_none(self : Node) -> Node {
  self.style.display_none()
  self
}

///|
/// Lays the node out as a block box.
pub fn Node::display_block(self : Node) -> Node {
  self.style.display_block()
  self
}

///|
/// Lays the node out as a flex container.
pub fn Node::display_flex(self : Node) -> Node {
  self.style.display_flex()
  self
}

///|
/// Lays the node out as a grid container.
pub fn Node::display_grid(self : Node) -> Node {
  self.style.display_grid()
  self
}

///|
/// Invisible but still occupies layout space (gpui `visibility`).
pub fn Node::visibility_hidden(self : Node) -> Node {
  self.style.visibility_hidden()
  self
}

///|
/// Restores visibility after `visibility_hidden`.
pub fn Node::visibility_visible(self : Node) -> Node {
  self.style.visibility_visible()
  self
}

///|
/// Width reserved for scrollbars on scroll containers, in pixels.
pub fn Node::scrollbar_width(self : Node, width : Int32) -> Node {
  self.style.scrollbar_width(width)
  self
}

///|
/// Restricts scrolling to the axis of the initiating gesture.
pub fn Node::restrict_scroll_to_axis(self : Node, value~ : Bool = true) -> Node {
  self.style.restrict_scroll_to_axis(value)
  self
}

///|
/// Allows simultaneous horizontal and vertical scrolling.
pub fn Node::allow_concurrent_scroll(self : Node, value~ : Bool = true) -> Node {
  self.style.allow_concurrent_scroll(value)
  self
}

///|
/// Absolute positioning.
pub fn Node::absolute(self : Node) -> Node {
  self.style.absolute()
  self
}

///|
/// Relative positioning.
pub fn Node::relative(self : Node) -> Node {
  self.style.relative()
  self
}

///|
/// Sets `top`.
pub fn Node::top(self : Node, value : Int32) -> Node {
  self.style.top(value)
  self
}

///|
/// Sets `right`.
pub fn Node::right(self : Node, value : Int32) -> Node {
  self.style.right(value)
  self
}

///|
/// Sets `bottom`.
pub fn Node::bottom(self : Node, value : Int32) -> Node {
  self.style.bottom(value)
  self
}

///|
/// Sets `left`.
pub fn Node::left(self : Node, value : Int32) -> Node {
  self.style.left(value)
  self
}

///|
/// Font size.
pub fn Node::text_size(self : Node, value : Int32) -> Node {
  self.style.font_size(value)
  self
}

///|
/// Font weight.
pub fn Node::font_weight(self : Node, value : Int32) -> Node {
  self.style.font_weight(value)
  self
}

///|
/// Line height.
pub fn Node::line_height(self : Node, value : Int32) -> Node {
  self.style.line_height(value)
  self
}

///|
/// Centers text.
pub fn Node::text_center(self : Node) -> Node {
  self.style.text_center()
  self
}

///|
/// Right-aligns text.
pub fn Node::text_right(self : Node) -> Node {
  self.style.text_right()
  self
}

///|
/// Left-aligns text.
pub fn Node::text_left(self : Node) -> Node {
  self.style.text_left()
  self
}

///|
/// Aligns text with an explicit alignment.
pub fn Node::text_align(self : Node, align : TextAlign) -> Node {
  self.style.text_align(align)
  self
}

///|
/// Highlights the text with a background color.
pub fn Node::text_background(self : Node, color : String) -> Node {
  self.style.text_background(color)
  self
}

///|
/// Truncates text with an ellipsis.
pub fn Node::ellipsis(self : Node) -> Node {
  self.style.ellipsis()
  self
}

///|
/// Truncates text with a leading ellipsis.
pub fn Node::ellipsis_start(self : Node) -> Node {
  self.style.ellipsis_start()
  self
}

///|
/// Truncates the middle of the text with an ellipsis.
pub fn Node::ellipsis_middle(self : Node) -> Node {
  self.style.ellipsis_middle()
  self
}

///|
/// A pointing-hand cursor.
pub fn Node::cursor_pointer(self : Node) -> Node {
  self.style.cursor_pointer()
  self
}

///|
/// Background on hover.
pub fn Node::hover_bg(self : Node, color : String) -> Node {
  self.style.hover_bg(color)
  self
}

///|
/// Text color on hover.
pub fn Node::hover_color(self : Node, color : String) -> Node {
  self.style.hover_color(color)
  self
}

///|
/// Background while pressed.
pub fn Node::active_bg(self : Node, color : String) -> Node {
  self.style.active_bg(color)
  self
}

///|
/// Makes the node focusable, with an optional tab order.
pub fn Node::focusable(
  self : Node,
  tab_index~ : Int32 = 0,
  tab_stop~ : Bool = true,
) -> Node {
  self.style.focusable(true)
  self.style.tab_index(tab_index)
  self.style.tab_stop(tab_stop)
  self
}

///|
/// Draws a border while the node has keyboard focus.
pub fn Node::focus_ring(
  self : Node,
  color : String,
  width~ : Int32 = 2,
) -> Node {
  self.style.focus_ring(color, width)
  self
}

///|
/// Adds a property to the `focusVisibleStyle` refinement, applied while the
/// node has platform-determined keyboard focus (`:focus-visible`).
pub fn Node::focus_visible_style(
  self : Node,
  key : String,
  value : @json.Json,
) -> Node {
  self.style.focus_visible_style(key, value)
  self
}

///|
/// A font family name.
pub fn Node::font_family(self : Node, name : String) -> Node {
  self.style.font_family(name)
  self
}

///|
/// Italic text.
pub fn Node::italic(self : Node) -> Node {
  self.style.italic()
  self
}

///|
/// Underlined text.
pub fn Node::underline(self : Node) -> Node {
  self.style.underline()
  self
}

///|
/// Struck-through text.
pub fn Node::strikethrough(self : Node) -> Node {
  self.style.strikethrough()
  self
}

///|
/// Truncates text after `lines` lines.
pub fn Node::line_clamp(self : Node, lines : Int32) -> Node {
  self.style.line_clamp(lines)
  self
}

///|
/// Turns off `calt` ligatures (for example `fi` stays two glyphs).
pub fn Node::disable_ligatures(self : Node) -> Node {
  self.style.disable_ligatures()
  self
}

///|
/// Sets the cursor shown while hovering this node.
pub fn Node::cursor(self : Node, kind : Cursor) -> Node {
  self.style.cursor(kind)
  self
}

///|
/// A border width on one side.
pub fn Node::border_top(self : Node, width : Int32) -> Node {
  self.style.border_top(width)
  self
}

///|
pub fn Node::border_right(self : Node, width : Int32) -> Node {
  self.style.border_right(width)
  self
}

///|
pub fn Node::border_bottom(self : Node, width : Int32) -> Node {
  self.style.border_bottom(width)
  self
}

///|
pub fn Node::border_left(self : Node, width : Int32) -> Node {
  self.style.border_left(width)
  self
}

///|
/// A two-stop linear gradient background.
pub fn Node::bg_gradient(
  self : Node,
  angle : Double,
  from_color : String,
  to_color : String,
  color_space~ : ColorSpace = ColorSpace::Srgb,
) -> Node {
  self.style.bg_gradient(angle, from_color, to_color, color_space~)
  self
}

///|
/// Fades opacity from `from` to `to` once.
pub fn Node::animate_opacity(
  self : Node,
  from : Double,
  to : Double,
  duration_ms~ : Int32 = 600,
  easing~ : Easing = Easing::EaseOut,
) -> Node {
  self.style.animate_opacity(from, to, duration_ms, easing)
  self
}

///|
/// Pulses opacity between `from` and `to` forever.
pub fn Node::pulse_opacity(
  self : Node,
  from : Double,
  to : Double,
  duration_ms~ : Int32 = 1200,
  easing~ : Easing = Easing::EaseInOut,
) -> Node {
  self.style.pulse_opacity(from, to, duration_ms, easing)
  self
}

// ---------------------------------------------------------------------------
// Style depth
// ---------------------------------------------------------------------------

///|
/// Individual corner radii, clockwise from the top left.
pub fn Node::rounded_corners(
  self : Node,
  top_left : Int32,
  top_right : Int32,
  bottom_right : Int32,
  bottom_left : Int32,
) -> Node {
  self.style.rounded_corners(top_left, top_right, bottom_right, bottom_left)
  self
}

///|
/// Grid rows.
pub fn Node::grid_rows(self : Node, rows : Int32) -> Node {
  self.style.grid_rows(rows)
  self
}

///|
/// Cells spanned in a grid.
pub fn Node::col_span(self : Node, span : Int32) -> Node {
  self.style.col_span(span)
  self
}

///|
/// Rows spanned in a grid.
pub fn Node::row_span(self : Node, span : Int32) -> Node {
  self.style.row_span(span)
  self
}

///|
/// A diagonal slash pattern background.
pub fn Node::pattern_slash(
  self : Node,
  color : String,
  width~ : Double = 1.0,
  interval~ : Double = 6.0,
) -> Node {
  self.style.pattern_slash(color, width~, interval~)
  self
}

///|
/// Underline color, thickness and style.
pub fn Node::underline_style(
  self : Node,
  color~ : String = "",
  thickness~ : Double = 0.0,
  wavy~ : Bool = false,
) -> Node {
  self.style.underline_style(color~, thickness~, wavy~)
  self
}

///|
/// Strikethrough color and thickness.
pub fn Node::strikethrough_style(
  self : Node,
  color~ : String = "",
  thickness~ : Double = 0.0,
) -> Node {
  self.style.strikethrough_style(color~, thickness~)
  self
}

///|
/// `normal` or `nowrap`.
pub fn Node::white_space(self : Node, value : WhiteSpace) -> Node {
  self.style.white_space(value)
  self
}

///|
/// Truncates overflowing text with an ellipsis.
pub fn Node::text_overflow_truncate(self : Node) -> Node {
  self.style.text_overflow_truncate()
  self
}

///|
/// Adds one property to the hover refinement.
pub fn Node::hover_style(self : Node, key : String, value : @json.Json) -> Node {
  self.style.hover_style(key, value)
  self
}

///|
/// Adds one property to the pressed refinement.
pub fn Node::active_style(
  self : Node,
  key : String,
  value : @json.Json,
) -> Node {
  self.style.active_style(key, value)
  self
}

///|
/// Adds one property to the focus refinement.
pub fn Node::focus_style(self : Node, key : String, value : @json.Json) -> Node {
  self.style.focus_style(key, value)
  self
}

// ---------------------------------------------------------------------------
// Serialization
// ---------------------------------------------------------------------------

///|
/// Serializes the tree and registers every event handler under
/// `"<path>|<event>"`.
pub fn Node::to_json(
  self : Node,
  handlers : Map[String, (Event) -> Unit],
  path : String,
) -> @json.Json {
  let path = if self.named.is_empty() { path } else { self.named }
  match self.kind {
    Text => {
      let fields = [
        ("kind", @json.Json::string("text")),
        ("value", @json.Json::string(self.value)),
        ("style", self.style.to_json()),
      ]
      if self.named != "" {
        fields.push(("id", @json.Json::string(self.named)))
      }
      @json.Json::object(Map::from_array(fields))
    }
    Input | Editor => {
      let kind_name = match self.kind {
        Editor => "editor"
        _ => "input"
      }
      let events = []
      for pair in self.events {
        events.push(@json.Json::string(pair.0))
        handlers.set(path + "|" + pair.0, pair.1)
      }
      @json.Json::object(
        [
          ("kind", @json.Json::string(kind_name)),
          ("id", @json.Json::string(path)),
          ("value", @json.Json::string(self.value)),
          ("placeholder", @json.Json::string(self.placeholder)),
          ("style", self.style.to_json()),
          ("events", @json.Json::array(events)),
          ("children", @json.Json::array([])),
        ]
        |> Map::from_array,
      )
    }
    Element => {
      let events = []
      for pair in self.events {
        events.push(@json.Json::string(pair.0))
        handlers.set(path + "|" + pair.0, pair.1)
      }
      let children = []
      let mut index = 0
      for child in self.children {
        children.push(child.to_json(handlers, path + "." + index.to_string()))
        index = index + 1
      }
      let fields = [
        ("kind", @json.Json::string("element")),
        ("id", @json.Json::string(path)),
        ("tag", @json.Json::string(self.tag)),
        ("style", self.style.to_json()),
        ("data", self.data),
        ("drag", self.drag),
        ("events", @json.Json::array(events)),
        ("children", @json.Json::array(children)),
      ]
      if self.capture_bounds {
        fields.push(("captureBounds", @json.Json::boolean(true)))
      }
      if !self.mouse_window.is_empty() {
        fields.push(
          (
            "mouseWindow",
            @json.Json::array(
              self.mouse_window.map(fn(kind) { @json.Json::string(kind) }),
            ),
          ),
        )
      }
      @json.Json::object(Map::from_array(fields))
    }
  }
}

///|
/// How an `image` is fitted inside its box (`objectFit`).
pub fn Node::object_fit(self : Node, fit : ObjectFit) -> Node {
  self.style.object_fit(fit)
  self
}

///|
/// Renders an `image` in grayscale.
pub fn Node::grayscale(self : Node, value : Bool) -> Node {
  self.style.grayscale(value)
  self
}
