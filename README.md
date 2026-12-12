# gmlewis/gpui (experimental)

![MoonBit × gpui](assets/moonbit-gpui-mascot.png)

Pure MoonBit bindings for [Zed's `gpui`](https://crates.io/crates/gpui):
native desktop windows, GPU-rendered by GPUI, compiled with
`moon build --target native`. No JavaScript, Bun, npm, `node_modules`, or
browser runtime.

The MoonBit side owns application state and describes an element tree each
frame. A Rust static library turns that tree into real GPUI elements and sends
input events back to MoonBit.

## Features

- Flexbox and grid layout, spacing, colors, gradients, per-side borders,
  corner radii, shadows, opacity and scrolling.
- Text, paragraphs, single-line inputs and a multi-line editor with IME,
  mouse caret, selection, clipboard and undo/redo.
- Local images with loading/fallback states, tintable SVG, and a canvas API
  for rects, circles, lines, text and vector paths.
- Virtual lists, drag and drop, focus/tab order, hover/active/focus
  refinements, opacity animation and easing.
- Multiple windows (normal, popup, floating, dialog), menus, key bindings,
  key contexts, native prompts and file/folder/save dialogs.
- Repeating and one-shot timers, animation clocks, clipboard access and
  display enumeration.
- A typed API throughout: window kinds, easings, cursors, shadows, filters
  and other closed sets are MoonBit enums, so typos are compile errors
  instead of silent no-ops. The raw string escape hatches remain available
  via `Style::set`.

## Requirements

- MoonBit with the native backend. Builds must run from the repository
  root; the `moon.pkg` files reference the shim via the `tools/mooncc.sh`
  link wrapper.
- A Rust toolchain (`cargo`), Rust 1.100 or newer (gpui 0.3 uses
  `str::trim_prefix`, stabilized in 1.100). `native/gpui_shim/rust-toolchain.toml`
  pins the 1.100 channel, so rustup installs it on the first build.
- gpui 0.3.0, pinned in `native/gpui_shim/Cargo.toml`.
- The ABI contract between MoonBit and the shim is documented in
  [`ABI.md`](ABI.md); module authors should read it before changing either
  side. `abi_version()` and `gpui_version()` expose the live values.

### Platform support

| Platform | Status | Notes |
| --- | --- | --- |
| macOS (Apple Silicon / Intel) | ✅ supported | Primary target. Builds and runs the demo out of the box. |
| Linux (Wayland) | ✅ builds | Uses gpui's Wayland backend. Runtime needs `libxkbcommon` and a Vulkan driver (`mesa-vulkan-drivers` or a GPU driver). Build needs `build-essential` and `libxkbcommon-dev`. See below. |
| Linux (X11) | ❌ unavailable | gpui 0.3's X11 backend depends on `zed-xim =0.3.0`, which no longer exists on crates.io, so the backend cannot be built. Use a Wayland session (XWayland covers X11 apps). |
| Windows | ❌ blocked upstream | The Rust shim contains no macOS-specific code and gpui has a full Windows backend, but the MoonBit toolchain itself has no Windows build yet (only macOS and Linux), so MoonBit apps cannot be built or shipped for Windows today. The shim is kept build-clean for Windows so the day MoonBit supports it, only packaging remains. |

## Build and run

```bash
./build.sh                 # builds the Rust shim, then moon build --target native
./run.sh                   # build + bundle + open the demo as a proper .app
moon run examples/demo     # run the unbundled binary (generic dock icon)
```

`./run.sh` produces `_build/apps/MoonBit GPUI Demo.app` (and the matching
Hello example) with a proper icon, menu name and activation, then opens it.
Launching a bare `examples/demo/demo.exe` works, but macOS shows a generic
icon for it; the bundle is the supported way to run it day to day.

```bash
moon check -d
moon test -j 12 --deny-warn
```

`build.sh` removes `_build/native` after rebuilding the shim. MoonBit does not
track changes to the Rust static library, so without that step the app can
silently run stale code.

### Linux

Ubuntu/Debian dependencies:

```bash
sudo apt-get install -y build-essential pkg-config binutils \
  libxkbcommon-dev libwayland-dev libvulkan-dev \
  libfontconfig-dev libfreetype-dev
```

Then build and run as usual:

```bash
./build.sh
./_build/native/debug/build/examples/demo/demo.exe
```

Notes:

- Only Wayland sessions are supported (see the table above). Under an X11
  session the app will not start.
- Rendering uses wgpu; you need a Vulkan-capable driver (any reasonably
  recent Intel/AMD/NVIDIA driver, or `mesa-vulkan-drivers` + `lavapipe` on
  VMs).

The Linux CI job (Ubuntu) builds the shim, runs `moon test` and links the
examples on every push. Note for contributors: MoonBit resolves the static
archiver relative to the `cc` setting in `moon.pkg`, which is why
`tools/ar` exists as a sibling of `tools/mooncc.sh` — don't remove it.

### Using the package in your own project

Run `moon add gmlewis/gpui`, then in your executable package's `moon.pkg`:

```
options(
  link: { "native": { "cc": ".mooncakes/gmlewis/gpui/tools/mooncc.sh" } },
)
```

No environment variables or sibling checkouts are needed. The first link
builds the Rust shim from the source shipped in this package and caches it per
user (`~/Library/Caches/moonbit-gpui` on macOS, `~/.cache/moonbit-gpui` on
Linux); that takes several minutes and needs `cargo` (<https://rustup.rs>).
Later builds reuse the cache. The script also adds the right `-L`/`-l` flags
for your OS. Optional overrides: `MOONBIT_GPUI_SHIM` (a prebuilt
`libgpui_shim.a` or its directory) and `MOONBIT_GPUI_CACHE` (cache location).

A minimal app:

```moonbit
struct State {
  mut count : Int32
}

fn main {
  let state : State = { count: 0 }
  @gpui.run(
    fn() {
      @gpui.div()
      .flex_col()
      .items_center()
      .gap(12)
      .p(24)
      .bg("#0b0b0d")
      .text_color("#ededed")
      .child(@gpui.text_view("Count: " + state.count.to_string()))
      .child(
        @gpui.div()
        .px(14)
        .py(8)
        .rounded(8)
        .bg("#7c9cff")
        .cursor_pointer()
        .on_click(fn(_) { state.count = state.count + 1 })
        .child(@gpui.text_view("+").text_color("#0b0b0d")),
      )
    },
    fn(_event) {},
    title="My app",
    width=800,
    height=600,
  )
}
```

Event handlers are registered while the view is built. After an event is
dispatched, the shim repaints, so changing captured state is enough to update
the UI.

## Architecture

```
MoonBit view ──JSON per frame──▶ Rust gpui_shim ──▶ GPUI window
      ▲                                  │
      └──────────── event JSON ──────────┘
```

1. `@gpui.run_with_options(view, on_event, options)` calls the Rust
   `gpui_run_with_options` C ABI.
2. GPUI asks the root `Render` implementation for a frame.
3. Rust calls MoonBit's view callback, which returns a JSON element tree.
4. Rust parses the tree and builds GPUI elements, applying styles and
   attaching listeners.
5. Input is serialized to JSON and passed back through `FuncRef` trampolines.
   MoonBit mutates state; GPUI notifies the root and renders again.

The FFI uses MoonBit's native `extern "C"`, `FuncRef` callbacks and
`moonbit_make_bytes` for C→MoonBit strings. The Rust half lives in
[`native/gpui_shim`](native/gpui_shim).

## API

### Tree constructors

```moonbit
@gpui.div(), @gpui.row(children), @gpui.column(children), @gpui.text(value),
@gpui.text_view(value), @gpui.paragraph(value), @gpui.input(value, placeholder),
@gpui.editor(value, placeholder), @gpui.text_runs(spans), @gpui.span(text, ...),
@gpui.image(src), @gpui.image_with(src, loading, fallback),
@gpui.svg(src, color~, width~, height~), @gpui.canvas(ops, w, h),
@gpui.canvas_paths(paths, w, h),
@gpui.list(key, count, fn(index) { ... }), @gpui.spacer(), @gpui.el(tag),
@gpui.anchored(child, x, y, priority~), @gpui.deferred(child, priority~)
```

Canvas ops: `canvas_rect`, `canvas_circle`, `canvas_line`, `canvas_text`;
coordinates are fractions of the canvas box. Vector paths use
`canvas_path(commands, fill~, stroke~, width~, dash~)` with `path_move`,
`path_line`, `path_quad`, `path_cubic`, `path_arc`, `path_close`.

### Node builders

- identity: `named(id)` for stable ids used by `focus`/`scroll_to`,
  `capture_bounds()` for measured bounds, `key_context(name)` for scoped keys
- children: `child`, `children`
- events: `on`, `on_click`, `on_mouse_down`, `on_mouse_up`, `on_mouse_move`,
  `on_mouse_window(kinds)`, `on_hover`, `on_scroll`, `on_key_down`, `on_key_up`,
  `on_drop`, `on_focus`, `on_blur`,
  `drag_with(payload, ghost_color~, ghost_label~)`
- layout: `flex_row`, `flex_col`, `flex_wrap`, `grid`, `items_center`,
  `items_start`, `items_end`, `items_stretch`, `align_self`,
  `justify_center`, `justify_start`, `justify_end`, `justify_between`, `gap`,
  `row_gap`, `column_gap`, `grow`, `shrink`, `basis`, `aspect_ratio`
- box: `p`, `px`, `py`, `pt`, `pr`, `pb`, `pl`, `m`, `mx`, `my`, `mt`, `mb`,
  `w`, `h`, `w_full`, `h_full`, `w_percent`, `h_percent`, `min_w`, `min_h`,
  `max_w`, `max_h`, `bg`, `bg_gradient(..., color_space~)`,
  `color`/`text_color`, `border`, `border_color`, `border_dashed`,
  `border_top/right/bottom/left`, `rounded`, `rounded_corners(tl, tr, br, bl)`,
  `pattern_slash(color, width~, interval~)`, `shadow`, `opacity`
- grid depth: `grid_rows`, `col_span`, `row_span`
- refinements: `hover_style(key, value)`, `active_style(key, value)`,
  `focus_style(key, value)`
- position: `absolute`, `relative`, `top`, `right`, `bottom`, `left`
- overflow: `overflow_y_scroll`, `overflow_x_scroll`, `overflow_hidden`
- text: `text_size`, `font_weight`, `font_family`, `italic`, `underline`,
  `strikethrough`, `underline_style(color~, thickness~, wavy~)`,
  `strikethrough_style(color~, thickness~)`, `line_clamp`,
  `disable_ligatures`, `line_height`, `text_center`, `text_right`, `ellipsis`,
  `white_space(value)`, `text_overflow_truncate()`
- focus: `focusable(tab_index~, tab_stop~)`, `focus_ring(color, width~)`
- motion: `animate_opacity(from, to, duration_ms~, easing~)`,
  `pulse_opacity(from, to, duration_ms~, easing~)`
- interaction: `cursor(kind)`, `cursor_pointer`, `hover_bg`, `hover_color`,
  `active_bg`

### Windows

```moonbit
@gpui.run(view, on_event, title~, width~, height~)
@gpui.run_with_options(view, on_event,
  @gpui.RunOptions::new()
  .title("App").size(1200, 800).min_size(800, 600)
  .titlebar(@gpui.Titlebar::Normal).app_id("example.app")
  .resizable(true).movable(true).minimizable(true)
  .background(@gpui.WindowBackground::Opaque)
  .decorations(@gpui.WindowDecorations::Server))

@gpui.open_window(@gpui.RunOptions::new()
  .title("Inspector").size(380, 660)
  .kind(@gpui.WindowKind::Floating).tag("inspector"))   // kind: Normal|Popup|Floating|Dialog
@gpui.window_id()                       // current window, 0 outside
@gpui.window_tag()                      // app tag from RunOptions::tag
@gpui.window_info()                     // id, tag, bounds, scale, active, ...
@gpui.window_bounds()                   // (x, y, w, h)
@gpui.scale_factor(), @gpui.is_active(), @gpui.is_fullscreen(),
@gpui.is_minimized(), @gpui.is_maximized(), @gpui.window_title()
@gpui.resize_window(w, h), set_bounds(x, y, w, h)
@gpui.set_fullscreen(bool), set_minimized(bool), set_maximized(bool)
@gpui.close_window(), @gpui.close_window_id(id)
@gpui.activate_window()                 // bring to front and focus
@gpui.zoom_window()                     // macOS green-button zoom
@gpui.set_close_veto(true)              // refuse OS close requests; see below
@gpui.set_window_edited(true)           // macOS "unsaved document" dot
```

For fully custom titlebars, `app_owns_titlebar_drag(true)` (macOS) stops the
system from dragging/interacting with your titlebar area, and mouse handlers
on your titlebar can call `start_window_move()` / `start_window_resize(edge)`
to initiate platform drags themselves.

@gpui.set_title("New title")
@gpui.minimize()
@gpui.toggle_fullscreen()
@gpui.quit()
@gpui.after(100UL, 1L)     // timer event (timerKind = "after") with timerId = 1
```

`RunOptions` also supports `display_id(id)`, `traffic_light_position(x, y)`,
`tabbing_identifier(id)`, `app_owns_titlebar_drag(true)`, `use_display_p3(true)`,
and frame-interval throttles (`inactive_frame_interval(ms)` with `0`
disabling the limit, same for `low_power_frame_interval` and
`thermal_frame_interval`). `kind(WindowKind::Dialog)` opens a native
dialog-class window.

`set_close_veto(true)` makes the red button, ⌘W and equivalent close
requests dispatch a `closeRequest` event instead of closing the window —
use it to protect unsaved work. `set_close_veto(false)` re-allows closes;
`close_window()`/`close_window_id()` always close immediately.

`set_bounds` sets the size; gpui 0.3 has no public position setter after a
window exists, so `x`/`y` are accepted but not applied.

### Shortcuts, dialogs, timers, clipboard

```moonbit
@gpui.bind_keys("cmd-s=save; cmd-o=open")   // fires a keyAction event
@gpui.bind_keys_scoped("AlphaKeys", "cmd-shift-k=alpha")
@gpui.menu_action_with_key("Save", 11, "cmd-s")

@gpui.open_paths(request_id=1L, prompt="Choose a file")
@gpui.open_paths(request_id=2L, files=false, directories=true)
@gpui.open_paths(request_id=3L, multiple=true)
@gpui.new_path(request_id=10L, suggested_name="notes.txt")

@gpui.tick(7L, 250)        // repeating timer, timerKind "tick"
@gpui.tick_stop(7L)
@gpui.delay(8L, 800)       // one-shot timer, timerKind "delay"
@gpui.delay_cancel(8L)
@gpui.animation(9L, 2000, @gpui.Easing::EaseInOut)
@gpui.animation_pause(9L); @gpui.animation_resume(9L); @gpui.animation_stop(9L)
@gpui.animation_phase(9L)  // eased 0..1
@gpui.animation_state(9L)  // AnimationState { phase, raw, state, running }
@gpui.easing_at(@gpui.Easing::EaseOut, 0.5)

@gpui.write_clipboard("text")
@gpui.read_clipboard()     // last value read by the shim
@gpui.request_clipboard()  // dispatches a clipboard event {text}
@gpui.displays()           // [{id, x, y, width, height}]
@gpui.primary_display()    // Display?
```

### Focus, scrolling, menus and prompts

```moonbit
@gpui.focus("card-a")       // node must be .named("card-a").focusable()
@gpui.focus_next()
@gpui.focus_previous()
@gpui.blur()
@gpui.focused_id()          // "" when nothing focusable is focused

@gpui.scroll_to("activity-scroller", 0.0, 0.0)
@gpui.scroll_offset("activity-scroller")         // (x, y) scrolled so far
@gpui.scroll_extent("activity-scroller")         // content/view/max/offset
@gpui.node_bounds("tip-right")                   // last measured node bounds
@gpui.scroll_to_index("demo-rows", 9999)
@gpui.list_offset("demo-rows")                   // (top row, y)

@gpui.set_menus([
  @gpui.menu("Demo", [
    @gpui.menu_action("About", 0, checked=true),   // checkmark state
    @gpui.menu_action("Export", 1, disabled=true), // greyed out
    @gpui.menu_separator(),
    @gpui.menu_action("Quit", 2),
    @gpui.menu_services(),                          // macOS Services submenu
  ]),
  @gpui.menu("View", [@gpui.menu_submenu(@gpui.menu("Theme", [...]))]),
])

@gpui.prompt(@gpui.PromptLevel::Warning, "Quit?", "State is lost.",
  ["Quit", "Stay"], 1L)
```

Menu items arrive as `menu` events with `menuId`. Prompt answers arrive as
`prompt` events with `promptId` and `answer` (the button index, or `-1` when
the dialog was dismissed). The first menu on macOS becomes the application
menu. Action ids and key-binding slots are pooled (32 actions / 64 bindings);
extras clamp to the last slot.

### Keyboard input

The root owns a GPUI `FocusHandle`, so app-level keys arrive as
`keyDown`/`keyUp` on the root. Tab and Shift-Tab move focus between tab stops.
`bind_keys` installs GPUI key bindings that dispatch `keyAction` events; menu
items with `keys` display and fire their macOS shortcut.

**⌘Q quits the app out of the box.** The shim binds `cmd-q` to a built-in
quit action at startup, so every app gets standard Mac behavior for free.
Apps that want to intercept it (e.g. to confirm unsaved changes) can bind
their own `cmd-q` — later registrations take precedence over the built-in —
and to keep the app from quitting, don't call `quit()` from your handler and
instead veto with `set_close_veto` if needed. (Note the built-in quit is not
affected by `set_close_veto`, matching macOS ⌘Q semantics.)

`input` is a single-line field. `editor` is a multi-line field. Both use
GPUI's `EntityInputHandler`/`ElementInputHandler` path and support IME
composition, click-to-place caret, drag selection (including outside the
field), Shift+arrow selection, Home/End, ⌘Home/End, Up/Down, PgUp/PgDn, ⌘A,
⌘C/⌘X/⌘V, ⌘Z/⇧⌘Z and ⌘Y. `input` submits on Enter; `editor` inserts a newline
on Enter and submits on ⌘Enter.

A focusable node with `.key_context("Name")` matches
`bind_keys_scoped("Name", spec)` only while it has focus, so one stroke can
resolve to different actions in different parts of the UI.

## Style reference

Base styles and `hoverStyle`/`activeStyle`/`focusStyle`/`focusVisibleStyle`
refinements accept exactly the same keys. `Style::unknown_keys()` reports any
key the shim does not understand (handy when assembling styles dynamically).

**Layout and size:** `display` (`flex|grid|block|none`), `visibility`
(`visible|hidden`), `flexDirection` (`row|column|row-reverse|column-reverse`),
`flexWrap` (`nowrap|wrap|wrap-reverse`), `justifyContent`, `alignItems`,
`alignSelf`, `alignContent` (`start|end|flex-start|flex-end|center|stretch|
space-between|space-around|space-evenly`), `gridCols`, `gridRows`, `colSpan`,
`rowSpan`, `colStart`, `rowStart`, `aspectRatio`, `flexGrow`, `flexShrink`,
`flexBasis`, `width`, `height`, `minWidth`, `minHeight`, `maxWidth`,
`maxHeight`.

**Spacing and position:** `gap`, `rowGap`, `columnGap`, `padding`,
`paddingX/Y`, `paddingTop/Right/Bottom/Left`, `margin`, `marginX/Y`,
`marginTop/Right/Bottom/Left`, `position` (`absolute|relative`),
`top/right/bottom/left`.

**Paint:** `backgroundColor`, `backgroundGradient` (`angle`, `stops`,
`colorSpace` `srgb|oklab`), `patternSlash` (`color`, `width`, `interval`),
`color`, `textBackground`, `borderColor`, `borderWidth`,
`borderTopWidth/RightWidth/BottomWidth/LeftWidth`, `borderStyle`,
`borderRadius`, `borderTopLeftRadius/TopRightRadius/BottomRightRadius/BottomLeftRadius`,
`shadow` (`sm|md|lg|xl`), `opacity`, `overflow` (`visible|clip|hidden|scroll`),
`overflowX`, `overflowY`, `scrollbarWidth`, `allowConcurrentScroll`,
`restrictScrollToAxis`, `cursor`.

**Text:** `fontSize`, `fontWeight`, `fontFamily`, `italic`, `underline`,
`strikethrough`, `lineHeight`, `lineClamp`, `disableLigatures`, `textAlign`,
`textEllipsis`, `textOverflow` (`truncate|start|middle`),
`whiteSpace` (`normal|nowrap`), `underlineColor`, `underlineThickness`,
`underlineWavy`, `strikethroughColor`, `strikethroughThickness`.

**Images** (on `image` nodes): `objectFit` (`fill|contain|cover|scale-down|none`),
`grayscale` (`true|false`).

**Interaction and motion:** `hoverBackground`, `hoverColor`,
`activeBackground`, `hoverStyle`, `activeStyle`, `focusStyle`, `focusVisibleStyle`,
`focusable`, `tabIndex`, `tabStop`, `focusRingColor`, `focusRingWidth`,
`keyContext`, `animation` (`durationMs`, `easing`, `pulse`, `fromOpacity`,
`toOpacity`).

Named CSS colors (`white`, `black`, `red`, `green`, `blue`, `gray`, `yellow`,
`orange`, `purple`, `pink`, `teal`, `cyan`) and `transparent` are accepted
alongside hex (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`). A font size sets a
`1.3×` line height unless `lineHeight` is given.

## Typed enums

Closed sets are enums, not strings, so mistakes are compile-time errors:

```moonbit
@gpui.WindowKind::{Normal, Popup, Floating, Dialog}
@gpui.Titlebar::{Normal, Transparent, Hidden}
@gpui.WindowBackground::{Opaque, Transparent, Blurred, Mica, MicaAlt}
@gpui.WindowDecorations::{Server, Client}
@gpui.PromptLevel::{Info, Warning, Critical}
@gpui.Easing::{Linear, EaseIn, EaseOut, EaseInOut}
@gpui.Cursor::{Arrow, IBeam, Crosshair, PointingHand, ...}  // all 21 gpui cursors
@gpui.Shadow::{Sm, Md, Lg, Xl}
@gpui.WhiteSpace::{Normal, Nowrap}
@gpui.TextAlign::{Left, Center, Right}
@gpui.AlignItems::{Start, End, FlexStart, FlexEnd, Center, Baseline, Stretch}
@gpui.AlignContent::{Start, End, FlexStart, FlexEnd, Center, Stretch,
                     SpaceBetween, SpaceAround, SpaceEvenly}
@gpui.ObjectFit::{Fill, Contain, Cover, ScaleDown, None_}
@gpui.MouseWindowKind::{MouseDown, MouseMove, MouseUp}
@gpui.Anchor::{TopLeft, TopRight, BottomLeft, BottomRight}
@gpui.ColorSpace::{Srgb, Oklab}
```

`animation_state()` returns a typed `AnimationState` (`phase`, `raw`,
`state: AnimationStateKind`, `running`).

## Events

Event payload fields: `type`, `windowId`, `id`, `key`, `keyChar`, `value`,
`button` (0 left, 1 middle, 2 right), `x`, `y`, `deltaX`, `deltaY`, `hovered`,
`isHeld`, `clickCount`, `timerId`, `timerKind` (`tick|delay|animation|after`), `menuId`,
`promptId`, `answer`, `width`, `height`, `focusedId`, `payload`, `requestId`,
`paths`, `path`, `cancelled`, `cursor`, `anchor`, `selected`, `lines`, `event`
(the `mouseWindow` sub-event), `w`, `h`, `name` (a `keyAction` name), `text`
(clipboard), and `modifiers` (`shift`, `ctrl`, `alt`, `cmd`).

Node event names: `click`, `mouseDown`, `mouseUp`, `mouseMove`,
`mouseDownOut`, `mouseUpOut`, `mouseExit`, `auxClick`, `mouseWindow`, `hover`,
`scroll`, `keyDown`, `keyUp`, `drop`, `focus`, `blur`.
`mouseDown`/`mouseUp` fire for every button (`button`: 0 left, 1 middle,
2 right) and carry `clickCount`. `mouseDownOut`/`mouseUpOut` fire when the
press/release happens outside the node; `mouseExit` fires when the pointer
leaves the node; `auxClick` fires for non-primary button clicks.

Window events use an empty id: `resize`, `moved`, `focus`, `blur`, `close`,
`closeRequest`, `timer`, `menu`, `prompt`, `keyAction`, `paths`, `newPath`,
`clipboard`. `closeRequest` fires instead of `close` while a close veto is
installed with `set_close_veto(true)`.

Event accessors include `kind()`, `target()`, `window_id()`, `action_name()`,
`request_id()`, `paths()`, `path()`, `cancelled()`, `key`, `key_char`,
`button`, `click_count()`, `is_held()`, `x`, `y`, `delta_x`, `delta_y`,
`hovered`, `menu_id`, `prompt_id`, `answer`, `width`, `height`, `focused_id`,
`payload_json()`, `payload_text()`, `cursor`, `anchor`, `selected`, `lines`,
`mouse_event`, `box_w`, `box_h`, `clipboard`, `command()`, `timer_id`,
`timer_kind`, and the modifier flags `shift`, `ctrl`, `alt`, `cmd`.

## JSON node protocol

MoonBit serializes this tree; it is useful when debugging or extending the
shim.

```json
{"kind":"element","id":"0.1.2","tag":"div",
 "style":{...},"data":null,"drag":null,
 "events":["click","mouseDown"],
 "children":[...]}
{"kind":"text","value":"Hello","id":"0.1.2.0","style":{...}}
{"kind":"input","id":"0.1","value":"...","placeholder":"...",
 "style":{...},"events":["change","submit"]}
{"kind":"editor","id":"notes","value":"multi\nline","placeholder":"...",
 "style":{...},"events":["change","submit"]}
{"kind":"element","tag":"img","data":"assets/foo.png", ...}
{"kind":"element","tag":"img_request","data":"assets/foo.png", ...,
 "children":[loading, fallback]}
{"kind":"element","tag":"runs","data":[{"text":"fn ","bold":true,"color":"#..."}, ...], ...}
{"kind":"element","tag":"svg","data":"assets/logo.svg", ...}
{"kind":"element","tag":"canvas","data":[{"type":"rect"|"circle"|"line"|"text"|"path", ...}], ...}
{"kind":"element","tag":"list","data":{"key":"rows","count":10000}, ...}
{"kind":"element","tag":"anchored","data":{"x":640,"y":220,"corner":"topLeft","priority":5}, ...}
{"kind":"element","tag":"deferred","data":{"priority":2}, ...}
```

Input and editor nodes are cached as `Entity<TextInput>` in each window's Rust
root. Editor `change` payloads are
`{"value","cursor","anchor","selected","lines"}` with byte offsets.

`img` draws a local image directly. `img_request` renders its first child while
the asset is pending, the image once it decodes, and the second child on error
or a missing file. Assets resolve against the working directory, then against
the repository root.

Virtual `list` rows are requested from MoonBit only for the visible range.
Rows are serialized with ids of the form `key@index`.

`anchored` positions children in window coordinates and snaps them inside the
window; `priority` also defers painting above later siblings. A node with
`mouseWindow = ["mouseDown","mouseMove","mouseUp"]` in its JSON (from
`on_mouse_window([...])`) receives window-level mouse events with coordinates
relative to the node and its measured width/height, so drags keep working
outside the element. The same goes for `captureBounds: true`
(`capture_bounds()`); both live at the top level of the node object.

## Scope: how gpui concepts map to this package

This package re-implements gpui's *policy-free* surface (layout, style, paint,
events, windows, menus, prompts, timers) but cannot re-export Rust's type
system, so the mapping is explicit:

