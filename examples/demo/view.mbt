// The demo view.

///|
fn base_size(app : App) -> Int32 {
  13 + app.font_scale
}

///|
fn muted(p : Palette, value : String, size : Int32) -> @gpui.Node {
  @gpui.text_view(value).text_size(size).text_color(p.dim)
}

///|
fn para(p : Palette, value : String, size : Int32) -> @gpui.Node {
  @gpui.paragraph(value).text_size(size).text_color(p.dim)
}

///|
fn card(p : Palette, children : Array[@gpui.Node]) -> @gpui.Node {
  @gpui.div()
  .flex_col()
  .items_stretch()
  .gap(10)
  .p(16)
  .bg(p.raised)
  .border(1, p.line)
  .rounded(12)
  .children(children)
}

///|
fn hbox(children : Array[@gpui.Node], gap : Int32) -> @gpui.Node {
  @gpui.div().flex_row().items_center().gap(gap).children(children)
}

///|
fn vbox(children : Array[@gpui.Node], gap : Int32) -> @gpui.Node {
  @gpui.div().flex_col().gap(gap).children(children)
}

///|
fn pill(p : Palette, value : String, color : String) -> @gpui.Node {
  @gpui.text_view(value)
  .px(8)
  .py(2)
  .rounded(999)
  .bg(p.sunken)
  .text_color(color)
  .text_size(11)
  .font_weight(600)
}

///|
fn primary_button(
  p : Palette,
  label_text : String,
  handler : (@gpui.Event) -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .px(13)
  .py(7)
  .bg(p.accent)
  .rounded(8)
  .cursor_pointer()
  .hover_bg(p.ink)
  .active_bg(p.accent)
  .on_click(handler)
  .child(
    @gpui.text_view(label_text)
    .text_color(p.accent_ink)
    .text_size(13)
    .font_weight(600),
  )
}

///|
fn ghost_button(
  p : Palette,
  label_text : String,
  handler : (@gpui.Event) -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .px(12)
  .py(7)
  .bg(p.sunken)
  .border(1, p.line)
  .rounded(8)
  .cursor_pointer()
  .hover_bg(p.raised)
  .on_click(handler)
  .child(@gpui.text_view(label_text).text_color(p.ink).text_size(13))
}

///|
fn quiet_button(
  p : Palette,
  label_text : String,
  handler : (@gpui.Event) -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .px(9)
  .py(5)
  .rounded(7)
  .cursor_pointer()
  .hover_bg(p.sunken)
  .on_click(handler)
  .child(@gpui.text_view(label_text).text_color(p.dim).text_size(12))
}

///|
fn section_title(p : Palette, title : String, hint : String) -> @gpui.Node {
  vbox(
    [
      @gpui.text_view(title).text_size(16).font_weight(650).text_color(p.ink),
      @gpui.text_view(hint).text_size(11).text_color(p.dim),
    ],
    2,
  )
}

///|
fn stat_card(
  p : Palette,
  title : String,
  value : String,
  hint : String,
) -> @gpui.Node {
  card(p, [
    @gpui.text_view(title).text_size(10).font_weight(700).text_color(p.faint),
    @gpui.text_view(value).text_size(24).font_weight(700).text_color(p.ink),
    @gpui.text_view(hint).text_size(10).text_color(p.dim),
  ]).grow(1.0)
}

///|
pub fn App::view(self : App) -> @gpui.Node {
  let p = self.palette()
  let root = @gpui.div()
    .flex_col()
    .relative()
    .w_full()
    .h_full()
    .bg(p.surface)
    .text_color(p.ink)
    .text_size(base_size(self))
    .child(self.header(p))
    .child(
      @gpui.div()
      .flex_row()
      .grow(1.0)
      .w_full()
      .min_h(0)
      .child(self.sidebar(p))
      .child(
        @gpui.div()
        .flex_col()
        .items_stretch()
        .grow(1.0)
        .min_h(0)
        .overflow_y_scroll()
        .p(20)
        .child(self.page(p)),
      ),
    )
    .child(self.status_bar(p))
  if self.modal {
    root.child(self.modal_overlay(p)) |> ignore
  }
  root
}

///|
fn App::header(self : App, p : Palette) -> @gpui.Node {
  let logo = @gpui.div()
    .w(30)
    .h(30)
    .rounded(9)
    .bg(p.accent)
    .flex_row()
    .items_center()
    .justify_center()
    .child(
      @gpui.text_view("M")
      .text_color(p.accent_ink)
      .text_size(16)
      .font_weight(700),
    )
  let title = vbox(
    [
      @gpui.text_view("MoonBit × gpui")
      .text_size(15)
      .font_weight(650)
      .text_color(p.ink),
      @gpui.text_view("A native desktop demo, no JavaScript in sight")
      .text_size(11)
      .text_color(p.dim),
    ],
    1,
  )
  @gpui.div()
  .flex_row()
  .items_center()
  .gap(12)
  .px(20)
  .py(12)
  .bg(p.raised)
  .border(1, p.line)
  .child(logo)
  .child(title)
  .child(@gpui.spacer())
  .child(pill(p, "native", p.success))
  .child(ghost_button(p, self.theme, fn(_) { self.cycle_theme() }))
  .child(quiet_button(p, "⤢", fn(_) { @gpui.toggle_fullscreen() }))
  .child(quiet_button(p, "—", fn(_) { @gpui.minimize() }))
}

///|
fn App::sidebar(self : App, p : Palette) -> @gpui.Node {
  let names = [
    "Overview", "Widgets", "Canvas", "Timeline", "Settings", "About", "Lab",
  ]
  let icons = ["◈", "▦", "◫", "◔", "⚙", "ⓘ", "⚗"]
  let items = []
  for index in 0..<names.length() {
    let active = self.tab == index
    let color = if active { p.accent_ink } else { p.dim }
    let item = @gpui.div()
      .flex_row()
      .items_center()
      .gap(10)
      .px(12)
      .py(9)
      .rounded(8)
      .bg(if active { p.accent } else { p.surface })
      .cursor_pointer()
      .hover_bg(if active { p.accent } else { p.raised })
      .on_click(fn(_) {
        self.tab = index
        self.log("tab → " + names[index])
      })
      .child(@gpui.text_view(icons[index]).text_size(14).text_color(color))
      .child(
        @gpui.text_view(names[index])
        .text_size(13)
        .font_weight(600)
        .text_color(color),
      )
    items.push(item)
  }
  @gpui.div()
  .flex_col()
  .gap(4)
  .p(12)
  .w(190)
  .bg(p.sunken)
  .border(1, p.line)
  .children(items)
  .child(@gpui.spacer())
  .child(@gpui.div().h(1).w_full().bg(p.line))
  .child(muted(p, "gmlewis/gpui", 11))
  .child(muted(p, "MoonBit · Rust · GPUI", 11))
}

///|
fn App::status_bar(self : App, p : Palette) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .items_center()
  .gap(8)
  .px(14)
  .py(7)
  .bg(p.raised)
  .border(1, p.line)
  .child(@gpui.div().w(7).h(7).rounded(999).bg(p.success))
  .child(pill(p, "GPUI", p.success))
  .child(pill(p, "native", p.dim))
  .child(pill(p, "tab " + (self.tab + 1).to_string(), p.dim))
  .child(@gpui.spacer())
  .child(muted(p, self.key_log, 11))
  .child(muted(p, "⌘1–7 tabs · ⌘T theme · Esc close", 11))
}

