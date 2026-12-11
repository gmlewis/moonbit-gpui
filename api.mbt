// Native GPUI application API.

///|
/// Every event handler registered by the element trees, keyed by window id.
/// The view callback replaces only the current window's inner map each frame.
let handlers : Map[Int64, Map[String, (Event) -> Unit]] = Map([])

///|
/// Row builders registered by `list`, keyed by `<window id>|<list key>`.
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
  mut kind : String
  mut tag : String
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
    kind: "normal",
    tag: "",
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
/// `normal`, `popup`, or `floating`.
pub fn RunOptions::kind(self : RunOptions, value : String) -> RunOptions {
  self.kind = value
  self
}

///|
/// A stable app-level name for this window. `window_tag()` returns it, so a
/// shared view can branch without racing the id `open_window` assigns.
pub fn RunOptions::tag(self : RunOptions, value : String) -> RunOptions {
  self.tag = value
  self
}

///|
pub fn RunOptions::to_json(self : RunOptions) -> @json.Json {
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
    ("kind", @json.Json::string(self.kind)),
    ("tag", @json.Json::string(self.tag)),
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
    let window_id = gpui_window_id_ffi()
    let map : Map[String, (Event) -> Unit] = Map([])
    handlers.set(window_id, map)
    @utf8.encode(view().to_json(map, "0").stringify())
  }
  let event_bytes = fn(bytes : Bytes) {
    let event = Event::from_json(@utf8.decode_lossy(bytes))
    match handlers.get(event.window_id) {
      Some(map) =>
        match map.get(event.id + "|" + event.type_) {
          Some(handler) => handler(event)
          None => ()
        }
      None => ()
    }
    on_event(event)
  }
  gpui_register_rows_ffi(
    fn(trampoline, window_id, id, start, end) {
      trampoline(window_id, id, start, end)
    },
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
/// Serves a uniform list's rows to the shim for one window.
fn rows_callback(
  window_id : Int64,
  id : Bytes,
  start : Int32,
  end : Int32,
) -> Bytes {
  let key = @utf8.decode_lossy(id)
  let items = []
  match handlers.get(window_id) {
    Some(map) =>
      match list_builders.get(window_id.to_string() + "|" + key) {
        Some(builder) => {
          let mut index = start
          while index < end {
            items.push(
              builder(index).to_json(map, key + "@" + index.to_string()),
            )
            index = index + 1
          }
        }
        None => ()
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
/// Closes a specific window by id.
pub fn close_window_id(id : Int64) -> Unit {
  gpui_close_window_id_ffi(id)
}

///|
/// Opens another window from the same app. The shared `view` callback runs for
/// it too; branch on `window_id()` or `window_tag()`. Safe to call from a view
/// callback: the request is queued and applied after the frame.
pub fn open_window(options : RunOptions) -> Unit {
  gpui_open_window_ffi(@utf8.encode(options.to_json().stringify()))
}

///|
/// The current window's id (0 outside a window callback).
pub fn window_id() -> Int64 {
  gpui_window_id_ffi()
}

///|
/// The current window's app-level tag, or `""`.
pub fn window_tag() -> String {
  @utf8.decode_lossy(gpui_window_tag_ffi())
}

///|
/// Everything the platform reports about the current window.
pub struct WindowInfo {
  id : Int64
  tag : String
  x : Double
  y : Double
  width : Double
  height : Double
  scale : Double
  active : Bool
  fullscreen : Bool
  minimized : Bool
  maximized : Bool
  title : String
}

///|
/// Reads the current window's live state. Values are refreshed every frame.
pub fn window_info() -> WindowInfo {
  let empty = {
    id: 0L,
    tag: "",
    x: 0.0,
    y: 0.0,
    width: 0.0,
    height: 0.0,
    scale: 1.0,
    active: false,
    fullscreen: false,
    minimized: false,
    maximized: false,
    title: "",
  }
  let text = @utf8.decode_lossy(gpui_window_state_ffi())
  let json = @json.parse(text) catch { _ => return empty }
  match json {
    @json.Json::Object(fields) =>
      {
        id: int64_field(fields, "id"),
        tag: string_field(fields, "tag"),
        x: double_field(fields, "x"),
        y: double_field(fields, "y"),
        width: double_field(fields, "width"),
        height: double_field(fields, "height"),
        scale: double_field(fields, "scale"),
        active: bool_field(fields, "active"),
        fullscreen: bool_field(fields, "fullscreen"),
        minimized: bool_field(fields, "minimized"),
        maximized: bool_field(fields, "maximized"),
        title: string_field(fields, "title"),
      }
    _ => empty
  }
}

///|
/// The current window's bounds as `(x, y, width, height)`.
pub fn window_bounds() -> (Double, Double, Double, Double) {
  let info = window_info()
  (info.x, info.y, info.width, info.height)
}

///|
/// The current window's backing scale factor.
pub fn scale_factor() -> Double {
  window_info().scale
}

///|
/// True while the current window is the active one.
pub fn is_active() -> Bool {
  window_info().active
}

///|
/// True while the current window is fullscreen.
pub fn is_fullscreen() -> Bool {
  window_info().fullscreen
}

///|
/// True while the current window is minimized.
pub fn is_minimized() -> Bool {
  window_info().minimized
}

///|
/// True while the current window is maximized.
pub fn is_maximized() -> Bool {
  window_info().maximized
}

///|
/// The current window's title as the shim tracks it.
pub fn window_title() -> String {
  window_info().title
}

///|
/// Resizes the current window.
pub fn resize_window(width : Int32, height : Int32) -> Unit {
  gpui_resize_ffi(width.to_double(), height.to_double())
}

///|
/// Sets the current window's size. gpui 0.2.2 has no public position setter
/// after a window exists, so `x` and `y` are accepted but not applied.
pub fn set_bounds(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> Unit {
  gpui_set_bounds_ffi(x, y, width, height)
}

///|
/// Enters or leaves fullscreen.
pub fn set_fullscreen(value : Bool) -> Unit {
  gpui_set_fullscreen_ffi(if value { 1 } else { 0 })
}

///|
/// Minimizes (`true`) or reactivates (`false`) the current window.
pub fn set_minimized(value : Bool) -> Unit {
  gpui_set_minimized_ffi(if value { 1 } else { 0 })
}

///|
/// Maximizes (`true`) or restores (`false`) the current window.
pub fn set_maximized(value : Bool) -> Unit {
  gpui_set_maximized_ffi(if value { 1 } else { 0 })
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

///|
/// Starts a repeating timer. Every `ms` milliseconds a `timer` event arrives
/// with `timerId` and `timerKind` `"tick"`. Stop it with `tick_stop`.
pub fn tick(id : Int64, ms : Int32) -> Unit {
  gpui_tick_ffi(id, ms.to_double())
}

///|
/// Stops a repeating timer.
pub fn tick_stop(id : Int64) -> Unit {
  gpui_tick_stop_ffi(id)
}

///|
/// Runs a one-shot delay. The event has `timerId` and `timerKind` `"delay"`.
pub fn delay(id : Int64, ms : Int32) -> Unit {
  gpui_delay_ffi(id, ms.to_double())
}

///|
/// Cancels a pending delay.
pub fn delay_cancel(id : Int64) -> Unit {
  gpui_delay_cancel_ffi(id)
}

///|
/// Starts a named animation clock over `ms` milliseconds. The shim repaints
/// while it runs; read the eased phase with `animation_phase`.
pub fn animation(id : Int64, ms : Int32, easing : String) -> Unit {
  gpui_animation_ffi(id, ms.to_double(), @utf8.encode(easing))
}

///|
/// Pauses an animation clock.
pub fn animation_pause(id : Int64) -> Unit {
  gpui_animation_pause_ffi(id)
}

///|
/// Resumes a paused animation clock.
pub fn animation_resume(id : Int64) -> Unit {
  gpui_animation_resume_ffi(id)
}

///|
/// Stops an animation clock.
pub fn animation_stop(id : Int64) -> Unit {
  gpui_animation_stop_ffi(id)
}

///|
/// The eased phase (0..1) of an animation clock.
pub fn animation_phase(id : Int64) -> Double {
  gpui_animation_phase_ffi(id)
}

///|
/// The state of an animation clock: `phase`, `raw`, `state`, `running`.
pub fn animation_state(id : Int64) -> @json.Json {
  let text = @utf8.decode_lossy(gpui_animation_state_ffi(id))
  @json.parse(text) catch {
    _ => @json.Json::null()
  }
}

///|
/// Evaluates a named easing at `t` without a clock.
pub fn easing_at(easing : String, t : Double) -> Double {
  gpui_easing_at_ffi(@utf8.encode(easing), t)
}

// ---------------------------------------------------------------------------
// Clipboard and displays
// ---------------------------------------------------------------------------

///|
/// The last clipboard text the shim read. Call `request_clipboard` to refresh
/// it; the answer also arrives in a `clipboard` event.
pub fn read_clipboard() -> String {
  @utf8.decode_lossy(gpui_read_clipboard_ffi())
}

///|
/// Reads the system clipboard in the background and dispatches a `clipboard`
/// event with `text`.
pub fn request_clipboard() -> Unit {
  gpui_request_clipboard_ffi()
}

///|
/// Writes text to the system clipboard.
pub fn write_clipboard(text : String) -> Unit {
  gpui_write_clipboard_ffi(@utf8.encode(text))
}

///|
/// One display reported by the platform.
pub struct Display {
  id : Int32
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
fn parse_display(fields : Map[String, @json.Json]) -> Display {
  {
    id: int_field(fields, "id"),
    x: double_field(fields, "x"),
    y: double_field(fields, "y"),
    width: double_field(fields, "w"),
    height: double_field(fields, "h"),
  }
}

///|
/// Every display the platform reports.
pub fn displays() -> Array[Display] {
  let result = []
  let text = @utf8.decode_lossy(gpui_displays_ffi())
  let json = @json.parse(text) catch { _ => return result }
  match json {
    @json.Json::Array(items) =>
      for item in items {
        match item {
          @json.Json::Object(fields) => result.push(parse_display(fields))
          _ => ()
        }
      }
    _ => ()
  }
  result
}

///|
/// The primary display, if the platform reports one.
pub fn primary_display() -> Display? {
  let text = @utf8.decode_lossy(gpui_primary_display_ffi())
  let json = @json.parse(text) catch { _ => return None }
  match json {
    @json.Json::Object(fields) => Some(parse_display(fields))
    _ => None
  }
}

// ---------------------------------------------------------------------------
// Menus
// ---------------------------------------------------------------------------

///|
/// One item in a menu bar menu.
pub enum MenuEntry {
  MenuAction(String, Int32)
  MenuActionWithKey(String, Int32, String)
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
/// An action item with a menu accelerator such as `"cmd-s"`. macOS displays
/// the shortcut, and pressing it fires the same `menu` event as clicking.
pub fn menu_action_with_key(
  label : String,
  id : Int32,
  keys : String,
) -> MenuEntry {
  MenuActionWithKey(label, id, keys)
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
pub fn Menu::to_json(self : Menu) -> @json.Json {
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
      MenuActionWithKey(label, id, keys) =>
        items.push(
          @json.Json::object(
            [
              ("type", @json.Json::string("action")),
              ("label", @json.Json::string(label)),
              ("id", @json.Json::number(id.to_double())),
              ("keys", @json.Json::string(keys)),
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

///|
/// Installs app-wide shortcuts. The spec is `stroke=name` pairs separated by
/// semicolons, for example `"cmd-s=save; cmd-o=open"`. A matched shortcut
/// fires a `keyAction` event carrying `name`.
pub fn bind_keys(spec : String) -> Unit {
  gpui_bind_keys_ffi(@utf8.encode(spec))
}

///|
/// Installs shortcuts that only fire while the focused node's `keyContext`
/// style matches `context`. The same stroke can be bound in several contexts.
pub fn bind_keys_scoped(context : String, spec : String) -> Unit {
  gpui_bind_keys_scoped_ffi(@utf8.encode(spec), @utf8.encode(context))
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
// Native path dialogs
// ---------------------------------------------------------------------------

///|
/// Shows the native open dialog. The result arrives in a `paths` event with
/// `requestId`, `paths` and `cancelled`. Set `directories` for a folder picker
/// and `multiple` for multi-select.
pub fn open_paths(
  request_id~ : Int64,
  files~ : Bool = true,
  directories~ : Bool = false,
  multiple~ : Bool = false,
  prompt~ : String = "",
) -> Unit {
  gpui_prompt_for_paths_ffi(
    @utf8.encode(
      @json.Json::object(
        [
          ("requestId", @json.Json::number(request_id.to_double())),
          ("files", @json.Json::boolean(files)),
          ("directories", @json.Json::boolean(directories)),
          ("multiple", @json.Json::boolean(multiple)),
          ("prompt", @json.Json::string(prompt)),
        ]
        |> Map::from_array,
      ).stringify(),
    ),
  )
}

///|
/// Shows the native save dialog. The chosen path arrives in a `newPath` event
/// with `requestId`, `path` and `cancelled`.
pub fn new_path(
  request_id~ : Int64,
  directory~ : String = "",
  suggested_name~ : String = "",
) -> Unit {
  gpui_prompt_for_new_path_ffi(
    @utf8.encode(
      @json.Json::object(
        [
          ("requestId", @json.Json::number(request_id.to_double())),
          ("directory", @json.Json::string(directory)),
          ("suggestedName", @json.Json::string(suggested_name)),
        ]
        |> Map::from_array,
      ).stringify(),
    ),
  )
}

///|
/// Undoes the last edit in the `editor` with this id.
pub fn editor_undo(id : String) -> Unit {
  gpui_editor_undo_ffi(@utf8.encode(id))
}

///|
/// Redoes the last undone edit in the `editor` with this id.
pub fn editor_redo(id : String) -> Unit {
  gpui_editor_redo_ffi(@utf8.encode(id))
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
/// Measured geometry of a scrollable node: the content and viewport sizes,
/// the current offset and the maximum offset. Use it to size a scrollbar.
pub struct ScrollExtent {
  offset_x : Double
  offset_y : Double
  content_width : Double
  content_height : Double
  view_width : Double
  view_height : Double
  max_x : Double
  max_y : Double
}

///|
/// Reads the measured scroll extent of a scrollable node.
pub fn scroll_extent(id : String) -> ScrollExtent {
  let empty = {
    offset_x: 0.0,
    offset_y: 0.0,
    content_width: 0.0,
    content_height: 0.0,
    view_width: 0.0,
    view_height: 0.0,
    max_x: 0.0,
    max_y: 0.0,
  }
  let text = @utf8.decode_lossy(gpui_scroll_extent_ffi(@utf8.encode(id)))
  let json = @json.parse(text) catch { _ => return empty }
  match json {
    @json.Json::Object(fields) =>
      {
        offset_x: number_or(fields, "x"),
        offset_y: number_or(fields, "y"),
        content_width: number_or(fields, "contentWidth"),
        content_height: number_or(fields, "contentHeight"),
        view_width: number_or(fields, "viewWidth"),
        view_height: number_or(fields, "viewHeight"),
        max_x: number_or(fields, "maxX"),
        max_y: number_or(fields, "maxY"),
      }
    _ => empty
  }
}

///|
/// The measured bounds of a node that called `capture_bounds`, in window
/// coordinates. Values are one frame behind.
pub struct NodeBounds {
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
/// The last measured bounds of a node marked with `capture_bounds`.
pub fn node_bounds(id : String) -> NodeBounds {
  let empty = { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
  let text = @utf8.decode_lossy(gpui_node_bounds_ffi(@utf8.encode(id)))
  let json = @json.parse(text) catch { _ => return empty }
  match json {
    @json.Json::Object(fields) =>
      {
        x: number_or(fields, "x"),
        y: number_or(fields, "y"),
        width: number_or(fields, "w"),
        height: number_or(fields, "h"),
      }
    _ => empty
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