| gpui concept | Here | Notes |
| --- | --- | --- |
| `Style` / `StyleRefinement` | `Style`, `hover_style`/`active_style`/`focus_style`/`focus_visible_style` | Full property set, one shared code path |
| `Element` / `div` / `Styled` / `InteractiveElement` | `Node` builders | JSON tree, rebuilt per frame (retained-mode ids give stable state) |
| `Render`, `RenderOnce`, `IntoElement` | the `view` callback in `run_with_options` | build nodes, return them; no manual element impls |
| `Entity<T>` / `Context<T>` | your own MoonBit state + `on_event` | state lives in MoonBit; GPUI entities stay inside the shim |
| `RenderImage` / `EntityInputHandler` | `editor()` | IME, selection, clipboard, undo are handled natively |
| `Menu`, `MenuItem`, `KeyBinding` | `menu_*`, `bind_keys` | slots for 32 menu actions / 64 bindings |
| `Prompt*` (dialog) | `prompt`, `open_paths`, `new_path` | async answers via events |
| `Animation`, `easing` | `animation*`, `Easing` | opacity-only node animation; named clocks for everything else |
| `UniformList` | `list` + `scroll_to_index` / `list_offset` | row builders run in MoonBit on demand |
| `WindowOptions` | `RunOptions` | see window section; frame intervals, `tabbing_identifier`, `use_display_p3` and friends included |