///|
fn App::page(self : App, p : Palette) -> @gpui.Node {
  match self.tab {
    0 => self.overview(p)
    1 => self.widgets(p)
    2 => canvas_page(p)
    3 => self.timeline(p)
    4 => self.settings(p)
    5 => about(p)
    _ => self.lab(p)
  }
}

///|
fn App::overview(self : App, p : Palette) -> @gpui.Node {
  let hero = card(p, [
    @gpui.div()
    .flex_row()
    .items_center()
    .w_full()
    .child(
      vbox(
        [
          @gpui.text_view("COUNTER")
          .text_size(10)
          .font_weight(700)
          .text_color(p.faint),
          @gpui.text_view(self.count.to_string())
          .text_size(56)
          .font_weight(700)
          .text_color(p.ink),
        ],
        0,
      ).grow(1.0),
    )
    .child(@gpui.spacer())
    .child(
      hbox(
        [
          ghost_button(p, "−", fn(_) {
            self.count = self.count - 1
            self.log("counter → " + self.count.to_string())
          }),
          primary_button(p, "+", fn(_) {
            self.count = self.count + 1
            self.log("counter → " + self.count.to_string())
          }),
          quiet_button(p, "Reset", fn(_) {
            self.count = 0
            self.log("counter reset")
          }),
        ],
        8,
      ),
    ),
    muted(
      p, "A click crosses GPUI → Rust shim → MoonBit and back in one frame.",
      11,
    ),
  ])
  let stats = hbox(
    [
      stat_card(
        p,
        "OPEN TODOS",
        self.open_todos().to_string(),
        self.todos.length().to_string() + " total",
      ),
      stat_card(
        p,
        "TIMER",
        format_ms(self.timer_ms),
        if self.timer_running {
          "running"
        } else {
          "stopped"
        },
      ),
      stat_card(p, "PROGRESS", self.progress.to_string() + "%", "local state"),
      stat_card(p, "THEME", self.theme, self.accent),
    ],
    12,
  )
  let timer = card(p, [
    hbox(
      [
        section_title(p, "Stopwatch", "GPUI timer through the C ABI"),
        @gpui.spacer(),
        pill(
          p,
          if self.timer_running {
            "running"
          } else {
            "stopped"
          },
          if self.timer_running {
            p.success
          } else {
            p.dim
          },
        ),
      ],
      10,
    ),
    @gpui.text_view(format_ms(self.timer_ms))
    .text_size(48)
    .font_weight(700)
    .text_color(p.ink),
    hbox(
      [
        primary_button(p, if self.timer_running { "Stop" } else { "Start" }, fn(
          _,
        ) {
          self.toggle_timer()
        }),
        ghost_button(p, "Lap", fn(_) { self.lap() }),
        quiet_button(p, "Reset", fn(_) { self.reset_timer() }),
      ],
      8,
    ),
  ])
  let activity = if self.show_activity {
    card(p, [
      hbox(
        [
          section_title(p, "Activity", "newest last"),
          @gpui.spacer(),
          quiet_button(p, "Clear", fn(_) {
            self.logs = []
            self.log("log cleared")
          }),
        ],
        8,
      ),
      @gpui.div()
      .named("activity-scroller")
      .h(160)
      .overflow_y_scroll()
      .child(vbox(self.log_nodes(p), 6)),
    ]).grow(1.0)
  } else {
    card(p, [
      section_title(p, "Activity", "hidden by a menu item"),
      muted(p, "Use Demo → Activity log to bring the log back.", 12),
      ghost_button(p, "Show log", fn(_) { self.show_activity = true }),
    ]).grow(1.0)
  }
  vbox(
    [
      hero,
      stats,
      hbox([timer, activity], 12),
      card(p, [
        hbox(
          [
            section_title(p, "Overlays and shortcuts", "absolute positioning"),
            @gpui.spacer(),
            primary_button(p, "Open modal", fn(_) {
              self.modal = true
              self.log("modal opened")
            }),
            ghost_button(p, "Cycle theme", fn(_) { self.cycle_theme() }),
          ],
          8,
        ),
      ]),
    ],
    16,
  )
}

///|
fn App::log_nodes(self : App, p : Palette) -> Array[@gpui.Node] {
  let nodes = []
  if self.logs.length() == 0 {
    nodes.push(muted(p, "Nothing logged yet.", 12))
  }
  for line in self.logs {
    nodes.push(hbox([pill(p, "•", p.accent), muted(p, line, 12)], 8))
  }
  nodes
}

///|
fn App::widgets(self : App, p : Palette) -> @gpui.Node {
  let composer = @gpui.input(
      self.draft,
      "Click and type a todo…",
      on_change=Some(fn(event) { self.draft = event.value }),
      on_submit=Some(fn(_) { self.add_todo() }),
    )
    .grow(1.0)
    .px(11)
    .py(7)
    .bg(p.sunken)
    .border(1, p.line)
    .rounded(8)
  let filters = hbox(
    [
      quiet_button(p, "All", fn(_) { self.filter = 0 }),
      quiet_button(p, "Open", fn(_) { self.filter = 1 }),
      quiet_button(p, "Done", fn(_) { self.filter = 2 }),
    ],
    6,
  )
  let rows = []
  for pair in self.filtered() {
    let (index, todo) = pair
    let mark = if todo.done { "☑" } else { "☐" }
    rows.push(
      hbox(
        [
          @gpui.div()
          .flex_row()
          .items_center()
          .grow(1.0)
          .px(8)
          .py(6)
          .rounded(7)
          .cursor_pointer()
          .hover_bg(p.sunken)
          .on_click(fn(_) { self.toggle_todo(index) })
          .child(
            @gpui.text_view(mark + "  " + todo.title)
            .text_size(13)
            .text_color(if todo.done { p.faint } else { p.ink }),
          ),
          quiet_button(p, "✕", fn(_) { self.delete_todo(index) }),
        ],
        4,
      ),
    )
  }
  if rows.length() == 0 {
    rows.push(muted(p, "No todos in this filter.", 12))
  }
  let todo_card = card(p, [
    section_title(p, "Todos", "root keyboard capture, filters, toggle"),
    hbox([composer, primary_button(p, "Add", fn(_) { self.add_todo() })], 8),
    filters,
    vbox(rows, 2),
  ])
  let segments = []
  for index in 0..<20 {
    let active = index < self.progress / 5
    segments.push(
      @gpui.div()
      .h(9)
      .grow(1.0)
      .rounded(4)
      .bg(if active { p.accent } else { p.line }),
    )
  }
  let progress = card(p, [
    hbox(
      [
        section_title(p, "Progress", "flex and color"),
        @gpui.spacer(),
        muted(p, self.progress.to_string() + "%", 12),
      ],
      8,
    ),
    hbox(segments, 3),
    hbox(
      [
        ghost_button(p, "−10", fn(_) { self.nudge_progress(-10) }),
        ghost_button(p, "+10", fn(_) { self.nudge_progress(10) }),
        quiet_button(p, "Reset", fn(_) { self.progress = 35 }),
      ],
      8,
    ),
  ])
  let showcase = card(p, [
    section_title(p, "Styling", "rounded, shadow, opacity, hover"),
    hbox(
      [
        @gpui.div()
        .w(54)
        .h(54)
        .rounded(12)
        .bg(p.accent)
        .shadow(@gpui.Shadow::Md),
        @gpui.div().w(54).h(54).rounded(999).bg(p.success).opacity(0.7),
        @gpui.div().w(54).h(54).rounded(4).bg(p.warning).border(2, p.ink),
        @gpui.div()
        .w(54)
        .h(54)
        .rounded(6)
        .bg(p.raised)
        .border_top(3)
        .border_left(3)
        .border_color(p.accent),
        @gpui.div()
        .px(10)
        .py(8)
        .rounded(8)
        .bg(p.sunken)
        .cursor(@gpui.Cursor::IBeam)
        .child(@gpui.text_view("text cursor").text_size(11).text_color(p.dim)),
        @gpui.div()
        .px(12)
        .py(8)
        .rounded(8)
        .bg(p.sunken)
        .cursor_pointer()
        .hover_bg(p.accent)
        .hover_color(p.accent_ink)
        .active_bg(p.success)
        .child(@gpui.text_view("Hover me").text_size(12).text_color(p.ink)),
      ],
      10,
    ),
  ])
  let long_rows = []
  for index in 0..<40 {
    long_rows.push(
      hbox(
        [
          pill(p, "#" + (index + 1).to_string(), p.faint),
          muted(p, "Scrollable row " + (index + 1).to_string(), 12),
        ],
        8,
      ),
    )
  }
  let scroller = card(p, [
    hbox(
      [
        section_title(p, "Scrolling", "overflow-y: scroll + scroll_to"),
        @gpui.spacer(),
        quiet_button(p, "Top", fn(_) {
          self.log("scroll → top")
          @gpui.scroll_to("widgets-scroller", 0.0, 0.0)
        }),
        quiet_button(p, "Bottom", fn(_) {
          self.log("scroll → bottom")
          @gpui.scroll_to("widgets-scroller", 0.0, 100000.0)
        }),
      ],
      8,
    ),
    @gpui.div()
    .named("widgets-scroller")
    .h(190)
    .overflow_y_scroll()
    .child(vbox(long_rows, 4)),
    muted(
      p,
      "scrolled " +
      @gpui.scroll_offset("widgets-scroller").1.to_int().to_string() +
      " px",
      11,
    ),
  ])
  vbox(
    [
      hbox(
        [
          todo_card.grow(1.0),
          vbox([progress.w_full(), showcase.w_full()], 12).grow(1.0),
        ],
        12,
      ),
      hbox(
        [
          scroller.grow(1.0),
          card(p, [
            section_title(p, "Modal", "absolute overlay"),
            muted(
              p, "Open a native overlay built from absolute-positioned divs.", 12,
            ),
            primary_button(p, "Open modal", fn(_) { self.modal = true }),
          ]).grow(1.0),
        ],
        12,
      ),
    ],
    16,
  )
}

