# The gpui ↔ MoonBit ABI

This document is the contract between the MoonBit package (`gmlewis/gpui`)
and the native Rust shim (`native/gpui_shim`). If you are changing either
side, read this first.

Two layers are involved, and they are stable in different ways:

| Layer | What it is | Stability |
| --- | --- | --- |
| **ABI** (this file) | The C symbols exported by the shim and the memory/threading contract around them. | Versioned with `gpui_abi_version()`. Bump on any incompatible change. |
| **Wire format** | The JSON documents exchanged over that C ABI (element tree, style, events, options). | Documented below; additive changes only within an ABI version. |
| **API** | The MoonBit functions you actually call (`@gpui.div()`, `RunOptions`, …). | Semver on the MoonBit package. Refine freely as long as the ABI and wire format hold. |

`ABI` = "how the two sides call each other". `API` = "what application
code writes". The ABI is deliberately small and boring; all ergonomics live
in the API layer.

Build matrix pinned by this repository:

| Component | Version | Where pinned |
| --- | --- | --- |
| `gpui` crate | 0.3.0 | `native/gpui_shim/Cargo.toml` (exact) |
| Rust toolchain | 1.100+ | `native/gpui_shim/rust-toolchain.toml` |
| MoonBit toolchain | 0.1.20261207 | CI / `update.sh` |
| ABI revision | 1 | `gpui_abi_version()` |

`gpui_gpui_version()` returns the `gpui` release the shim is built against
("0.3.0"). `gpui_abi_version()` returns 1. If MoonBit code depends on newer
shim behavior, it should compare against a constant it declares itself and
fail fast (or fall back) on mismatch, rather than link-time only checks.

## Memory ownership

Two FFI styles are used:

1. **MoonBit → shim (`Bytes` in).** The shim borrows the MoonBit `Bytes`
   object. It must not retain the pointer past the call. SunMoonBit objects
   are read with their length prefix (`bytes_string` in the shim); content is
   treated as UTF-8 (lossy-decoded where convenient) and is **not**
   NUL-terminated.
2. **shim → MoonBit (`Bytes` out).** The shim allocates a MoonBit object with
   `moonbit_make_bytes(len, 0)` and copies the bytes in. MoonBit then owns the
   object; the shim never touches it afterwards. The shim also calls
   `moonbit_decref` on nothing — ownership of the returned object is fully
   transferred.

Callbacks from Rust into MoonBit go through `FuncRef` trampolines
(`FuncRef[(...) -> ...]` + the closure value as a separate `*mut c_void`).
The shim stores both halves; it never calls the trampoline from a thread
other than the thread that entered GPUUI's event loop (the UI thread).

**No cross-thread callbacks exist.** All MoonBit code runs on the thread that
entered `gpui_run_with_options`. `gpui_after`/`gpui_tick`/`gpui_delay` schedule
on that same thread.

## Threading

Every symbol below is only legal to call on the UI thread (i.e. synchronously
inside a MoonBit callback that the shim invoked, or from `main` before
`gpui_run_with_options` returns).

## Re-entrancy

Calling any `gpui_*` symbol from inside a MoonBit callback is supported.
Commands are enqueued (`QUEUE`) and drained after the current callback
returns, so ordering is deterministic: activity happens in the order of the
calls, one frame later at the latest.

## ABI version 1 — exported symbols

Memory notes: `Bytes` = `moonbit_make_bytes` object pointer (or a borrowed
argument); `i32/i64/f64` map directly; `i32` is used for booleans (0 = false).