What is deliberately **not** possible across a C ABI and therefore absent:
generic `Entity<T>`/`Context<T>` traits, gpui `Action`-typed callbacks,
`AssetSource` plugin loading (assets resolve as files relative to the working
directory), `AsyncApp`/background spawning (timers and window spawn cover the
common cases), `RenderOnce` custom element implementations, and
platform-specific integration hooks outside `WindowOptions`. If
you need one of those, write the view natively in Rust and link it into the
shim — the shim is plain Rust.

`capture_bounds()` records a node's bounds during paint; `node_bounds(id)`
returns them one frame later. This is the basis for anchored tooltips and
popovers. `key_context(name)` adds the focus context used by
`bind_keys_scoped`.

## C ABI

The full contract — symbol table, memory ownership, threading, wire format
and versioning — lives in [`ABI.md`](ABI.md). Summary of the exports:

```moonbit
gpui_run_with_options(options : Bytes, view, view_closure, event, event_closure) -> Int32
gpui_register_rows(cb, closure)
gpui_window_id() -> Int64
gpui_window_tag() -> Bytes
gpui_window_state() -> Bytes
gpui_open_window(json : Bytes)
gpui_set_title(title : Bytes)
gpui_minimize()
gpui_toggle_fullscreen()
gpui_set_fullscreen(value : Int32)
gpui_set_minimized(value : Int32)
gpui_set_maximized(value : Int32)
gpui_resize(w : Double, h : Double)
gpui_set_bounds(x, y, w, h)
gpui_close_window()
gpui_close_window_id(id : Int64)
gpui_quit()
gpui_activate()
gpui_zoom_window()
gpui_set_close_veto(value : Int32)
gpui_abi_version() -> Int32
gpui_gpui_version() -> Bytes
gpui_after(ms : UInt64, timer_id : Int64)
gpui_tick(id : Int64, ms : Double)
gpui_tick_stop(id : Int64)
gpui_delay(id : Int64, ms : Double)
gpui_delay_cancel(id : Int64)
gpui_animation(id : Int64, ms : Double, easing : Bytes)
gpui_animation_pause/resume/stop(id : Int64)
gpui_animation_phase(id : Int64) -> Double
gpui_animation_state(id : Int64) -> Bytes
gpui_easing_at(easing : Bytes, t : Double) -> Double
gpui_set_menus(json : Bytes)
gpui_bind_keys(spec : Bytes)
gpui_bind_keys_scoped(spec : Bytes, context : Bytes)
gpui_prompt(json : Bytes)
gpui_prompt_for_paths(json : Bytes)
gpui_prompt_for_new_path(json : Bytes)
gpui_focus(id : Bytes)
gpui_focus_next()
gpui_focus_previous()
gpui_blur()
gpui_focused_id() -> Bytes
gpui_scroll_to(id : Bytes, x : Double, y : Double)
gpui_scroll_index(id : Bytes, index : Int32)
gpui_scroll_offset(id : Bytes) -> Bytes
gpui_scroll_extent(id : Bytes) -> Bytes
gpui_node_bounds(id : Bytes) -> Bytes
gpui_list_offset(id : Bytes) -> Bytes
gpui_editor_undo(id : Bytes)
gpui_editor_redo(id : Bytes)
gpui_read_clipboard() -> Bytes
gpui_request_clipboard()
gpui_write_clipboard(text : Bytes)
gpui_displays() -> Bytes
gpui_primary_display() -> Bytes
```

