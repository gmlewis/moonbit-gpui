// Input events from the native GPUI shim.

///|
/// One GPUI input event, flattened to what an app usually reads.
pub struct Event {
  window_id : Int64
  id : String
  type_ : String
  key : String
  key_char : String
  value : String
  button : Int32
  /// Number of consecutive clicks (1 = single, 2 = double, ...).
  click_count : Int32
  x : Double
  y : Double
  delta_x : Double
  delta_y : Double
  hovered : Bool
  /// True while the key is held down (key repeat). Only meaningful on `keyDown`.
  is_held : Bool
  shift : Bool
  ctrl : Bool
  alt : Bool
  cmd : Bool
  timer_id : Int64
  timer_kind : String
  menu_id : Int32
  prompt_id : Int64
  answer : Int32
  width : Double
  height : Double
  focused_id : String
  payload : String
  request_id : Int64
  paths : Array[String]
  path : String
  cancelled : Bool
  action_name : String
  cursor : Int32
  anchor : Int32
  selected : String
  lines : Int32
  mouse_event : String
  box_w : Double
  box_h : Double
  clipboard : String
}

///|
/// Parses the shim's event JSON.
pub fn Event::from_json(source : String) -> Event {
  let event = {
    window_id: 0L,
    id: "",
    type_: "",
    key: "",
    key_char: "",
    value: "",
    button: 0,
    click_count: 1,
    x: 0.0,
    y: 0.0,
    delta_x: 0.0,
    delta_y: 0.0,
    hovered: false,
    is_held: false,
    shift: false,
    ctrl: false,
    alt: false,
    cmd: false,
    timer_id: 0L,
    timer_kind: "",
    menu_id: 0,
    prompt_id: 0L,
    answer: 0,
    width: 0.0,
    height: 0.0,
    focused_id: "",
    payload: "",
    request_id: 0L,
    paths: [],
    path: "",
    cancelled: false,
    action_name: "",
    cursor: 0,
    anchor: 0,
    selected: "",
    lines: 1,
    mouse_event: "",
    box_w: 0.0,
    box_h: 0.0,
    clipboard: "",
  }
  let json = @json.parse(source) catch { _ => return event }
  match json {
    @json.Json::Object(fields) => {
      let modifiers = match fields.get("modifiers") {
        Some(@json.Json::Object(m)) => m
        _ => Map([])
      }
      let payload = match fields.get("payload") {
        Some(json) => json.stringify()
        None => ""
      }
      {
        window_id: int64_field(fields, "windowId"),
        id: string_field(fields, "id"),
        type_: string_field(fields, "type"),
        key: string_field(fields, "key"),
        key_char: string_field(fields, "keyChar"),
        value: string_field(fields, "value"),
        button: int_field(fields, "button"),
        click_count: {
          let n = int_field(fields, "clickCount")
          if n == 0 {
            1
          } else {
            n
          }
        },
        x: double_field(fields, "x"),
        y: double_field(fields, "y"),
        delta_x: double_field(fields, "deltaX"),
        delta_y: double_field(fields, "deltaY"),
        hovered: bool_field(fields, "hovered"),
        is_held: bool_field(fields, "isHeld"),
        shift: bool_field(modifiers, "shift"),
        ctrl: bool_field(modifiers, "ctrl"),
        alt: bool_field(modifiers, "alt"),
        cmd: bool_field(modifiers, "cmd"),
        timer_id: int64_field(fields, "timerId"),
        timer_kind: string_field(fields, "timerKind"),
        menu_id: int_field(fields, "menuId"),
        prompt_id: int64_field(fields, "promptId"),
        answer: int_field(fields, "answer"),
        width: double_field(fields, "width"),
        height: double_field(fields, "height"),
        focused_id: string_field(fields, "focusedId"),
        payload,
        request_id: int64_field(fields, "requestId"),
        paths: string_array_field(fields, "paths"),
        path: string_field(fields, "path"),
        cancelled: bool_field(fields, "cancelled"),
        action_name: string_field(fields, "name"),
        cursor: int_field(fields, "cursor"),
        anchor: int_field(fields, "anchor"),
        selected: string_field(fields, "selected"),
        lines: int_field(fields, "lines"),
        mouse_event: string_field(fields, "event"),
        box_w: double_field(fields, "w"),
        box_h: double_field(fields, "h"),
        clipboard: string_field(fields, "text"),
      }
    }
    _ => event
  }
}