///|
fn canvas_page(p : Palette) -> @gpui.Node {
  let ops = []
  for index in 0..<5 {
    ops.push(
      @gpui.canvas_line(
        0.05,
        0.2 + 0.18 * index.to_double(),
        0.95,
        0.2 + 0.18 * index.to_double(),
        p.line,
        thickness=0.0015,
      ),
    )
  }
  ops.push(@gpui.canvas_line(0.05, 0.94, 0.95, 0.94, p.faint, thickness=0.003))
  ops.push(@gpui.canvas_text(0.05, 0.06, "Monthly activity", p.dim, size=13.0))
  for index in 0..<16 {
    let value = 0.12 + (index * 37 % 70).to_double() / 100.0
    let color = match index % 3 {
      0 => p.accent
      1 => p.success
      _ => p.warning
    }
    ops.push(
      @gpui.canvas_rect(
        0.07 + index.to_double() * 0.056,
        0.92 - value,
        0.038,
        value,
        color,
        radius=0.012,
      ),
    )
  }
  for index in 0..<7 {
    let x = 0.1 + index.to_double() * 0.13
    ops.push(
      @gpui.canvas_circle(
        x,
        0.92 - (0.12 + (index * 29 % 70).to_double() / 100.0),
        0.012,
        p.ink,
      ),
    )
  }
  let tiles = []
  for index in 0..<6 {
    let color = match index % 3 {
      0 => p.accent
      1 => p.success
      _ => p.warning
    }
    tiles.push(
      @gpui.div()
      .w_full()
      .h(54)
      .rounded(10)
      .bg(color)
      .flex_row()
      .items_center()
      .justify_center()
      .child(
        @gpui.text_view((index + 1).to_string())
        .text_size(18)
        .font_weight(700)
        .text_color(p.accent_ink),
      ),
    )
  }
  vbox(
    [
      card(p, [
        section_title(p, "Canvas", "custom painting from MoonBit commands"),
        muted(
          p, "Bars, stroked grid lines, dots and text are painted by GPUI's canvas from MoonBit commands.",
          12,
        ),
        @gpui.canvas(ops, 900, 240).w_full().rounded(10).bg(p.sunken),
        @gpui.canvas_paths(
          [
            @gpui.canvas_path(
              [
                @gpui.path_move(0.05, 0.85),
                @gpui.path_cubic(0.18, 0.3, 0.26, 0.2, 0.34, 0.55),
                @gpui.path_cubic(0.45, 0.9, 0.52, 0.95, 0.62, 0.6),
                @gpui.path_cubic(0.7, 0.35, 0.8, 0.25, 0.95, 0.4),
                @gpui.path_line(0.95, 0.95),
                @gpui.path_line(0.05, 0.95),
                @gpui.path_close(),
              ],
              fill="#7c9cff33",
            ),
            @gpui.canvas_path(
              [@gpui.path_move(0.05, 0.5), @gpui.path_line(0.95, 0.5)],
              stroke=p.faint,
              width=1.0,
              dash=[5.0, 5.0],
            ),
            @gpui.canvas_path(
              [
                @gpui.path_move(0.05, 0.85),
                @gpui.path_cubic(0.18, 0.3, 0.26, 0.2, 0.34, 0.55),
                @gpui.path_cubic(0.45, 0.9, 0.52, 0.95, 0.62, 0.6),
                @gpui.path_cubic(0.7, 0.35, 0.8, 0.25, 0.95, 0.4),
              ],
              stroke=p.accent,
              width=3.0,
            ),
            @gpui.canvas_path(
              [
                @gpui.path_move(0.55, 0.18),
                @gpui.path_arc(0.08, 0.08, 0.0, true, false, 0.73, 0.18),
              ],
              stroke=p.warning,
              width=3.0,
            ),
          ],
          900,
          220,
        )
        .w_full()
        .rounded(10)
        .bg(p.sunken),
        muted(
          p, "Cubic Béziers, a translucent fill, a dashed guide and an arc, all built from MoonBit path commands.",
          11,
        ),
      ]),
      hbox(
        [
          card(p, [
            section_title(p, "Grid", "three columns"),
            @gpui.div().grid(3).w_full().gap(10).children(tiles),
          ]).grow(1.0),
          card(p, [
            section_title(p, "Image", "local PNG, loading and fallback"),
            @gpui.image("assets/moonbit-gpui-mascot.png", width=180, height=180).rounded(
              20,
            ),
            muted(p, "The mascot, loaded from disk by GPUI.", 11),
            @gpui.image_with(
              "assets/moonbit-gpui-mascot.png",
              @gpui.div()
              .w(120)
              .h(80)
              .rounded(10)
              .bg(p.sunken)
              .flex_row()
              .items_center()
              .justify_center()
              .child(
                @gpui.text_view("loading…").text_size(11).text_color(p.faint),
              ),
              @gpui.text_view("missing").text_size(11).text_color(p.danger),
            )
            .w(120)
            .h(80)
            .rounded(10),
            @gpui.image_with(
              "assets/does-not-exist.png",
              @gpui.text_view("loading…").text_size(11).text_color(p.faint),
              @gpui.div()
              .w(120)
              .h(80)
              .rounded(10)
              .border(1, p.danger)
              .flex_row()
              .items_center()
              .justify_center()
              .child(
                @gpui.text_view("image unavailable")
                .text_size(11)
                .text_color(p.danger),
              ),
            )
            .w(120)
            .h(80),
          ]).grow(1.0),
        ],
        12,
      ),
      card(p, [
        section_title(p, "What is bound", "beyond painting"),
        muted(
          p, "SVG tinting, menus, native prompts, drag and drop, virtual lists, focus rings, gradients and animation are bound.",
          12,
        ),
        muted(
          p, "The editor has IME, mouse caret, selection, clipboard and undo/redo; multi-window, dialogs, shortcuts, timers, paths and components are bound too.",
          12,
        ),
      ]),
    ],
    16,
  )
}