## Shim behavior

- Window commands are queued and applied where a real `&mut Window`/`&mut App`
  exists. Each action carries its target window id.
- One MoonBit `App` object backs all windows. Views branch on `window_id()` or
  `window_tag()`; every event repaints all windows so shared state stays
  current.
- Menus are app-global; menu and key actions dispatch to the active window.
- Timers and animation clocks run on the UI thread via `window.spawn`.
- Prompts are not re-entrant. Each window has a FIFO; only the head prompt is
  shown. Path dialogs are asynchronous and answer with `paths`/`newPath`.
- Opening a window is deferred until after the current frame.
- Focus handles are stable per `(window, node id)`; unseen ids are pruned each
  frame. GPUI element ids are namespaced by window.
- Window bounds, scale and active state are recorded at the end of a frame, so
  `window_info()` reports the previous frame until the first notify.
- `mouseWindow` listeners are registered per frame during paint. Coordinates
  are relative to the node and include its measured size; guard them before
  acting on a click.
- The editor maps a click to a text index by re-shaping the value at the
  measured width. Selection ranges passed to `StyledText` are byte ranges and
  must land on character boundaries.
- Percent widths plus flex `min-content` can starve siblings; prefer grid
  columns or `min_w(0)` for constrained columns. Wrapping text needs a
  constrained width (`paragraph()` does this).