### Application lifecycle

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_run_with_options` | `(options: Bytes, view: ViewFn, view_data: *mut c_void, event: EventFn, event_data: *mut c_void) -> i32` | Enter the GPUUI app. `options` is a JSON object (see below). `view` is called every frame; it must return a JSON `Bytes` with the element tree. `event` receives JSON event bytes. Returns 0. |
| `gpui_register_rows` | `(cb: RowsFn, rows_data: *mut c_void)` | Registers the uniform-list row provider. `cb(window_id: i64, key: Bytes, start: i32, end: i32) -> Bytes` returns a JSON array of rows. |
| `gpui_open_window` | `(options: Bytes)` | Queue opening an additional window with the same view callback. |
| `gpui_window_id` | `() -> i64` | Id of the window whose frame is active (0 outside). |
| `gpui_window_tag` | `() -> Bytes` | App tag of the current window (empty if unset). |
| `gpui_window_state` | `() -> Bytes` | JSON `{id, tag, x, y, width, height, scale, active, fullscreen, minimized, maximized, title}`. |
| `gpui_abi_version` | `() -> i32` | ABI revision (currently `1`). |
| `gpui_gpui_version` | `() -> Bytes` | Rust crate version of gpui (e.g. `"0.3.0"`). |

### Window control

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_set_title` | `(title: Bytes)` | Set the current window's title. |
| `gpui_minimize` | `()` | Minimize the current window. |
| `gpui_toggle_fullscreen` | `()` | Toggle fullscreen. |
| `gpui_set_fullscreen` | `(value: i32)` | Set fullscreen on/off. |
| `gpui_set_minimized` | `(value: i32)` | Minimize / reactivate. |
| `gpui_set_maximized` | `(value: i32)` | Zoom (toggle) the window. |
| `gpui_activate` | `()` | Bring the window to front and focus it. |
| `gpui_zoom_window` | `()` | Perform the platform "zoom" (green traffic-light) action. |
| `gpui_set_close_veto` | `(value: i32)` | If non-zero, OS-initiated close requests for this window are refused and a `closeRequest` event is dispatched instead. `gpui_close_window*` bypass the veto. |
| `gpui_start_window_move` | `()` | Begin a platform window-move drag (custom titlebars; pair with `appOwnsTitlebarDrag`). |
| `gpui_start_window_resize` | `(edge: i32)` | Begin a platform resize drag. Edge: 0=Top, 1=TopRight, 2=Right, 3=BottomRight, 4=Bottom, 5=BottomLeft, 6=Left, 7=TopLeft. |
| `gpui_set_window_edited` | `(value: i32)` | Set/clear the document-edited state (macOS close-button dot). |
| `gpui_resize` | `(width: f64, height: f64)` | Resize the content area (pixels). |
| `gpui_set_bounds` | `(x: f64, y: f64, w: f64, h: f64)` | Resize only; `x`/`y` are accepted for forward compatibility but currently ignored (gpui has no post-creation position setter). |
| `gpui_close_window` | `()` | Close the current window. |
| `gpui_close_window_id` | `(id: i64)` | Close a specific window. |
| `gpui_quit` | `()` | Quit the application. |

### Window capture

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_capture_window_png` | `(path: Bytes) -> Bytes` | Capture the active window to a PNG at `path` (macOS only; `screencapture -l <windowNumber> -o -x`). Returns JSON `{"ok":true,"width":1280,"height":900,"scale":2.0,"contentOriginX":0.0,"contentOriginY":28.0}` on success, or `{"ok":false,"error":"..."}` on failure (no active window, non-macOS, or capture failure). `width`/`height` are the exact PNG pixel dimensions, `scale` the window backing scale factor, and `contentOriginX`/`contentOriginY` the logical offset of GPUI's `(0, 0)` viewport inside the captured PNG so `node_bounds` can be mapped with `(bounds + origin) * scale`. Called on the UI thread; does not hold any `RefCell` borrow while `screencapture` runs. |

### Timers and animation clocks

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_after` | `(ms: u64, timer_id: i64)` | One-shot; fires `timer` with `timerKind: "after"`. |
| `gpui_tick` | `(id: i64, ms: f64)` | Repeating; fires `timer` with `timerKind: "tick"`. |
| `gpui_tick_stop` | `(id: i64)` | Stop a repeating timer. |
| `gpui_delay` | `(id: i64, ms: f64)` | One-shot; fires `timer` with `timerKind: "delay"`. |
| `gpui_delay_cancel` | `(id: i64)` | Cancel a pending delay. |
| `gpui_animation` | `(id: i64, ms: f64, easing: Bytes)` | Start an animation clock; easing names: `linear`, `easeIn`, `easeOut`, `easeInOut` (kebab-case `ease-in` etc. also accepted). |
| `gpui_animation_pause` / `gpui_animation_resume` / `gpui_animation_stop` | `(id: i64)` | Control a clock. |
| `gpui_animation_phase` | `(id: i64) -> f64` | Eased phase in `0..=1` (0.0 for unknown ids). |
| `gpui_animation_state` | `(id: i64) -> Bytes` | JSON `{phase, raw, state, running}`; `state` ∈ `idle|running|paused|stopped|done`. |
| `gpui_easing_at` | `(easing: Bytes, t: f64) -> f64` | Evaluate an easing at `t`. |

