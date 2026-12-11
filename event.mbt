// Input events from the native GPUI shim.

///|
/// One GPUI input event, flattened to what an app usually reads.
pub struct Event {
  id : String
  type_ : String
  key : String
  key_char : String
  value : String
  button : Int32
  x : Double
  y : Double
  delta_x : Double
  delta_y : Double
  hovered : Bool
  shift : Bool
  ctrl : Bool
  alt : Bool
  cmd : Bool
  timer_id : Int64
  menu_id : Int32
  prompt_id : Int64
  answer : Int32
  width : Double
  height : Double
  focused_id : String
  payload : String
}

///|
/// Parses the shim's event JSON.
pub fn Event::from_json(source : String) -> Event {
  let event = {
    id: "",
    type_: "",
    key: "",
    key_char: "",
    value: "",
    button: 0,
    x: 0.0,
    y: 0.0,
    delta_x: 0.0,
    delta_y: 0.0,
    hovered: false,
    shift: false,
    ctrl: false,
    alt: false,
    cmd: false,
    timer_id: 0L,
    menu_id: 0,
    prompt_id: 0L,
    answer: 0,
    width: 0.0,
    height: 0.0,
    focused_id: "",
    payload: "",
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
        id: string_field(fields, "id"),
        type_: string_field(fields, "type"),
        key: string_field(fields, "key"),
        key_char: string_field(fields, "keyChar"),
        value: string_field(fields, "value"),
        button: int_field(fields, "button"),
        x: double_field(fields, "x"),
        y: double_field(fields, "y"),
        delta_x: double_field(fields, "deltaX"),
        delta_y: double_field(fields, "deltaY"),
        hovered: bool_field(fields, "hovered"),
        shift: bool_field(modifiers, "shift"),
        ctrl: bool_field(modifiers, "ctrl"),
        alt: bool_field(modifiers, "alt"),
        cmd: bool_field(modifiers, "cmd"),
        timer_id: int64_field(fields, "timerId"),
        menu_id: int_field(fields, "menuId"),
        prompt_id: int64_field(fields, "promptId"),
        answer: int_field(fields, "answer"),
        width: double_field(fields, "width"),
        height: double_field(fields, "height"),
        focused_id: string_field(fields, "focusedId"),
        payload,
      }
    }
    _ => event
  }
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