- Style refinements (`hoverStyle`/`activeStyle`/`focusStyle`/
  `focusVisibleStyle`) support exactly the same keys as base styles. gpui
  still has no z-index, transforms, box sizing or radial gradients; use
  `deferred` / `with_priority` for paint order.
- An arc path's radii are pixels, not canvas fractions.

## Demo

`examples/demo` is a seven-page application that exercises the API:

- **Overview:** counter, stat cards, stopwatch/timer, activity log, modal.
- **Widgets:** input and todos, filters, progress, styling gallery, scrolling
  list, absolute-positioned modal.
- **Canvas:** bars, dots, grid and text; a Bézier area chart with dashed guide
  and arc; grid layout; local PNG loading and missing-image fallback.
- **Timeline:** keyboard readout and stopwatch laps.
- **Settings:** themes, accents, window controls and geometry, multi-window
  inspector/palette, native dialogs and prompt queue, checkbox, slider,
  progress, anchored tooltips and popover, clipboard and displays, font scale.
- **About:** capability summary and wrapped prose.
- **Lab:** 10,000-row virtual list, drag and drop, focus order, gradient and
  tinted SVG, opacity animation, rich text, notes editor with IME/selection/
  undo, style-depth examples, clocks, measured scrollbar, virtualized data
  table, selectable tree, keyboard list navigation, scoped keys and event
  readouts.

