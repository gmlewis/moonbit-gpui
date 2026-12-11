# gmlewis/gpui (experimental)

![MoonBit × gpui](assets/moonbit-gpuix-mascot.png)

Pure MoonBit bindings for [Zed's `gpui`](https://crates.io/crates/gpui) —
native desktop windows, GPU-rendered by GPUI, compiled with
`moon build --target native`. No JavaScript, Bun, npm, `node_modules`, or a
browser runtime.

The MoonBit side owns the state and describes an element tree each frame. A
small Rust static library turns that tree into real GPUI elements and calls
back into MoonBit for input events.

## Architecture

```
MoonBit view ──JSON──▶ Rust gpui_shim ──▶ GPUI window
     ▲                       │
     └──── event JSON ───────┘
```

1. `@gpui.run_with_options(view, on_event, options)` calls the Rust
   `gpui_run_with_options` C ABI.
2. GPUI asks the root `Render` implementation for a frame.
3. Rust calls MoonBit's view callback, which returns a JSON element tree.
4. Rust parses the tree and builds `gpui::Div`/text/input/image/svg/canvas/list
   elements, applying styles and attaching listeners.
5. Events are serialized to JSON and passed back to MoonBit through `FuncRef`
   trampolines. MoonBit mutates state; GPUI notifies the root and renders
   again.

The FFI uses MoonBit's native `extern "C"`, `FuncRef` callbacks, and
`moonbit_make_bytes` for C→MoonBit strings. The Rust half lives in
[`native/gpui_shim`](native/gpui_shim).

### C ABI

```moonbit
gpui_run_with_options(options : Bytes, view, view_closure, event, event_closure) -> Int32
gpui_register_rows(cb, closure)          // (windowId, key, start, end) row provider
gpui_window_id() -> Int64
gpui_window_tag() -> Bytes
gpui_window_state() -> Bytes             // bounds, scale, active, fullscreen, title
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
gpui_scroll_extent(id : Bytes) -> Bytes      // content/view/max/offset sizes
gpui_node_bounds(id : Bytes) -> Bytes        // last paint-time bounds
gpui_list_offset(id : Bytes) -> Bytes
gpui_editor_undo(id : Bytes)
gpui_editor_redo(id : Bytes)
gpui_read_clipboard() -> Bytes
gpui_request_clipboard()
gpui_write_clipboard(text : Bytes)
gpui_displays() -> Bytes
gpui_primary_display() -> Bytes
```

Window commands are queued and drained where a real `&mut Window`/`&mut App`
exists. Each action carries its target window id. Menus are app-global; every
menu callback runs for the active window. Timers use `window.spawn`; the
`Task` is kept alive so it is not cancelled on drop. Prompts go through a
per-window FIFO queue because `Window::prompt` may not be re-entered.

### JSON node protocol

```json
{"kind":"element","id":"0.1.2","tag":"div",
 "style":{...},"data":null,"drag":null,
 "events":["click","mouseDown"],
 "children":[...]}
{"kind":"text","value":"Hello"}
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

Input and editor nodes are cached as `Entity<TextInput>` in each Rust root.
`TextInput` implements GPUI's `EntityInputHandler` and registers an
`ElementInputHandler` from a paint-time canvas, so IME marked text, the IME
candidate window and UTF-16 indexing work through the platform. It dispatches
`change` with `{"value","cursor","anchor","selected","lines"}`. The single-line
`input` submits on Enter; the multi-line `editor` inserts a newline (through
the platform input path, so an IME commit on Enter does not add one) and
submits on ⌘Enter. Both support click-to-place caret, drag selection (including
outside the field via window-level listeners), Shift+arrow selection,
Home/End (⌘Home/End for the document), Up/Down, PgUp/PgDn, ⌘A, ⌘C/⌘X/⌘V,
⌘Z/⇧⌘Z and ⌘Y. The editor paints selection and marked text with `StyledText`
highlights.

Images load through GPUI's real asset system (`use_asset` with
`ImgResourceLoader` and the filesystem `AssetSource`, which tries the path as
is, then `CARGO_MANIFEST_DIR/../../path`). While an asset is pending,
`img_request` renders its first child; once it decodes, the image is drawn; a
missing file renders the second child as the fallback. There is no timer
heuristic, and a cached image draws on the first frame without a loading
flash. SVG assets are tinted with the node's text color. Canvas ops are fractions of the canvas box; rects use
rounded quads, circles are painted from `radius`, lines and paths use stroked
or filled `PathBuilder` paths, and text is shaped and painted by GPUI's text
system. Path commands are `move`, `line`, `quad`, `cubic`, `arc` and `close`,
with optional fill, stroke, width and dash array.

Virtual lists call back into MoonBit for just the visible row range, with the
window id. Rows are serialized with ids of the form `key@index`; the row
builder lives in a map keyed by `<window id>|<list key>`.

`anchored` positions its children in window coordinates and snaps them away
from the edges; `priority` also defers painting above later siblings.
`deferred` only changes paint order. A node with
`data.mouseWindow = ["mouseDown","mouseMove","mouseUp"]` installs
window-level mouse listeners during paint and dispatches `mouseWindow` events
with coordinates relative to the node and its measured width/height, so a drag
keeps working after the pointer leaves the element.

A node marked with `capture_bounds()` sets `data.captureBounds`. During paint a
full-size canvas records its bounds keyed by `(window, id)`; `node_bounds(id)`
returns them one frame later. `anchored` plus captured bounds is how the demo
tooltip follows its label and snaps inside the window.

A focusable node can carry a key context through the `keyContext` style.
`bind_keys_scoped(context, spec)` installs bindings that fire only while the
focused node has that context, so one stroke can resolve to different actions
in different parts of the UI.

### Style keys

`display`, `flexDirection`, `flexWrap`, `gap`, `rowGap`, `columnGap`,
`justifyContent`, `alignItems`, `alignSelf`, `width`, `height`, `minWidth`,
`minHeight`, `maxWidth`, `maxHeight`, `padding`, `paddingX`, `paddingY`,
`paddingTop/Right/Bottom/Left`, `margin`, `marginX`, `marginY`,
`marginTop/Right/Bottom/Left`, `flexGrow`, `flexShrink`, `flexBasis`,
`backgroundColor`, `backgroundGradient`, `color`, `borderColor`, `borderWidth`,
`borderTopWidth/RightWidth/BottomWidth/LeftWidth`, `borderStyle`,
`borderRadius`, `shadow` (`sm|md|lg|xl`), `opacity`, `overflow`, `overflowY`,
`overflowX`, `position` (`absolute|relative`), `top/right/bottom/left`,
`fontSize`, `fontWeight`, `fontFamily`, `italic`, `underline`, `strikethrough`,
`lineClamp`, `disableLigatures`, `lineHeight`, `textAlign`, `textEllipsis`,
`cursor`, `gridCols`,
`aspectRatio`, `hoverBackground`, `hoverColor`, `activeBackground`,
`focusable`, `tabIndex`, `tabStop`, `focusRingColor`, `focusRingWidth`,
`animation` (`durationMs`, `easing`, `pulse`, `fromOpacity`, `toOpacity`),
`borderTopLeftRadius`/`TopRight`/`BottomRight`/`BottomLeft`, `gridRows`,
`colSpan`, `rowSpan`, `patternSlash` (`color`, `width`, `interval`),
`backgroundGradient.colorSpace` (`srgb|oklab`), `underlineColor`,
`underlineThickness`, `underlineWavy`, `strikethroughColor`,
`strikethroughThickness`, `whiteSpace` (`normal|nowrap`), `textOverflow`
(`truncate`), `keyContext`, and nested `hoverStyle`/`activeStyle`/`focusStyle`
objects.

The refinement objects accept the same keys as the base style for layout,
spacing, size, paint and text: display/flex/grid/position, width/height/min/max,
padding/margin/inset/gap, flex grow/shrink/basis, background, borders, corner
radii, shadow, opacity, overflow, cursor, font size/family/weight/style,
line height/clamp, white space, text align, underline and strikethrough. Each
property is optional, so a refinement that stops matching restores the base
style; hover background/color and `hoverStyle` now merge into one `.hover`
closure (likewise active). Named CSS colors (`white`, `black`, `red`, `green`,
`blue`, `gray`, `yellow`, `orange`, `purple`, `pink`, `teal`, `cyan`) and
`transparent` are accepted alongside hex.

A font size sets a `1.3×` line height only when `lineHeight` is absent.

### Event payload

`type`, `windowId`, `id`, `key`, `keyChar`, `value`, `button` (0 left,
1 middle, 2 right), `x`, `y`, `deltaX`, `deltaY`, `hovered`, `isHeld`,
`timerId`, `timerKind` (`tick|delay|animation`), `menuId`, `promptId`,
`answer`, `width`, `height`, `focusedId`, `payload`, `requestId`, `paths`,
`path`, `cancelled`, `cursor`, `anchor`, `selected`, `lines`, `event`
(the `mouseWindow` sub-event), `w`, `h`, `name` (a `keyAction` name), `text`
(clipboard), and a `modifiers` object with `shift`, `ctrl`, `alt`, `cmd`.

Supported event names: `click`, `mouseDown`, `mouseUp`, `mouseMove`,
`mouseWindow`, `hover`, `scroll`, `keyDown`, `keyUp`, `drop`, `focus`,
`blur`. Window events are dispatched with an empty id: `resize`, `moved`,
`focus`, `blur`, `close`, `timer`, `menu`, `prompt`, `keyAction`, `paths`,
`newPath`, `clipboard`. Every one carries the window id.

## Requirements

- MoonBit with the native backend.
- A Rust toolchain (`cargo`).
- macOS for the current link flags (AppKit, Metal, CoreGraphics, ...). The
  shim is portable in principle; the frameworks in `examples/demo/moon.pkg`
  are the macOS set.

## Build and run

```bash
./build.sh                 # cargo build the shim, then moon build --target native
moon run examples/demo     # or: ./run.sh
```

The first Rust build downloads and compiles GPUI (about a minute on this
machine); later builds are incremental. MoonBit does not know the static
library changed, so `build.sh` drops `_build/native` before linking.

Checks:

```bash
moon check -d
moon test -j 12 --deny-warn
./build.sh
```

## API

Tree constructors:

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

Canvas ops: `canvas_rect`, `canvas_circle`, `canvas_line`, and `canvas_text`
with coordinates as fractions of the canvas box. Vector paths use
`canvas_path(commands, fill~, stroke~, width~, dash~)` with `path_move`,
`path_line`, `path_quad`, `path_cubic`, `path_arc` and `path_close`.

Builders on `Node`:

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

Window API:

```moonbit
@gpui.run(view, on_event, title~, width~, height~)
@gpui.run_with_options(view, on_event,
  @gpui.RunOptions::new()
  .title("App").size(1200, 800).min_size(800, 600)
  .titlebar("normal").app_id("example.app")
  .resizable(true).movable(true).minimizable(true)
  .background("opaque").decorations("server"))

// multi-window
@gpui.open_window(@gpui.RunOptions::new()
  .title("Inspector").size(380, 660)
  .kind("floating").tag("inspector"))   // kind: normal|popup|floating
@gpui.window_id()                       // current window, 0 outside
@gpui.window_tag()                      // app tag from RunOptions::tag
@gpui.window_info()                     // id, tag, bounds, scale, active, ...
@gpui.window_bounds()                   // (x, y, w, h)
@gpui.scale_factor(), @gpui.is_active(), @gpui.is_fullscreen(),
@gpui.is_minimized(), @gpui.is_maximized(), @gpui.window_title()
@gpui.resize_window(w, h), set_bounds(x, y, w, h)
@gpui.set_fullscreen(bool), set_minimized(bool), set_maximized(bool)
@gpui.close_window()                    // current window
@gpui.close_window_id(id)

@gpui.set_title("New title")
@gpui.minimize()
@gpui.toggle_fullscreen()
@gpui.quit()
@gpui.after(100UL, 1L)     // timer event with timerId = 1
```

`set_bounds` sets the size; gpui 0.2.2 has no public position setter after a
window exists, so `x`/`y` are accepted but not applied.

Shortcuts, dialogs, timers, clipboard and displays:

```moonbit
@gpui.bind_keys("cmd-s=save; cmd-o=open")   // keyboard fires a keyAction event
@gpui.bind_keys_scoped("AlphaKeys", "cmd-shift-k=alpha")  // focus-scoped
@gpui.menu_action_with_key("Save", 11, "cmd-s")  // macOS displays the shortcut

@gpui.open_paths(request_id=1L, prompt="Choose a file")
@gpui.open_paths(request_id=2L, files=false, directories=true)  // folder
@gpui.open_paths(request_id=3L, multiple=true)                  // multi-select
@gpui.new_path(request_id=10L, suggested_name="notes.txt")

@gpui.tick(7L, 250)        // repeating; timer event with timerKind "tick"
@gpui.tick_stop(7L)
@gpui.delay(8L, 800)       // one-shot; timer event with timerKind "delay"
@gpui.delay_cancel(8L)
@gpui.animation(9L, 2000, "easeInOut")
@gpui.animation_pause(9L); @gpui.animation_resume(9L); @gpui.animation_stop(9L)
@gpui.animation_phase(9L)  // eased 0..1
@gpui.animation_state(9L)  // {phase, raw, state, running}
@gpui.easing_at("easeOut", 0.5)

@gpui.write_clipboard("text")
@gpui.read_clipboard()     // last value read by the shim
@gpui.request_clipboard()  // dispatches a clipboard event {text}
@gpui.displays()           // [{id, x, y, width, height}]
@gpui.primary_display()    // Display?
```

Focus, scrolling, menus and prompts:

```moonbit
@gpui.focus("card-a")       // needs a node .named("card-a").focusable()
@gpui.focus_next()
@gpui.focus_previous()
@gpui.blur()
@gpui.focused_id()          // "" when nothing focusable is focused

@gpui.scroll_to("activity-scroller", 0.0, 0.0)   // pixels scrolled, clamped
@gpui.scroll_offset("activity-scroller")         // (x, y) scrolled so far
@gpui.scroll_extent("activity-scroller")         // content/view/max/offset
@gpui.node_bounds("tip-right")                   // last measured node bounds
@gpui.scroll_to_index("demo-rows", 9999)
@gpui.list_offset("demo-rows")             // (top row, y)

@gpui.set_menus([
  @gpui.menu("Demo", [
    @gpui.menu_action("About", 0),
    @gpui.menu_separator(),
    @gpui.menu_action("Quit", 2),
  ]),
  @gpui.menu("View", [@gpui.menu_submenu(@gpui.menu("Theme", [...]))]),
])

@gpui.prompt("warning", "Quit?", "State is lost.", ["Quit", "Stay"], 1L)
```

Menu items arrive as `menu` events with `menuId`. Prompt answers arrive as
`prompt` events with `promptId` and `answer` (button index). The first menu on
macOS becomes the application menu. GPUI 0.2.2 has no checked menu item, so
the demo emulates one by prefixing the label with `✓` and reinstalling the
menus.

Events expose `kind()`, `target()`, `window_id()`, `action_name()`,
`request_id()`, `paths()`, `path()`, `cancelled()`, `key`, `key_char`,
`button`, `x`, `y`, `delta_x`, `delta_y`, `hovered`, `menu_id`, `prompt_id`,
`answer`, `width`, `height`, `focused_id`, `payload_json()`,
`payload_text()`, `cursor`, `anchor`, `selected`, `lines`, `mouse_event`,
`box_w`, `box_h`, `clipboard`, modifiers (`shift`, `ctrl`, `alt`, `cmd`),
`command()`, `timer_id`, and `timer_kind`.

## Keyboard input

The root owns a GPUI `FocusHandle`, so app-level key events arrive as
`keyDown`/`keyUp` on the root (used for `⌘1`–`⌘7`, `⌘T`, `Esc`). Tab and
Shift-Tab move focus between tab stops. `bind_keys` installs real GPUI key
bindings that dispatch `keyAction` events; menu items with `keys` display and
fire their macOS shortcut.

`@gpui.input` is a focusable single-line field. `@gpui.editor` is a
multi-line field with selection (`StyledText` highlight), line moves,
Home/End/PgUp/PgDn, clipboard cut/copy/paste, and an undo/redo stack; Enter
inserts a newline and ⌘Enter submits. Both use GPUI's
`EntityInputHandler`/`ElementInputHandler` path registered during paint, so
IME composition is routed through the platform: marked text is underlined and
repainted without committing, and the commit produces one `change` event.
Clicking places the caret from the shaped line's index/point mapping (with
wrapping and padding accounted for), and dragging selects, including when the
pointer leaves the field.

Focus-scoped keys use the same context model as GPUI: a focusable node with
`.key_context("Name")` matches `bind_keys_scoped("Name", spec)` only while it
has focus. The demo maps ⇧⌘K to two different actions from two contexts.

## Demo

`examples/demo` is a seven-page app:

- **Overview** — counter, stat cards, GPUI timer, activity log (toggleable
  from the menu), modal
- **Widgets** — input field and todos, filters, progress segments,
  rounded/shadow/opacity/per-side-border swatches, hover/active buttons,
  scrolling list, absolute-positioned modal
- **Canvas** — painted bars, dots, text and grid; a Bezier area chart with a
  dashed guide and an arc; three-column grid; a local PNG loaded through GPUI's
  asset system, its loading state, and the missing-image fallback
- **Timeline** — keyboard focus report, laps, explanation
- **Settings** — themes, accents, window controls and live geometry
  readout, multi-window (floating inspector, popup palette), native file and
  folder dialogs plus a two-prompt queue, checkbox/slider/progress components,
  anchored tooltips (one near the right edge, which snaps inside), an anchored
  popover, clipboard round-trip, display list, font scale
- **About** — what the binding offers and where it stops
- **Lab** — 10,000-row virtual list, drag and drop, focus/tab order, gradient
  and tinted SVG, opacity animation, rich text, a multi-line notes editor with
  IME composition, click-to-place caret, drag selection and undo/redo, styled
  runs, style-depth gallery (corner radii, grid spans, slash pattern, OKLab
  gradient, wavy underline, truncation, focus refinement, a hover refinement
  that changes padding, font size and shadow then restores), tick/delay/
  animation clocks, a measured custom scrollbar, a virtualized 5,000-row
  sortable/selectable data table, a selectable keyboard tree, keyboard list
  navigation, key-context scopes (⇧⌘K resolves differently in Alpha and Beta
  scopes), and live window/menu/prompt/path/clipboard readouts

Keyboard: `⌘1`–`⌘7` switch pages, `⌘T` cycles the theme, `⌘K` opens the
palette, `⇧⌘I` opens the inspector, `⇧⌘K` fires the focused key context, Tab
moves focus, `Esc` closes the modal.
The File menu carries Open… (⌘O), Save (⌘S), Save As… (⇧⌘S) and Quit (⌘Q).

## Manual checklist

Run `./build.sh && moon run examples/demo`, then check each item. Verified on
this machine at 1180×820 and 1000×700 content sizes (window 32 px taller), with
app-only `screencapture -R` images.

Windows and application

- [x] Main window opens at 1180×820, title “MoonBit × gpui”.
- [x] `⇧⌘I` opens the floating inspector; its geometry readout matches the
      window; shared counter/theme update both windows.
- [x] `⌘K` opens the resizable-off popup palette; theme buttons change the main
      window live; Close closes only the palette.
- [x] Inspector “Close window” closes only the inspector; closing the last
      window quits.
- [x] Resize the main window; `resize`/`moved` readouts update; min size holds.

Menus, shortcuts, dialogs

- [x] ⌘1–⌘7 switch pages; ⌘T cycles themes; ⌘K and ⇧⌘I fire key actions.
- [x] File menu accelerators ⌘O/⌘S/⇧⌘S/⌘Q fire their menu ids.
- [x] Open file/folder/multi-select and Save As dialogs open and report
      cancel/paths.
- [x] Two prompts requested in one frame appear one after the other.

Text input and editor

- [x] Todo input accepts typing; Enter adds the todo with one character per
      keystroke (no duplication).
- [x] Editor accepts typing, Enter newline, ⌘Enter submit path, Home/End,
      PgUp/PgDn, Shift+arrow selection, cut/copy/paste, multi-line paste,
      ⌘Z/⇧⌘Z/⌘Y.
- [x] Click mid-text places the caret at the clicked character; drag-select
      highlights the range; dragging outside the field keeps selecting.
- [x] Japanese Romaji IME shows marked text (underlined) and the candidate
      window; committing inserts the composition once and does not add a
      newline; the change event and line/cursor readout update.

Components

- [x] Checkbox, slider (drag past either end), progress bar, tooltip hover.
- [x] Both tooltips anchor under their labels via measured bounds; the
      right-edge tip snaps back inside the window.
- [x] Popover appears above siblings at its anchored position.
- [x] Custom scrollbar thumb size/position match the measured extent; dragging
      and clicking clamp at 0 and the maximum (356 px in the demo).
- [x] Virtual table scrolls 5,000 rows, sorts by header, selects by click and
      with Up/Down/Home/End/PgUp/PgDn, and scrolls the selection into view.
- [x] Tree selects a row, Enter toggles expansion, Up/Down move selection.
- [x] Keyboard list Home/End/PgUp/PgDn scroll the virtual list.

Rendering and integration

- [x] Canvas bars, lines, circles, text, cubic Bézier fill, dashed guide and
      arc render; grid column spans render.
- [x] Local PNG loads through the asset loader; missing asset shows the
      fallback; no loading flash once cached.
- [x] Rich runs show color/weight/slant/underline/background/strikethrough.
- [x] Style-depth gallery: corner radii, slash pattern, OKLab gradient, wavy
      underline, row/col spans, truncation, focus refinement; hover
      refinement changes padding/font size/shadow and restores on leave.
- [x] Tick, delay and animation clocks run; pause/resume/stop and eased phase.
- [x] Scoped ⇧⌘K reports “alpha context fired” with the Alpha chip focused and
      “beta context fired” with the Beta chip focused.
- [x] Clipboard write/read round trip; display list reports the primary
      display.
- [x] Drag the chip onto the drop zone; payload arrives in a `drop` event.
- [x] Every page and both extra windows were reviewed at both sizes for
      clipping, overlap, dead controls and scroll traps.

## Comparison with `gmlewis/gpuix-svelte`

Both packages describe a tree from MoonBit and route input back by node path.
The developer experience differs sharply.

| | `gmlewis/gpuix-svelte` | `gmlewis/gpui` |
|---|---|---|
| Runtime | Bun + Svelte + GPUI addon | one native executable |
| Targets | `--target native` MoonBit → JS → Bun | `--target native` MoonBit + Rust staticlib |
| Dependencies | `gpuix-svelte`, npm tree, `node_modules` | Rust crate build (`gpui`), no JS |
| Iteration | edit `.svelte`, instant hot reload | rebuild Rust shim when ABI/style changes, relink MoonBit |
| UI primitives | HTML tags mapped to GPUI, Svelte components | direct `gpui::Div`/text, hand-written fluent DSL |
| Styling | CSS text (`<style>` or inline), CSS vars | typed builder methods serialized to JSON |
| Components | `Scroller`, `Portal`, `Tooltip`, `Popover` ready-made | scrolling, grid, modal, virtual list, menus, prompts, drag and drop |
| Text input | real `<input>` with Svelte binding | input/editor entities with IME, mouse caret, selection, clipboard, undo |
| Canvas / images | via gpuix-svelte or Svelte | canvas rects/circles/lines/text, local images, tinted SVG |
| Focus | browser focus | `focus`, tab order, focus ring, `focus`/`blur` events |
| Animation | CSS transitions | opacity animation and easing through GPUI |
| Startup | Bun + Svelte startup | native, immediate |
| Debugging | JS stack, Svelte devtools | Rust panics/linker errors plus MoonBit |
| Best fit | fast UI iteration, rich components | smallest binary, direct GPUI, no JS |

The gpuix-svelte demo reached a comparable feature set with less Rust work and
much faster iteration. The gpui demo is smaller at runtime and has no
JavaScript dependency, at the cost of a Rust build step and a smaller binding
surface.

## Limitations

- macOS link flags only right now. Linux and Windows need their own framework
  and windowing flags.
- The tree is serialized to JSON every frame. It is fine for a demo; a
  retained/imperative tree API would be the next step for large apps.
- The editor maps a point to a text index by re-shaping the value with GPUI's
  `shape_text` at the element's measured width. It accounts for explicit
  newlines and wrapping, but it is a per-click layout rather than a cached
  retained layout; extremely large documents pay for that shaping on each
  click.
- IME verification requires an installed input method. The Japanese Romaji IME
  was enabled temporarily for testing (marked text, candidate window and
  commit were observed, and the input source was restored afterward).
- Font features are limited to turning `calt` ligatures off; arbitrary
  OpenType feature tags (`font_features`) are not exposed.
- One MoonBit `App` object backs every window. Views branch on `window_id()`
  or `window_tag()`; there is no separate MoonBit state object per window.
  Every event repaints all windows so shared state stays current.
- `set_bounds` cannot move an existing window: gpui 0.2.2 has no public
  position setter. Window kinds are `normal`, `popup` and `floating`.
- Accessibility props are out of scope: gpui 0.2.2 exposes no `aria_*`,
  `role`, or accessibility-node API to forward, so there is nothing to bind.
- Menu items cannot show a native checkmark in gpui 0.2.2; the demo emulates a
  checked item by relabeling it.
- A linear gradient supports two stops in this GPUI version; per-side border
  colors are not supported (only per-side widths). Color spaces are sRGB and
  OKLab only.
- gpui 0.2.2 has no z-index, generic transform/rotate, box-sizing or radial
  gradients; `deferred`/`with_priority` controls paint order instead.
- Animations are opacity-only as a style, but named animation clocks expose an
  eased phase the app can drive any layout value with.
- Image and SVG paths are resolved against the working directory, then against
  the repository root; a packaged app should pass absolute paths. Images go
  through GPUI's asynchronous asset loader, so the first frame of a never-seen
  asset shows the `img_request` loading child; cached assets draw immediately.
  `data:` URLs are not decoded (filesystem assets only).
- Clipboard reads are asynchronous: `request_clipboard()` dispatches a
  `clipboard` event, while `read_clipboard()` returns the last cached value.
  Displays report id and bounds only (no per-display scale or color space).
- GPUI elements are rebuilt every frame; stable element ids are used for
  interaction, focus, scrolling and animation state.
- The static library path in `examples/demo/moon.pkg` is relative to this
  repository. A published package needs a build helper that points the linker
  at the installed staticlib.

## Layout

```
moon.mod, moon.pkg          MoonBit module `gmlewis/gpui`
ffi.mbt                     extern "C" declarations and the shim ABI
api.mbt                     run/options, windows, menus, dialogs, prompts,
                            keys, timers, focus, scrolling, clipboard, displays
node.mbt                    Node, builders, canvas ops, JSON serialization
style.mbt                   Style properties
event.mbt                   Event parsing
event_test.mbt, style_test.mbt   headless unit tests
native/gpui_shim/           Rust GPUI → C ABI static library
examples/demo/              the seven-page demo
examples/demo/components.mbt  checkbox, slider, progress, measured scrollbar,
                            anchored tooltip, virtual/array data table, tree,
                            keyboard list
examples/hello/             a small counter smoke test
assets/                     the mascot PNG and the tintable logo SVG
build.sh, run.sh            shim build + native run
update.sh                   registry/deps, fmt, info, checks, tests, build
test-all.sh                 build + moon test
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
