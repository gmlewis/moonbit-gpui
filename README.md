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
gpui_register_rows(cb, closure)          // virtual list row provider
gpui_set_title(title : Bytes)
gpui_minimize()
gpui_toggle_fullscreen()
gpui_close_window()
gpui_quit()
gpui_after(ms : UInt64, timer_id : Int64)
gpui_set_menus(json : Bytes)
gpui_prompt(json : Bytes)
gpui_focus(id : Bytes)
gpui_focus_next()
gpui_focus_previous()
gpui_blur()
gpui_focused_id() -> Bytes
gpui_scroll_to(id : Bytes, x : Double, y : Double)
gpui_scroll_index(id : Bytes, index : Int32)
gpui_scroll_offset(id : Bytes) -> Bytes
gpui_list_offset(id : Bytes) -> Bytes
```

Window commands are queued and drained where a real `&mut Window`/`&mut App`
exists. Timers use `window.spawn`; the `Task` is kept alive so it is not
cancelled on drop.

### JSON node protocol

```json
{"kind":"element","id":"0.1.2","tag":"div",
 "style":{...},"data":null,"drag":null,
 "events":["click","mouseDown"],
 "children":[...]}
{"kind":"text","value":"Hello"}
{"kind":"input","id":"0.1","value":"...","placeholder":"...",
 "style":{...},"events":["change","submit"]}
{"kind":"element","tag":"img","data":"assets/foo.png", ...}
{"kind":"element","tag":"svg","data":"assets/logo.svg", ...}
{"kind":"element","tag":"canvas","data":[{"type":"rect"|"circle"|"line"|"text", ...}], ...}
{"kind":"element","tag":"list","data":{"key":"rows","count":10000}, ...}
```

Input nodes are cached as `Entity<TextInput>` in the Rust root. `TextInput`
dispatches `change` with `{"value": "..."}` and `submit`; it supports
Left/Right/Home/End, Backspace/Delete, and whole-value copy/paste.

Images use a filesystem `AssetSource` that tries the path as-is, then
`CARGO_MANIFEST_DIR/../../path`. SVG assets are tinted with the node's text
color. Canvas ops are fractions of the canvas box; rects use rounded quads,
circles are painted from `radius`, lines use stroked paths, and text is shaped
and painted by GPUI's text system.

Virtual lists call back into MoonBit for just the visible row range. Rows are
serialized with ids of the form `key@index`; the row builder lives in a map
keyed by the list's stable key.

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
`animation` (`durationMs`, `easing`, `pulse`, `fromOpacity`, `toOpacity`).

Hover background and color are merged into one `.hover(...)` closure. A font
size sets a `1.3×` line height only when `lineHeight` is absent.

### Event payload

`type`, `id`, `key`, `keyChar`, `value`, `button` (0 left, 1 middle, 2 right),
`x`, `y`, `deltaX`, `deltaY`, `hovered`, `isHeld`, `timerId`, `menuId`,
`promptId`, `answer`, `width`, `height`, `focusedId`, `payload`, and a
`modifiers` object with `shift`, `ctrl`, `alt`, `cmd`.

Supported event names: `click`, `mouseDown`, `mouseUp`, `mouseMove`, `hover`,
`scroll`, `keyDown`, `keyUp`, `drop`, `focus`, `blur`. Window events are
dispatched with an empty id: `resize`, `moved`, `focus`, `blur`, `close`,
`timer`, `menu`, `prompt`.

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
@gpui.image(src),
@gpui.svg(src, color~, width~, height~), @gpui.canvas(ops, w, h),
@gpui.list(key, count, fn(index) { ... }), @gpui.spacer(), @gpui.el(tag)
```

Canvas ops: `canvas_rect`, `canvas_circle`, `canvas_line`, and `canvas_text`
with coordinates as fractions of the canvas box.

Builders on `Node`:

- identity: `named(id)` for stable ids used by `focus`/`scroll_to`
- children: `child`, `children`
- events: `on`, `on_click`, `on_mouse_down`, `on_mouse_up`, `on_mouse_move`,
  `on_hover`, `on_scroll`, `on_key_down`, `on_key_up`, `on_drop`, `on_focus`,
  `on_blur`, `drag_with(payload, ghost_color~, ghost_label~)`
- layout: `flex_row`, `flex_col`, `flex_wrap`, `grid`, `items_center`,
  `items_start`, `items_end`, `items_stretch`, `align_self`,
  `justify_center`, `justify_start`, `justify_end`, `justify_between`, `gap`,
  `row_gap`, `column_gap`, `grow`, `shrink`, `basis`, `aspect_ratio`
- box: `p`, `px`, `py`, `pt`, `pr`, `pb`, `pl`, `m`, `mx`, `my`, `mt`, `mb`,
  `w`, `h`, `w_full`, `h_full`, `w_percent`, `h_percent`, `min_w`, `min_h`,
  `max_w`, `max_h`, `bg`, `bg_gradient`, `color`/`text_color`, `border`,
  `border_color`, `border_dashed`, `border_top/right/bottom/left`, `rounded`,
  `shadow`, `opacity`
