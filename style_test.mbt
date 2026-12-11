///|
test "style serializes new properties" {
  let style = @gpui.Style::new()
  style.focusable(true)
  style.tab_index(2)
  style.focus_ring("#7c9cff", 2)
  style.italic()
  style.line_clamp(2)
  style.border_top(3)
  style.bg_gradient(135.0, "#111111", "#222222")

  //
  let json = style.to_json().stringify()
  assert_true(json.contains("\"focusable\":true"))
  assert_true(json.contains("\"tabIndex\":2"))
  assert_true(json.contains("\"focusRingColor\":\"#7c9cff\""))
  assert_true(json.contains("\"italic\":true"))
  assert_true(json.contains("\"lineClamp\":2"))
  assert_true(json.contains("\"borderTopWidth\":3"))
  assert_true(json.contains("\"backgroundGradient\""))
}

///|
test "style depth serializes" {
  let style = @gpui.Style::new()
  style.rounded_corners(18, 4, 18, 4)
  style.grid_rows(2)
  style.col_span(2)
  style.row_span(3)
  style.pattern_slash("#888888", width=1.0, interval=5.0)
  style.bg_gradient(
    120.0,
    "#111111",
    "#222222",
    color_space=@gpui.ColorSpace::Oklab,
  )
  style.underline_style(color="#ff0000", thickness=1.0, wavy=true)
  style.strikethrough_style(color="#00ff00", thickness=2.0)
  style.white_space(@gpui.WhiteSpace::Nowrap)
  style.text_overflow_truncate()
  style.hover_style("borderRadius", @json.Json::number(999.0))
  style.focus_style("backgroundColor", @json.Json::string("#00ff00"))

  //
  let json = style.to_json().stringify()
  assert_true(json.contains("\"borderTopLeftRadius\":18"))
  assert_true(json.contains("\"borderBottomRightRadius\":18"))
  assert_true(json.contains("\"gridRows\":2"))
  assert_true(json.contains("\"colSpan\":2"))
  assert_true(json.contains("\"rowSpan\":3"))
  assert_true(json.contains("\"patternSlash\""))
  assert_true(json.contains("\"colorSpace\":\"oklab\""))
  assert_true(json.contains("\"underlineWavy\":true"))
  assert_true(json.contains("\"strikethroughColor\":\"#00ff00\""))
  assert_true(json.contains("\"whiteSpace\":\"nowrap\""))
  assert_true(json.contains("\"textOverflow\":\"truncate\""))
  assert_true(json.contains("\"hoverStyle\""))
  assert_true(json.contains("\"focusStyle\""))
}

///|
test "rich runs, image requests and canvas paths serialize" {
  let handlers : Map[String, (@gpui.Event) -> Unit] = Map([])
  let runs = @gpui.text_runs([
    @gpui.span("save", color="#ff0000", bold=true),
    @gpui.span("()", italic=true),
  ])
  let runs_json = runs.to_json(handlers, "0").stringify()
  assert_true(runs_json.contains("\"tag\":\"runs\""))
  assert_true(runs_json.contains("\"bold\":true"))

  //
  let image = @gpui.image_with(
    "assets/x.png",
    @gpui.text_view("loading"),
    @gpui.text_view("missing"),
  )
  let image_json = image.to_json(handlers, "0").stringify()
  assert_true(image_json.contains("\"tag\":\"img_request\""))
  assert_true(image_json.contains("missing"))

  //
  let paths = @gpui.canvas_paths(
    [
      @gpui.canvas_path(
        [
          @gpui.path_move(0.0, 0.0),
          @gpui.path_cubic(0.1, 0.2, 0.3, 0.0, 0.5, 0.5),
          @gpui.path_close(),
        ],
        fill="#ffffff",
      ),
    ],
    100,
    100,
  )
  let paths_json = paths.to_json(handlers, "0").stringify()
  assert_true(paths_json.contains("\"type\":\"path\""))
  assert_true(paths_json.contains("\"cubic\""))
  assert_true(paths_json.contains("\"close\""))
}

///|
test "window options and menu keys serialize" {
  let options = @gpui.RunOptions::new()
    .title("Inspector")
    .size(380, 660)
    .kind(@gpui.WindowKind::Floating)
    .tag("inspector")
  let options_json = options.to_json().stringify()
  assert_true(options_json.contains("\"kind\":\"floating\""))
  assert_true(options_json.contains("\"tag\":\"inspector\""))

  //
  let menu = @gpui.menu("File", [
    @gpui.menu_action_with_key("Save", 11, "cmd-s"),
  ])
  let menu_json = menu.to_json().stringify()
  assert_true(menu_json.contains("\"keys\":\"cmd-s\""))
}