Keyboard: `⌘1`–`⌘7` pages, `⌘T` theme, `⌘K` palette, `⇧⌘I` inspector,
`⇧⌘K` active key context, Tab focus, `Esc` closes the modal. The File menu
carries Open… (⌘O), Save (⌘S), Save As… (⇧⌘S) and Quit (⌘Q).

## Limitations

- Linux (Wayland) and macOS are supported; see the platform table above.
  Windows is blocked on the MoonBit toolchain adding a Windows target.
- The whole tree is serialized to JSON every frame. This is simple and fine
  for typical desktop UI; very large retained trees would benefit from an
  imperative API.
- One state object backs all windows. Branch on `window_id()`/`window_tag()`;
  there is not a separate MoonBit state object per window.
- `set_bounds` cannot move an existing window; gpui 0.3 has no public
  position setter. Window kinds are `normal`, `popup`, `floating` and
  `dialog`.
- Accessibility props are unavailable: gpui 0.3 exposes no `aria_*`, `role`
  or accessibility-node API.
- Linear gradients use two stops; per-side border colors are unsupported (only
  per-side widths). Color spaces are sRGB and OKLab.
- gpui 0.3 has no z-index, generic transform/rotate, box sizing or radial
  gradients. `deferred`/`with_priority` controls paint order only.