- position: `absolute`, `relative`, `top`, `right`, `bottom`, `left`
- overflow: `overflow_y_scroll`, `overflow_x_scroll`, `overflow_hidden`
- text: `text_size`, `font_weight`, `font_family`, `italic`, `underline`,
  `strikethrough`, `line_clamp`, `disable_ligatures`, `line_height`,
  `text_center`, `text_right`, `ellipsis`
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
@gpui.set_title("New title")
@gpui.minimize()
@gpui.toggle_fullscreen()
@gpui.close_window()
@gpui.quit()
@gpui.after(100UL, 1L)     // timer event with timerId = 1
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

Events expose `kind()`, `target()`, `key`, `key_char`, `button`, `x`, `y`,
`delta_x`, `delta_y`, `hovered`, `menu_id`, `prompt_id`, `answer`, `width`,
`height`, `focused_id`, `payload_json()`, `payload_text()`, modifiers
(`shift`, `ctrl`, `alt`, `cmd`), `command()`, and `timer_id`.

## Keyboard input

The root owns a GPUI `FocusHandle`, so app-level key events arrive as
`keyDown`/`keyUp` on the root (used for `⌘1`–`⌘7`, `⌘T`, `Esc`). Tab and
Shift-Tab move focus between tab stops.

`@gpui.input` is a real focusable GPUI entity with its own `FocusHandle` and
caret. Click it, type, Backspace/Delete edits, Left/Right/Home/End move the
caret, `⌘C`/`⌘V` copy and paste the whole value, and Enter emits `submit`. It
is not a full `EntityInputHandler` yet: no IME, selection, or drag-select.

## Demo

`examples/demo` is a seven-page app:

- **Overview** — counter, stat cards, GPUI timer, activity log (toggleable
  from the menu), modal
- **Widgets** — real input field, todo filters, progress segments,
  rounded/shadow/opacity/per-side-border swatches, hover/active buttons,
  scrolling list, absolute-positioned modal
- **Canvas** — stroked grid and axis paths, painted bars and dots, canvas text,
  three-column grid, local PNG image
- **Timeline** — keyboard focus report, laps, explanation
- **Settings** — dark/light/nord themes, accent colors, window options and
  controls, destructive-action prompt, font scale
- **About** — what the binding offers and where it stops
- **Lab** — 10,000-row virtual list with jump-to-top/bottom, drag and drop
  with a ghost, focusable cards with a focus ring and tab order, gradient and
  tinted SVG, pulsing and fade-in animations, rich text, native prompt, and
  live window/menu readouts

Keyboard: `⌘1`–`⌘7` switch pages, `⌘T` cycles the theme, Tab moves focus, `Esc`
closes the modal. The menu bar offers About, an activity-log check item, Quit,
and a Theme submenu.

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
| Text input | real `<input>` with Svelte binding | focusable input entity with caret, arrows, clipboard; no IME |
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
- Text input has no IME, selection, or drag-select.
- Font features are limited to turning `calt` ligatures off; arbitrary
  OpenType feature tags (`font_features`) are not exposed.
- Multiple windows are out of scope for now: the shim owns one root view and
  one callback pair. Supporting several windows means one root, callback pair
  and event queue per window, plus a `open_window`/`close_window` API and
  per-window event routing; that refactor was deferred until the single-window
  API settled.
- Accessibility props are out of scope: gpui 0.2.2 exposes no `aria_*`,
  `role`, or accessibility-node API to forward, so there is nothing to bind.
- Menu items cannot show a native checkmark in gpui 0.2.2; the demo emulates a
  checked item by relabeling it.
- A linear gradient supports two stops in this GPUI version; per-side border
  colors are not supported (only per-side widths).
- Animations are opacity-only: gpui 0.2.2 exposes no generic transform/scale
  style, so the animation node interpolates opacity and easing.
- Image and SVG paths are resolved against the working directory, then against
  the repository root; a packaged app should pass absolute paths.
- GPUI elements are rebuilt every frame; stable element ids are used for
  interaction, focus, scrolling and animation state.
- The static library path in `examples/demo/moon.pkg` is relative to this
  repository. A published package needs a build helper that points the linker
  at the installed staticlib.

## Layout

```
moon.mod, moon.pkg          MoonBit module `gmlewis/gpui`
ffi.mbt                     extern "C" declarations and the shim ABI
api.mbt                     run/options, window, menus, prompts, focus, scrolling
node.mbt                    Node, builders, canvas ops, JSON serialization
style.mbt                   Style properties
event.mbt                   Event parsing
event_test.mbt, style_test.mbt   headless unit tests
native/gpui_shim/           Rust GPUI → C ABI static library
examples/demo/              the seven-page demo
examples/hello/             a small counter smoke test
assets/                     the mascot PNG and the tintable logo SVG
build.sh, run.sh            shim build + native run
update.sh                   registry/deps, fmt, info, checks, tests, build
test-all.sh                 build + moon test
```

Apache-2.0.
