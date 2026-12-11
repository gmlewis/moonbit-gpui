// GPUI style values, serialized as JSON for the native shim.

///|
/// A set of GPUI style properties.
pub struct Style {
  props : Map[String, @json.Json]
}

///|
/// An empty style.
pub fn Style::new() -> Style {
  { props: Map([]), }
}

///|
/// Sets one raw property.
pub fn Style::set(self : Style, key : String, value : @json.Json) -> Unit {
  self.props.set(key, value)
}

///|
/// Sets a pixel value.
pub fn Style::px(self : Style, key : String, value : Int32) -> Unit {
  self.set(key, @json.Json::number(value.to_double()))
}

///|
/// Sets a floating-point value.
pub fn Style::num(self : Style, key : String, value : Double) -> Unit {
  self.set(key, @json.Json::number(value))
}

///|
/// Sets a string value.
pub fn Style::text(self : Style, key : String, value : String) -> Unit {
  self.set(key, @json.Json::string(value))
}

///|
/// Sets a percentage dimension.
pub fn Style::percent(self : Style, key : String, value : Double) -> Unit {
  self.text(key, value.to_string() + "%")
}

///|
pub fn Style::padding(self : Style, value : Int32) -> Unit {
  self.px("padding", value)
}

///|
pub fn Style::padding_x(self : Style, value : Int32) -> Unit {
  self.px("paddingX", value)
}

///|
pub fn Style::padding_y(self : Style, value : Int32) -> Unit {
  self.px("paddingY", value)
}

///|
pub fn Style::padding_top(self : Style, value : Int32) -> Unit {
  self.px("paddingTop", value)
}

///|
pub fn Style::padding_right(self : Style, value : Int32) -> Unit {
  self.px("paddingRight", value)
}

///|
pub fn Style::padding_bottom(self : Style, value : Int32) -> Unit {
  self.px("paddingBottom", value)
}

///|
pub fn Style::padding_left(self : Style, value : Int32) -> Unit {
  self.px("paddingLeft", value)
}

///|
pub fn Style::margin(self : Style, value : Int32) -> Unit {
  self.px("margin", value)
}

///|
pub fn Style::margin_x(self : Style, value : Int32) -> Unit {
  self.px("marginX", value)
}

///|
pub fn Style::margin_y(self : Style, value : Int32) -> Unit {
  self.px("marginY", value)
}

///|
pub fn Style::margin_top(self : Style, value : Int32) -> Unit {
  self.px("marginTop", value)
}

///|
pub fn Style::margin_bottom(self : Style, value : Int32) -> Unit {
  self.px("marginBottom", value)
}

///|
/// Right margin.
pub fn Style::margin_right(self : Style, value : Int32) -> Unit {
  self.px("marginRight", value)
}

///|
/// Left margin.
pub fn Style::margin_left(self : Style, value : Int32) -> Unit {
  self.px("marginLeft", value)
}

///|
pub fn Style::gap(self : Style, value : Int32) -> Unit {
  self.px("gap", value)
}

///|
pub fn Style::row_gap(self : Style, value : Int32) -> Unit {
  self.px("rowGap", value)
}

///|
pub fn Style::column_gap(self : Style, value : Int32) -> Unit {
  self.px("columnGap", value)
}

///|
pub fn Style::width(self : Style, value : Int32) -> Unit {
  self.px("width", value)
}

///|
pub fn Style::height(self : Style, value : Int32) -> Unit {
  self.px("height", value)
}

///|
pub fn Style::width_percent(self : Style, value : Double) -> Unit {
  self.percent("width", value)
}

///|
pub fn Style::height_percent(self : Style, value : Double) -> Unit {
  self.percent("height", value)
}

///|
pub fn Style::width_full(self : Style) -> Unit {
  self.text("width", "100%")
}

///|
pub fn Style::height_full(self : Style) -> Unit {
  self.text("height", "100%")
}

///|
pub fn Style::min_width(self : Style, value : Int32) -> Unit {
  self.px("minWidth", value)
}

///|
pub fn Style::min_height(self : Style, value : Int32) -> Unit {
  self.px("minHeight", value)
}

///|
pub fn Style::max_width(self : Style, value : Int32) -> Unit {
  self.px("maxWidth", value)
}

///|
pub fn Style::max_height(self : Style, value : Int32) -> Unit {
  self.px("maxHeight", value)
}