### Focus and input

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_focus` | `(id: Bytes)` | Focus the node with this id (element id or input/editor id). |
| `gpui_focus_next` / `gpui_focus_previous` | `()` | Move focus in tab order. |
| `gpui_blur` | `()` | Clear focus. |
| `gpui_focused_id` | `() -> Bytes` | Focused node id, or empty. |
| `gpui_editor_undo` / `gpui_editor_redo` | `(id: Bytes)` | Undo/redo in a named `editor`. |

### Menus, keys, prompts

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_set_menus` | `(value: Bytes)` | JSON `{menus: [...]}`; item `{type:"action", label, id, keys?, checked?, disabled?}` or `{type:"separator"}` or `{type:"submenu", menu}` or `{type:"services", label?}`. Max 32 distinct action ids (64 key bindings); extras clamp to the last slot. |
| `gpui_bind_keys` | `(spec: Bytes)` | `stroke=name; ...`, e.g. `cmd-s=save; cmd-o=open`. |
| `gpui_bind_keys_scoped` | `(spec: Bytes, context: Bytes)` | Same, scoped to elements whose `keyContext` matches. |
| `gpui_prompt` | `(value: Bytes)` | Modal prompt; JSON `{level, message, detail?, buttons[], promptId}`. `detail: null` shows no detail line. Answer arrives as a `prompt` event; `answer` is the button index, or `-1` if dismissed. |
| `gpui_prompt_for_paths` | `(value: Bytes)` | Open-file dialog. JSON `{requestId, files?, directories?, multiple?, prompt?}`; answer arrives as `paths`. |
| `gpui_prompt_for_new_path` | `(value: Bytes)` | Save dialog. JSON `{requestId, directory?, suggestedName?}`; answer arrives as `newPath`. |

