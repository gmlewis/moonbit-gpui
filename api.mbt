// Native GPUI application API.

///|
/// Every event handler registered by the element tree for the current frame.
let handlers : Map[String, (Event) -> Unit] = Map([])

///|
/// Row builders registered by `list`, keyed by the list's stable key.
let list_builders : Map[String, (Int32) -> Node] = Map([])

///|
/// Window options for `run_with_options`.
pub struct RunOptions {
  mut title : String
  mut width : Int32
  mut height : Int32
  mut x : Int32
  mut y : Int32
  mut has_position : Bool
  mut titlebar : String
  mut focus : Bool
  mut show : Bool
  mut movable : Bool
  mut resizable : Bool
  mut minimizable : Bool
  mut min_width : Int32
  mut min_height : Int32
  mut background : String
  mut app_id : String
  mut decorations : String
}

///|
/// Sensible defaults: a 1100×760 resizable window with a normal titlebar.
pub fn RunOptions::new() -> RunOptions {
  {
    title: "MoonBit GPUI",
    width: 1100,
    height: 760,
    x: 0,
    y: 0,
    has_position: false,
    titlebar: "normal",
    focus: true,
    show: true,
    movable: true,
    resizable: true,
    minimizable: true,
    min_width: 0,
    min_height: 0,
    background: "opaque",
    app_id: "",
    decorations: "server",
  }
}

///|
pub fn RunOptions::title(self : RunOptions, value : String) -> RunOptions {
  self.title = value
  self
}

///|
pub fn RunOptions::size(
  self : RunOptions,
  width : Int32,
  height : Int32,
) -> RunOptions {
  self.width = width
  self.height = height
  self
}

///|
/// Places the window's top-left corner at `(x, y)` instead of centering it.
pub fn RunOptions::position(
  self : RunOptions,
  x : Int32,
  y : Int32,
) -> RunOptions {
  self.x = x
  self.y = y
  self.has_position = true
  self
}

///|
/// `normal`, `transparent`, or `hidden`.
pub fn RunOptions::titlebar(self : RunOptions, style : String) -> RunOptions {
  self.titlebar = style
  self
}

///|
pub fn RunOptions::focus(self : RunOptions, value : Bool) -> RunOptions {
  self.focus = value
  self
}

///|
pub fn RunOptions::show(self : RunOptions, value : Bool) -> RunOptions {
  self.show = value
  self
}

///|
pub fn RunOptions::movable(self : RunOptions, value : Bool) -> RunOptions {
  self.movable = value
  self
}

///|
pub fn RunOptions::resizable(self : RunOptions, value : Bool) -> RunOptions {
  self.resizable = value
  self
}

///|
pub fn RunOptions::minimizable(self : RunOptions, value : Bool) -> RunOptions {
  self.minimizable = value
  self
}

///|
pub fn RunOptions::min_size(
  self : RunOptions,
  width : Int32,
  height : Int32,
) -> RunOptions {
  self.min_width = width
  self.min_height = height
  self
}

///|
/// `opaque`, `transparent`, or `blurred`.
pub fn RunOptions::background(self : RunOptions, style : String) -> RunOptions {
  self.background = style
  self
}

///|
pub fn RunOptions::app_id(self : RunOptions, value : String) -> RunOptions {
  self.app_id = value
  self
}

///|
/// `server` or `client`.
pub fn RunOptions::decorations(self : RunOptions, style : String) -> RunOptions {
  self.decorations = style
  self
}

///|
fn RunOptions::to_json(self : RunOptions) -> @json.Json {
  let fields = [
    ("title", @json.Json::string(self.title)),
    ("width", @json.Json::number(self.width.to_double())),
    ("height", @json.Json::number(self.height.to_double())),
    ("titlebar", @json.Json::string(self.titlebar)),
    ("focus", @json.Json::boolean(self.focus)),
    ("show", @json.Json::boolean(self.show)),
    ("movable", @json.Json::boolean(self.movable)),
    ("resizable", @json.Json::boolean(self.resizable)),
    ("minimizable", @json.Json::boolean(self.minimizable)),
    ("minWidth", @json.Json::number(self.min_width.to_double())),
    ("minHeight", @json.Json::number(self.min_height.to_double())),
    ("background", @json.Json::string(self.background)),
    ("appId", @json.Json::string(self.app_id)),
    ("decorations", @json.Json::string(self.decorations)),
  ]
  if self.has_position {
    fields.push(("x", @json.Json::number(self.x.to_double())))
    fields.push(("y", @json.Json::number(self.y.to_double())))
  }
  @json.Json::object(Map::from_array(fields))
}