///|
fn App::timeline(self : App, p : Palette) -> @gpui.Node {
  let laps = []
  if self.laps.length() == 0 {
    laps.push(muted(p, "No laps yet.", 12))
  }
  let mut index = self.laps.length() - 1
  while index >= 0 {
    laps.push(
      hbox(
        [
          pill(p, "Lap " + (index + 1).to_string(), p.accent),
          muted(p, format_ms(self.laps[index]), 12),
        ],
        8,
      ),
    )
    index = index - 1
  }
  vbox(
    [
      card(p, [
        section_title(p, "Keyboard", "captured on the focused root"),
        muted(
          p, "Click the todo input, type, and press Enter. Tab moves focus, ⌘1–7 switch pages, ⌘T cycles the theme, Esc closes the modal.",
          12,
        ),
        hbox(
          [
            pill(p, "last key", p.faint),
            @gpui.text_view(self.key_log).text_size(12).text_color(p.accent),
          ],
          8,
        ),
      ]),
      card(p, [section_title(p, "Laps", "stopwatch state"), vbox(laps, 6)]),
      card(p, [
        section_title(p, "Why this exists", "pure MoonBit, native target"),
        muted(p, "MoonBit owns the state and describes a tree each frame.", 12),
        muted(
          p, "A small Rust static library turns the tree into GPUI elements and calls back for events.",
          12,
        ),
        muted(p, "No JavaScript, Bun, npm, or node_modules.", 12),
      ]),
    ],
    16,
  )
}

///|
fn App::settings(self : App, p : Palette) -> @gpui.Node {
  let info = @gpui.window_info()
  let screens = @gpui.displays()
  let primary = @gpui.primary_display()
  let themes = []
  for name in ["dark", "light", "nord"] {
    if self.theme == name {
      themes.push(primary_button(p, name, fn(_) { self.set_theme(name) }))
    } else {
      themes.push(ghost_button(p, name, fn(_) { self.set_theme(name) }))
    }
  }
  let accents = []
  for name in ["theme", "indigo", "emerald", "amber", "rose", "sky"] {
    if self.accent == name {
      accents.push(primary_button(p, name, fn(_) { self.set_accent(name) }))
    } else {
      accents.push(ghost_button(p, name, fn(_) { self.set_accent(name) }))
    }
  }
  let page = vbox(
    [
      card(p, [
        section_title(p, "Appearance", "inline palette, no CSS"),
        muted(p, "Theme", 11),
        hbox(themes, 8),
        muted(p, "Accent", 11),
        hbox(accents, 6),
      ]),
      card(p, [
        section_title(p, "Window", "GPUI window controls"),
        hbox(
          [
            ghost_button(p, "Set title", fn(_) {
              @gpui.set_title("MoonBit GPUI · " + self.theme)
              self.log("window title set")
            }),
            ghost_button(p, "Fullscreen", fn(_) { @gpui.toggle_fullscreen() }),
            ghost_button(p, "Minimize", fn(_) { @gpui.minimize() }),
            ghost_button(p, "Quit…", fn(_) {
              @gpui.prompt(
                @gpui.PromptLevel::Warning,
                "Quit the demo?",
                "Any unsaved demo state is lost.",
                ["Quit", "Stay"],
                1L,
              )
            }),
          ],
          8,
        ),
        muted(
          p, "RunOptions · titlebar normal · min 860×620 · app gmlewis.gpui.demo",
          11,
        ),
        muted(p, "resize / move: " + self.resize_note, 11),
      ]),
      card(p, [
        section_title(p, "Windows", "multi-window, floating and popup"),
        hbox(
          [
            ghost_button(p, "Pop out inspector", fn(_) { self.open_inspector() }),
            ghost_button(p, "Quick palette", fn(_) { self.open_palette() }),
            ghost_button(p, "Resize +100", fn(_) {
              let info = @gpui.window_info()
              @gpui.resize_window(
                info.width.to_int() + 100,
                info.height.to_int(),
              )
            }),
          ],
          8,
        ),
        muted(
          p,
          "window " +
          info.id.to_string() +
          " · tag " +
          (if info.tag == "" { "main" } else { info.tag }) +
          " · " +
          info.width.to_int().to_string() +
          "×" +
          info.height.to_int().to_string() +
          " · scale " +
          info.scale.to_string(),
          11,
        ),
        muted(
          p,
          "last action: " +
          self.windows_note +
          " · close an extra window without losing this one",
          11,
        ),
      ]),
      card(p, [
        section_title(
          p, "Native dialogs", "files, folders, save and a prompt queue",
        ),
        hbox(
          [
            ghost_button(p, "Open file…", fn(_) {
              @gpui.open_paths(request_id=1L, prompt="Choose a file")
            }),
            ghost_button(p, "Open folder…", fn(_) {
              @gpui.open_paths(
                request_id=2L,
                files=false,
                directories=true,
                prompt="Choose a folder",
              )
            }),
            ghost_button(p, "Save as…", fn(_) {
              @gpui.new_path(request_id=10L, suggested_name="notes.txt")
            }),
          ],
          8,
        ),
        hbox(
          [
            ghost_button(p, "Open several…", fn(_) {
              @gpui.open_paths(
                request_id=3L,
                multiple=true,
                prompt="Choose files",
              )
            }),
            ghost_button(p, "Two prompts", fn(_) {
              @gpui.prompt(
                @gpui.PromptLevel::Info,
                "First of two prompts",
                "Queued while another dialog is up.",
                ["One", "Cancel"],
                100L,
              )
              @gpui.prompt(
                @gpui.PromptLevel::Info,
                "Second of two prompts",
                "Shown after the first answers.",
                ["Two", "Cancel"],
                101L,
              )
              self.log("two prompts requested in one frame")
            }),
          ],
          8,
        ),
        muted(p, "file: " + self.file_note, 11),
        muted(p, "folder: " + self.folder_note, 11),
        muted(p, "save: " + self.save_note, 11),
        muted(p, "multi: " + self.multi_note, 11),
      ]),
      card(p, [
        section_title(p, "Components", "checkbox, slider, progress, tooltip"),
        checkbox(p, "Reduce motion", self.reduce_motion, fn() {
          self.reduce_motion = !self.reduce_motion
        }),
        slider(
          p,
          self.slider_value,
          fn() { self.slider_dragging },
          fn(value) { self.slider_dragging = value },
          fn(value) { self.set_slider(value) },
        ),
        progress_bar(p, self.slider_value),
        divider(p),
        hbox(
          [
            tooltip(
              p,
              "tip-left",
              "Hover for a tip",
              "Anchored to the label's measured bounds.",
              self.tip_open,
              fn(open) { self.tip_open = open },
            ),
            ghost_button(p, "Popover", fn(_) {
              self.popover_open = !self.popover_open
            }),
            @gpui.spacer(),
            tooltip(
              p,
              "tip-right",
              "Near the edge",
              "This tip snaps back inside the window.",
              self.tip_right_open,
              fn(open) { self.tip_right_open = open },
            ),
          ],
          10,
        ),
        muted(
          p, "Drag the slider past its ends; the drag survives the edge.", 11,
        ),
      ]),
      card(p, [
        section_title(p, "Clipboard and displays", "system integration"),
        hbox(
          [
            ghost_button(p, "Copy", fn(_) {
              @gpui.write_clipboard("MoonBit × GPUI clipboard")
              self.clipboard_note = "written"
              self.log("clipboard written")
            }),
            ghost_button(p, "Paste", fn(_) { @gpui.request_clipboard() }),
            @gpui.text_view(self.clipboard_note).text_size(11).text_color(p.dim),
          ],
          8,
        ),
        muted(
          p,
          "displays: " +
          screens.length().to_string() +
          " · " +
          (match primary {
            Some(screen) =>
              "primary " +
              screen.width.to_int().to_string() +
              "×" +
              screen.height.to_int().to_string() +
              " @ " +
              screen.x.to_int().to_string() +
              "," +
              screen.y.to_int().to_string()
            None => "no primary display"
          }),
          11,
        ),
      ]),
      card(p, [
        section_title(p, "Typography", "font scale"),
        hbox(
          [
            ghost_button(p, "A−", fn(_) {
              self.font_scale = if self.font_scale > -2 {
                self.font_scale - 1
              } else {
                self.font_scale
              }
            }),
            @gpui.text_view((13 + self.font_scale).to_string() + "px")
            .text_size(13)
            .text_color(p.ink),
            ghost_button(p, "A+", fn(_) {
              self.font_scale = if self.font_scale < 6 {
                self.font_scale + 1
              } else {
                self.font_scale
              }
            }),
          ],
          10,
        ),
      ]),
    ],
    16,
  )
  if self.popover_open {
    page.child(
      @gpui.anchored(
        card(p, [
          hbox(
            [
              section_title(p, "Popover", "anchored above siblings"),
              @gpui.spacer(),
              quiet_button(p, "✕", fn(_) { self.popover_open = false }),
            ],
            8,
          ),
          muted(
            p, "Laid out next to window coordinates and snapped away from the edges.",
            11,
          ),
        ])
        .w(280)
        .shadow(@gpui.Shadow::Xl),
        640.0,
        220.0,
        priority=5,
      ),
    )
  } else {
    page
  }
}