### Scrolling and measurement

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_scroll_to` | `(id: Bytes, x: f64, y: f64)` | Scroll a scroll container to an offset. |
| `gpui_scroll_index` | `(id: Bytes, index: i32)` | Scroll a `list` (by its list key) to a row. |
| `gpui_scroll_offset` | `(id: Bytes) -> Bytes` | JSON `{x, y}`. |
| `gpui_scroll_extent` | `(id: Bytes) -> Bytes` | JSON `{x, y, contentWidth, contentHeight, viewWidth, viewHeight, maxX, maxY}`. |
| `gpui_list_offset` | `(id: Bytes) -> Bytes` | JSON `{x, y, index}` — top visible row of a `list` (by list key). |
| `gpui_node_bounds` | `(id: Bytes) -> Bytes` | JSON `{x, y, w, h}` — last measured bounds (one frame lag), requires `captureBounds` on the node. |

### Clipboard and displays

| Symbol | Signature | Purpose |
| --- | --- | --- |
| `gpui_read_clipboard` | `() -> Bytes` | Last clipboard text read by the shim (refresh with `gpui_request_clipboard`). |
| `gpui_request_clipboard` | `()` | Asynchronously read the clipboard; result arrives as a `clipboard` event. |
| `gpui_write_clipboard` | `(text: Bytes)` | Write text to the clipboard. |
| `gpui_displays` | `() -> Bytes` | JSON array `[{id, x, y, w, h}]`. |
| `gpui_primary_display` | `() -> Bytes` | JSON object or `null`. |

### Legacy (kept for compatibility)

| Symbol | Notes |
| --- | --- |
| `gpui_run(title, width, height, view, view_data, event, event_data)` | Predecessor of `gpui_run_with_options`; not used by the MoonBit package. |
| `gpui_notify` | Empty no-op. |

## Wire format

### Element tree (MoonBit → shim, every frame)

`{"kind": "element"|"text"|"input"|"editor", ...}`
See README § "JSON node protocol" for the full field reference. Notes:

- Element nodes carry top-level `captureBounds: true` / `mouseWindow: ["mouseDown", …]`
  flags (older shims read them from `data`).
- Text nodes carry `id` (when named), `style`, and `value`; they take no events.
- Inputs/editors are keyed by their `id`; their values are owned by the shim
  and echo back through `change`/`submit` events.

### Events (shim → MoonBit)

One JSON object per event with at least `type`, `id`, `windowId`. `id == ""`
means window-scoped; otherwise the element id. Node-scoped events:
`click`, `mouseDown`, `mouseUp`, `mouseMove`, `mouseDownOut`, `mouseUpOut`,
`mouseExit`, `auxClick`, `mouseWindow`, `hover`, `scroll`, `keyDown`, `keyUp`,
`drop`, `change`, `submit`, `focus`, `blur`.
`mouseDown`/`mouseUp`/`mouseDownOut`/`mouseUpOut` fire for every button
(`button`: 0 left, 1 middle, 2 right) and carry `clickCount`; `auxClick`
fires for non-primary button clicks. Window-scoped events: `resize`, `moved`,
`close`, `closeRequest`, `timer`, `menu`, `prompt`, `keyAction`, `paths`,
`newPath`, `clipboard`. Shared fields: `modifiers` (`{shift, ctrl, alt, cmd}`),
`x`, `y`, `button`, `clickCount`, `isHeld`.

### Window options (MoonBit → shim, `gpui_open_window` / `gpui_run_with_options`)

JSON object; keys mirror `RunOptions`: `title`, `width`, `height`, `x`, `y`,
`titlebar` (`normal|transparent|hidden`), `trafficLightX`/`trafficLightY`,
`focus`, `show`, `movable`, `resizable`, `minimizable`, `minWidth`,
`minHeight`, `background` (`opaque|transparent|blurred|mica|micaAlt`),
`appId`, `decorations` (`server|client`), `kind`
(`normal|popup|floating|dialog`), `tag`, `displayId`,
`tabbingIdentifier`, `appOwnsTitlebarDrag`, `useDisplayP3`,
`inactiveFrameInterval`, `lowPowerFrameInterval`, `thermalFrameInterval`
(milliseconds; JSON `null` disables the limit for that interval).

### Style keys

The full list of supported style keys is enumerated in
`Style::known_keys()` in the MoonBit package; `Style::unknown_keys()` reports
typos. `hoverStyle` / `activeStyle` / `focusStyle` / `focusVisibleStyle`
accept exactly the same keys — there is no reduced "refinement subset"
anymore.

## Failure modes

- Unknown enum-like strings in JSON (e.g. `kind: "dialogx"`) fall back to the
  default (`normal`). Typos are silent; MoonBit-side enums prevent this.
- Malformed JSON anywhere → the shim ignores the offending document; handlers
  receive nothing for that frame.
- Closing an input/editor's host window destroys its state; ids are not
  stable across windows.
