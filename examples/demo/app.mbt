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
  mut inspector_note : String
  mut windows_note : String
  mut file_note : String
  mut folder_note : String
  mut save_note : String
  mut multi_note : String
  mut action_note : String
  mut notes : String
  mut notes_info : String
  mut reduce_motion : Bool
  mut slider_value : Int32
  mut slider_dragging : Bool
  mut tip_open : Bool
  mut tip_right_open : Bool
  mut popover_open : Bool
  mut table_sort : Int32
  mut table_selected : Int32
  mut tree_open : Array[Bool]
  mut tree_selected : Int32
  mut context_note : String
  mut scroll_dragging : Bool
  mut clock_ticks : Int32
  mut anim_playing : Bool
  mut clipboard_note : String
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
    inspector_note: "",
    windows_note: "none",
    file_note: "none",
    folder_note: "none",
    save_note: "none",
    multi_note: "none",
    action_note: "none",
    notes: "gpui notes\n\nType here. Select with shift-arrows,\ncopy, paste and undo.\n",
    notes_info: "5 lines",
    reduce_motion: false,
    slider_value: 40,
    slider_dragging: false,
    tip_open: false,
    tip_right_open: false,
    popover_open: false,
    table_sort: 0,
    table_selected: 0,
    tree_open: [true, false],
    tree_selected: 0,
    context_note: "none",
    scroll_dragging: false,
    clock_ticks: 0,
    anim_playing: false,
    clipboard_note: "none",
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
    @gpui.menu("File", [
      @gpui.menu_action_with_key("Open…", 10, "cmd-o"),
      @gpui.menu_action_with_key("Save", 11, "cmd-s"),
      @gpui.menu_action_with_key("Save As…", 12, "shift-cmd-s"),
      @gpui.menu_separator(),
      @gpui.menu_action_with_key("Quit", 13, "cmd-q"),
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
pub fn App::open_inspector(self : App) -> Unit {
  @gpui.open_window(
    @gpui.RunOptions::new()
    .title("Inspector")
    .size(380, 660)
    .min_size(300, 400)
    .kind(@gpui.WindowKind::Floating)
    .tag("inspector"),
  )
  self.windows_note = "inspector opened"
  self.log("inspector window opened")
}

///|
pub fn App::open_palette(self : App) -> Unit {
  @gpui.open_window(
    @gpui.RunOptions::new()
    .title("Palette")
    .size(300, 240)
    .resizable(false)
    .kind(@gpui.WindowKind::Popup)
    .tag("palette"),
  )
  self.windows_note = "palette opened"
  self.log("palette popup opened")
}

///|
pub fn App::note_paths(self : App, event : @gpui.Event) -> Unit {
  let result = if event.cancelled() {
    "cancelled"
  } else if event.paths().length() == 0 {
    "nothing chosen"
  } else {
    let parts = []
    for path in event.paths() {
      parts.push(path)
    }
    parts.join(", ")
  }
  match event.request_id() {
    1L => self.file_note = result
    2L => self.folder_note = result
    _ => self.multi_note = result
  }
  self.log("paths[" + event.request_id().to_string() + "]: " + result)
}

///|
pub fn App::note_new_path(self : App, event : @gpui.Event) -> Unit {
  self.save_note = if event.cancelled() { "cancelled" } else { event.path() }
  self.log("new path: " + self.save_note)
}

///|
pub fn App::note_prompt(self : App, event : @gpui.Event) -> Unit {
  let answer = event.answer.to_string()
  self.prompt_answer = "prompt " +
    event.prompt_id.to_string() +
    " → " +
    answer
  self.log("prompt " + event.prompt_id.to_string() + " answered " + answer)
}

///|
pub fn App::note_action(self : App, event : @gpui.Event) -> Unit {
  let name = event.action_name()
  self.action_note = name
  self.log("key action: " + name)
  match name {
    "palette" => self.open_palette()
    "inspector" => self.open_inspector()
    "save" => {
      self.toast = "Saved"
      self.log("saved (⌘S action)")
    }
    "open" => @gpui.open_paths(request_id=1L, prompt="Choose a file")
    "alpha-context" => {
      self.context_note = "alpha context fired"
      self.log("scoped action: alpha")
    }
    "beta-context" => {
      self.context_note = "beta context fired"
      self.log("scoped action: beta")
    }
    _ => ()
  }
}

///|
pub fn App::notes_changed(self : App, event : @gpui.Event) -> Unit {
  self.notes = event.value
  let selection = if event.selected == "" {
    "no selection"
  } else {
    event.selected.length().to_string() + " chars selected"
  }
  self.notes_info = event.lines.to_string() +
    " lines · cursor " +
    event.cursor.to_string() +
    " · " +
    selection
}

///|
pub fn App::set_slider(self : App, value : Int32) -> Unit {
  self.slider_value = if value < 0 {
    0
  } else if value > 100 {
    100
  } else {
    value
  }
}

///|
pub fn App::toggle_tree(self : App, index : Int32) -> Unit {
  let updated = []
  for position in 0..<self.tree_open.length() {
    updated.push(
      if position == index {
        !self.tree_open[position]
      } else {
        self.tree_open[position]
      },
    )
  }
  self.tree_open = updated
}

///|
/// Demo table data, ordered by the active column.
pub fn table_rows(sort : Int32) -> Array[Array[String]] {
  match sort {
    1 =>
      [
        ["Beta", "1", "waiting"],
        ["Gamma", "2", "ready"],
        ["Alpha", "3", "ready"],
        ["Delta", "5", "done"],
      ]
    2 =>
      [
        ["Delta", "5", "done"],
        ["Alpha", "3", "ready"],
        ["Gamma", "2", "ready"],
        ["Beta", "1", "waiting"],
      ]
    _ =>
      [
        ["Alpha", "3", "ready"],
        ["Beta", "1", "waiting"],
        ["Delta", "5", "done"],
        ["Gamma", "2", "ready"],
      ]
  }
}

///|
/// The number of rows behind the virtual table in the Lab.
pub fn table_count() -> Int32 {
  5000
}

///|
/// One virtual-table cell. The record order follows the active sort column, so
/// re-sorting never materializes the array.
pub fn table_cell(row : Int32, column : Int32, sort : Int32) -> String {
  let count = table_count()
  let record = match sort {
    1 => row * 7919 % count
    2 => count - 1 - row
    _ => row
  }
  match column {
    1 => (record * 37 % 1000).to_string()
    2 =>
      match record % 3 {
        0 => "ready"
        1 => "waiting"
        _ => "done"
      }
    _ => "Item " + record.to_string()
  }
}

///|
pub fn App::note_timer(self : App, event : @gpui.Event) -> Unit {
  match event.timer_kind {
    "tick" =>
      if event.timer_id == 7L {
        self.clock_ticks = self.clock_ticks + 1
      }
    "delay" =>
      if event.timer_id == 8L {
        self.toast = "Delayed toast arrived"
        self.log("delay 8 fired")
      }
    "animation" => {
      self.anim_playing = false
      self.toast = "Animation finished"
      self.log("animation clock finished")
    }
    _ => self.tick()
  }
}

///|
pub fn App::note_clipboard(self : App, event : @gpui.Event) -> Unit {
  self.clipboard_note = event.clipboard
  self.log("clipboard: " + event.clipboard)
}

///|
pub fn format_ms(ms : Int32) -> String {
  let seconds = ms / 1000
  let tenths = ms % 1000 / 100
  seconds.to_string() + "." + tenths.to_string() + "s"
}