///|
fn about(p : Palette) -> @gpui.Node {
  vbox(
    [
      card(p, [
        section_title(p, "MoonBit × gpui", "experimental native bindings"),
        muted(
          p, "This app is a MoonBit program compiled with --target native.", 12,
        ),
        muted(
          p, "It builds an element tree, serializes it to JSON, and a Rust static library turns it into GPUI elements.",
          12,
        ),
        muted(p, "Input events come back as JSON.", 12),
        muted(
          p, "It covers flex and grid layout, spacing, colors, gradients, per-side borders, radii, shadows, opacity and scrolling.",
          12,
        ),
        muted(
          p, "Hover/active/focus styles, mouse, keyboard, drop events, timers, menus, prompts and window events are bound too.",
          12,
        ),
        muted(
          p, "Canvas paints rects, circles, paths and text; SVG can be tinted; lists are virtualized to 10,000 rows.",
          12,
        ),
      ]),
      card(p, [
        section_title(p, "Developer experience", "versus gpuix-svelte"),
        muted(
          p, "gpuix-svelte gave instant hot reload and the Svelte component ecosystem.",
          12,
        ),
        muted(
          p, "It cost Bun, npm, node_modules, and a JSON/Svelte bridge.", 12,
        ),
        muted(
          p, "gmlewis/gpui is one native binary with direct GPUI APIs; the Rust shim is rebuilt and the app relinked when the ABI changes.",
          12,
        ),
        para(
          p, "This paragraph is deliberately long and is not split by hand, so it exercises GPUI's automatic text wrapping against the card width. If wrapping regressed it would run straight past the right edge of the card instead of flowing onto another line.",
          12,
        ),
      ]),
      card(p, [
        section_title(p, "Toolchain", "no JavaScript"),
        muted(p, "moon build · Rust staticlib · macOS frameworks", 12),
        muted(p, "Apache-2.0 · gmlewis/gpui", 11),
      ]),
    ],
    16,
  )
}

// ---------------------------------------------------------------------------
// Lab: virtual list, drag and drop, focus, animation, SVG, rich text
// ---------------------------------------------------------------------------

///|
fn App::lab(self : App, p : Palette) -> @gpui.Node {
  @gpui.div()
  .grid(2)
  .gap(16)
  .items_start()
  .children([
    lab_list(p),
    self.lab_drag(p),
    self.lab_focus(p),
    lab_motion(p),
    lab_text(p),
    lab_runs(p),
    lab_style(p),
    self.lab_clocks(p),
    self.lab_window(p),
    self.lab_notes(p),
    self.lab_scroll(p),
    lab_table(self, p),
    lab_tree(self, p),
    lab_key_list(p),
  ])
}

///|
fn App::lab_scroll(self : App, p : Palette) -> @gpui.Node {
  let rows = []
  for index in 0..<20 {
    rows.push(
      @gpui.div()
      .h(22)
      .flex_row()
      .items_center()
      .px(8)
      .rounded(5)
      .bg(if index % 2 == 0 { p.surface } else { p.sunken })
      .child(
        @gpui.text_view("Scroll row " + (index + 1).to_string())
        .text_size(11)
        .text_color(p.dim),
      ),
    )
  }
  let extent = @gpui.scroll_extent("cust-scroll")
  let shown_offset = if extent.offset_y > extent.max_y {
    extent.max_y
  } else {
    extent.offset_y
  }
  card(p, [
    section_title(p, "Custom scrollbar", "measured extent, window-level drag"),
    @gpui.div()
    .flex_row()
    .gap(8)
    .w_full()
    .child(
      @gpui.div()
      .named("cust-scroll")
      .h(160)
      .grow(1.0)
      .overflow_y_scroll()
      .child(vbox(rows, 4)),
    )
    .child(
      custom_scrollbar(p, "cust-scroll", fn() { self.scroll_dragging }, fn(
        value,
      ) {
        self.scroll_dragging = value
      }).h(160),
    ),
    muted(
      p,
      "offset " +
      shown_offset.to_int().to_string() +
      " of " +
      extent.max_y.to_int().to_string() +
      " px",
      11,
    ),
  ]).grow(1.0)
}

///|
fn lab_table(app : App, p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Data table", "virtualized: 5,000 rows, sort and select"),
    virtual_table(
      p,
      "lab-table",
      ["NAME", "COUNT", "STATUS"],
      table_count(),
      180,
      24,
      app.table_sort,
      app.table_selected,
      fn(row, column) { table_cell(row, column, app.table_sort) },
      fn(column) {
        app.table_sort = column
        app.log("table sorted by column " + column.to_string())
      },
      fn(row) {
        app.table_selected = row
        app.log("table row " + row.to_string() + " selected")
      },
    ),
    muted(
      p,
      "row " +
      (app.table_selected + 1).to_string() +
      " · click or focus and use Up/Down/Home/End/PgUp/PgDn",
      11,
    ),
  ]).grow(1.0)
}

///|
fn lab_tree(app : App, p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Tree", "expand and collapse rows"),
    tree_view(
      p,
      "lab-tree",
      ["src", "examples"],
      ["main.mbt · view.mbt · components.mbt", "demo/ · hello/"],
      app.tree_open,
      app.tree_selected,
      fn(index) { app.toggle_tree(index) },
      fn(index) { app.tree_selected = index },
    ),
    muted(
      p,
      "selected node " + app.tree_selected.to_string() + " · Enter toggles",
      11,
    ),
  ]).grow(1.0)
}

