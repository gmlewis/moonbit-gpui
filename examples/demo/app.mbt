// Demo state.

///|
pub struct Palette {
  surface : String
  raised : String
  sunken : String
  ink : String
  dim : String
  faint : String
  line : String
  accent : String
  accent_ink : String
  success : String
  warning : String
  danger : String
}

///|
pub struct Todo {
  title : String
  mut done : Bool
}

///|
pub struct App {
  mut tab : Int32
  mut count : Int32
  todos : Array[Todo]
  mut draft : String
  mut filter : Int32
  mut theme : String
  mut accent : String
  mut progress : Int32
  mut timer_ms : Int32
  mut timer_running : Bool
  mut laps : Array[Int32]
  mut logs : Array[String]
  mut modal : Bool
  mut toast : String
  mut font_scale : Int32
  mut key_log : String
  mut dropped : String
  mut last_focus : String
  mut resize_note : String
  mut prompt_answer : String
  mut menu_note : String
  mut show_activity : Bool
}

///|
pub fn App::new() -> App {
  {
    tab: 0,
    count: 3,
    todos: [
      { title: "Bind Zed's gpui crate", done: true, },
      { title: "Describe a tree from MoonBit", done: true, },
      { title: "Ship a native demo", done: false, },
      { title: "Read a key on the root", done: false, },
    ],
    draft: "",
    filter: 0,
    theme: "dark",
    accent: "indigo",
    progress: 35,
    timer_ms: 0,
    timer_running: false,
    laps: [],
    logs: ["app started", "GPUI window created", "MoonBit state ready"],
    modal: false,
    toast: "",
    font_scale: 0,
    key_log: "",
    dropped: "",
    last_focus: "",
    resize_note: "unchanged",
    prompt_answer: "none",
    menu_note: "none",
    show_activity: true,
  }
}

///|
pub fn theme_palette(name : String) -> Palette {
  match name {
    "light" =>
      {
        surface: "#f6f7fb",
        raised: "#ffffff",
        sunken: "#eceef5",
        ink: "#17181c",
        dim: "#5a5d68",
        faint: "#8b8f9b",
        line: "#d9dce6",
        accent: "#4b62e8",
        accent_ink: "#ffffff",
        success: "#1f9d63",
        warning: "#b7791f",
        danger: "#d64545",
      }
    "nord" =>
      {
        surface: "#2e3440",
        raised: "#3b4252",
        sunken: "#272c36",
        ink: "#eceff4",
        dim: "#aeb6c5",
        faint: "#7b8597",
        line: "#4c566a",
        accent: "#88c0d0",
        accent_ink: "#2e3440",
        success: "#a3be8c",
        warning: "#ebcb8b",
        danger: "#bf616a",
      }
    _ =>
      {
        surface: "#0b0b0d",
        raised: "#141418",
        sunken: "#101014",
        ink: "#ededed",
        dim: "#a1a1aa",
        faint: "#71717a",
        line: "#26262c",
        accent: "#7c9cff",
        accent_ink: "#0b0b0d",
        success: "#4ade80",
        warning: "#fbbf24",
        danger: "#f87171",
      }
  }
}

///|
pub fn accent_hex(name : String) -> String {
  match name {
    "emerald" => "#34d399"
    "amber" => "#fbbf24"
    "rose" => "#fb7185"
    "sky" => "#38bdf8"
    _ => "#7c9cff"
  }
}

///|
pub fn accent_ink(name : String, fallback : String) -> String {
  match name {
    "emerald" => "#062e1f"
    "amber" => "#3a2a00"
    "rose" => "#3b0a14"
    "sky" => "#062a3a"
    "indigo" => "#0b0b0d"
    _ => fallback
  }
}

///|
pub fn App::accent_color(self : App) -> String {
  if self.accent == "theme" {
    theme_palette(self.theme).accent
  } else {
    accent_hex(self.accent)
  }
}

///|
pub fn App::palette(self : App) -> Palette {
  let base = theme_palette(self.theme)
  {
    surface: base.surface,
    raised: base.raised,
    sunken: base.sunken,
    ink: base.ink,
    dim: base.dim,
    faint: base.faint,
    line: base.line,
    accent: self.accent_color(),
    accent_ink: accent_ink(self.accent, base.accent_ink),
    success: base.success,
    warning: base.warning,
    danger: base.danger,
  }
}

///|
pub fn App::log(self : App, message : String) -> Unit {
  self.logs.push(message)
  while self.logs.length() > 30 {
    self.logs.remove(0) |> ignore
  }
}