///|
pub fn Style::flex_grow(self : Style, value : Double) -> Unit {
  self.num("flexGrow", value)
}

///|
pub fn Style::flex_shrink(self : Style, value : Double) -> Unit {
  self.num("flexShrink", value)
}

///|
pub fn Style::flex_basis(self : Style, value : Int32) -> Unit {
  self.px("flexBasis", value)
}

///|
pub fn Style::flex_row(self : Style) -> Unit {
  self.text("display", "flex")
  self.text("flexDirection", "row")
}

///|
pub fn Style::flex_col(self : Style) -> Unit {
  self.text("display", "flex")
  self.text("flexDirection", "column")
}

///|
pub fn Style::flex_wrap(self : Style) -> Unit {
  self.text("flexWrap", "wrap")
}

///|
/// Wraps flex children in reverse order.
pub fn Style::flex_wrap_reverse(self : Style) -> Unit {
  self.text("flexWrap", "wrap-reverse")
}

///|
/// Lays children out in a row, right to left.
pub fn Style::flex_row_reverse(self : Style) -> Unit {
  self.text("flexDirection", "row-reverse")
}

///|
/// Lays children out in a column, bottom to top.
pub fn Style::flex_col_reverse(self : Style) -> Unit {
  self.text("flexDirection", "column-reverse")
}

///|
pub fn Style::grid(self : Style, columns : Int32) -> Unit {
  self.text("display", "grid")
  self.num("gridCols", columns.to_double())
}

///|
pub fn Style::align_self(self : Style, value : AlignItems) -> Unit {
  self.text("alignSelf", value.as_str())
}

///|
/// Aligns all children on the cross axis.
pub fn Style::align_items(self : Style, value : AlignItems) -> Unit {
  self.text("alignItems", value.as_str())
}

///|
/// Aligns children on their text baseline.
pub fn Style::items_baseline(self : Style) -> Unit {
  self.text("alignItems", "baseline")
}

///|
/// Distributes children along the cross axis of a multi-line container.
pub fn Style::align_content(self : Style, value : AlignContent) -> Unit {
  self.text("alignContent", value.as_str())
}

///|
/// Sets how space is distributed along the main axis.
pub fn Style::justify_content(self : Style, value : AlignContent) -> Unit {
  self.text("justifyContent", value.as_str())
}

///|
pub fn Style::aspect_ratio(self : Style, value : Double) -> Unit {
  self.num("aspectRatio", value)
}

///|
pub fn Style::items_center(self : Style) -> Unit {
  self.text("alignItems", "center")
}

///|
pub fn Style::items_start(self : Style) -> Unit {
  self.text("alignItems", "start")
}

///|
pub fn Style::items_end(self : Style) -> Unit {
  self.text("alignItems", "end")
}

///|
pub fn Style::items_stretch(self : Style) -> Unit {
  self.text("alignItems", "stretch")
}

///|
pub fn Style::justify_center(self : Style) -> Unit {
  self.text("justifyContent", "center")
}

///|
pub fn Style::justify_start(self : Style) -> Unit {
  self.text("justifyContent", "start")
}

///|
pub fn Style::justify_end(self : Style) -> Unit {
  self.text("justifyContent", "end")
}

///|
pub fn Style::justify_between(self : Style) -> Unit {
  self.text("justifyContent", "between")
}

///|
/// Centers children with equal space around them.
pub fn Style::justify_around(self : Style) -> Unit {
  self.text("justifyContent", "around")
}

///|
/// Distributes children with strictly equal spacing.
pub fn Style::justify_evenly(self : Style) -> Unit {
  self.text("justifyContent", "evenly")
}

///|
pub fn Style::bg(self : Style, color : String) -> Unit {
  self.text("backgroundColor", color)
}

///|
pub fn Style::color(self : Style, color : String) -> Unit {
  self.text("color", color)
}

///|
pub fn Style::border(self : Style, width : Int32, color : String) -> Unit {
  self.px("borderWidth", width)
  self.text("borderColor", color)
  self.text("borderStyle", "solid")
}

///|
pub fn Style::border_dashed(self : Style) -> Unit {
  self.text("borderStyle", "dashed")
}

///|
/// Sets the border color without touching the width.
pub fn Style::border_color(self : Style, color : String) -> Unit {
  self.text("borderColor", color)
}