///|
fn lab_key_list(p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Keyboard list", "focus it, then Home/End/PgUp/PgDn"),
    key_list(p, "nav-rows", 500, 180, 24, fn(index) {
      @gpui.div()
      .flex_row()
      .items_center()
      .gap(8)
      .w_full()
      .h(24)
      .px(8)
      .bg(if index % 2 == 0 { p.surface } else { p.sunken })
      .child(
        @gpui.text_view("#" + (index + 1).to_string())
        .text_size(10)
        .text_color(p.faint),
      )
      .child(
        @gpui.text_view("Keyboard row " + (index + 1).to_string())
        .text_size(11)
        .text_color(p.dim),
      )
    }),
    muted(
      p,
      "top row " + (@gpui.list_offset("nav-rows").0 + 1).to_string() + " of 500",
      11,
    ),
  ]).grow(1.0)
}

///|
fn App::lab_notes(self : App, p : Palette) -> @gpui.Node {
  card(p, [
    hbox(
      [
        section_title(
          p, "Notes editor", "IME, click-to-place caret, drag select, undo",
        ),
        @gpui.spacer(),
        quiet_button(p, "Undo", fn(_) { @gpui.editor_undo("notes-editor") }),
        quiet_button(p, "Redo", fn(_) { @gpui.editor_redo("notes-editor") }),
      ],
      8,
    ),
    @gpui.editor(
      self.notes,
      "Write some notes…",
      on_change=Some(fn(event) { self.notes_changed(event) }),
    )
    .named("notes-editor")
    .w_full()
    .h(150)
    .p(8)
    .bg(p.sunken)
    .border(1, p.line)
    .rounded(8)
    .overflow_hidden(),
    muted(p, self.notes_info, 11),
    muted(
      p, "Click to place the caret, drag to select · IME composition · ↵ newline · Shift+arrows select · ⌘A/⌘C/⌘X/⌘V · ⌘Z/⇧⌘Z undo · Home/End/PgUp/PgDn",
      11,
    ),
  ]).grow(1.0)
}

///|
fn lab_list(p : Palette) -> @gpui.Node {
  let rows = @gpui.list("demo-rows", 10000, fn(index) {
    @gpui.div()
    .flex_row()
    .items_center()
    .gap(10)
    .w_full()
    .h(28)
    .px(10)
    .bg(if index % 2 == 0 { p.surface } else { p.sunken })
    .child(
      @gpui.text_view("#" + (index + 1).to_string())
      .text_size(11)
      .text_color(p.faint),
    )
    .child(
      @gpui.text_view("Virtual row " + (index + 1).to_string())
      .text_size(12)
      .text_color(p.dim),
    )
  })
  card(p, [
    hbox(
      [
        section_title(p, "Virtual list", "10,000 rows, visible ones only"),
        @gpui.spacer(),
        quiet_button(p, "Top", fn(_) { @gpui.scroll_to_index("demo-rows", 0) }),
        quiet_button(p, "Bottom", fn(_) {
          @gpui.scroll_to_index("demo-rows", 9999)
        }),
      ],
      8,
    ),
    @gpui.div()
    .w_full()
    .h(250)
    .border(1, p.line)
    .rounded(10)
    .overflow_hidden()
    .child(rows.h_full().w_full()),
    muted(
      p,
      "top row " +
      (@gpui.list_offset("demo-rows").0 + 1).to_string() +
      " of 10000",
      11,
    ),
  ]).grow(1.0)
}

///|
fn App::lab_drag(self : App, p : Palette) -> @gpui.Node {
  let drop_color = if self.dropped.is_empty() { p.line } else { p.success }
  let drop_text = if self.dropped.is_empty() {
    "Drop the chip here"
  } else {
    "Dropped: " + self.dropped
  }
  card(p, [
    section_title(p, "Drag and drop", "GPUI on_drag and on_drop"),
    hbox(
      [
        @gpui.div()
        .named("drag-chip")
        .px(14)
        .py(10)
        .rounded(9)
        .bg(p.accent)
        .cursor(@gpui.Cursor::OpenHand)
        .hover_bg(p.ink)
        .drag_with(
          @gpui.drag_payload("Gem"),
          ghost_color=p.accent,
          ghost_label="Gem",
        )
        .child(
          @gpui.text_view("Drag me")
          .text_color(p.accent_ink)
          .text_size(12)
          .font_weight(600),
        ),
        @gpui.div()
        .named("drop-zone")
        .flex_col()
        .items_center()
        .justify_center()
        .grow(1.0)
        .h(64)
        .border(2, drop_color)
        .border_dashed()
        .rounded(10)
        .bg(p.sunken)
        .on_drop(fn(event) { self.dropped_payload(event) })
        .child(@gpui.text_view(drop_text).text_size(12).text_color(p.dim)),
      ],
      12,
    ),
    muted(p, "Drag the chip onto the dashed zone.", 11),
  ]).grow(1.0)
}

///|
fn focusable_button(
  p : Palette,
  app : App,
  id : String,
  label : String,
  tab : Int32,
) -> @gpui.Node {
  @gpui.div()
  .named(id)
  .focusable(tab_index=tab)
  .focus_ring(p.accent, width=2)
  .px(12)
  .py(8)
  .rounded(9)
  .bg(p.sunken)
  .cursor_pointer()
  .hover_bg(p.raised)
  .on_click(fn(_) { @gpui.focus(id) })
  .on_focus(fn(_) { app.last_focus = id })
  .child(@gpui.text_view(label).text_size(12).text_color(p.ink))
}

///|
fn App::lab_focus(self : App, p : Palette) -> @gpui.Node {
  let focused = @gpui.focused_id()
  card(p, [
    section_title(p, "Focus and tab order", "focus ring, on_focus, on_blur"),
    hbox(
      [
        focusable_button(p, self, "focus-a", "Focusable A", 1),
        focusable_button(p, self, "focus-b", "Focusable B", 2),
        quiet_button(p, "Next ⇥", fn(_) { @gpui.focus_next() }),
        quiet_button(p, "Blur", fn(_) { @gpui.blur() }),
      ],
      8,
    ),
    hbox(
      [
        pill(p, "focused", p.faint),
        @gpui.text_view(if focused == "" { "none" } else { focused })
        .text_size(12)
        .text_color(p.accent),
        @gpui.spacer(),
        muted(
          p,
          "last: " +
          (if self.last_focus == "" { "—" } else { self.last_focus }),
          11,
        ),
      ],
      8,
    ),
    muted(p, "Press Tab or use the buttons to move focus.", 11),
  ]).grow(1.0)
}

///|
fn lab_motion(p : Palette) -> @gpui.Node {
  card(p, [
    section_title(
      p, "Gradient, animation, SVG", "linear_gradient, with_animation",
    ),
    @gpui.div()
    .w_full()
    .h(78)
    .rounded(12)
    .bg_gradient(135.0, p.accent, p.success)
    .flex_row()
    .items_center()
    .justify_center()
    .gap(12)
    .child(
      @gpui.svg("assets/logo.svg", color=p.accent_ink, width=44, height=44),
    )
    .child(
      @gpui.text_view("Tinted SVG on a gradient")
      .text_color(p.accent_ink)
      .text_size(14)
      .font_weight(700),
    ),
    hbox(
      [
        @gpui.div()
        .w(10)
        .h(10)
        .rounded(999)
        .bg(p.warning)
        .pulse_opacity(0.2, 1.0, duration_ms=1200),
        muted(p, "pulsing dot", 12),
        @gpui.spacer(),
        @gpui.div()
        .animate_opacity(
          0.0,
          1.0,
          duration_ms=900,
          easing=@gpui.Easing::EaseOut,
        )
        .px(10)
        .py(5)
        .rounded(7)
        .bg(p.sunken)
        .child(@gpui.text_view("fade-in badge").text_size(11).text_color(p.dim)),
      ],
      10,
    ),
  ]).grow(1.0)
}

