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
///
/// All methods are builder-style and return the options for chaining.
/// Enum-typed options (`titlebar`, `background`, `decorations`, `kind`) are
/// checked at compile time; see the `Window*` and `Titlebar` types.
pub struct RunOptions {
  mut title : String
  mut width : Int32
  mut height : Int32
  mut x : Int32
  mut y : Int32
  mut has_position : Bool
  mut titlebar : Titlebar
  mut focus : Bool
  mut show : Bool
  mut movable : Bool
  mut resizable : Bool
  mut minimizable : Bool
  mut min_width : Int32
  mut min_height : Int32
  mut background : WindowBackground
  mut app_id : String
  mut decorations : WindowDecorations
  mut kind : WindowKind
  mut tag : String
  mut display_id : Int64?
  mut traffic_light : (Double, Double)?
  mut tabbing_identifier : String?
  mut app_owns_titlebar_drag : Bool
  mut use_display_p3 : Bool
  mut inactive_frame_interval : Int32?
  mut low_power_frame_interval : Int32?
  mut thermal_frame_interval : Int32?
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
    titlebar: Titlebar::Normal,
    focus: true,
    show: true,
    movable: true,
    resizable: true,
    minimizable: true,
    min_width: 0,
    min_height: 0,
    background: WindowBackground::Opaque,
    app_id: "",
    decorations: WindowDecorations::Server,
    kind: WindowKind::Normal,
    tag: "",
    display_id: None,
    traffic_light: None,
    tabbing_identifier: None,
    app_owns_titlebar_drag: false,
    use_display_p3: false,
    inactive_frame_interval: None,
    low_power_frame_interval: None,
    thermal_frame_interval: None,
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
/// `Normal`, `Transparent` or `Hidden`. `Hidden` removes the titlebar
/// entirely; `Transparent` hides its background (macOS).
pub fn RunOptions::titlebar(self : RunOptions, style : Titlebar) -> RunOptions {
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
/// `Opaque`, `Transparent`, `Blurred`, or `Mica`/`MicaAlt` (Windows only).
pub fn RunOptions::background(
  self : RunOptions,
  style : WindowBackground,
) -> RunOptions {
  self.background = style
  self
}

///|
pub fn RunOptions::app_id(self : RunOptions, value : String) -> RunOptions {
  self.app_id = value
  self
}

///|
/// `Server` (platform-drawn) or `Client` (framework-drawn) decorations.
/// Only meaningful on Linux.
pub fn RunOptions::decorations(
  self : RunOptions,
  style : WindowDecorations,
) -> RunOptions {
  self.decorations = style
  self
}

///|
/// `Normal`, `Popup`, `Floating` or `Dialog`.
pub fn RunOptions::kind(self : RunOptions, value : WindowKind) -> RunOptions {
  self.kind = value
  self
}

///|
/// Opens the window on a specific display instead of the active one.
/// Display ids come from `displays()`.
pub fn RunOptions::display_id(self : RunOptions, id : Int64) -> RunOptions {
  self.display_id = Some(id)
  self
}

///|
/// Positions the macOS traffic-light buttons when the titlebar is hidden.
pub fn RunOptions::traffic_light_position(
  self : RunOptions,
  x : Double,
  y : Double,
) -> RunOptions {
  self.traffic_light = Some((x, y))
  self
}

///|
/// Groups windows with the same identifier into a native macOS tab group.
pub fn RunOptions::tabbing_identifier(
  self : RunOptions,
  identifier : String,
) -> RunOptions {
  self.tabbing_identifier = Some(identifier)
  self
}

///|
/// Set to `true` when your custom titlebar handles its own dragging
/// (macOS). Leave `false` when using the system titlebar.
pub fn RunOptions::app_owns_titlebar_drag(
  self : RunOptions,
  value : Bool,
) -> RunOptions {
  self.app_owns_titlebar_drag = value
  self
}

///|
/// Renders the window with the Display P3 color space on macOS.
pub fn RunOptions::use_display_p3(
  self : RunOptions,
  value : Bool,
) -> RunOptions {
  self.use_display_p3 = value
  self
}

///|
/// Minimum wall-clock interval between frames while the window is inactive.
/// Pass 0 to disable the limit. Defaults to gpui's built-in value.
pub fn RunOptions::inactive_frame_interval(
  self : RunOptions,
  ms : Int32,
) -> RunOptions {
  self.inactive_frame_interval = Some(ms)
  self
}

///|
/// Minimum frame interval while the system is in low-power mode.
/// Pass 0 to disable the limit.
pub fn RunOptions::low_power_frame_interval(
  self : RunOptions,
  ms : Int32,
) -> RunOptions {
  self.low_power_frame_interval = Some(ms)
  self
}

///|
/// Minimum frame interval under thermal pressure. Pass 0 to disable.
pub fn RunOptions::thermal_frame_interval(
  self : RunOptions,
  ms : Int32,
) -> RunOptions {
  self.thermal_frame_interval = Some(ms)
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
    ("titlebar", @json.Json::string(self.titlebar.as_str())),
    ("focus", @json.Json::boolean(self.focus)),
    ("show", @json.Json::boolean(self.show)),
    ("movable", @json.Json::boolean(self.movable)),
    ("resizable", @json.Json::boolean(self.resizable)),
    ("minimizable", @json.Json::boolean(self.minimizable)),
    ("minWidth", @json.Json::number(self.min_width.to_double())),
    ("minHeight", @json.Json::number(self.min_height.to_double())),
    ("background", @json.Json::string(self.background.as_str())),
    ("appId", @json.Json::string(self.app_id)),
    ("decorations", @json.Json::string(self.decorations.as_str())),
    ("kind", @json.Json::string(self.kind.as_str())),
    ("tag", @json.Json::string(self.tag)),
    ("appOwnsTitlebarDrag", @json.Json::boolean(self.app_owns_titlebar_drag)),
    ("useDisplayP3", @json.Json::boolean(self.use_display_p3)),
  ]
  if self.has_position {
    fields.push(("x", @json.Json::number(self.x.to_double())))
    fields.push(("y", @json.Json::number(self.y.to_double())))
  }
  match self.display_id {
    Some(id) => fields.push(("displayId", @json.Json::number(id.to_double())))
    None => ()
  }
  match self.traffic_light {
    Some((x, y)) => {
      fields.push(("trafficLightX", @json.Json::number(x)))
      fields.push(("trafficLightY", @json.Json::number(y)))
    }
    None => ()
  }
  match self.tabbing_identifier {
    Some(identifier) =>
      fields.push(("tabbingIdentifier", @json.Json::string(identifier)))
    None => ()
  }
  let frame_interval = fn(key : String, value : Int32?) {
    match value {
      Some(0) => fields.push((key, @json.Json::null()))
      Some(ms) => fields.push((key, @json.Json::number(ms.to_double())))
      None => ()
    }
  }
  frame_interval("inactiveFrameInterval", self.inactive_frame_interval)
  frame_interval("lowPowerFrameInterval", self.low_power_frame_interval)
  frame_interval("thermalFrameInterval", self.thermal_frame_interval)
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
/// Brings the current window to the front and gives it keyboard focus.
pub fn activate_window() -> Unit {
  gpui_activate_ffi()
}

///|
/// Zooms the current window (the macOS green-button behavior).
pub fn zoom_window() -> Unit {
  gpui_zoom_window_ffi()
}

///|
/// When `veto` is true, the user cannot close the window with the red
/// button, Cmd/Ctrl+W, or the window menu. Each refused attempt dispatches
/// a `closeRequest` event; the window stays open. Clear the flag with
/// `set_close_veto(false)` — or call `close_window()` / `close_window_id`,
/// which bypass the veto — to actually close. Use this to protect unsaved
/// work: veto first, confirm with the user, then close explicitly.
///
/// Note: `quit()` is not affected by the veto.
pub fn set_close_veto(veto : Bool) -> Unit {
  gpui_set_close_veto_ffi(if veto { 1 } else { 0 })
}

///|
/// Begins a platform window-move drag. Call from a mouse-down handler on a
/// custom titlebar (with `app_owns_titlebar_drag(true)` on macOS).
pub fn start_window_move() -> Unit {
  gpui_start_window_move_ffi()
}

///|
/// Begins a platform window-resize drag from the given edge. Pair with
/// `app_owns_titlebar_drag(true)` when drawing a custom titlebar/frame.
pub fn start_window_resize(edge : ResizeEdge) -> Unit {
  gpui_start_window_resize_ffi(edge.as_i32())
}

///|
/// Marks the window's document as edited (macOS shows the dot in the close
/// button). Useful for "unsaved changes" affordances.
pub fn set_window_edited(edited : Bool) -> Unit {
  gpui_set_window_edited_ffi(if edited { 1 } else { 0 })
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
/// Sets the current window's size. gpui 0.3 has no public position setter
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
/// ABI revision of the Rust shim this package was built against.
/// Increments whenever the C ABI changes in a backwards-incompatible way.
/// See `ABI.md`.
pub fn abi_version() -> Int32 {
  gpui_abi_version_ffi()
}

///|
/// The version of the Rust `gpui` crate the shim is built against.
pub fn gpui_version() -> String {
  @utf8.decode_lossy(gpui_gpui_version_ffi())
}

///|
/// Quits the application.
pub fn quit() -> Unit {
  gpui_quit_ffi()
}

///|
/// Schedules a `timer` event with `timerKind` `"after"` after `ms`
/// milliseconds. Cannot be cancelled; use `delay` for a cancellable
/// one-shot timer.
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
pub fn animation(id : Int64, ms : Int32, easing : Easing) -> Unit {
  gpui_animation_ffi(id, ms.to_double(), @utf8.encode(easing.as_str()))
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
/// The state of an animation clock: eased phase, raw phase, lifecycle
/// state and whether it is running.
pub fn animation_state(id : Int64) -> AnimationState {
  let text = @utf8.decode_lossy(gpui_animation_state_ffi(id))
  let json = @json.parse(text) catch { _ => return missing_animation_state() }
  AnimationState::from_json(json)
}

///|
fn missing_animation_state() -> AnimationState {
  { phase: 0.0, raw: 0.0, state: AnimationStateKind::Idle, running: false, }
}

///|
/// Evaluates a named easing at `t` without a clock.
pub fn easing_at(easing : Easing, t : Double) -> Double {
  gpui_easing_at_ffi(@utf8.encode(easing.as_str()), t)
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
/// An actionable menu item: label, action id, optional keyboard
/// accelerator, and checked/disabled state. Ids are dispatched as `menu`
/// events; ids above 31 are not supported (see the note on `set_menus`).
pub struct MenuItem {
  label : String
  id : Int32
  keys : String
  checked : Bool
  disabled : Bool
}

///|
/// One entry in a menu bar menu.
pub(all) enum MenuEntry {
  /// An action item; `id` arrives as `menuId` in a `menu` event.
  MenuAction(MenuItem)
  MenuSeparator
  MenuSubmenu(Menu)
  /// A submenu bound to the macOS Services menu with the given label.
  MenuServices(String)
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
/// `checked` renders a checkmark and `disabled` greys the item out (both
/// states are painted natively; macOS and Linux only for now).
pub fn menu_action(
  label : String,
  id : Int32,
  checked~ : Bool = false,
  disabled~ : Bool = false,
) -> MenuEntry {
  MenuAction({ label, id, keys: "", checked, disabled, })
}

///|
/// An action item with a menu accelerator such as `"cmd-s"`. macOS displays
/// the shortcut, and pressing it fires the same `menu` event as clicking.
pub fn menu_action_with_key(
  label : String,
  id : Int32,
  keys : String,
  checked~ : Bool = false,
  disabled~ : Bool = false,
) -> MenuEntry {
  MenuAction({ label, id, keys, checked, disabled, })
}

///|
/// A separator line in a menu.
pub fn menu_separator() -> MenuEntry {
  MenuSeparator
}

///|
/// A nested submenu.
pub fn menu_submenu(menu : Menu) -> MenuEntry {
  MenuSubmenu(menu)
}

///|
/// The system "Services" submenu (macOS only). `label` defaults to
/// `"Services"`.
pub fn menu_services(label~ : String = "Services") -> MenuEntry {
  MenuServices(label)
}

///|
pub fn Menu::to_json(self : Menu) -> @json.Json {
  let items = []
  for entry in self.entries {
    match entry {
      MenuAction(item) => {
        let fields = [
          ("type", @json.Json::string("action")),
          ("label", @json.Json::string(item.label)),
          ("id", @json.Json::number(item.id.to_double())),
        ]
        if item.keys != "" {
          fields.push(("keys", @json.Json::string(item.keys)))
        }
        if item.checked {
          fields.push(("checked", @json.Json::boolean(true)))
        }
        if item.disabled {
          fields.push(("disabled", @json.Json::boolean(true)))
        }
        items.push(@json.Json::object(Map::from_array(fields)))
      }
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
      MenuServices(label) =>
        items.push(
          @json.Json::object(
            [
              ("type", @json.Json::string("services")),
              ("label", @json.Json::string(label)),
            ]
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
/// Installs the application's menu bar. Items dispatch a `menu` event with
/// `menuId` set to their id.
///
/// Note: menu accelerators and menu actions are implemented with a fixed
/// pool of native action slots — at most 32 distinct menu action ids and
/// 64 distinct key-binding names can be registered at once; excess items
/// still appear but their ids clamp to the last slot. The first menu is the
/// application menu on macOS.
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
/// `promptId` and `answer` (the index of the clicked button, or `-1` when
/// the user dismissed the dialog). `detail` may be empty to show no detail
/// line.
pub fn prompt(
  level : PromptLevel,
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
          ("level", @json.Json::string(level.as_str())),
          ("message", @json.Json::string(message)),
          (
            "detail",
            if detail == "" {
              @json.Json::null()
            } else {
              @json.Json::string(detail)
            },
          ),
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
/// Scrolls a `list` so the given row index is at the top. Note that `id`
/// is the list's *key* (the `key` passed to `list()`), not a node id.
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
/// The top visible row index and offset of a `list`. `id` is the list's
/// *key* (the `key` passed to `list()`), not a node id.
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

///|
/// Geometry metadata for a captured GPUI window PNG.
pub(all) struct CaptureInfo {
  /// Captured PNG width in pixels.
  width : Int32
  /// Captured PNG height in pixels.
  height : Int32
  /// Backing scale factor (e.g. 2.0 on Retina, 1.0 on non-Retina).
  scale : Double
  /// Logical X offset of GPUI's (0, 0) viewport inside the captured PNG.
  content_origin_x : Double
  /// Logical Y offset of GPUI's (0, 0) viewport inside the captured PNG.
  content_origin_y : Double
}

///|
/// Capture the active GPUI window to a PNG file at `path`.
/// Must be called on the UI thread while a window is open (e.g. from a timer
/// callback after initial layout/paint). Returns `Err(message)` when no
/// window is open, on non-macOS platforms, or when the capture fails.
/// The returned `CaptureInfo` lets callers map `@gpui.node_bounds(id)`
/// directly into captured image pixel coordinates:
///   px_x = (bounds.x + info.content_origin_x) * info.scale
///   px_y = (bounds.y + info.content_origin_y) * info.scale
///   px_w = bounds.width * info.scale
///   px_h = bounds.height * info.scale
pub fn capture_window_png(path : String) -> Result[CaptureInfo, String] {
  let text = @utf8.decode_lossy(gpui_capture_window_png_ffi(@utf8.encode(path)))
  let json = @json.parse(text) catch {
    _ => return Err("invalid capture_window_png response")
  }
  capture_info_from_json(json)
}

///|
fn capture_info_from_json(json : @json.Json) -> Result[CaptureInfo, String] {
  match json {
    @json.Json::Object(fields) =>
      match fields.get("ok") {
        Some(@json.Json::True) => {
          let width = match fields.get("width") {
            Some(@json.Json::Number(value, ..)) => value.to_int()
            _ => return Err("capture_window_png response is missing width")
          }
          let height = match fields.get("height") {
            Some(@json.Json::Number(value, ..)) => value.to_int()
            _ => return Err("capture_window_png response is missing height")
          }
          let scale = match fields.get("scale") {
            Some(@json.Json::Number(value, ..)) => value
            _ => return Err("capture_window_png response is missing scale")
          }
          let content_origin_x = match fields.get("contentOriginX") {
            Some(@json.Json::Number(value, ..)) => value
            _ =>
              return Err(
                "capture_window_png response is missing contentOriginX",
              )
          }
          let content_origin_y = match fields.get("contentOriginY") {
            Some(@json.Json::Number(value, ..)) => value
            _ =>
              return Err(
                "capture_window_png response is missing contentOriginY",
              )
          }
          Ok({ width, height, scale, content_origin_x, content_origin_y, })
        }
        Some(_) | None => {
          let message = match fields.get("error") {
            Some(@json.Json::String(text)) => text
            _ => "capture_window_png failed"
          }
          Err(message)
        }
      }
    _ => Err("capture_window_png returned an invalid response")
  }
}
