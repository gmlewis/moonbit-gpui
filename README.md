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

1. `@gpui.run(view, on_event)` calls the Rust `gpui_run` C ABI.
2. GPUI asks the root `Render` implementation for a frame.
3. Rust calls MoonBit's view callback, which returns a JSON element tree.
4. Rust parses the tree and builds `gpui::Div`/`Text` elements, applying styles
   and attaching input listeners.
5. Events are serialized to JSON and passed back to MoonBit through a
   `FuncRef` trampoline. MoonBit mutates state; GPUI notifies the root and
   renders again.

The FFI uses MoonBit's native `extern "C"`, `FuncRef` callbacks, and
`moonbit_make_bytes` for C→MoonBit strings. The Rust half lives in
[`native/gpui_shim`](native/gpui_shim).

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

The demo can also be built directly once the shim exists:

```bash
moon build --target native
moon run examples/demo
```

## API

Tree constructors:

```moonbit
@div(), @row(children), @column(children), @text(value),
@text_view(value), @input(value, placeholder), @image(src), @canvas(ops, w, h),
@spacer(), @el(tag)
```

Canvas ops are `@gpui.canvas_rect(x, y, w, h, color, radius=...)` and
`@gpui.canvas_circle(cx, cy, r, color)` with coordinates as fractions of the
canvas box.

Builders on `Node`:

- children: `child`, `children`
- events: `on`, `on_click`, `on_mouse_down`, `on_mouse_up`, `on_mouse_move`,
  `on_hover`, `on_scroll`, `on_key_down`, `on_key_up`
- layout: `flex_row`, `flex_col`, `flex_wrap`, `grid`, `items_center`,
  `items_start`, `items_end`, `items_stretch`, `align_self`,
  `justify_center`, `justify_start`, `justify_end`, `justify_between`, `gap`,
  `row_gap`, `column_gap`, `grow`, `shrink`, `basis`, `aspect_ratio`
- box: `p`, `px`, `py`, `pt`, `pr`, `pb`, `pl`, `m`, `mx`, `my`, `mt`, `mb`,
  `w`, `h`, `w_full`, `h_full`, `w_percent`, `h_percent`, `min_w`, `min_h`,
  `max_w`, `max_h`, `bg`, `color`, `border`, `rounded`, `shadow`, `opacity`
- position: `absolute`, `relative`, `top`, `right`, `bottom`, `left`
- overflow: `overflow_y_scroll`, `overflow_x_scroll`, `overflow_hidden`
- text: `text_size`, `font_weight`, `line_height`, `text_center`,
  `text_right`, `ellipsis`
- interaction: `cursor_pointer`, `hover_bg`, `hover_color`, `active_bg`

Window API:

```moonbit
@gpui.set_title("New title")
@gpui.minimize()
@gpui.toggle_fullscreen()
@gpui.close_window()
@gpui.quit()
@gpui.after(100UL, 1L)     // timer event with timerId = 1
```

Events expose `kind()`, `target()`, `key`, `key_char`, `button`, `x`, `y`,
`delta_x`, `delta_y`, `hovered`, modifiers (`shift`, `ctrl`, `alt`, `cmd`),
`command()`, and `timer_id`.

## Keyboard input

The root owns a GPUI `FocusHandle`, so app-level key events arrive as
`keyDown`/`keyUp` on the root (used for `⌘1`–`⌘6`, `⌘T`, `Esc`).

`@gpui.input` is a real focusable GPUI entity with its own `FocusHandle` and
caret. Click it, type, Backspace deletes, Enter emits `submit`. It is not a
full `EntityInputHandler` yet: no IME, selection, clipboard, or cursor
movement by arrow keys.

## Demo

`examples/demo` is a six-page app:

- **Overview** — counter, stat cards, GPUI timer, activity log, modal
- **Widgets** — real input field, todo filters, progress segments,
  rounded/shadow/opacity swatches, hover/active buttons, scrolling list,
  absolute-positioned modal
- **Canvas** — custom-painted bar chart, three-column grid, local PNG image
- **Timeline** — keyboard focus report, laps, explanation
- **Settings** — dark/light/nord themes, accent colors, window controls,
  font scale
- **About** — what the binding offers and where it stops

Keyboard: `⌘1`–`⌘6` switch pages, `⌘T` cycles the theme, `Esc` closes the modal.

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
| Components | `Scroller`, `Portal`, `Tooltip`, `Popover` ready-made | scrolling, grid and modal built in; no tooltip/popover yet |
| Text input | real `<input>` with Svelte binding | focusable input entity with caret; no IME/selection |
| Canvas / images | via gpuix-svelte or Svelte | canvas ops and local PNGs bound |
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
- Text input has no IME, selection, clipboard, or arrow-key cursor movement.
- SVG tinting, menus, dialogs, drag-and-drop, animation and accessibility are
  not bound yet.
- Image paths are resolved against the working directory, then against the
  repository root; a packaged app should pass absolute paths.
- GPUI elements are rebuilt every frame; stable element ids are used for
  interaction and scrolling.
- The static library path in `examples/demo/moon.pkg` is relative to this
  repository. A published package needs a build helper that points the linker
  at the installed staticlib.

## Layout

```
moon.mod, moon.pkg          MoonBit module `gmlewis/gpui`
ffi.mbt                     extern "C" declarations and the shim ABI
api.mbt                     run, window commands, timers
node.mbt                    Node, builders, JSON serialization
style.mbt                   Style properties
event.mbt                   Event parsing
native/gpui_shim/           Rust GPUI → C ABI static library
examples/demo/              the five-page demo
examples/hello/             a small counter smoke test
build.sh, run.sh            shim build + native run
update.sh                   registry/deps, fmt, info, checks, build
```

Apache-2.0.