///|
fn lab_text(p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Rich text", "italic, underline, line clamp, families"),
    hbox(
      [
        @gpui.text_view("Italic").italic().text_size(13).text_color(p.ink),
        @gpui.text_view("Underlined")
        .underline()
        .text_size(13)
        .text_color(p.ink),
        @gpui.text_view("Struck")
        .strikethrough()
        .text_size(13)
        .text_color(p.ink),
        @gpui.text_view("Georgia")
        .font_family("Georgia")
        .text_size(13)
        .text_color(p.ink),
        @gpui.text_view("office fi")
        .disable_ligatures()
        .text_size(13)
        .text_color(p.ink),
      ],
      14,
    ),
    @gpui.text_view(
      "This paragraph is clamped to two lines. It keeps going well past the visible area so the line clamp has something to hide, exactly the way a summary cell in a table would behave.",
    )
    .line_clamp(2)
    .w_full()
    .text_size(12)
    .text_color(p.dim),
  ]).grow(1.0)
}

///|
fn lab_runs(p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Rich inline text", "styled runs inside one line"),
    @gpui.text_runs([
      @gpui.span("fn ", color=p.accent, bold=true),
      @gpui.span("main", color=p.ink, bold=true),
      @gpui.span("() { ", color=p.dim),
      @gpui.span("// entry point", color=p.faint, italic=true),
      @gpui.span(" }", color=p.dim),
    ]).text_size(13),
    @gpui.text_runs([
      @gpui.span("Search: ", color=p.faint),
      @gpui.span("gpui", color=p.ink, bold=true, background=p.sunken),
      @gpui.span(" binding for ", color=p.dim),
      @gpui.span("MoonBit", color=p.accent, underline=true),
      @gpui.span(" — deprecated", color=p.danger, strikethrough=true),
    ]).text_size(13),
    muted(
      p, "Each run can change color, weight, slant, underline and background.", 11,
    ),
  ]).grow(1.0)
}

///|
fn lab_style(p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Style depth", "corners, spans, patterns, OKLab"),
    hbox(
      [
        @gpui.div().w(54).h(54).rounded_corners(18, 4, 18, 4).bg(p.accent),
        @gpui.div()
        .w(54)
        .h(54)
        .pattern_slash(p.faint, width=1.0, interval=5.0)
        .bg(p.sunken)
        .border(1, p.line),
        @gpui.div()
        .w(120)
        .h(54)
        .rounded(10)
        .bg_gradient(
          120.0,
          p.accent,
          p.success,
          color_space=@gpui.ColorSpace::Oklab,
        ),
        @gpui.text_view("wavy underline")
        .text_size(13)
        .text_color(p.ink)
        .underline_style(color=p.warning, thickness=1.0, wavy=true),
      ],
      10,
    ),
    @gpui.div()
    .grid(2)
    .gap(8)
    .w_full()
    .child(
      @gpui.div()
      .col_span(2)
      .h(28)
      .rounded(6)
      .bg(p.sunken)
      .flex_row()
      .items_center()
      .px(8)
      .child(@gpui.text_view("col span 2").text_size(11).text_color(p.dim)),
    )
    .child(
      @gpui.div()
      .row_span(2)
      .h(64)
      .rounded(6)
      .bg(p.sunken)
      .flex_row()
      .items_center()
      .justify_center()
      .child(@gpui.text_view("row span 2").text_size(11).text_color(p.dim)),
    )
    .child(
      @gpui.div()
      .h(28)
      .rounded(6)
      .bg(p.sunken)
      .flex_row()
      .items_center()
      .px(8)
      .child(@gpui.text_view("cell").text_size(11).text_color(p.dim)),
    )
    .child(
      @gpui.div()
      .h(28)
      .rounded(6)
      .bg(p.sunken)
      .hover_bg(p.accent)
      .active_bg(p.success)
      .cursor_pointer()
      .hover_style("borderRadius", @json.Json::number(999.0))
      .hover_style("paddingLeft", @json.Json::number(14.0))
      .hover_style("fontSize", @json.Json::number(13.0))
      .hover_style("shadow", @json.Json::string("md"))
      .active_style("fontSize", @json.Json::number(11.0))
      .flex_row()
      .items_center()
      .px(8)
      .child(
        @gpui.text_view("hover refinement").text_size(11).text_color(p.dim),
      ),
    ),
    @gpui.div()
    .named("style-focus")
    .focusable()
    .focus_style("backgroundColor", @json.Json::string(p.success))
    .on_click(fn(_) { @gpui.focus("style-focus") })
    .px(10)
    .py(6)
    .rounded(7)
    .bg(p.sunken)
    .child(
      @gpui.text_view("focus me: focus refinement")
      .text_size(11)
      .text_color(p.ink),
    ),
    @gpui.div()
    .w_full()
    .overflow_hidden()
    .child(
      @gpui.text_view(
        "This line is far too long for its box and is truncated with an ellipsis instead of overflowing the card.",
      )
      .text_size(12)
      .text_color(p.dim)
      .white_space(@gpui.WhiteSpace::Nowrap)
      .text_overflow_truncate(),
    ),
  ]).grow(1.0)
}

///|
fn App::lab_clocks(self : App, p : Palette) -> @gpui.Node {
  let phase = @gpui.animation_phase(9L)
  card(p, [
    section_title(p, "Clocks", "tick, delay and an eased animation"),
    hbox(
      [
        pill(p, "ticks", p.faint),
        @gpui.text_view(self.clock_ticks.to_string())
        .text_size(13)
        .text_color(p.accent),
        @gpui.spacer(),
        quiet_button(p, "Start tick", fn(_) { @gpui.tick(7L, 250) }),
        quiet_button(p, "Stop tick", fn(_) { @gpui.tick_stop(7L) }),
      ],
      8,
    ),
    hbox(
      [
        ghost_button(p, "Delay 800ms", fn(_) { @gpui.delay(8L, 800) }),
        quiet_button(p, "Cancel delay", fn(_) { @gpui.delay_cancel(8L) }),
        @gpui.spacer(),
        pill(p, if self.anim_playing { "animating" } else { "idle" }, p.dim),
      ],
      8,
    ),
    hbox(
      [
        ghost_button(p, "Animate", fn(_) {
          self.anim_playing = true
          @gpui.animation(9L, 2000, @gpui.Easing::EaseInOut)
        }),
        quiet_button(p, "Pause", fn(_) { @gpui.animation_pause(9L) }),
        quiet_button(p, "Resume", fn(_) { @gpui.animation_resume(9L) }),
        quiet_button(p, "Stop", fn(_) {
          self.anim_playing = false
          @gpui.animation_stop(9L)
        }),
      ],
      8,
    ),
    progress_bar(p, (phase * 100.0).to_int()),
    muted(
      p,
      "eased phase " +
      (phase * 100.0).to_int().to_string() +
      "% · easeOut(0.5) = " +
      @gpui.easing_at(@gpui.Easing::EaseOut, 0.5).to_string(),
      11,
    ),
  ]).grow(1.0)
}