///|
/// Corner radius.
pub fn Style::rounded(self : Style, radius : Int32) -> Unit {
  self.px("borderRadius", radius)
}

///|
/// Individual corner radii, clockwise from the top left.
pub fn Style::rounded_corners(
  self : Style,
  top_left : Int32,
  top_right : Int32,
  bottom_right : Int32,
  bottom_left : Int32,
) -> Unit {
  self.px("borderTopLeftRadius", top_left)
  self.px("borderTopRightRadius", top_right)
  self.px("borderBottomRightRadius", bottom_right)
  self.px("borderBottomLeftRadius", bottom_left)
}

///|
/// Grid rows.
pub fn Style::grid_rows(self : Style, rows : Int32) -> Unit {
  self.text("display", "grid")
  self.num("gridRows", rows.to_double())
}

///|
/// Cells spanned in a grid.
pub fn Style::col_span(self : Style, span : Int32) -> Unit {
  self.num("colSpan", span.to_double())
}

///|
/// Rows spanned in a grid.
pub fn Style::row_span(self : Style, span : Int32) -> Unit {
  self.num("rowSpan", span.to_double())
}

///|
/// A diagonal slash pattern background.
pub fn Style::pattern_slash(
  self : Style,
  color : String,
  width~ : Double = 1.0,
  interval~ : Double = 6.0,
) -> Unit {
  self.set(
    "patternSlash",
    @json.Json::object(
      [
        ("color", @json.Json::string(color)),
        ("width", @json.Json::number(width)),
        ("interval", @json.Json::number(interval)),
      ]
      |> Map::from_array,
    ),
  )
}

///|
pub fn Style::shadow(self : Style, preset : Shadow) -> Unit {
  self.text("shadow", preset.as_str())
}

///|
pub fn Style::opacity(self : Style, value : Double) -> Unit {
  self.num("opacity", value)
}

///|
pub fn Style::overflow_y_scroll(self : Style) -> Unit {
  self.text("overflowY", "scroll")
}

///|
pub fn Style::overflow_x_scroll(self : Style) -> Unit {
  self.text("overflowX", "scroll")
}

///|
pub fn Style::overflow_hidden(self : Style) -> Unit {
  self.text("overflow", "hidden")
}

///|
pub fn Style::absolute(self : Style) -> Unit {
  self.text("position", "absolute")
}

///|
pub fn Style::relative(self : Style) -> Unit {
  self.text("position", "relative")
}

///|
pub fn Style::top(self : Style, value : Int32) -> Unit {
  self.px("top", value)
}

///|
pub fn Style::right(self : Style, value : Int32) -> Unit {
  self.px("right", value)
}

///|
pub fn Style::bottom(self : Style, value : Int32) -> Unit {
  self.px("bottom", value)
}

///|
pub fn Style::left(self : Style, value : Int32) -> Unit {
  self.px("left", value)
}

///|
pub fn Style::font_size(self : Style, value : Int32) -> Unit {
  self.px("fontSize", value)
}

///|
pub fn Style::font_weight(self : Style, value : Int32) -> Unit {
  self.px("fontWeight", value)
}

///|
pub fn Style::line_height(self : Style, value : Int32) -> Unit {
  self.px("lineHeight", value)
}

///|
pub fn Style::text_center(self : Style) -> Unit {
  self.text("textAlign", "center")
}

///|
pub fn Style::text_right(self : Style) -> Unit {
  self.text("textAlign", "right")
}

///|
pub fn Style::ellipsis(self : Style) -> Unit {
  self.set("textEllipsis", @json.Json::boolean(true))
}

///|
pub fn Style::cursor_pointer(self : Style) -> Unit {
  self.text("cursor", "pointer")
}

///|
pub fn Style::hover_bg(self : Style, color : String) -> Unit {
  self.text("hoverBackground", color)
}

///|
pub fn Style::hover_color(self : Style, color : String) -> Unit {
  self.text("hoverColor", color)
}

///|
pub fn Style::active_bg(self : Style, color : String) -> Unit {
  self.text("activeBackground", color)
}

// ---------------------------------------------------------------------------
// Rich text, focus, cursors, borders, gradients, animation
// ---------------------------------------------------------------------------

///|
/// Sets a boolean property.
pub fn Style::bool(self : Style, key : String, value : Bool) -> Unit {
  self.set(key, @json.Json::boolean(value))
}