///|
/// The window that produced the event.
pub fn Event::window_id(self : Event) -> Int64 {
  self.window_id
}

///|
/// The event type: `click`, `mouseDown`, `keyDown`, `timer`, ...
pub fn Event::kind(self : Event) -> String {
  self.type_
}

///|
/// The node id that produced the event, or `""` for a timer.
pub fn Event::target(self : Event) -> String {
  self.id
}

///|
/// True for a command modifier (Command on macOS, Ctrl elsewhere).
pub fn Event::command(self : Event) -> Bool {
  self.cmd || self.ctrl
}

///|
/// Number of consecutive clicks for `click` events (1 = single, 2 = double).
pub fn Event::click_count(self : Event) -> Int32 {
  self.click_count
}

///|
/// True while the key is held (key repeat) on `keyDown` events.
pub fn Event::is_held(self : Event) -> Bool {
  self.is_held
}

///|
/// The JSON payload of a drop event.
pub fn Event::payload_json(self : Event) -> @json.Json {
  if self.payload == "" {
    return @json.Json::null()
  }
  @json.parse(self.payload) catch {
    _ => @json.Json::null()
  }
}

///|
/// The payload of a drop event when it is a JSON string, else its raw JSON.
pub fn Event::payload_text(self : Event) -> String {
  match self.payload_json() {
    @json.Json::String(s) => s
    _ => self.payload
  }
}

///|
/// The request id carried by `paths` and `newPath` events.
pub fn Event::request_id(self : Event) -> Int64 {
  self.request_id
}

///|
/// The chosen paths of a `paths` event, or an empty array.
pub fn Event::paths(self : Event) -> Array[String] {
  self.paths
}

///|
/// The chosen path of a `newPath` event, or `""`.
pub fn Event::path(self : Event) -> String {
  self.path
}

///|
/// The action name carried by a `keyAction` event, or `""`.
pub fn Event::action_name(self : Event) -> String {
  self.action_name
}

///|
/// True when a path dialog was cancelled.
pub fn Event::cancelled(self : Event) -> Bool {
  self.cancelled
}

///|
fn string_array_field(
  fields : Map[String, @json.Json],
  key : String,
) -> Array[String] {
  match fields.get(key) {
    Some(@json.Json::Array(values)) => {
      let result = []
      for value in values {
        match value {
          @json.Json::String(text) => result.push(text)
          _ => ()
        }
      }
      result
    }
    _ => []
  }
}

///|
fn string_field(fields : Map[String, @json.Json], key : String) -> String {
  match fields.get(key) {
    Some(@json.Json::String(s)) => s
    _ => ""
  }
}

///|
fn int_field(fields : Map[String, @json.Json], key : String) -> Int32 {
  match fields.get(key) {
    Some(@json.Json::Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
fn int64_field(fields : Map[String, @json.Json], key : String) -> Int64 {
  match fields.get(key) {
    Some(@json.Json::Number(n, ..)) => n.to_int64()
    _ => 0L
  }
}

///|
fn double_field(fields : Map[String, @json.Json], key : String) -> Double {
  match fields.get(key) {
    Some(@json.Json::Number(n, ..)) => n
    _ => 0.0
  }
}

///|
fn bool_field(fields : Map[String, @json.Json], key : String) -> Bool {
  match fields.get(key) {
    Some(@json.Json::True) => true
    _ => false
  }
}