///|
/// A focusable chip that installs a key context. While it has focus, the
/// scoped ⇧⌘K binding fires that scope's action only.
fn keyed_scope(
  p : Palette,
  id : String,
  label_text : String,
  context : String,
) -> @gpui.Node {
  @gpui.div()
  .named(id)
  .key_context(context)
  .focusable(tab_index=3)
  .focus_ring(p.accent, width=2)
  .px(12)
  .py(7)
  .rounded(8)
  .bg(p.sunken)
  .cursor_pointer()
  .hover_bg(p.raised)
  .on_click(fn(_) { @gpui.focus(id) })
  .child(@gpui.text_view(label_text).text_size(12).text_color(p.ink))
}

///|
fn App::lab_window(self : App, p : Palette) -> @gpui.Node {
  card(p, [
    section_title(p, "Window events", "options and live events"),
    muted(p, "resize / move: " + self.resize_note, 12),
    muted(
      p,
      "menu: " + self.menu_note + " · prompt: " + self.prompt_answer,
      12,
    ),
    muted(p, "key action: " + self.action_note, 12),
    muted(p, "⇧⌘K scope: " + self.context_note, 12),
    hbox(
      [
        keyed_scope(p, "ctx-alpha", "Alpha scope", "AlphaKeys"),
        keyed_scope(p, "ctx-beta", "Beta scope", "BetaKeys"),
      ],
      8,
    ),
    hbox(
      [
        ghost_button(p, "Focus A", fn(_) { @gpui.focus("focus-a") }),
        ghost_button(p, "Confirm…", fn(_) {
          @gpui.prompt(
            @gpui.PromptLevel::Info,
            "Confirm this action?",
            "A native GPUI dialog, answered as an event.",
            ["Yes", "No"],
            2L,
          )
        }),
        ghost_button(p, "Fullscreen", fn(_) { @gpui.toggle_fullscreen() }),
      ],
      8,
    ),
  ]).grow(1.0)
}

///|
/// Picks the view for the window whose callback is running.
pub fn App::window_view(self : App) -> @gpui.Node {
  match @gpui.window_tag() {
    "inspector" => self.inspector_view()
    "palette" => self.palette_view()
    _ => self.view()
  }
}

///|
/// A floating window that mirrors the main window's live state.
fn App::inspector_view(self : App) -> @gpui.Node {
  let p = self.palette()
  let info = @gpui.window_info()
  let rows = [
    section_title(p, "Window", "live geometry"),
    hbox(
      [
        muted(p, "window id", 11),
        @gpui.spacer(),
        @gpui.text_view(info.id.to_string()).text_size(12).text_color(p.accent),
      ],
      8,
    ),
    hbox(
      [
        muted(p, "tag", 11),
        @gpui.spacer(),
        @gpui.text_view(info.tag).text_size(12).text_color(p.accent),
      ],
      8,
    ),
    hbox(
      [
        muted(p, "bounds", 11),
        @gpui.spacer(),
        @gpui.text_view(
          info.width.to_int().to_string() +
          "×" +
          info.height.to_int().to_string(),
        )
        .text_size(12)
        .text_color(p.ink),
      ],
      8,
    ),
  ]
  @gpui.div()
  .flex_col()
  .w_full()
  .h_full()
  .gap(12)
  .p(16)
  .overflow_y_scroll()
  .bg(p.surface)
  .text_color(p.ink)
  .child(
    hbox(
      [
        @gpui.text_view("Live inspector")
        .text_size(16)
        .font_weight(700)
        .text_color(p.ink),
        @gpui.spacer(),
        pill(p, self.theme, p.accent),
      ],
      10,
    ),
  )
  .child(card(p, rows))
  .child(
    card(p, [
      section_title(p, "Shared state", "one App across both windows"),
      hbox(
        [
          pill(p, "counter", p.faint),
          @gpui.text_view(self.count.to_string())
          .text_size(13)
          .text_color(p.ink),
          @gpui.spacer(),
          pill(p, "progress", p.faint),
          @gpui.text_view(self.progress.to_string() + "%")
          .text_size(13)
          .text_color(p.ink),
        ],
        8,
      ),
      hbox(
        [
          pill(p, "todos", p.faint),
          @gpui.text_view(self.open_todos().to_string())
          .text_size(13)
          .text_color(p.ink),
          @gpui.spacer(),
          pill(p, "accent", p.faint),
          @gpui.text_view(self.accent).text_size(13).text_color(p.ink),
        ],
        8,
      ),
    ]),
  )
  .child(
    card(p, [
      section_title(p, "Own input", "separate window-local handlers"),
      @gpui.input(
        self.inspector_note,
        "Type in the inspector only…",
        on_change=Some(fn(event) { self.inspector_note = event.value }),
      )
      .named("inspector-note")
      .px(11)
      .py(7)
      .bg(p.sunken)
      .border(1, p.line)
      .rounded(8),
      muted(p, "value: " + self.inspector_note, 11),
    ]),
  )
  .child(
    card(p, [
      section_title(p, "Own scroll", "separate window-local scroll state"),
      @gpui.div()
      .named("inspector-activity")
      .grow(1.0)
      .min_h(60)
      .overflow_y_scroll()
      .child(vbox(self.log_nodes(p), 6)),
    ]).grow(1.0),
  )
  .child(
    hbox(
      [
        ghost_button(p, "Close window", fn(_) { @gpui.close_window() }),
        @gpui.spacer(),
        muted(p, "id " + info.id.to_string(), 11),
      ],
      8,
    ),
  )
}

///|
/// A small popup palette window.
fn App::palette_view(self : App) -> @gpui.Node {
  let p = self.palette()
  @gpui.div()
  .flex_col()
  .w_full()
  .h_full()
  .gap(12)
  .p(16)
  .bg(p.surface)
  .text_color(p.ink)
  .child(
    hbox(
      [
        @gpui.text_view("Quick palette")
        .text_size(15)
        .font_weight(700)
        .text_color(p.ink),
        @gpui.spacer(),
        pill(p, self.theme, p.accent),
      ],
      8,
    ),
  )
  .child(muted(p, "Popup window · changes the main window live", 11))
  .child(
    hbox(
      [
        ghost_button(p, "Dark", fn(_) { self.set_theme("dark") }),
        ghost_button(p, "Light", fn(_) { self.set_theme("light") }),
      ],
      8,
    ),
  )
  .child(
    hbox(
      [
        ghost_button(p, "Nord", fn(_) { self.set_theme("nord") }),
        ghost_button(p, "Close", fn(_) { @gpui.close_window() }),
      ],
      8,
    ),
  )
}

///|
fn App::modal_overlay(self : App, p : Palette) -> @gpui.Node {
  let dialog = card(p, [
    hbox(
      [
        section_title(p, "Modal", "absolute-positioned div"),
        @gpui.spacer(),
        quiet_button(p, "✕", fn(_) { self.modal = false }),
      ],
      10,
    ),
    muted(
      p, "An absolutely positioned backdrop and card, both described from MoonBit. Escape closes it.",
      12,
    ).w_full(),
    hbox(
      [
        primary_button(p, "Close", fn(_) {
          self.modal = false
          self.log("modal closed")
        }),
        ghost_button(p, "Stay", fn(_) { () }),
      ],
      8,
    ),
  ])
  @gpui.div()
  .absolute()
  .top(0)
  .left(0)
  .w_full()
  .h_full()
  .bg("#00000099")
  .flex_col()
  .items_center()
  .justify_center()
  .on_click(fn(_) { self.modal = false })
  .child(dialog.w(420).shadow(@gpui.Shadow::Xl))
}
