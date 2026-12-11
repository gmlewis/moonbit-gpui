// The element tree a MoonBit app builds each frame.

///|
/// The kind of a node.
pub enum NodeKind {
  Element
  Text
}

///|
/// One node: a styled element or a plain text run.
pub struct Node {
  kind : NodeKind
  tag : String
  value : String
  mut style : Style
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
    style: Style::new(),
    events: [],
    children: [],
  }
}

///|
/// A plain text run.
pub fn text(value : String) -> Node {
  { kind: Text, tag: "", value, style: Style::new(), events: [], children: [], }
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
/// Wraps flex children.
pub fn Node::flex_wrap(self : Node) -> Node {
  self.style.flex_wrap()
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
/// Corner radius.
pub fn Node::rounded(self : Node, radius : Int32) -> Node {
  self.style.rounded(radius)
  self
}

///|
/// A shadow preset.
pub fn Node::shadow(self : Node, preset : String) -> Node {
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
/// Truncates text with an ellipsis.
pub fn Node::ellipsis(self : Node) -> Node {
  self.style.ellipsis()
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
  match self.kind {
    Text =>
      @json.Json::object(
        [
          ("kind", @json.Json::string("text")),
          ("value", @json.Json::string(self.value)),
        ]
        |> Map::from_array,
      )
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
      @json.Json::object(
        [
          ("kind", @json.Json::string("element")),
          ("id", @json.Json::string(path)),
          ("tag", @json.Json::string(self.tag)),
          ("style", self.style.to_json()),
          ("events", @json.Json::array(events)),
          ("children", @json.Json::array(children)),
        ]
        |> Map::from_array,
      )
    }
  }
}