///|
test "mouse window and anchored nodes serialize" {
  let handlers : Map[String, (@gpui.Event) -> Unit] = Map([])
  let slider = @gpui.div().on_mouse_window([
    @gpui.MouseWindowKind::MouseDown,
    @gpui.MouseWindowKind::MouseMove,
    @gpui.MouseWindowKind::MouseUp,
  ])
  let slider_json = slider.to_json(handlers, "0").stringify()
  assert_true(slider_json.contains("\"mouseWindow\""))
  assert_true(slider_json.contains("mouseMove"))

  //
  let overlay = @gpui.anchored(@gpui.text_view("tip"), 10.0, 20.0, priority=5)
  let overlay_json = overlay.to_json(handlers, "0").stringify()
  assert_true(overlay_json.contains("\"tag\":\"anchored\""))
  assert_true(overlay_json.contains("\"priority\":5"))
}

///|
test "named node ids are honored and handlers registered" {
  let handlers : Map[String, (@gpui.Event) -> Unit] = Map([])
  let node = @gpui.div()
    .named("card")
    .child(@gpui.text("hello"))
    .on_click(fn(_) { () })
  let json = node.to_json(handlers, "0").stringify()

  //
  assert_true(json.contains("\"id\":\"card\""))
  assert_true(json.contains("\"events\":[\"click\"]"))
  assert_true(handlers.contains("card|click"))
}

///|
test "style enum serializations" {
  let style = @gpui.Style::new()
  style.white_space(@gpui.WhiteSpace::Nowrap)
  style.cursor(@gpui.Cursor::Crosshair)
  style.shadow(@gpui.Shadow::Lg)
  style.align_content(@gpui.AlignContent::SpaceEvenly)
  style.align_items(@gpui.AlignItems::Baseline)
  style.align_self(@gpui.AlignItems::FlexStart)
  style.object_fit(@gpui.ObjectFit::Cover)
  style.text_align(@gpui.TextAlign::Center)
  let json = style.to_json().stringify()
  assert_true(json.contains("\"whiteSpace\":\"nowrap\""))
  assert_true(json.contains("\"cursor\":\"crosshair\""))
  assert_true(json.contains("\"shadow\":\"lg\""))
  assert_true(json.contains("\"alignContent\":\"space-evenly\""))
  assert_true(json.contains("\"alignItems\":\"baseline\""))
  assert_true(json.contains("\"alignSelf\":\"flex-start\""))
  assert_true(json.contains("\"objectFit\":\"cover\""))
  assert_true(json.contains("\"textAlign\":\"center\""))
}

///|
test "unknown style keys are reported" {
  let style = @gpui.Style::new()
  style.set("thisIsNotARealKey", @json.Json::number(1.0))
  style.padding(4)
  assert_eq(style.unknown_keys(), ["thisIsNotARealKey"])
}

///|
test "known style keys pass validation" {
  let style = @gpui.Style::new()
  style.padding(4)
  style.gap(8)
  style.scrollbar_width(8)
  assert_eq(style.unknown_keys(), [])
}

///|
test "window options serialize enum kinds and new fields" {
  let options = @gpui.RunOptions::new()
    .kind(@gpui.WindowKind::Dialog)
    .titlebar(@gpui.Titlebar::Transparent)
    .background(@gpui.WindowBackground::Mica)
    .decorations(@gpui.WindowDecorations::Client)
    .display_id(7L)
    .traffic_light_position(12.0, 8.0)
    .tabbing_identifier("demo")
    .app_owns_titlebar_drag(true)
    .use_display_p3(true)
    .inactive_frame_interval(0)
  let json = options.to_json().stringify()
  assert_true(json.contains("\"kind\":\"dialog\""))
  assert_true(json.contains("\"titlebar\":\"transparent\""))
  assert_true(json.contains("\"background\":\"mica\""))
  assert_true(json.contains("\"decorations\":\"client\""))
  assert_true(json.contains("\"displayId\":7"))
  assert_true(json.contains("\"trafficLightX\":12"))
  assert_true(json.contains("\"tabbingIdentifier\":\"demo\""))
  assert_true(json.contains("\"appOwnsTitlebarDrag\":true"))
  assert_true(json.contains("\"useDisplayP3\":true"))
  assert_true(json.contains("\"inactiveFrameInterval\":null"))
}

///|
test "animation state parses shim payload" {
  let state = @gpui.AnimationState::from_json(
    @json.parse(
      "{\"phase\":0.5,\"raw\":0.25,\"state\":\"running\",\"running\":true}",
    ) catch {
      _ => @json.Json::null()
    },
  )
  assert_eq(state.phase, 0.5)
  assert_eq(state.raw, 0.25)
  assert_eq(state.running, true)
  match state.state {
    @gpui.AnimationStateKind::Running => ()
    _ => fail("expected Running")
  }
}

///|
test "menus serialize checked items and services entries" {
  let menus = [
    @gpui.menu("File", [
      @gpui.menu_action("Save", 1, checked=true),
      @gpui.menu_action("Export", 2, disabled=true),
      @gpui.menu_services(),
    ]),
  ]
  let json = menus[0].to_json().stringify()
  assert_true(json.contains("\"checked\":true"))
  assert_true(json.contains("\"disabled\":true"))
  assert_true(json.contains("\"type\":\"services\""))
}