///|
/// Marks the element focusable by `tab_index` and tab navigation.
pub fn Style::focusable(self : Style, value : Bool) -> Unit {
  self.bool("focusable", value)
}

///|
/// Sets the element's position in the tab order.
pub fn Style::tab_index(self : Style, value : Int32) -> Unit {
  self.px("tabIndex", value)
}

///|
/// Includes the element in tab navigation.
pub fn Style::tab_stop(self : Style, value : Bool) -> Unit {
  self.bool("tabStop", value)
}

///|
/// A border drawn while the element has keyboard focus.
pub fn Style::focus_ring(self : Style, color : String, width : Int32) -> Unit {
  self.text("focusRingColor", color)
  self.px("focusRingWidth", width)
}

///|
pub fn Style::font_family(self : Style, name : String) -> Unit {
  self.text("fontFamily", name)
}

///|
pub fn Style::italic(self : Style) -> Unit {
  self.bool("italic", true)
}

///|
pub fn Style::underline(self : Style) -> Unit {
  self.bool("underline", true)
}

///|
/// Underline color, thickness and style.
pub fn Style::underline_style(
  self : Style,
  color~ : String = "",
  thickness~ : Double = 0.0,
  wavy~ : Bool = false,
) -> Unit {
  if color != "" {
    self.text("underlineColor", color)
  }
  if thickness > 0.0 {
    self.num("underlineThickness", thickness)
  }
  if wavy {
    self.bool("underlineWavy", true)
  }
}

///|
pub fn Style::strikethrough(self : Style) -> Unit {
  self.bool("strikethrough", true)
}

///|
/// Strikethrough color and thickness.
pub fn Style::strikethrough_style(
  self : Style,
  color~ : String = "",
  thickness~ : Double = 0.0,
) -> Unit {
  if color != "" {
    self.text("strikethroughColor", color)
  }
  if thickness > 0.0 {
    self.num("strikethroughThickness", thickness)
  }
}

///|
/// `normal` wraps, `nowrap` keeps one line.
pub fn Style::white_space(self : Style, value : WhiteSpace) -> Unit {
  self.text("whiteSpace", value.as_str())
}

///|
/// Truncates overflowing text with an ellipsis.
pub fn Style::text_overflow_truncate(self : Style) -> Unit {
  self.text("textOverflow", "truncate")
}

///|
/// Adds one property to a nested `hoverStyle` object.
pub fn Style::hover_style(
  self : Style,
  key : String,
  value : @json.Json,
) -> Unit {
  self.refinement("hoverStyle", key, value)
}

///|
/// Adds one property to a nested `activeStyle` object.
pub fn Style::active_style(
  self : Style,
  key : String,
  value : @json.Json,
) -> Unit {
  self.refinement("activeStyle", key, value)
}

///|
/// Adds one property to a nested `focusStyle` object.
pub fn Style::focus_style(
  self : Style,
  key : String,
  value : @json.Json,
) -> Unit {
  self.refinement("focusStyle", key, value)
}

///|
fn Style::refinement(
  self : Style,
  name : String,
  key : String,
  value : @json.Json,
) -> Unit {
  let fields = match self.props.get(name) {
    Some(@json.Json::Object(fields)) => fields
    _ => Map([])
  }
  fields.set(key, value)
  self.props.set(name, @json.Json::object(fields))
}

///|
/// Truncates text after `lines` lines.
pub fn Style::line_clamp(self : Style, lines : Int32) -> Unit {
  self.px("lineClamp", lines)
}

///|
/// Turns off OpenType `calt` ligatures for the text.
pub fn Style::disable_ligatures(self : Style) -> Unit {
  self.bool("disableLigatures", true)
}

///|
/// Sets a cursor style: `pointer`, `text`, `crosshair`, `grab`, `grabbing`,
/// `move`, `not-allowed`, `ew-resize`, `ns-resize`, `col-resize`,
/// `row-resize`, `default`, or `none`.
pub fn Style::cursor(self : Style, kind : Cursor) -> Unit {
  self.text("cursor", kind.as_str())
}

///|
/// A per-side border width.
pub fn Style::border_top(self : Style, width : Int32) -> Unit {
  self.px("borderTopWidth", width)
}

///|
pub fn Style::border_right(self : Style, width : Int32) -> Unit {
  self.px("borderRightWidth", width)
}

///|
pub fn Style::border_bottom(self : Style, width : Int32) -> Unit {
  self.px("borderBottomWidth", width)
}