- Styled animation is opacity-only; named animation clocks expose an eased
  phase that the app can apply to any layout value.
- Image and SVG paths resolve against the working directory, then the
  repository root; a packaged app should pass absolute paths. `data:` URLs are
  not decoded.
- Clipboard reads are asynchronous: `request_clipboard()` dispatches a
  `clipboard` event; `read_clipboard()` returns the cached last value.
  Displays report id and bounds only.
- GPUI elements are rebuilt each frame; stable element ids carry interaction,
  focus, scrolling and animation state.
- `tools/mooncc.sh` builds the shim into a per-user cache on first use, so
  the first link of a new app takes several minutes.
- IME behavior depends on the platform input method installed on the machine.
- Font features are limited to disabling `calt` ligatures; arbitrary OpenType
  feature tags are not exposed.

## Layout

```
moon.mod, moon.pkg          MoonBit module `gmlewis/gpui`
ABI.md                      the C ABI contract (symbols, ownership, versioning)
ffi.mbt                     extern "C" declarations, mirrors ABI.md
api.mbt                     run/options, windows, menus, dialogs, prompts,
                            keys, timers, focus, scrolling, clipboard, displays
node.mbt                    Node, builders, canvas ops, JSON serialization
style.mbt                   Style properties (+ unknown-key validation)
types.mbt                   typed enums (window kind, easings, cursors, ...)
event.mbt                   Event parsing
event_test.mbt, style_test.mbt, node_test.mbt   headless unit tests
native/gpui_shim/           Rust GPUI → C ABI static library
examples/demo/              seven-page demo
examples/demo/components.mbt  checkbox, slider, progress, measured scrollbar,
                            anchored tooltip, data tables, tree, keyboard list
examples/hello/             minimal counter smoke test
assets/                     mascot PNG and tintable logo SVG
build.sh, run.sh            shim build; run builds the .app bundles and opens them
tools/mooncc.sh             MoonBit-native `cc` wrapper (per-OS link flags)
tools/make-app.sh           macOS .app bundler for the examples
update.sh                   update, format, check, test, build
test-all.sh                 build and test
```

Apache-2.0.

## Status

Built and tested with this MoonBit toolchain:

```bash
$ moon version --all
moon 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moon
moonc v1.0.0-rc2+ca74ebe6d (2026-12-04) ~/.moon/bin/moonc
moonrun 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moonrun

```