///|
/// Runs a native GPUI window. `view` is called once per frame and returns the
/// element tree; `on_event` receives input events.
pub fn run(
  view : () -> Node,
  on_event : (Event) -> Unit,
  title~ : String = "MoonBit GPUI",
  width~ : Int32 = 1100,
  height~ : Int32 = 760,
) -> Unit {
  run_with_options(
    view,
    on_event,
    RunOptions::new().title(title).size(width, height),
  )
}

///|
/// Runs a native GPUI window with explicit window options.
pub fn run_with_options(
  view : () -> Node,
  on_event : (Event) -> Unit,
  options : RunOptions,
) -> Unit {
  let view_bytes = fn() {
    handlers.clear()
    @utf8.encode(view().to_json(handlers, "0").stringify())
  }
  let event_bytes = fn(bytes : Bytes) {
    let event = Event::from_json(@utf8.decode_lossy(bytes))
    match handlers.get(event.id + "|" + event.type_) {
      Some(handler) => handler(event)
      None => ()
    }
    on_event(event)
  }
  gpui_register_rows_ffi(
    fn(trampoline, id, start, end) { trampoline(id, start, end) },
    rows_callback,
  )
  let _ = gpui_run_with_options_ffi(
    @utf8.encode(options.to_json().stringify()),
    fn(f) { f() },
    view_bytes,
    fn(f, bytes) { f(bytes) },
    event_bytes,
  )
}

///|
/// Serves a uniform list's rows to the shim.
fn rows_callback(id : Bytes, start : Int32, end : Int32) -> Bytes {
  let key = @utf8.decode_lossy(id)
  let items = []
  match list_builders.get(key) {
    Some(builder) => {
      let mut index = start
      while index < end {
        items.push(
          builder(index).to_json(handlers, key + "@" + index.to_string()),
        )
        index = index + 1
      }
    }
    None => ()
  }
  @utf8.encode(@json.Json::array(items).stringify())
}

///|
/// Sets the window title.
pub fn set_title(title : String) -> Unit {
  gpui_set_title_ffi(@utf8.encode(title))
}

///|
/// Minimizes the window.
pub fn minimize() -> Unit {
  gpui_minimize_ffi()
}

///|
/// Toggles fullscreen.
pub fn toggle_fullscreen() -> Unit {
  gpui_toggle_fullscreen_ffi()
}

///|
/// Closes the window.
pub fn close_window() -> Unit {
  gpui_close_window_ffi()
}

///|
/// Quits the application.
pub fn quit() -> Unit {
  gpui_quit_ffi()
}

///|
/// Schedules a `timer` event after `ms` milliseconds.
pub fn after(ms : UInt64, timer_id : Int64) -> Unit {
  gpui_after_ffi(ms, timer_id)
}

// ---------------------------------------------------------------------------
// Menus
// ---------------------------------------------------------------------------

///|
/// One item in a menu bar menu.
pub enum MenuEntry {
  MenuAction(String, Int32)
  MenuSeparator
  MenuSubmenu(Menu)
}

///|
/// A menu bar menu.
pub struct Menu {
  name : String
  entries : Array[MenuEntry]
}

///|
pub fn menu(name : String, entries : Array[MenuEntry]) -> Menu {
  { name, entries, }
}

///|
/// An action item; `id` arrives in the `menuId` field of a `menu` event.
pub fn menu_action(label : String, id : Int32) -> MenuEntry {
  MenuAction(label, id)
}

///|
pub fn menu_separator() -> MenuEntry {
  MenuSeparator
}

///|
pub fn menu_submenu(menu : Menu) -> MenuEntry {
  MenuSubmenu(menu)
}

///|
fn Menu::to_json(self : Menu) -> @json.Json {
  let items = []
  for entry in self.entries {
    match entry {
      MenuAction(label, id) =>
        items.push(
          @json.Json::object(
            [
              ("type", @json.Json::string("action")),
              ("label", @json.Json::string(label)),
              ("id", @json.Json::number(id.to_double())),
            ]
            |> Map::from_array,
          ),
        )
      MenuSeparator =>
        items.push(
          @json.Json::object(
            [("type", @json.Json::string("separator"))] |> Map::from_array,
          ),
        )
      MenuSubmenu(sub) =>
        items.push(
          @json.Json::object(
            [("type", @json.Json::string("submenu")), ("menu", sub.to_json())]
            |> Map::from_array,
          ),
        )
    }
  }
  @json.Json::object(
    [
      ("name", @json.Json::string(self.name)),
      ("items", @json.Json::array(items)),
    ]
    |> Map::from_array,
  )
}