///|
pub fn App::set_theme(self : App, name : String) -> Unit {
  self.theme = name
  self.log("theme → " + name)
}

///|
pub fn App::cycle_theme(self : App) -> Unit {
  self.set_theme(
    match self.theme {
      "dark" => "light"
      "light" => "nord"
      _ => "dark"
    },
  )
}

///|
pub fn App::set_accent(self : App, name : String) -> Unit {
  self.accent = name
  self.log("accent → " + name)
}

///|
pub fn App::open_todos(self : App) -> Int32 {
  let mut open = 0
  for todo in self.todos {
    if !todo.done {
      open = open + 1
    }
  }
  open
}

///|
pub fn App::add_todo(self : App) -> Unit {
  let title = self.draft.trim().to_owned()
  if title.is_empty() {
    return
  }
  self.todos.push({ title, done: false, })
  self.log("todo added: " + title)
  self.draft = ""
  self.toast = "Added “" + title + "”"
}

///|
pub fn App::toggle_todo(self : App, index : Int32) -> Unit {
  if index >= 0 && index < self.todos.length() {
    let todo = self.todos[index]
    todo.done = !todo.done
    self.log((if todo.done { "done: " } else { "reopened: " }) + todo.title)
  }
}

///|
pub fn App::delete_todo(self : App, index : Int32) -> Unit {
  if index >= 0 && index < self.todos.length() {
    let todo = self.todos[index]
    self.todos.remove(index) |> ignore
    self.log("removed: " + todo.title)
  }
}

///|
pub fn App::filtered(self : App) -> Array[(Int32, Todo)] {
  let result = []
  for index in 0..<self.todos.length() {
    let todo = self.todos[index]
    let keep = match self.filter {
      1 => !todo.done
      2 => todo.done
      _ => true
    }
    if keep {
      result.push((index, todo))
    }
  }
  result
}

///|
pub fn App::nudge_progress(self : App, delta : Int32) -> Unit {
  let next = self.progress + delta
  self.progress = if next < 0 { 0 } else if next > 100 { 100 } else { next }
}

///|
pub fn App::toggle_timer(self : App) -> Unit {
  if self.timer_running {
    self.timer_running = false
    self.log("timer stopped at " + format_ms(self.timer_ms))
  } else {
    self.timer_running = true
    self.log("timer started")
    @gpui.after(100UL, 1L)
  }
}

///|
pub fn App::lap(self : App) -> Unit {
  if self.timer_running {
    self.laps.push(self.timer_ms)
    self.log("lap " + self.laps.length().to_string())
  }
}

///|
pub fn App::reset_timer(self : App) -> Unit {
  self.timer_running = false
  self.timer_ms = 0
  self.laps = []
  self.log("timer reset")
}

///|
pub fn App::tick(self : App) -> Unit {
  if self.timer_running {
    self.timer_ms = self.timer_ms + 100
    @gpui.after(100UL, 1L)
  }
}

///|
/// The menu bar. The first entry becomes the macOS application menu.
pub fn App::menus(self : App) -> Array[@gpui.Menu] {
  let check = if self.show_activity { "✓ " } else { "   " }
  [
    @gpui.menu("Demo", [
      @gpui.menu_action("About", 0),
      @gpui.menu_action(check + "Activity log", 1),
      @gpui.menu_separator(),
      @gpui.menu_action("Quit", 2),
    ]),
    @gpui.menu("View", [
      @gpui.menu_submenu(
        @gpui.menu("Theme", [
          @gpui.menu_action("Dark", 3),
          @gpui.menu_action("Light", 4),
          @gpui.menu_action("Nord", 5),
        ]),
      ),
    ]),
  ]
}

///|
/// Installs the menu bar, reflecting the current check state.
pub fn App::install_menus(self : App) -> Unit {
  @gpui.set_menus(self.menus())
}

///|
pub fn App::dropped_payload(self : App, event : @gpui.Event) -> Unit {
  let text = event.payload_text()
  self.dropped = text
  self.log("dropped: " + text)
  self.toast = "Dropped “" + text + "”"
}

///|
pub fn App::note_resize(self : App, event : @gpui.Event) -> Unit {
  self.resize_note = event.width.to_int().to_string() +
    " × " +
    event.height.to_int().to_string()
}

///|
pub fn format_ms(ms : Int32) -> String {
  let seconds = ms / 1000
  let tenths = ms % 1000 / 100
  seconds.to_string() + "." + tenths.to_string() + "s"
}