///|
pub fn Style::border_left(self : Style, width : Int32) -> Unit {
  self.px("borderLeftWidth", width)
}

///|
/// A two-stop linear gradient background in degrees.
pub fn Style::bg_gradient(
  self : Style,
  angle : Double,
  from_color : String,
  to_color : String,
  color_space~ : ColorSpace = ColorSpace::Srgb,
) -> Unit {
  let stops = [
    @json.Json::object(
      [
        ("color", @json.Json::string(from_color)),
        ("position", @json.Json::number(0.0)),
      ]
      |> Map::from_array,
    ),
    @json.Json::object(
      [
        ("color", @json.Json::string(to_color)),
        ("position", @json.Json::number(1.0)),
      ]
      |> Map::from_array,
    ),
  ]
  self.set(
    "backgroundGradient",
    @json.Json::object(
      [
        ("angle", @json.Json::number(angle)),
        ("colorSpace", @json.Json::string(color_space.as_str())),
        ("stops", @json.Json::array(stops)),
      ]
      |> Map::from_array,
    ),
  )
}

///|
/// Fades/scales opacity from `from` to `to` once over `duration_ms`.
pub fn Style::animate_opacity(
  self : Style,
  from : Double,
  to : Double,
  duration_ms : Int32,
  easing : Easing,
) -> Unit {
  self.set(
    "animation",
    @json.Json::object(
      [
        ("fromOpacity", @json.Json::number(from)),
        ("toOpacity", @json.Json::number(to)),
        ("durationMs", @json.Json::number(duration_ms.to_double())),
        ("easing", @json.Json::string(easing.as_str())),
        ("pulse", @json.Json::boolean(false)),
      ]
      |> Map::from_array,
    ),
  )
}

///|
/// Pulses opacity between `from` and `to`, looping over `duration_ms`.
pub fn Style::pulse_opacity(
  self : Style,
  from : Double,
  to : Double,
  duration_ms : Int32,
  easing : Easing,
) -> Unit {
  self.set(
    "animation",
    @json.Json::object(
      [
        ("fromOpacity", @json.Json::number(from)),
        ("toOpacity", @json.Json::number(to)),
        ("durationMs", @json.Json::number(duration_ms.to_double())),
        ("easing", @json.Json::string(easing.as_str())),
        ("pulse", @json.Json::boolean(true)),
      ]
      |> Map::from_array,
    ),
  )
}

///|
/// Serializes the style for the native shim.
pub fn Style::to_json(self : Style) -> @json.Json {
  @json.Json::object(self.props)
}

///|
/// Hides the node entirely, including its layout space.
pub fn Style::display_none(self : Style) -> Unit {
  self.text("display", "none")
}

///|
/// Lays the node out as a block box.
pub fn Style::display_block(self : Style) -> Unit {
  self.text("display", "block")
}

///|
/// Lays the node out as a flex container.
pub fn Style::display_flex(self : Style) -> Unit {
  self.text("display", "flex")
}

///|
/// Lays the node out as a grid container.
pub fn Style::display_grid(self : Style) -> Unit {
  self.text("display", "grid")
}

///|
/// Invisible but still occupies layout space (gpui `visibility`).
pub fn Style::visibility_hidden(self : Style) -> Unit {
  self.text("visibility", "hidden")
}

///|
/// Restores visibility after `visibility_hidden`.
pub fn Style::visibility_visible(self : Style) -> Unit {
  self.text("visibility", "visible")
}

///|
/// Clips overflowing content without a scroll container.
pub fn Style::overflow_clip(self : Style) -> Unit {
  self.text("overflow", "clip")
}

///|
/// Width reserved for scrollbars on scroll containers, in pixels.
pub fn Style::scrollbar_width(self : Style, width : Int32) -> Unit {
  self.px("scrollbarWidth", width)
}

///|
/// Restricts scrolling to the axis of the initiating gesture.
pub fn Style::restrict_scroll_to_axis(self : Style, value : Bool) -> Unit {
  self.bool("restrictScrollToAxis", value)
}

///|
/// Allows simultaneous horizontal and vertical scrolling.
pub fn Style::allow_concurrent_scroll(self : Style, value : Bool) -> Unit {
  self.bool("allowConcurrentScroll", value)
}

///|
/// Places the item starting at this 1-based column line (grid).
pub fn Style::col_start(self : Style, line : Int32) -> Unit {
  self.px("colStart", line)
}