///|
/// Installs the window's menu bar. Items dispatch a `menu` event with
/// `menuId` set to their id.
pub fn set_menus(menus : Array[Menu]) -> Unit {
  let items = []
  for menu in menus {
    items.push(menu.to_json())
  }
  gpui_set_menus_ffi(
    @utf8.encode(
      @json.Json::object(
        [("menus", @json.Json::array(items))] |> Map::from_array,
      ).stringify(),
    ),
  )
}

// ---------------------------------------------------------------------------
// Prompts
// ---------------------------------------------------------------------------

///|
/// Shows a native dialog. The answer arrives in a `prompt` event with
/// `promptId` and `answer` (the index of the clicked button).
pub fn prompt(
  level : String,
  message : String,
  detail : String,
  buttons : Array[String],
  prompt_id : Int64,
) -> Unit {
  let labels = []
  for label in buttons {
    labels.push(@json.Json::string(label))
  }
  gpui_prompt_ffi(
    @utf8.encode(
      @json.Json::object(
        [
          ("level", @json.Json::string(level)),
          ("message", @json.Json::string(message)),
          ("detail", @json.Json::string(detail)),
          ("buttons", @json.Json::array(labels)),
          ("promptId", @json.Json::number(prompt_id.to_double())),
        ]
        |> Map::from_array,
      ).stringify(),
    ),
  )
}

// ---------------------------------------------------------------------------
// Focus
// ---------------------------------------------------------------------------

///|
/// Moves keyboard focus to the focusable node with this id.
pub fn focus(id : String) -> Unit {
  gpui_focus_ffi(@utf8.encode(id))
}

///|
/// Moves focus to the next tab stop.
pub fn focus_next() -> Unit {
  gpui_focus_next_ffi()
}

///|
/// Moves focus to the previous tab stop.
pub fn focus_previous() -> Unit {
  gpui_focus_previous_ffi()
}

///|
/// Clears focus.
pub fn blur() -> Unit {
  gpui_blur_ffi()
}

///|
/// The id of the currently focused node, or `""`.
pub fn focused_id() -> String {
  @utf8.decode_lossy(gpui_focused_id_ffi())
}

// ---------------------------------------------------------------------------
// Programmatic scrolling
// ---------------------------------------------------------------------------

///|
/// Scrolls a scrollable node by an amount of pixels, clamped to the content.
/// `scroll_to("id", 0, 0)` returns to the top.
pub fn scroll_to(id : String, x : Double, y : Double) -> Unit {
  gpui_scroll_to_ffi(@utf8.encode(id), x, y)
}

///|
/// Scrolls a `list` so the given row index is at the top.
pub fn scroll_to_index(id : String, index : Int32) -> Unit {
  gpui_scroll_index_ffi(@utf8.encode(id), index)
}

///|
/// The current scroll offset `(x, y)` of a scrollable div.
pub fn scroll_offset(id : String) -> (Double, Double) {
  let text = @utf8.decode_lossy(gpui_scroll_offset_ffi(@utf8.encode(id)))
  let json = @json.parse(text) catch { _ => return (0.0, 0.0) }
  match json {
    @json.Json::Object(fields) =>
      (number_or(fields, "x"), number_or(fields, "y"))
    _ => (0.0, 0.0)
  }
}

///|
/// The top visible row index and offset of a `list`.
pub fn list_offset(id : String) -> (Int32, Double) {
  let text = @utf8.decode_lossy(gpui_list_offset_ffi(@utf8.encode(id)))
  let json = @json.parse(text) catch { _ => return (0, 0.0) }
  match json {
    @json.Json::Object(fields) =>
      (int32_or(fields, "index"), number_or(fields, "y"))
    _ => (0, 0.0)
  }
}

///|
fn number_or(fields : Map[String, @json.Json], key : String) -> Double {
  match fields.get(key) {
    Some(@json.Json::Number(n, ..)) => n
    _ => 0.0
  }
}

///|
fn int32_or(fields : Map[String, @json.Json], key : String) -> Int32 {
  match fields.get(key) {
    Some(@json.Json::Number(n, ..)) => n.to_int()
    _ => 0
  }
}