///|
/// Places the item starting at this 1-based row line (grid).
pub fn Style::row_start(self : Style, line : Int32) -> Unit {
  self.px("rowStart", line)
}

///|
/// Left-aligns text.
pub fn Style::text_left(self : Style) -> Unit {
  self.text("textAlign", "left")
}

///|
/// Aligns text with an explicit alignment.
pub fn Style::text_align(self : Style, align : TextAlign) -> Unit {
  self.text("textAlign", align.as_str())
}

///|
/// Highlights the text with a background color.
pub fn Style::text_background(self : Style, color : String) -> Unit {
  self.text("textBackground", color)
}

///|
/// Truncates the start of the text with an ellipsis.
pub fn Style::ellipsis_start(self : Style) -> Unit {
  self.text("textOverflow", "start")
}

///|
/// Truncates the middle of the text with an ellipsis.
pub fn Style::ellipsis_middle(self : Style) -> Unit {
  self.text("textOverflow", "middle")
}

///|
/// A 1:1 aspect ratio.
pub fn Style::aspect_square(self : Style) -> Unit {
  self.num("aspectRatio", 1.0)
}

///|
/// How an image is fitted inside its box.
pub fn Style::object_fit(self : Style, fit : ObjectFit) -> Unit {
  self.text("objectFit", fit.as_str())
}

///|
/// Renders an image in grayscale.
pub fn Style::grayscale(self : Style, value : Bool) -> Unit {
  self.bool("grayscale", value)
}

///|
/// Adds one property to the `focusVisibleStyle` refinement, applied while
/// the node has platform-determined keyboard focus (`:focus-visible`).
pub fn Style::focus_visible_style(
  self : Style,
  key : String,
  value : @json.Json,
) -> Unit {
  self.refinement("focusVisibleStyle", key, value)
}

///|
/// Every style key understood by the native shim. Exposed so callers can
/// validate styles built dynamically — see `Style::unknown_keys`.
pub fn Style::known_keys() -> Array[String] {
  [
    "display", "visibility", "flexDirection", "flexWrap", "flexGrow", "flexShrink",
    "flexBasis", "gap", "rowGap", "columnGap", "justifyContent", "alignItems", "alignSelf",
    "alignContent", "position", "top", "right", "bottom", "left", "width", "height",
    "minWidth", "minHeight", "maxWidth", "maxHeight", "aspectRatio", "gridCols",
    "gridRows", "colSpan", "rowSpan", "colStart", "rowStart", "padding", "paddingX",
    "paddingY", "paddingTop", "paddingRight", "paddingBottom", "paddingLeft", "margin",
    "marginX", "marginY", "marginTop", "marginRight", "marginBottom", "marginLeft",
    "backgroundColor", "backgroundGradient", "patternSlash", "color", "textBackground",
    "borderColor", "borderWidth", "borderTopWidth", "borderRightWidth", "borderBottomWidth",
    "borderLeftWidth", "borderStyle", "borderRadius", "borderTopLeftRadius", "borderTopRightRadius",
    "borderBottomRightRadius", "borderBottomLeftRadius", "shadow", "opacity", "scrollbarWidth",
    "allowConcurrentScroll", "restrictScrollToAxis", "overflow", "overflowX", "overflowY",
    "cursor", "fontSize", "lineHeight", "fontWeight", "fontFamily", "italic", "underline",
    "underlineColor", "underlineThickness", "underlineWavy", "strikethrough", "strikethroughColor",
    "strikethroughThickness", "whiteSpace", "lineClamp", "disableLigatures", "textAlign",
    "textEllipsis", "textOverflow", "focusable", "tabIndex", "tabStop", "focusRingColor",
    "focusRingWidth", "keyContext", "hoverBackground", "hoverColor", "hoverStyle",
    "activeBackground", "activeStyle", "focusStyle", "focusVisibleStyle", "animation",
    "objectFit", "grayscale",
  ]
}

///|
/// Returns the keys set on this style that the native shim does not
/// understand. Empty for well-formed styles; typos show up here instead of
/// failing silently.
pub fn Style::unknown_keys(self : Style) -> Array[String] {
  let known = Style::known_keys()
  let unknown = []
  for key in self.props.keys() {
    if !known.contains(key) {
      unknown.push(key)
    }
  }
  unknown
}
