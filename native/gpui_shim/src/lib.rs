// GPUI C ABI for MoonBit.
//
// MoonBit describes its UI as a JSON tree once per frame. This shim parses
// that tree, builds real GPUI elements, and sends input events back as JSON.
// The callback boundary uses MoonBit `Bytes` objects (moonbit_make_bytes).

use std::borrow::Cow;
use std::cell::{Cell, RefCell};
use std::collections::{HashMap, HashSet, VecDeque};
use std::ffi::{c_char, c_void, CStr};
use std::ops::Range;
use std::rc::Rc;
use std::slice;
use std::time::{Duration, Instant};

use gpui::prelude::*;
use gpui::{
    actions, anchored, canvas, deferred, div, img,
    pattern_slash, point, px, quad, relative, rgb,
    rgba, size, svg, transparent_black, uniform_list, Action as GpuiAction,
    Anchor, AnyElement, AnyWindowHandle, Animation, AnimationExt, App, AssetSource, Bounds,
    ClipboardItem, ClickEvent, ColorSpace, Context,
    CursorStyle, DispatchPhase, ElementId, ElementInputHandler, Entity, EntityId,
    EntityInputHandler, FocusHandle, FontStyle, FontWeight,
    GridLocation, GridPlacement, GridTemplate, GridTemplateMinSize,
    HighlightStyle, Hsla, ImgResourceLoader, InteractiveElement,
    IntoElement, KeyBinding, KeyDownEvent, Length, Menu, MenuItem, MouseButton, MouseDownEvent,
    MouseMoveEvent, MouseUpEvent, ParentElement, PathPromptOptions,
    PromptButton,
    PromptLevel, Render, ScrollDelta, ScrollHandle, SharedString, Stateful,
    StatefulInteractiveElement, StrikethroughStyle, Styled, StyledText, SystemMenuType,
    TextAlign, TextOverflow, TitlebarOptions, UTF16Selection,
    UniformListScrollHandle, UniformListScrollState, UnderlineStyle, Window,
    WindowBackgroundAppearance, WindowBounds, WindowDecorations, WindowKind,
    WindowOptions,
};
use smol::Timer;
use serde_json::{json, Value};

/// Version of the gpui crate this shim links against.
const GPUUTIL_GPUI_VERSION: &str = "0.3.0";

type ViewFn = extern "C" fn(*mut c_void) -> *mut u8;
type EventFn = extern "C" fn(*mut c_void, *mut u8);
type RowsFn = extern "C" fn(*mut c_void, i64, *mut u8, i32, i32) -> *mut u8;

extern "C" {
    fn moonbit_make_bytes(len: i32, init: i32) -> *mut u8;
    fn moonbit_decref(obj: *mut c_void);
}

/// Per-window facts the app can read back through the ABI.
#[derive(Clone)]
struct WindowState {
    bounds: Option<Bounds<gpui::Pixels>>,
    active: bool,
    fullscreen: bool,
    minimized: bool,
    maximized: bool,
    scale: f32,
    title: String,
}

impl Default for WindowState {
    fn default() -> Self {
        Self {
            bounds: None,
            active: false,
            fullscreen: false,
            minimized: false,
            maximized: false,
            scale: 1.0,
            title: String::new(),
        }
    }
}

thread_local! {
    static VIEW: Cell<Option<(ViewFn, *mut c_void)>> = const { Cell::new(None) };
    static EVENT: Cell<Option<(EventFn, *mut c_void)>> = const { Cell::new(None) };
    static ROWS: Cell<Option<(RowsFn, *mut c_void)>> = const { Cell::new(None) };
    static NEXT_WINDOW_ID: Cell<u64> = const { Cell::new(1) };
    static CURRENT_WINDOW: Cell<u64> = const { Cell::new(0) };
    static WINDOWS: RefCell<HashMap<u64, AnyWindowHandle>> = RefCell::new(HashMap::new());
    static WINDOW_TAGS: RefCell<HashMap<u64, String>> = RefCell::new(HashMap::new());
    static WINDOW_STATE: RefCell<HashMap<u64, WindowState>> = RefCell::new(HashMap::new());
    static ROOTS: RefCell<HashMap<u64, u64>> = RefCell::new(HashMap::new());
    static QUEUE: RefCell<Vec<Action>> = const { RefCell::new(Vec::new()) };
    static FOCUS: RefCell<HashMap<(u64, String), FocusHandle>> = RefCell::new(HashMap::new());
    static CLOSE_VETO: RefCell<HashSet<u64>> = RefCell::new(HashSet::new());
    static SCROLL: RefCell<HashMap<(u64, String), ScrollHandle>> = RefCell::new(HashMap::new());
    static LIST_SCROLL: RefCell<HashMap<(u64, String), UniformListScrollHandle>> =
        RefCell::new(HashMap::new());
    static LIST_COUNT: RefCell<HashMap<(u64, String), usize>> = RefCell::new(HashMap::new());
    static FOCUSED_ID: RefCell<HashMap<u64, String>> = RefCell::new(HashMap::new());
    static EDITORS: RefCell<HashMap<(u64, String), Entity<TextInput>>> =
        RefCell::new(HashMap::new());
    static NODE_BOUNDS: RefCell<HashMap<(u64, String), Bounds<gpui::Pixels>>> =
        RefCell::new(HashMap::new());
    static DISPLAYS: RefCell<Vec<Value>> = RefCell::new(Vec::new());
    static PRIMARY_DISPLAY: RefCell<Value> = RefCell::new(Value::Null);
    static CLIPBOARD: RefCell<String> = const { RefCell::new(String::new()) };
}

/// Geometry needed to capture a native window on macOS.
#[cfg(target_os = "macos")]
#[derive(Clone, Copy)]
struct CaptureMetrics {
    window_number: i64,
    content_height: f64,
    content_origin_x: f64,
    titlebar_height: f64,
    scale: f64,
}

#[cfg(target_os = "macos")]
thread_local! {
    static WINDOW_CAPTURE: RefCell<HashMap<u64, CaptureMetrics>> =
        RefCell::new(HashMap::new());
}

/// Sets the window id that callbacks and events belong to, restoring it on drop.
struct WindowCtx(u64);

impl WindowCtx {
    fn enter(id: u64) -> Self {
        let previous = CURRENT_WINDOW.with(|cell| cell.replace(id));
        Self(previous)
    }
}

impl Drop for WindowCtx {
    fn drop(&mut self) {
        CURRENT_WINDOW.with(|cell| cell.set(self.0));
    }
}

fn current_window() -> u64 {
    CURRENT_WINDOW.with(|cell| cell.get())
}

fn allocate_window_id() -> u64 {
    let id = NEXT_WINDOW_ID.with(|cell| cell.get());
    NEXT_WINDOW_ID.with(|cell| cell.set(id + 1));
    id
}

fn window_id_for_handle(handle: AnyWindowHandle) -> Option<u64> {
    WINDOWS.with(|map| {
        map.borrow()
            .iter()
            .find(|(_, other)| **other == handle)
            .map(|(id, _)| *id)
    })
}

fn active_window_id(cx: &App) -> u64 {
    cx.active_window()
        .and_then(window_id_for_handle)
        .unwrap_or_else(current_window)
}

#[cfg(target_os = "macos")]
unsafe fn capture_metrics_from_ns_view(
    ns_view: *mut c_void,
    fallback_scale: f64,
) -> Option<CaptureMetrics> {
    if ns_view.is_null() {
        return None;
    }
    let view = &*(ns_view as *const objc2_app_kit::NSView);
    let window = view.window()?;
    let number = window.windowNumber();
    if number == 0 {
        return None;
    }
    let frame = window.frame();
    let content_rect = window.contentRectForFrameRect(frame);
    let scale = {
        let value = window.backingScaleFactor() as f64;
        if value > 0.0 {
            value
        } else if fallback_scale > 0.0 {
            fallback_scale
        } else {
            1.0
        }
    };
    let frame_height = frame.size.height;
    let content_height = content_rect.size.height;
    let content_origin_x = content_rect.origin.x - frame.origin.x;
    let content_top = content_rect.origin.y - frame.origin.y + content_height;
    let titlebar_height = (frame_height - content_top).max(0.0);
    Some(CaptureMetrics {
        window_number: number as i64,
        content_height,
        content_origin_x,
        titlebar_height,
        scale,
    })
}

#[cfg(target_os = "macos")]
fn refresh_capture_metrics(window_id: u64, window: &Window) {
    use raw_window_handle::RawWindowHandle;
    let Ok(handle) = raw_window_handle::HasWindowHandle::window_handle(&*window) else {
        return;
    };
    if let RawWindowHandle::AppKit(appkit) = handle.as_raw() {
        let scale = window.scale_factor() as f64;
        if let Some(metrics) =
            unsafe { capture_metrics_from_ns_view(appkit.ns_view.as_ptr(), scale) }
        {
            WINDOW_CAPTURE.with(|map| {
                map.borrow_mut().insert(window_id, metrics);
            });
        }
    }
}

#[cfg(not(target_os = "macos"))]
fn refresh_capture_metrics(_window_id: u64, _window: &Window) {}

/// A native prompt waiting for its turn. `Window::prompt` panics if a second
/// dialog is raised while one is up, so each window shows one at a time.
struct PendingPrompt {
    level: PromptLevel,
    message: String,
    detail: Option<String>,
    labels: Vec<String>,
    prompt_id: i64,
}

thread_local! {
    static PROMPTS: RefCell<HashMap<u64, VecDeque<PendingPrompt>>> = RefCell::new(HashMap::new());
    static PROMPT_ACTIVE: RefCell<HashSet<u64>> = RefCell::new(HashSet::new());
}

fn prompt_level(value: &Value) -> PromptLevel {
    match value.get("level").and_then(|v| v.as_str()) {
        Some("warning") => PromptLevel::Warning,
        Some("critical") => PromptLevel::Critical,
        _ => PromptLevel::Info,
    }
}

fn pending_prompt(value: &Value) -> PendingPrompt {
    let labels: Vec<String> = value
        .get("buttons")
        .and_then(|v| v.as_array())
        .map(|list| {
            list.iter()
                .filter_map(|v| v.as_str().map(|s| s.to_owned()))
                .collect()
        })
        .unwrap_or_else(|| vec!["OK".to_owned()]);
    PendingPrompt {
        level: prompt_level(value),
        message: value
            .get("message")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_owned(),
        detail: value
            .get("detail")
            .and_then(|v| v.as_str())
            .map(|s| s.to_owned()),
        labels,
        prompt_id: value.get("promptId").and_then(|v| v.as_i64()).unwrap_or(0),
    }
}

fn enqueue_prompt(window_id: u64, prompt: PendingPrompt) {
    PROMPTS.with(|prompts| {
        prompts
            .borrow_mut()
            .entry(window_id)
            .or_default()
            .push_back(prompt);
    });
}

fn show_next_prompt(window_id: u64, window: &mut Window, cx: &mut App) {
    if PROMPT_ACTIVE.with(|active| active.borrow().contains(&window_id)) {
        return;
    }
    let next = PROMPTS.with(|prompts| {
        prompts
            .borrow_mut()
            .get_mut(&window_id)
            .and_then(|queue| queue.pop_front())
    });
    let Some(prompt) = next else {
        return;
    };
    PROMPT_ACTIVE.with(|active| {
        active.borrow_mut().insert(window_id);
    });
    let buttons: Vec<PromptButton> = prompt
        .labels
        .iter()
        .map(|label| PromptButton::new(SharedString::from(label.clone())))
        .collect();
    let prompt_id = prompt.prompt_id;
    let receiver = window.prompt(
        prompt.level,
        &prompt.message,
        prompt.detail.as_deref(),
        &buttons,
        cx,
    );
    let task = window.spawn(cx, async move |cx| {
        let answer = receiver.await.map(|index| index as i64).unwrap_or(-1);
        let _ = cx.update(|window, cx| {
            dispatch_event(
                window_id,
                "",
                "prompt",
                json!({ "promptId": prompt_id, "answer": answer }),
            );
            PROMPT_ACTIVE.with(|active| {
                active.borrow_mut().remove(&window_id);
            });
            show_next_prompt(window_id, window, cx);
            request_root_notify(cx, window_id);
        });
    });
    std::mem::forget(task);
}

fn path_prompt_json(target: u64, request_id: i64, paths: Option<Vec<String>>) -> (String, Value) {
    let cancelled = paths.is_none();
    let list = paths.unwrap_or_default();
    (
        "paths".to_owned(),
        json!({
            "windowId": target,
            "requestId": request_id,
            "paths": list,
            "cancelled": cancelled,
        }),
    )
}

struct AnimClock {
    start: Instant,
    duration_ms: f32,
    easing: String,
    paused: bool,
    elapsed_at_pause: f32,
    phase: f32,
    state: String,
    generation: u64,
    running: bool,
}

thread_local! {
    static TICK_GEN: RefCell<HashMap<(u64, i64), u64>> = RefCell::new(HashMap::new());
    static DELAY_GEN: RefCell<HashMap<(u64, i64), u64>> = RefCell::new(HashMap::new());
    static ANIM_CLOCKS: RefCell<HashMap<(u64, i64), Rc<RefCell<AnimClock>>>> =
        RefCell::new(HashMap::new());
}

fn animation_generation() -> u64 {
    static COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
    COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed)
}

/// Eased value of `t` for a named easing.
fn easing_value(name: &str, t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    easing(name)(t)
}

/// The value dragged by `on_drag` and delivered to `on_drop`.
#[derive(Clone, Debug, PartialEq)]
struct DragPayload(Value);

/// The floating ghost painted under the cursor while dragging.
struct DragGhost {
    payload: DragPayload,
    position: gpui::Point<gpui::Pixels>,
    color: Hsla,
    label: String,
}

impl Render for DragGhost {
    fn render(&mut self, _window: &mut Window, _cx: &mut Context<Self>) -> impl IntoElement {
        let _ = &self.payload;
        let w = 132.0;
        let h = 44.0;
        div()
            .absolute()
            .pl(self.position.x - px(w / 2.0))
            .pt(self.position.y - px(h / 2.0))
            .child(
                div()
                    .w(px(w))
                    .h(px(h))
                    .flex()
                    .items_center()
                    .justify_center()
                    .rounded(px(10.0))
                    .bg(self.color.opacity(0.85))
                    .shadow_lg()
                    .text_size(px(13.0))
                    .text_color(rgb(0x0b0b0d))
                    .child(SharedString::from(self.label.clone())),
            )
    }
}

enum Action {
    OpenWindow(Value),
    SetTitle(u64, String),
    Minimize(u64),
    Activate(u64),
    Zoom(u64),
    StartWindowMove(u64),
    StartWindowResize(u64, i32),
    SetWindowEdited(u64, bool),
    Fullscreen(u64),
    SetFullscreen(u64, bool),
    SetMinimized(u64, bool),
    SetMaximized(u64, bool),
    Resize(u64, f32, f32),
    Close(u64),
    Quit,
    After(u64, u64, i64),
    SetMenus(Value),
    BindKeys(String),
    BindKeysScoped(String, String),
    Prompt(u64, Value),
    PromptForPaths(u64, Value),
    PromptForNewPath(u64, Value),
    Focus(u64, String),
    FocusNext(u64),
    FocusPrevious(u64),
    Blur(u64),
    ScrollTo(u64, String, f32, f32),
    ListScrollTo(u64, String, usize),
    EditorUndo(u64, String),
    EditorRedo(u64, String),
    Tick(u64, i64, f32, u64),
    TickStop(u64, i64),
    Delay(u64, i64, f32, u64),
    DelayCancel(u64, i64),
    AnimationStart(u64, i64, f32, String, u64),
    AnimationPause(u64, i64),
    AnimationResume(u64, i64),
    AnimationStop(u64, i64),
    ReadClipboard(u64),
    WriteClipboard(String),
}

fn bytes_len(ptr: *const u8) -> usize {
    // MoonBit object header: rc (i32), meta (i32); meta holds the byte length.
    unsafe { *((ptr as *const i32).offset(-1)) as usize }
}

fn bytes_string(ptr: *const u8) -> String {
    if ptr.is_null() {
        return String::new();
    }
    let len = bytes_len(ptr);
    let bytes = unsafe { slice::from_raw_parts(ptr, len) };
    String::from_utf8_lossy(bytes).into_owned()
}

fn make_mbt_bytes(text: &str) -> *mut u8 {
    let bytes = text.as_bytes();
    let ptr = unsafe { moonbit_make_bytes(bytes.len() as i32, 0) };
    unsafe { std::ptr::copy_nonoverlapping(bytes.as_ptr(), ptr, bytes.len()) };
    ptr
}

fn call_view(window_id: u64) -> String {
    VIEW.with(|slot| match slot.get() {
        Some((f, data)) => {
            let _guard = WindowCtx::enter(window_id);
            let ptr = f(data);
            if ptr.is_null() {
                return "{}".to_owned();
            }
            let text = bytes_string(ptr);
            unsafe { moonbit_decref(ptr as *mut c_void) };
            text
        }
        None => "{}".to_owned(),
    })
}

fn call_rows(window_id: u64, key: &str, start: usize, end: usize) -> String {
    ROWS.with(|slot| match slot.get() {
        Some((f, data)) => {
            let _guard = WindowCtx::enter(window_id);
            let key_ptr = make_mbt_bytes(key);
            let ptr = f(data, window_id as i64, key_ptr, start as i32, end as i32);
            unsafe { moonbit_decref(key_ptr as *mut c_void) };
            if ptr.is_null() {
                return "[]".to_owned();
            }
            let text = bytes_string(ptr);
            unsafe { moonbit_decref(ptr as *mut c_void) };
            text
        }
        None => "[]".to_owned(),
    })
}

fn dispatch(json_text: &str) {
    let window_id = current_window();
    EVENT.with(|slot| {
        if let Some((f, data)) = slot.get() {
            let _guard = WindowCtx::enter(window_id);
            let ptr = make_mbt_bytes(json_text);
            f(data, ptr);
        }
    });
}

fn request_root_notify(cx: &mut App, _window_id: u64) {
    // One MoonBit App object backs every window, so shared state changed by an
    // event in one window must repaint the others too.
    let roots: Vec<u64> = ROOTS.with(|map| map.borrow().values().copied().collect());
    for id in roots {
        cx.notify(EntityId::from(id));
    }
}

fn display_json(display: &Rc<dyn gpui::PlatformDisplay>) -> Value {
    let bounds = display.bounds();
    json!({
        "id": u64::from(display.id()),
        "x": f32::from(bounds.origin.x),
        "y": f32::from(bounds.origin.y),
        "w": f32::from(bounds.size.width),
        "h": f32::from(bounds.size.height),
    })
}

fn refresh_displays(cx: &App) {
    let displays: Vec<Value> = cx.displays().iter().map(display_json).collect();
    DISPLAYS.with(|slot| {
        *slot.borrow_mut() = displays;
    });
    let primary = cx
        .primary_display()
        .map(|display| display_json(&display))
        .unwrap_or(Value::Null);
    PRIMARY_DISPLAY.with(|slot| {
        *slot.borrow_mut() = primary;
    });
}

fn color(value: &Value) -> Option<Hsla> {
    let text = value.as_str()?;
    let named = match text.to_ascii_lowercase().as_str() {
        "transparent" => Some(rgba(0x00000000)),
        "white" => Some(rgb(0xffffff)),
        "black" => Some(rgb(0x000000)),
        "red" => Some(rgb(0xff0000)),
        "green" => Some(rgb(0x008000)),
        "blue" => Some(rgb(0x0000ff)),
        "gray" | "grey" => Some(rgb(0x808080)),
        "yellow" => Some(rgb(0xffff00)),
        "orange" => Some(rgb(0xffa500)),
        "purple" => Some(rgb(0x800080)),
        "pink" => Some(rgb(0xffc0cb)),
        "teal" => Some(rgb(0x008080)),
        "cyan" => Some(rgb(0x00ffff)),
        _ => None,
    };
    if let Some(color) = named {
        return Some(color.into());
    }
    let hex = text.trim_start_matches('#');
    let expanded;
    let hex = match hex.len() {
        3 | 4 => {
            let mut buf = String::with_capacity(hex.len() * 2);
            for ch in hex.chars() {
                buf.push(ch);
                buf.push(ch);
            }
            expanded = buf;
            expanded.as_str()
        }
        6 | 8 => hex,
        _ => return None,
    };
    let number = u32::from_str_radix(hex, 16).ok()?;
    if hex.len() == 8 {
        Some(rgba(number).into())
    } else {
        Some(rgb(number).into())
    }
}

/// A box-shadow preset, shared by `apply_style` and `refine_style`.
fn shadow_value(name: &str) -> Option<Vec<gpui::BoxShadow>> {
    let (blur, offset_y, alpha) = match name {
        "sm" => (2.0, 1.0, 0x33),
        "md" => (6.0, 2.0, 0x33),
        "lg" => (12.0, 6.0, 0x30),
        "xl" => (20.0, 10.0, 0x2e),
        _ => return None,
    };
    Some(vec![gpui::BoxShadow {
        color: rgba(alpha as u32).into(),
        offset: point(px(0.0), px(offset_y)),
        blur_radius: px(blur),
        spread_radius: px(0.0),
        inset: false,
    }])
}

/// Applies the supported subset of a style object to a refinement. Every
/// property here can be unset, so hover/active/focus refinements restore the
/// base style when they stop matching.
/// Builds a [`gpui::StyleRefinement`] from the JSON style map shared by
/// base styles and `hover`/`active`/`focus` refinements. Both paths use this
/// one function so they can never drift apart.
fn style_refinement_from(s: &serde_json::Map<String, Value>) -> gpui::StyleRefinement {
    let mut r = gpui::StyleRefinement::default();

    //
    // Layout.
    if let Some(v) = s.get("display").and_then(|v| v.as_str()) {
        r.display = Some(match v {
            "grid" => gpui::Display::Grid,
            "block" => gpui::Display::Block,
            "none" => gpui::Display::None,
            _ => gpui::Display::Flex,
        });
    }
    if let Some(v) = s.get("visibility").and_then(|v| v.as_str()) {
        r.visibility = Some(match v {
            "hidden" => gpui::Visibility::Hidden,
            _ => gpui::Visibility::Visible,
        });
    }
    if let Some(v) = s.get("flexDirection").and_then(|v| v.as_str()) {
        r.flex_direction = Some(match v {
            "row" => gpui::FlexDirection::Row,
            "row-reverse" => gpui::FlexDirection::RowReverse,
            "column-reverse" => gpui::FlexDirection::ColumnReverse,
            _ => gpui::FlexDirection::Column,
        });
    }
    if let Some(v) = s.get("flexWrap").and_then(|v| v.as_str()) {
        r.flex_wrap = Some(match v {
            "wrap" => gpui::FlexWrap::Wrap,
            "wrap-reverse" => gpui::FlexWrap::WrapReverse,
            _ => gpui::FlexWrap::NoWrap,
        });
    }
    let parse_align_items = |v: &str| -> Option<gpui::AlignItems> {
        match v {
            "center" => Some(gpui::AlignItems::Center),
            "start" => Some(gpui::AlignItems::Start),
            "end" => Some(gpui::AlignItems::End),
            "stretch" => Some(gpui::AlignItems::Stretch),
            "baseline" => Some(gpui::AlignItems::Baseline),
            "flex-start" => Some(gpui::AlignItems::FlexStart),
            "flex-end" => Some(gpui::AlignItems::FlexEnd),
            _ => None,
        }
    };
    if let Some(v) = s.get("alignItems").and_then(|v| v.as_str()).and_then(parse_align_items) {
        r.align_items = Some(v);
    }
    if let Some(v) = s.get("alignSelf").and_then(|v| v.as_str()).and_then(parse_align_items) {
        r.align_self = Some(v);
    }
    let parse_align_content = |v: &str| -> Option<gpui::AlignContent> {
        match v {
            "center" => Some(gpui::AlignContent::Center),
            "start" => Some(gpui::AlignContent::Start),
            "end" => Some(gpui::AlignContent::End),
            "flex-start" => Some(gpui::AlignContent::FlexStart),
            "flex-end" => Some(gpui::AlignContent::FlexEnd),
            "stretch" => Some(gpui::AlignContent::Stretch),
            "between" | "space-between" => Some(gpui::AlignContent::SpaceBetween),
            "around" | "space-around" => Some(gpui::AlignContent::SpaceAround),
            "evenly" | "space-evenly" => Some(gpui::AlignContent::SpaceEvenly),
            _ => None,
        }
    };
    if let Some(v) = s.get("alignContent").and_then(|v| v.as_str()).and_then(parse_align_content) {
        r.align_content = Some(v);
    }
    if let Some(v) = s.get("justifyContent").and_then(|v| v.as_str()).and_then(parse_align_content) {
        r.justify_content = Some(v);
    }
    if let Some(v) = s.get("position").and_then(|v| v.as_str()) {
        r.position = Some(match v {
            "absolute" => gpui::Position::Absolute,
            _ => gpui::Position::Relative,
        });
    }
    if let Some(v) = s.get("width").and_then(length) {
        r.size.width = Some(v);
    }
    if let Some(v) = s.get("height").and_then(length) {
        r.size.height = Some(v);
    }
    if let Some(v) = s.get("minWidth").and_then(length) {
        r.min_size.width = Some(v);
    }
    if let Some(v) = s.get("minHeight").and_then(length) {
        r.min_size.height = Some(v);
    }
    if let Some(v) = s.get("maxWidth").and_then(length) {
        r.max_size.width = Some(v);
    }
    if let Some(v) = s.get("maxHeight").and_then(length) {
        r.max_size.height = Some(v);
    }
    if let Some(v) = s.get("aspectRatio").and_then(number) {
        r.aspect_ratio = Some(v);
    }
    if let Some(v) = s.get("flexGrow").and_then(number) {
        r.flex_grow = Some(v);
    }
    if let Some(v) = s.get("flexShrink").and_then(number) {
        r.flex_shrink = Some(v);
    }
    if let Some(v) = s.get("flexBasis").and_then(length) {
        r.flex_basis = Some(v);
    }

    //
    // Grid.
    let has_col_span = s.get("colSpan").is_some();
    let has_row_span = s.get("rowSpan").is_some();
    let has_col_start = s.get("colStart").is_some();
    let has_row_start = s.get("rowStart").is_some();
    if let Some(v) = s.get("gridCols").and_then(|v| v.as_u64()) {
        r.grid_cols = Some(GridTemplate {
            repeat: v as u16,
            min_size: GridTemplateMinSize::Zero,
        });
    }
    if let Some(v) = s.get("gridRows").and_then(|v| v.as_u64()) {
        r.grid_rows = Some(GridTemplate {
            repeat: v as u16,
            min_size: GridTemplateMinSize::Zero,
        });
    }
    if r.grid_cols.is_some() || r.grid_rows.is_some() {
        // Match the old apply-path behavior: declaring grid tracks enables grid.
        if r.display.is_none() {
            r.display = Some(gpui::Display::Grid);
        }
    }
    if has_col_span || has_row_span || has_col_start || has_row_start {
        let mut location = r.grid_location.clone().unwrap_or(GridLocation {
            row: GridPlacement::Auto..GridPlacement::Auto,
            column: GridPlacement::Auto..GridPlacement::Auto,
        });
        if has_col_span {
            location.column.end =
                GridPlacement::Span(s.get("colSpan").and_then(|v| v.as_u64()).unwrap_or(1) as u16);
        }
        if has_row_span {
            location.row.end =
                GridPlacement::Span(s.get("rowSpan").and_then(|v| v.as_u64()).unwrap_or(1) as u16);
        }
        if has_col_start {
            if let Some(v) = s.get("colStart").and_then(|v| v.as_i64()) {
                location.column.start = GridPlacement::Line(v as i16);
            }
        }
        if has_row_start {
            if let Some(v) = s.get("rowStart").and_then(|v| v.as_i64()) {
                location.row.start = GridPlacement::Line(v as i16);
            }
        }
        r.grid_location = Some(location);
        // Placing an item into an implicit grid needs `display: grid`.
        if r.display.is_none() {
            r.display = Some(gpui::Display::Grid);
        }
    }

    //
    // Spacing.
    if let Some(v) = s.get("gap").and_then(definite) {
        r.gap.width = Some(v);
        r.gap.height = Some(v);
    }
    if let Some(v) = s.get("rowGap").and_then(definite) {
        r.gap.height = Some(v);
    }
    if let Some(v) = s.get("columnGap").and_then(definite) {
        r.gap.width = Some(v);
    }
    if s.keys().any(|k| k.starts_with("padding")) {
        let base = s.get("padding").and_then(definite);
        let x = s.get("paddingX").and_then(definite).or(base);
        let y = s.get("paddingY").and_then(definite).or(base);
        r.padding = gpui::EdgesRefinement {
            top: Some(s.get("paddingTop").and_then(definite).or(y).unwrap_or_default()),
            right: Some(s.get("paddingRight").and_then(definite).or(x).unwrap_or_default()),
            bottom: Some(s.get("paddingBottom").and_then(definite).or(y).unwrap_or_default()),
            left: Some(s.get("paddingLeft").and_then(definite).or(x).unwrap_or_default()),
        };
    }
    if s.keys().any(|k| k.starts_with("margin")) {
        let base = s.get("margin").and_then(length);
        let x = s.get("marginX").and_then(length).or(base);
        let y = s.get("marginY").and_then(length).or(base);
        r.margin = gpui::EdgesRefinement {
            top: Some(s.get("marginTop").and_then(length).or(y).unwrap_or_default()),
            right: Some(s.get("marginRight").and_then(length).or(x).unwrap_or_default()),
            bottom: Some(s.get("marginBottom").and_then(length).or(y).unwrap_or_default()),
            left: Some(s.get("marginLeft").and_then(length).or(x).unwrap_or_default()),
        };
    }
    for (key, side) in [
        ("top", 0usize),
        ("right", 1),
        ("bottom", 2),
        ("left", 3),
    ] {
        if let Some(v) = s.get(key).and_then(length) {
            match side {
                0 => r.inset.top = Some(v),
                1 => r.inset.right = Some(v),
                2 => r.inset.bottom = Some(v),
                _ => r.inset.left = Some(v),
            }
        }
    }

    //
    // Paint.
    if let Some(c) = s.get("backgroundColor").and_then(color) {
        r.background = Some(c.into());
    }
    if let Some(gradient) = s.get("backgroundGradient") {
        if let Some(fill) = gradient_fill(gradient) {
            r.background = Some(fill.into());
        }
    }
    if let Some(pattern) = s.get("patternSlash").and_then(|v| v.as_object()) {
        let pattern_color = pattern
            .get("color")
            .and_then(color)
            .unwrap_or_else(|| rgb(0xffffff).into());
        let pattern_width = pattern.get("width").and_then(number).unwrap_or(1.0);
        let interval = pattern.get("interval").and_then(number).unwrap_or(6.0);
        r.background = Some(pattern_slash(pattern_color, pattern_width, interval).into());
    }
    if let Some(c) = s.get("color").and_then(color) {
        r.text.color = Some(c);
    }
    if let Some(c) = s.get("textBackground").and_then(color) {
        r.text.background_color = Some(c);
    }
    if let Some(c) = s.get("borderColor").and_then(color) {
        r.border_color = Some(c);
    }
    if let Some(w) = s.get("borderWidth").and_then(number) {
        let width = px(w).into();
        r.border_widths = gpui::EdgesRefinement {
            top: Some(width),
            right: Some(width),
            bottom: Some(width),
            left: Some(width),
        };
    }
    {
        let side_keys = ["borderTopWidth", "borderRightWidth", "borderBottomWidth", "borderLeftWidth"];
        if side_keys.iter().any(|k| s.contains_key(*k)) {
            let base = s.get("borderWidth").and_then(number).unwrap_or(0.0);
            let side = |key: &str| -> gpui::AbsoluteLength {
                px(s.get(key).and_then(number).unwrap_or(base)).into()
            };
            r.border_widths = gpui::EdgesRefinement {
                top: Some(side("borderTopWidth")),
                right: Some(side("borderRightWidth")),
                bottom: Some(side("borderBottomWidth")),
                left: Some(side("borderLeftWidth")),
            };
        }
    }
    if let Some(v) = s.get("borderStyle").and_then(|v| v.as_str()) {
        r.border_style = Some(if v == "dashed" {
            gpui::BorderStyle::Dashed
        } else {
            gpui::BorderStyle::Solid
        });
    }
    if let Some(radius) = s.get("borderRadius").and_then(|v| v.as_f64()) {
        let radius = px(radius as f32).into();
        r.corner_radii = gpui::CornersRefinement {
            top_left: Some(radius),
            top_right: Some(radius),
            bottom_right: Some(radius),
            bottom_left: Some(radius),
        };
    }
    {
        let corner_keys = [
            "borderTopLeftRadius",
            "borderTopRightRadius",
            "borderBottomRightRadius",
            "borderBottomLeftRadius",
        ];
        if corner_keys.iter().any(|key| s.contains_key(*key)) {
            let base = s.get("borderRadius").and_then(number).unwrap_or(0.0);
            let corner = |key: &str| -> gpui::AbsoluteLength {
                px(s.get(key).and_then(number).unwrap_or(base)).into()
            };
            r.corner_radii = gpui::CornersRefinement {
                top_left: Some(corner("borderTopLeftRadius")),
                top_right: Some(corner("borderTopRightRadius")),
                bottom_right: Some(corner("borderBottomRightRadius")),
                bottom_left: Some(corner("borderBottomLeftRadius")),
            };
        }
    }
    if let Some(v) = s.get("shadow").and_then(|v| v.as_str()) {
        r.box_shadow = shadow_value(v);
    }
    if let Some(o) = s.get("opacity").and_then(number) {
        r.opacity = Some(o);
    }
    if let Some(v) = s.get("scrollbarWidth").and_then(number) {
        r.scrollbar_width = Some(px(v).into());
    }
    if let Some(v) = s.get("allowConcurrentScroll").and_then(|v| v.as_bool()) {
        r.allow_concurrent_scroll = Some(v);
    }
    if let Some(v) = s.get("restrictScrollToAxis").and_then(|v| v.as_bool()) {
        r.restrict_scroll_to_axis = Some(v);
    }
    let parse_overflow = |v: &str| match v {
        "hidden" => Some(gpui::Overflow::Hidden),
        "clip" => Some(gpui::Overflow::Clip),
        "scroll" => Some(gpui::Overflow::Scroll),
        "visible" => Some(gpui::Overflow::Visible),
        _ => None,
    };
    if let Some(v) = s.get("overflow").and_then(|v| v.as_str()).and_then(parse_overflow) {
        r.overflow.x = Some(v);
        r.overflow.y = Some(v);
    }
    if let Some(v) = s.get("overflowX").and_then(|v| v.as_str()).and_then(parse_overflow) {
        r.overflow.x = Some(v);
    }
    if let Some(v) = s.get("overflowY").and_then(|v| v.as_str()).and_then(parse_overflow) {
        r.overflow.y = Some(v);
    }
    if let Some(v) = s.get("cursor").and_then(|v| v.as_str()) {
        r.mouse_cursor = Some(cursor_style(v));
    }

    //
    // Text.
    if let Some(v) = s.get("fontSize").and_then(number) {
        let size = px(v);
        r.text.font_size = Some(size.into());
        if !s.contains_key("lineHeight") {
            r.text.line_height = Some(px(v * 1.3).into());
        }
    }
    if let Some(v) = s.get("lineHeight").and_then(number) {
        r.text.line_height = Some(px(v).into());
    }
    if let Some(v) = s.get("fontWeight").and_then(weight) {
        r.text.font_weight = Some(v);
    }
    if let Some(v) = s.get("fontFamily").and_then(|v| v.as_str()) {
        r.text.font_family = Some(SharedString::from(v.to_owned()));
    }
    if s.get("italic").and_then(|v| v.as_bool()) == Some(true) {
        r.text.font_style = Some(FontStyle::Italic);
    }
    if s.get("underline").and_then(|v| v.as_bool()) == Some(true) {
        r.text.underline = Some(UnderlineStyle::default());
    }
    if s.get("strikethrough").and_then(|v| v.as_bool()) == Some(true) {
        r.text.strikethrough = Some(StrikethroughStyle::default());
    }
    if let Some(v) = s.get("whiteSpace").and_then(|v| v.as_str()) {
        r.text.white_space = Some(if v == "nowrap" {
            gpui::WhiteSpace::Nowrap
        } else {
            gpui::WhiteSpace::Normal
        });
    }
    if let Some(v) = s.get("lineClamp").and_then(|v| v.as_u64()) {
        r.text.line_clamp = Some(v as usize);
    }
    if s.get("disableLigatures").and_then(|v| v.as_bool()) == Some(true) {
        r.text.font_features = Some(gpui::FontFeatures::disable_ligatures());
    }
    match s.get("textAlign").and_then(|v| v.as_str()) {
        Some("center") => r.text.text_align = Some(gpui::TextAlign::Center),
        Some("right") => r.text.text_align = Some(gpui::TextAlign::Right),
        Some("left") => r.text.text_align = Some(gpui::TextAlign::Left),
        _ => {}
    }
    if s.get("textEllipsis").and_then(|v| v.as_bool()) == Some(true) {
        r.text.text_overflow = Some(TextOverflow::Truncate("…".into()));
    }
    if let Some(v) = s.get("textOverflow").and_then(|v| v.as_str()) {
        r.text.text_overflow = match v {
            "truncate" => Some(TextOverflow::Truncate("…".into())),
            "start" => Some(TextOverflow::TruncateStart("…".into())),
            "middle" => Some(TextOverflow::TruncateMiddle("…".into())),
            _ => r.text.text_overflow.take(),
        };
    }
    if s.contains_key("underlineColor") || s.contains_key("underlineThickness") || s.contains_key("underlineWavy") {
        let mut underline = r.text.underline.take().unwrap_or_default();
        if let Some(c) = s.get("underlineColor").and_then(color) {
            underline.color = Some(c);
        }
        if let Some(t) = s.get("underlineThickness").and_then(number) {
            underline.thickness = px(t);
        }
        if s.get("underlineWavy").and_then(|v| v.as_bool()) == Some(true) {
            underline.wavy = true;
        }
        r.text.underline = Some(underline);
    }
    if s.contains_key("strikethroughColor") || s.contains_key("strikethroughThickness") {
        let mut strike = r.text.strikethrough.take().unwrap_or_default();
        if let Some(c) = s.get("strikethroughColor").and_then(color) {
            strike.color = Some(c);
        }
        if let Some(t) = s.get("strikethroughThickness").and_then(number) {
            strike.thickness = px(t);
        }
        r.text.strikethrough = Some(strike);
    }

    r
}

/// Builds a linear-gradient fill from a `backgroundGradient` style object.
fn gradient_fill(gradient: &Value) -> Option<gpui::Background> {
    let g = gradient.as_object()?;
    let angle = g.get("angle").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
    let mut stops: Vec<(Hsla, f32)> = Vec::new();
    if let Some(list) = g.get("stops").and_then(|v| v.as_array()) {
        for stop in list {
            let c = stop.get("color").and_then(color).unwrap_or_else(|| rgb(0xffffff).into());
            let p = stop.get("position").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
            stops.push((c, p));
        }
    }
    if stops.len() < 2 {
        let from = g.get("from").and_then(color).unwrap_or_else(|| rgb(0xffffff).into());
        let to = g.get("to").and_then(color).unwrap_or_else(|| rgb(0x000000).into());
        let from_p = g.get("fromPosition").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
        let to_p = g.get("toPosition").and_then(|v| v.as_f64()).unwrap_or(1.0) as f32;
        stops = vec![(from, from_p), (to, to_p)];
    }
    let first = stops.first().copied().unwrap_or((rgb(0xffffff).into(), 0.0));
    let last = stops.last().copied().unwrap_or((rgb(0x000000).into(), 1.0));
    let mut background = gpui::linear_gradient(
        angle,
        gpui::linear_color_stop(first.0, first.1),
        gpui::linear_color_stop(last.0, last.1),
    );
    if g.get("colorSpace").and_then(|v| v.as_str()) == Some("oklab") {
        background = background.color_space(ColorSpace::Oklab);
    }
    Some(background)
}


fn object_fit_of(node: &Value) -> Option<gpui::ObjectFit> {
    let style = node.get("style")?;
    let v = style.get("objectFit").and_then(|v| v.as_str())?;
    match v {
        "fill" => Some(gpui::ObjectFit::Fill),
        "contain" => Some(gpui::ObjectFit::Contain),
        "cover" => Some(gpui::ObjectFit::Cover),
        "scale-down" | "scaleDown" => Some(gpui::ObjectFit::ScaleDown),
        "none" => Some(gpui::ObjectFit::None),
        _ => None,
    }
}

fn styled_img_from_node(image: gpui::Img, node: &Value) -> gpui::Img {
    use gpui::StyledImage;
    let mut image = image;
    if let Some(fit) = object_fit_of(node) {
        image = image.object_fit(fit);
    }
    let gray = node
        .get("style")
        .and_then(|s| s.get("grayscale"))
        .and_then(|v| v.as_bool())
        .unwrap_or(false);
    if gray {
        image = image.grayscale(true);
    }
    image
}

fn refine_style(mut style: gpui::StyleRefinement, value: &Value) -> gpui::StyleRefinement {
    if let Some(object) = value.as_object() {
        style.refine(&style_refinement_from(object));
    }
    style
}


fn length(value: &Value) -> Option<Length> {
    match value {
        Value::Number(n) => Some(px(n.as_f64()? as f32).into()),
        Value::String(s) => {
            if s == "auto" {
                Some(Length::Auto)
            } else if let Some(rest) = s.strip_suffix('%') {
                Some(relative(rest.parse::<f32>().ok()? / 100.0).into())
            } else if let Some(rest) = s.strip_suffix("px") {
                Some(px(rest.parse::<f32>().ok()?).into())
            } else {
                None
            }
        }
        _ => None,
    }
}

fn definite(value: &Value) -> Option<gpui::DefiniteLength> {
    match value {
        Value::Number(n) => Some(px(n.as_f64()? as f32).into()),
        Value::String(s) => {
            if let Some(rest) = s.strip_suffix('%') {
                Some(relative(rest.parse::<f32>().ok()? / 100.0))
            } else if let Some(rest) = s.strip_suffix("px") {
                Some(px(rest.parse::<f32>().ok()?).into())
            } else {
                None
            }
        }
        _ => None,
    }
}

fn number(value: &Value) -> Option<f32> {
    value.as_f64().map(|n| n as f32)
}

fn weight(value: &Value) -> Option<FontWeight> {
    number(value).map(FontWeight)
}

fn cursor_style(name: &str) -> CursorStyle {
    match name {
        "pointer" => CursorStyle::PointingHand,
        "text" => CursorStyle::IBeam,
        "crosshair" => CursorStyle::Crosshair,
        "grab" => CursorStyle::OpenHand,
        "grabbing" => CursorStyle::ClosedHand,
        "move" => CursorStyle::OpenHand,
        "not-allowed" => CursorStyle::OperationNotAllowed,
        "ew-resize" => CursorStyle::ResizeLeftRight,
        "ns-resize" => CursorStyle::ResizeUpDown,
        "col-resize" => CursorStyle::ResizeColumn,
        "row-resize" => CursorStyle::ResizeRow,
        "default" => CursorStyle::Arrow,
        // gpui 0.3 removed CursorStyle::None; there is no hidden-cursor value.
        "none" => CursorStyle::Arrow,
        _ => CursorStyle::Arrow,
    }
}

fn easing(name: &str) -> Rc<dyn Fn(f32) -> f32> {
    match name {
        "easeIn" | "ease-in" => Rc::new(|t: f32| t * t),
        "easeOut" | "ease-out" => Rc::new(|t: f32| 1.0 - (1.0 - t) * (1.0 - t)),
        "easeInOut" | "ease-in-out" => Rc::new(|t: f32| {
            if t < 0.5 {
                2.0 * t * t
            } else {
                1.0 - (-2.0 * t + 2.0) * (-2.0 * t + 2.0) / 2.0
            }
        }),
        _ => Rc::new(|t: f32| t),
    }
}

fn apply_style<T>(mut el: T, style: &Value, focused: bool) -> T
where
    T: Styled + InteractiveElement + StatefulInteractiveElement,
{
    let s = match style.as_object() {
        Some(s) => s,
        None => return el,
    };
    let refinement = style_refinement_from(s);
    gpui::Refineable::refine(el.style(), &refinement);

    if focused {
        if let Some(c) = s.get("focusRingColor").and_then(color) {
            let w = s.get("focusRingWidth").and_then(number).unwrap_or(2.0);
            el = el.border(px(w)).border_color(c);
        }
    }
    let hover_bg = s.get("hoverBackground").and_then(color);
    let hover_color = s.get("hoverColor").and_then(color);
    let hover_style = s.get("hoverStyle").cloned();
    if hover_bg.is_some() || hover_color.is_some() || hover_style.is_some() {
        el = el.hover(move |mut style| {
            if let Some(c) = hover_bg {
                style = style.bg(c);
            }
            if let Some(c) = hover_color {
                style = style.text_color(c);
            }
            if let Some(ref hover_style) = hover_style {
                style = refine_style(style, hover_style);
            }
            style
        });
    }
    let active_bg = s.get("activeBackground").and_then(color);
    let active_style = s.get("activeStyle").cloned();
    if active_bg.is_some() || active_style.is_some() {
        el = el.active(move |mut style| {
            if let Some(c) = active_bg {
                style = style.bg(c);
            }
            if let Some(ref active_style) = active_style {
                style = refine_style(style, active_style);
            }
            style
        });
    }
    if let Some(focus_visible) = s.get("focusVisibleStyle") {
        let focus_visible = focus_visible.clone();
        el = el.focus_visible(move |style| refine_style(style, &focus_visible));
    }
    if focused {
        if let Some(focus_style) = s.get("focusStyle") {
            let current = el.style().clone();
            *el.style() = refine_style(current, focus_style);
        }
    }
    el
}


fn modifier_json(modifiers: &gpui::Modifiers) -> Value {
    json!({
        "shift": modifiers.shift,
        "ctrl": modifiers.control,
        "alt": modifiers.alt,
        "cmd": modifiers.platform,
    })
}

fn button_number(button: MouseButton) -> i32 {
    match button {
        MouseButton::Left => 0,
        MouseButton::Middle => 1,
        MouseButton::Right => 2,
        MouseButton::Navigate(_) => 0,
    }
}

fn dispatch_event(window_id: u64, id: &str, kind: &str, detail: Value) {
    let mut event = detail;
    if let Value::Object(map) = &mut event {
        map.insert("id".to_owned(), json!(id));
        map.insert("type".to_owned(), json!(kind));
        map.insert("windowId".to_owned(), json!(window_id));
    }
    let _guard = WindowCtx::enter(window_id);
    dispatch(&event.to_string());
}

fn focus_handle_for(window_id: u64, id: &str, cx: &mut App) -> FocusHandle {
    let key = (window_id, id.to_owned());
    let existing = FOCUS.with(|map| map.borrow().get(&key).cloned());
    if let Some(handle) = existing {
        return handle;
    }
    let handle = cx.focus_handle();
    FOCUS.with(|map| {
        map.borrow_mut().insert(key, handle.clone());
    });
    handle
}

fn scroll_handle_for(window_id: u64, id: &str) -> ScrollHandle {
    let key = (window_id, id.to_owned());
    let existing = SCROLL.with(|map| map.borrow().get(&key).cloned());
    if let Some(handle) = existing {
        return handle;
    }
    let handle = ScrollHandle::new();
    SCROLL.with(|map| {
        map.borrow_mut().insert(key, handle.clone());
    });
    handle
}

/// The measured height of one uniform-list row. `last_item_size.contents`
/// holds the whole list's content height, so divide it by the row count.
fn list_row_height(state: &UniformListScrollState, count: usize) -> f32 {
    if count > 0 {
        if let Some(size) = state.last_item_size {
            let height = f32::from(size.contents.height) / count as f32;
            if height > 0.0 {
                return height;
            }
        }
    }
    28.0
}

fn list_scroll_handle_for(window_id: u64, id: &str) -> UniformListScrollHandle {
    let key = (window_id, id.to_owned());
    let existing = LIST_SCROLL.with(|map| map.borrow().get(&key).cloned());
    if let Some(handle) = existing {
        return handle;
    }
    let handle = UniformListScrollHandle::new();
    LIST_SCROLL.with(|map| {
        map.borrow_mut().insert(key, handle.clone());
    });
    handle
}

fn apply_svg_style(mut el: gpui::Svg, style: &Value) -> gpui::Svg {
    if let Some(s) = style.as_object() {
        if let Some(v) = s.get("width").and_then(length) {
            el = el.w(v);
        }
        if let Some(v) = s.get("height").and_then(length) {
            el = el.h(v);
        }
        if let Some(c) = s.get("color").and_then(color) {
            el = el.text_color(c);
        }
        if let Some(v) = s.get("opacity").and_then(number) {
            el = el.opacity(v);
        }
    }
    el
}


fn animation_spec(node: &Value) -> Option<&Value> {
    // Preferred location: inside the style object (where MoonBit emits it).
    // Fall back to the top level for forwards compatibility.
    node.get("style")
        .and_then(|style| style.get("animation"))
        .or_else(|| node.get("animation"))
}

fn animation_of(node: &Value) -> Option<Animation> {
    let spec = animation_spec(node)?.as_object()?;
    let duration_ms = spec.get("durationMs").and_then(|v| v.as_f64()).unwrap_or(600.0);
    let pulse = spec.get("pulse").and_then(|v| v.as_bool()).unwrap_or(false);
    let ease = spec.get("easing").and_then(|v| v.as_str()).unwrap_or("linear");
    Some(Animation {
        duration: Duration::from_millis(duration_ms.max(1.0) as u64),
        oneshot: !pulse,
        synced: false,
        easing: easing(ease),
        max_fps: None,
        steps: None,
    })
}

fn animation_bounds(node: &Value) -> (f32, f32) {
    let spec = animation_spec(node).and_then(|v| v.as_object());
    match spec {
        Some(spec) => (
            spec.get("fromOpacity").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32,
            spec.get("toOpacity").and_then(|v| v.as_f64()).unwrap_or(1.0) as f32,
        ),
        None => (0.0, 1.0),
    }
}

fn animation_is_pulse(node: &Value) -> bool {
    animation_spec(node)
        .and_then(|v| v.as_object())
        .and_then(|spec| spec.get("pulse"))
        .and_then(|v| v.as_bool())
        .unwrap_or(false)
}

fn apply_path_commands(
    builder: &mut gpui::PathBuilder,
    commands: &[Value],
    origin_x: f32,
    origin_y: f32,
    width: f32,
    height: f32,
) {
    let number_at = |command: &Value, index: usize| -> f32 {
        command
            .get(index)
            .and_then(|value| value.as_f64())
            .unwrap_or(0.0) as f32
    };
    let point_at = |command: &Value, index: usize| -> gpui::Point<gpui::Pixels> {
        point(
            px(origin_x + width * number_at(command, index)),
            px(origin_y + height * number_at(command, index + 1)),
        )
    };
    for command in commands {
        let Some(list) = command.as_array() else {
            continue;
        };
        match list.first().and_then(|value| value.as_str()).unwrap_or("") {
            "move" => builder.move_to(point_at(command, 1)),
            "line" => builder.line_to(point_at(command, 1)),
            "quad" => {
                builder.curve_to(point_at(command, 3), point_at(command, 1));
            }
            "cubic" => {
                builder.cubic_bezier_to(
                    point_at(command, 5),
                    point_at(command, 1),
                    point_at(command, 3),
                );
            }
            "arc" => {
                let radii = point(
                    px(width * number_at(command, 1)),
                    px(height * number_at(command, 2)),
                );
                let rotation = px(number_at(command, 3));
                let large = command
                    .get(4)
                    .and_then(|value| value.as_bool())
                    .unwrap_or(false);
                let sweep = command
                    .get(5)
                    .and_then(|value| value.as_bool())
                    .unwrap_or(false);
                builder.arc_to(radii, rotation, large, sweep, point_at(command, 6));
            }
            "close" => builder.close(),
            _ => {}
        }
    }
}

fn build_node(
    node: &Value,
    window_id: u64,
    inputs: &HashMap<String, Entity<TextInput>>,
    window: &mut Window,
    cx: &mut App,
    focused_now: &mut Option<String>,
) -> AnyElement {
    match node.get("kind").and_then(|v| v.as_str()).unwrap_or("element") {
        "input" | "editor" => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("");
            match inputs.get(id) {
                Some(entity) => {
                    let handle = entity.read(cx).focus.clone();
                    if handle.is_focused(window) {
                        *focused_now = Some(id.to_string());
                    }
                    FOCUS.with(|map| {
                        map.borrow_mut().insert((window_id, id.to_string()), handle);
                    });
                    entity.clone().into_any_element()
                }
                None => div().into_any_element(),
            }
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("img") => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let src = node.get("data").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(id.into()))
                .flex_col()
                .overflow_hidden();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style, false);
            }
            el.child(styled_img_from_node(img(src), node).size_full())
                .into_any_element()
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("img_request") => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let src = node.get("data").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let children: Vec<&Value> = node
                .get("children")
                .and_then(|v| v.as_array())
                .map(|list| list.iter().collect())
                .unwrap_or_default();
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(format!("{}|{}", window_id, id).into()))
                .flex_col()
                .items_center()
                .justify_center()
                .overflow_hidden();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style, false);
            }

            //
            // Ask GPUI's real asset loader. The first frame reports the asset
            // as pending; `use_asset` repaints when the decode finishes.
            let resource = gpui::Resource::Embedded(src.clone().into());
            let loaded = window.use_asset::<ImgResourceLoader>(&resource, cx);
            match loaded {
                Some(Ok(image)) => el
                    .child(styled_img_from_node(img(image), node).size_full())
                    .into_any_element(),
                Some(Err(_missing)) => match children.get(1) {
                    Some(child) => build_node(
                        child,
                        window_id,
                        inputs,
                        window,
                        cx,
                        focused_now,
                    ),
                    None => div().into_any_element(),
                },
                None => match children.first() {
                    Some(child) => build_node(
                        child,
                        window_id,
                        inputs,
                        window,
                        cx,
                        focused_now,
                    ),
                    None => div().into_any_element(),
                },
            }
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("svg") => {
            let src = node.get("data").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let mut el = svg().path(src);
            if let Some(style) = node.get("style") {
                el = apply_svg_style(el, style);
            }
            el.into_any_element()
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("list") => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let data = node.get("data").cloned().unwrap_or_else(|| json!({}));
            let key = data.get("key").and_then(|v| v.as_str()).unwrap_or(&id).to_owned();
            let count = data.get("count").and_then(|v| v.as_u64()).unwrap_or(0) as usize;
            let handle = list_scroll_handle_for(window_id, &key);
            LIST_COUNT.with(|map| {
                map.borrow_mut().insert((window_id, key.clone()), count);
            });
            let list = uniform_list(
                ElementId::Name(format!("{}|{}|list", window_id, id).into()),
                count,
                move |range, window, cx| {
                    let rows = call_rows(window_id, &key, range.start, range.end);
                    let parsed: Value = serde_json::from_str(&rows).unwrap_or_else(|_| json!([]));
                    let mut out: Vec<AnyElement> = Vec::new();
                    let empty: HashMap<String, Entity<TextInput>> = HashMap::new();
                    let mut row_focus = None;
                    if let Some(items) = parsed.as_array() {
                        for item in items {
                            out.push(build_node(
                                item,
                                window_id,
                                &empty,
                                window,
                                cx,
                                &mut row_focus,
                            ));
                        }
                    }
                    out
                },
            )
            .track_scroll(&handle)
            .size_full();
            let mut wrapper: Stateful<gpui::Div> = div()
                .id(ElementId::Name(id.into()))
                .flex_col()
                .overflow_hidden();
            if let Some(style) = node.get("style") {
                wrapper = apply_style(wrapper, style, false);
            }
            wrapper.child(list).into_any_element()
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("canvas") => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let ops = node.get("data").cloned().unwrap_or_else(|| json!([]));
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(id.into()))
                .flex_col()
                .overflow_hidden();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style, false);
            }
            let painted = canvas(
                move |_, _, _| (),
                move |bounds, _, window, cx| {
                    let width = f32::from(bounds.size.width);
                    let height = f32::from(bounds.size.height);
                    let origin_x = f32::from(bounds.origin.x);
                    let origin_y = f32::from(bounds.origin.y);
                    if let Some(ops) = ops.as_array() {
                        for op in ops {
                            let kind = op.get("type").and_then(|v| v.as_str()).unwrap_or("rect");
                            let fx = op.get("x").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
                            let fy = op.get("y").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
                            let fw = op.get("w").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
                            let fh = op.get("h").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32;
                            let radius = op
                                .get("radius")
                                .and_then(|v| v.as_f64())
                                .unwrap_or(0.0) as f32;
                            let fill = op
                                .get("color")
                                .and_then(color)
                                .unwrap_or_else(|| rgb(0xffffff).into());
                            if kind == "circle" {
                                let radius = radius * width.min(height);
                                let cx = origin_x + width * (fx + fw * 0.5);
                                let cy = origin_y + height * (fy + fh * 0.5);
                                let circle = Bounds {
                                    origin: point(px(cx - radius), px(cy - radius)),
                                    size: size(px(radius * 2.0), px(radius * 2.0)),
                                };
                                window.paint_quad(quad(
                                    circle,
                                    px(radius),
                                    fill,
                                    px(0.),
                                    transparent_black(),
                                    Default::default(),
                                ));
                                continue;
                            }
                            if kind == "text" {
                                let text = op
                                    .get("text")
                                    .and_then(|v| v.as_str())
                                    .unwrap_or("");
                                let size = op
                                    .get("size")
                                    .and_then(|v| v.as_f64())
                                    .unwrap_or(12.0) as f32;
                                if !text.is_empty() {
                                    let run = gpui::TextRun {
                                        len: text.len(),
                                        font: gpui::font(".SystemUIFont"),
                                        color: fill,
                                        background_color: None,
                                        underline: None,
                                        strikethrough: None,
                                    };
                                    let shaped = window.text_system().shape_line(
                                        SharedString::from(text.to_owned()),
                                        px(size),
                                        &[run],
                                        None,
                                    );
                                    let origin = point(
                                        px(origin_x + width * fx),
                                        px(origin_y + height * fy),
                                    );
                                    let _ = shaped.paint(
                                        origin,
                                        px(size * 1.3),
                                        TextAlign::Left,
                                        None,
                                        window,
                                        cx,
                                    );
                                }
                                continue;
                            }
                            if kind == "line" {
                                let thickness = (radius * height).max(1.0);
                                let x1 = origin_x + width * fx;
                                let y1 = origin_y + height * fy;
                                let x2 = origin_x + width * fw;
                                let y2 = origin_y + height * fh;
                                let mut path = gpui::PathBuilder::stroke(px(thickness));
                                path.move_to(point(px(x1), px(y1)));
                                path.line_to(point(px(x2), px(y2)));
                                if let Ok(path) = path.build() {
                                    window.paint_path(path, fill);
                                }
                                continue;
                            }
                            if kind == "path" {
                                let commands = op
                                    .get("commands")
                                    .and_then(|value| value.as_array())
                                    .cloned()
                                    .unwrap_or_default();
                                let stroke_width = op
                                    .get("width")
                                    .and_then(|value| value.as_f64())
                                    .unwrap_or(2.0) as f32;
                                let fill_color = op.get("fill").and_then(color);
                                let stroke_color = op.get("stroke").and_then(color);
                                let dash: Vec<gpui::Pixels> = op
                                    .get("dash")
                                    .and_then(|value| value.as_array())
                                    .map(|list| {
                                        list.iter()
                                            .filter_map(|value| value.as_f64())
                                            .map(|value| px(value as f32))
                                            .collect()
                                    })
                                    .unwrap_or_default();
                                if let Some(fill) = fill_color {
                                    let mut builder = gpui::PathBuilder::fill();
                                    apply_path_commands(
                                        &mut builder,
                                        &commands,
                                        origin_x,
                                        origin_y,
                                        width,
                                        height,
                                    );
                                    if let Ok(path) = builder.build() {
                                        window.paint_path(path, fill);
                                    }
                                }
                                if let Some(stroke) = stroke_color {
                                    let mut builder =
                                        gpui::PathBuilder::stroke(px(stroke_width));
                                    if !dash.is_empty() {
                                        builder = builder.dash_array(&dash);
                                    }
                                    apply_path_commands(
                                        &mut builder,
                                        &commands,
                                        origin_x,
                                        origin_y,
                                        width,
                                        height,
                                    );
                                    if let Ok(path) = builder.build() {
                                        window.paint_path(path, stroke);
                                    }
                                }
                                continue;
                            }
                            let quad_bounds = Bounds {
                                origin: point(
                                    px(origin_x + width * fx),
                                    px(origin_y + height * fy),
                                ),
                                size: size(px(width * fw), px(height * fh)),
                            };
                            let corner = px(radius * (width * fw).min(height * fh));
                            window.paint_quad(quad(
                                quad_bounds,
                                corner,
                                fill,
                                px(0.),
                                transparent_black(),
                                Default::default(),
                            ));
                        }
                    }
                },
            )
            .size_full();
            el.child(painted).into_any_element()
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("runs") => {
            let mut full = String::new();
            let mut highlights: Vec<(std::ops::Range<usize>, HighlightStyle)> = Vec::new();
            if let Some(runs) = node.get("data").and_then(|v| v.as_array()) {
                for run in runs {
                    let text = run.get("text").and_then(|v| v.as_str()).unwrap_or("");
                    let start = full.len();
                    full.push_str(text);
                    let end = full.len();
                    let mut style = HighlightStyle::default();
                    if let Some(c) = run.get("color").and_then(color) {
                        style.color = Some(c);
                    }
                    if let Some(c) = run.get("backgroundColor").and_then(color) {
                        style.background_color = Some(c);
                    }
                    if run.get("bold").and_then(|v| v.as_bool()) == Some(true) {
                        style.font_weight = Some(FontWeight(700.0));
                    }
                    if run.get("italic").and_then(|v| v.as_bool()) == Some(true) {
                        style.font_style = Some(FontStyle::Italic);
                    }
                    if run.get("underline").and_then(|v| v.as_bool()) == Some(true) {
                        style.underline = Some(UnderlineStyle::default());
                    }
                    if run.get("strikethrough").and_then(|v| v.as_bool()) == Some(true) {
                        style.strikethrough = Some(StrikethroughStyle::default());
                    }
                    if start < end {
                        highlights.push((start..end, style));
                    }
                }
            }
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(format!("{}|runs{}", window_id, full.len()).into()))
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style, false);
            }
            el.child(StyledText::new(full).with_highlights(highlights))
                .into_any_element()
        }
        "text" => {
            let text = node.get("value").and_then(|v| v.as_str()).unwrap_or("");
            let text_id = node.get("id").and_then(|v| v.as_str()).filter(|s| !s.is_empty());
            let element_id = text_id
                .map(|s| s.to_owned())
                .unwrap_or_else(|| format!("t{}", text.len()));
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(element_id.into()))
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style, false);
            }
            el.child(SharedString::from(text.to_owned())).into_any_element()
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("anchored") => {
            let data = node.get("data").cloned().unwrap_or_else(|| json!({}));
            let mut element = anchored();
            if let (Some(x), Some(y)) = (
                data.get("x").and_then(|v| v.as_f64()),
                data.get("y").and_then(|v| v.as_f64()),
            ) {
                element = element.position(point(px(x as f32), px(y as f32)));
            }
            element = element.anchor(match data.get("corner").and_then(|v| v.as_str()) {
                Some("topRight") => Anchor::TopRight,
                Some("bottomLeft") => Anchor::BottomLeft,
                Some("bottomRight") => Anchor::BottomRight,
                _ => Anchor::TopLeft,
            });
            if data.get("snap").and_then(|v| v.as_bool()).unwrap_or(true) {
                element = element.snap_to_window();
            }
            if let (Some(x), Some(y)) = (
                data.get("offsetX").and_then(|v| v.as_f64()),
                data.get("offsetY").and_then(|v| v.as_f64()),
            ) {
                element = element.offset(point(px(x as f32), px(y as f32)));
            }
            let mut children: Vec<AnyElement> = Vec::new();
            if let Some(list) = node.get("children").and_then(|v| v.as_array()) {
                for child in list {
                    if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                        let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                        children.push(
                            div()
                                .child(SharedString::from(text.to_owned()))
                                .into_any_element(),
                        );
                    } else {
                        children.push(build_node(
                            child,
                            window_id,
                            inputs,
                            window,
                            cx,
                            focused_now,
                        ));
                    }
                }
            }
            element.extend(children);
            let mut any = element.into_any_element();
            let priority = data
                .get("priority")
                .and_then(|v| v.as_u64())
                .unwrap_or(0) as usize;
            if priority > 0 {
                any = deferred(any).with_priority(priority).into_any_element();
            }
            any
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("deferred") => {
            let data = node.get("data").cloned().unwrap_or_else(|| json!({}));
            let mut children: Vec<AnyElement> = Vec::new();
            if let Some(list) = node.get("children").and_then(|v| v.as_array()) {
                for child in list {
                    if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                        let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                        children.push(div().child(SharedString::from(text.to_owned())).into_any_element());
                    } else {
                        children.push(build_node(child, window_id, inputs, window, cx, focused_now));
                    }
                }
            }
            let child = if children.len() == 1 {
                children.remove(0)
            } else {
                div().flex_col().children(children).into_any_element()
            };
            let priority = data
                .get("priority")
                .and_then(|v| v.as_u64())
                .unwrap_or(0) as usize;
            deferred(child).with_priority(priority).into_any_element()
        }
        _ => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let style = node.get("style").cloned().unwrap_or_else(|| json!({}));
            let focus_key = style
                .get("focusable")
                .and_then(|v| v.as_bool())
                .unwrap_or(false);
            let handle = if focus_key {
                let idx = style.get("tabIndex").and_then(|v| v.as_i64()).unwrap_or(0) as isize;
                let stop = style.get("tabStop").and_then(|v| v.as_bool()).unwrap_or(true);
                let handle = focus_handle_for(window_id, &id, cx)
                    .tab_index(idx)
                    .tab_stop(stop);
                FOCUS.with(|map| {
                    map.borrow_mut().insert((window_id, id.clone()), handle.clone());
                });
                Some(handle)
            } else {
                None
            };
            let focused = handle
                .as_ref()
                .map(|h| h.is_focused(window))
                .unwrap_or(false);
            if focused {
                *focused_now = Some(id.clone());
            }
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(format!("{}|{}", window_id, id).into()))
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal();
            el = apply_style(el, &style, focused);
            if let Some(handle) = handle.as_ref() {
                el = el.track_focus(handle);
            }
            if let Some(context) = style.get("keyContext").and_then(|v| v.as_str()) {
                el = el.key_context(context);
            }
            let scrolls = style.get("overflowY").and_then(|v| v.as_str()) == Some("scroll")
                || style.get("overflowX").and_then(|v| v.as_str()) == Some("scroll");
            if scrolls {
                let handle = scroll_handle_for(window_id, &id);
                el = el.track_scroll(&handle);
            }
            if let Some(children) = node.get("children").and_then(|v| v.as_array()) {
                for child in children {
                    if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                        let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                        el = el.child(SharedString::from(text.to_owned()));
                    } else {
                        el = el.child(build_node(
                            child,
                            window_id,
                            inputs,
                            window,
                            cx,
                            focused_now,
                        ));
                    }
                }
            }
            if let Some(events) = node.get("events").and_then(|v| v.as_array()) {
                for event in events.iter().filter_map(|v| v.as_str()) {
                    match event {
                        "click" => {
                            let id = id.clone();
                            el = el.on_click(move |event: &ClickEvent, window, cx| {
                                let (button, x, y, count, modifiers) = match event {
                                    ClickEvent::Mouse(m) => (
                                        button_number(m.down.button),
                                        f32::from(m.down.position.x),
                                        f32::from(m.down.position.y),
                                        m.down.click_count,
                                        modifier_json(&m.down.modifiers),
                                    ),
                                    ClickEvent::Keyboard(_) => (0, 0.0, 0.0, 1, Value::Null),
                                    ClickEvent::Touch(t) => (
                                        0,
                                        f32::from(t.position.x),
                                        f32::from(t.position.y),
                                        t.tap_count,
                                        Value::Null,
                                    ),
                                };
                                dispatch_event(
                                    window_id,
                                    &id,
                                    "click",
                                    json!({ "button": button, "x": x, "y": y, "clickCount": count, "modifiers": modifiers }),
                                );
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "mouseDown" => {
                            let id = id.clone();
                            el = el.on_any_mouse_down(move |event, window, cx| {
                                dispatch_event(window_id, &id, "mouseDown", json!({
                                    "button": button_number(event.button),
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "clickCount": event.click_count,
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "mouseDownOut" => {
                            let id = id.clone();
                            el = el.on_mouse_down_out(move |event, window, cx| {
                                dispatch_event(window_id, &id, "mouseDownOut", json!({
                                    "button": button_number(event.button),
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "clickCount": event.click_count,
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "mouseUp" => {
                            // gpui has no any-button mouse_up; subscribe to all three.
                            for button in [MouseButton::Left, MouseButton::Right, MouseButton::Middle] {
                                let id = id.clone();
                                el = el.on_mouse_up(button, move |event, window, cx| {
                                    dispatch_event(window_id, &id, "mouseUp", json!({
                                        "button": button_number(event.button),
                                        "x": f32::from(event.position.x),
                                        "y": f32::from(event.position.y),
                                        "clickCount": event.click_count,
                                        "modifiers": modifier_json(&event.modifiers),
                                    }));
                                    drain_actions(window_id, window, cx);
                                    request_root_notify(cx, window_id);
                                });
                            }
                        }
                        "mouseUpOut" => {
                            // gpui's on_mouse_up_out is per-button; subscribe to all three.
                            for button in [MouseButton::Left, MouseButton::Right, MouseButton::Middle] {
                                let id = id.clone();
                                el = el.on_mouse_up_out(button, move |event, window, cx| {
                                    dispatch_event(window_id, &id, "mouseUpOut", json!({
                                        "button": button_number(event.button),
                                        "x": f32::from(event.position.x),
                                        "y": f32::from(event.position.y),
                                        "clickCount": event.click_count,
                                        "modifiers": modifier_json(&event.modifiers),
                                    }));
                                    drain_actions(window_id, window, cx);
                                    request_root_notify(cx, window_id);
                                });
                            }
                        }
                        "mouseExit" => {
                            let id = id.clone();
                            el = el.on_mouse_exit(move |event, window, cx| {
                                dispatch_event(window_id, &id, "mouseExit", json!({
                                    "button": event
                                        .pressed_button
                                        .map(button_number)
                                        .unwrap_or(-1),
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "auxClick" => {
                            let id = id.clone();
                            el = el.on_aux_click(move |event, window, cx| {
                                let (button, x, y, count, modifiers) = match event {
                                    ClickEvent::Mouse(m) => (
                                        button_number(m.down.button),
                                        f32::from(m.down.position.x),
                                        f32::from(m.down.position.y),
                                        m.down.click_count,
                                        modifier_json(&m.down.modifiers),
                                    ),
                                    ClickEvent::Keyboard(_) => (0, 0.0, 0.0, 1, Value::Null),
                                    ClickEvent::Touch(t) => (
                                        0,
                                        f32::from(t.position.x),
                                        f32::from(t.position.y),
                                        t.tap_count,
                                        Value::Null,
                                    ),
                                };
                                dispatch_event(window_id, &id, "auxClick", json!({
                                    "button": button, "x": x, "y": y,
                                    "clickCount": count, "modifiers": modifiers,
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "mouseMove" => {
                            let id = id.clone();
                            el = el.on_mouse_move(move |event, window, cx| {
                                dispatch_event(window_id, &id, "mouseMove", json!({
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "hover" => {
                            let id = id.clone();
                            el = el.on_hover(move |hovered, window, cx| {
                                dispatch_event(
                                    window_id,
                                    &id,
                                    "hover",
                                    json!({ "hovered": hovered }),
                                );
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "scroll" => {
                            let id = id.clone();
                            el = el.on_scroll(move |event, window, cx| {
                                let (dx, dy) = match event.delta {
                                    ScrollDelta::Pixels(point) => (f32::from(point.x), f32::from(point.y)),
                                    ScrollDelta::Lines(point) => (point.x, point.y),
                                };
                                dispatch_event(window_id, &id, "scroll", json!({
                                    "deltaX": dx,
                                    "deltaY": dy,
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "keyDown" => {
                            let id = id.clone();
                            el = el.on_key_down(move |event, window, cx| {
                                dispatch_event(window_id, &id, "keyDown", json!({
                                    "key": event.keystroke.key,
                                    "keyChar": event.keystroke.key_char,
                                    "isHeld": event.is_held,
                                    "modifiers": modifier_json(&event.keystroke.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "keyUp" => {
                            let id = id.clone();
                            el = el.on_key_up(move |event, window, cx| {
                                dispatch_event(window_id, &id, "keyUp", json!({
                                    "key": event.keystroke.key,
                                    "keyChar": event.keystroke.key_char,
                                    "modifiers": modifier_json(&event.keystroke.modifiers),
                                }));
                                drain_actions(window_id, window, cx);
                                request_root_notify(cx, window_id);
                            });
                        }
                        "drop" => {
                            let id = id.clone();
                            el = el.on_drop(move |payload: &DragPayload, _window, cx| {
                                dispatch_event(
                                    window_id,
                                    &id,
                                    "drop",
                                    json!({ "payload": payload.0.clone() }),
                                );
                                request_root_notify(cx, window_id);
                            });
                        }
                        _ => {}
                    }
                }
            }
            if let Some(drag) = node.get("drag") {
                if let Some(drag_obj) = drag.as_object() {
                    let payload = DragPayload(
                        drag_obj
                            .get("payload")
                            .cloned()
                            .unwrap_or_else(|| json!(null)),
                    );
                    let ghost_color = drag_obj
                        .get("ghostColor")
                        .and_then(color)
                        .unwrap_or_else(|| rgb(0x7c9cff).into());
                    let ghost_label = drag_obj
                        .get("ghostLabel")
                        .and_then(|v| v.as_str())
                        .unwrap_or("drag")
                        .to_owned();
                    el = el.on_drag(payload, move |payload: &DragPayload, position, _, cx| {
                        cx.new(|_| DragGhost {
                            payload: payload.clone(),
                            position,
                            color: ghost_color,
                            label: ghost_label.clone(),
                        })
                    });
                }
            }
            let capture_bounds = node
                .get("captureBounds")
                .and_then(|value| value.as_bool())
                .or_else(|| {
                    node.get("data")
                        .and_then(|data| data.get("captureBounds"))
                        .and_then(|value| value.as_bool())
                })
                .unwrap_or(false);
            if capture_bounds {
                let bounds_id = id.clone();
                let capture = div()
                    .absolute()
                    .top(px(0.0))
                    .left(px(0.0))
                    .w_full()
                    .h_full()
                    .child(
                        canvas(
                            move |_, _, _| (),
                            move |bounds, _, _window, _cx| {
                                NODE_BOUNDS.with(|map| {
                                    map.borrow_mut()
                                        .insert((window_id, bounds_id.clone()), bounds);
                                });
                            },
                        )
                        .size_full(),
                    );
                el = el.child(capture);
            }
            let mouse_window_kinds = node
                .get("mouseWindow")
                .and_then(|value| value.as_array().cloned())
                .or_else(|| {
                    node.get("data")
                        .and_then(|data| data.get("mouseWindow"))
                        .and_then(|value| value.as_array().cloned())
                });
            if let Some(kinds) = mouse_window_kinds.as_ref() {
                let wants: Vec<String> = kinds
                    .iter()
                    .filter_map(|value| value.as_str().map(|s| s.to_owned()))
                    .collect();
                let mouse_id = id.clone();
                let overlay = div().absolute().top(px(0.0)).left(px(0.0)).w_full().h_full().child(
                    canvas(
                        move |_, _, _| (),
                        move |bounds, _, window, _cx| {
                            let origin_x = f32::from(bounds.origin.x);
                            let origin_y = f32::from(bounds.origin.y);
                            let box_width = f32::from(bounds.size.width);
                            let box_height = f32::from(bounds.size.height);
                            if wants.iter().any(|kind| kind == "mouseMove") {
                                let id = mouse_id.clone();
                                window.on_mouse_event(
                                    move |event: &MouseMoveEvent, phase, _window, cx| {
                                        if !matches!(phase, DispatchPhase::Bubble) {
                                            return;
                                        }
                                        dispatch_event(
                                            window_id,
                                            &id,
                                            "mouseWindow",
                                            json!({
                                                "event": "mouseMove",
                                                "x": f32::from(event.position.x) - origin_x,
                                                "y": f32::from(event.position.y) - origin_y,
                                                "w": box_width,
                                                "h": box_height,
                                                "modifiers": modifier_json(&event.modifiers),
                                            }),
                                        );
                                        request_root_notify(cx, window_id);
                                    },
                                );
                            }
                            if wants.iter().any(|kind| kind == "mouseDown") {
                                let id = mouse_id.clone();
                                window.on_mouse_event(
                                    move |event: &MouseDownEvent, phase, _window, cx| {
                                        if !matches!(phase, DispatchPhase::Bubble) {
                                            return;
                                        }
                                        dispatch_event(
                                            window_id,
                                            &id,
                                            "mouseWindow",
                                            json!({
                                                "event": "mouseDown",
                                                "button": button_number(event.button),
                                                "x": f32::from(event.position.x) - origin_x,
                                                "y": f32::from(event.position.y) - origin_y,
                                                "w": box_width,
                                                "h": box_height,
                                                "modifiers": modifier_json(&event.modifiers),
                                            }),
                                        );
                                        request_root_notify(cx, window_id);
                                    },
                                );
                            }
                            if wants.iter().any(|kind| kind == "mouseUp") {
                                let id = mouse_id.clone();
                                window.on_mouse_event(
                                    move |event: &MouseUpEvent, phase, _window, cx| {
                                        if !matches!(phase, DispatchPhase::Bubble) {
                                            return;
                                        }
                                        dispatch_event(
                                            window_id,
                                            &id,
                                            "mouseWindow",
                                            json!({
                                                "event": "mouseUp",
                                                "button": button_number(event.button),
                                                "x": f32::from(event.position.x) - origin_x,
                                                "y": f32::from(event.position.y) - origin_y,
                                                "w": box_width,
                                                "h": box_height,
                                                "modifiers": modifier_json(&event.modifiers),
                                            }),
                                        );
                                        request_root_notify(cx, window_id);
                                    },
                                );
                            }
                        },
                    )
                    .size_full(),
                );
                el = el.child(overlay);
            }
            if let Some(animation) = animation_of(node) {
                let (from, to) = animation_bounds(node);
                let pulse = animation_is_pulse(node);
                let anim_id = ElementId::Name(format!("{}|anim", id).into());
                return el
                    .with_animation(anim_id, animation, move |el, delta| {
                        let t = if pulse {
                            1.0 - (2.0 * delta - 1.0).abs()
                        } else {
                            delta
                        };
                        el.opacity(from + (to - from) * t)
                    })
                    .into_any_element();
            }
            el.into_any_element()
        }
    }
}

struct TextInput {
    window_id: u64,
    id: String,
    value: String,
    placeholder: String,
    style: Value,
    focus: FocusHandle,
    cursor: usize,
    anchor: usize,
    multiline: bool,
    marked_range: Option<Range<usize>>,
    ime_commit_at: Option<Instant>,
    last_bounds: Option<Bounds<gpui::Pixels>>,
    is_selecting: bool,
    undo: Vec<(String, usize, usize)>,
    redo: Vec<(String, usize, usize)>,
}

impl TextInput {
    fn new(
        window_id: u64,
        id: String,
        value: String,
        placeholder: String,
        style: Value,
        multiline: bool,
        cx: &mut Context<Self>,
    ) -> Self {
        let cursor = value.len();
        Self {
            window_id,
            id,
            value,
            placeholder,
            style,
            focus: cx.focus_handle(),
            cursor,
            anchor: cursor,
            multiline,
            marked_range: None,
            ime_commit_at: None,
            last_bounds: None,
            is_selecting: false,
            undo: Vec::new(),
            redo: Vec::new(),
        }
    }

    fn sync(
        &mut self,
        value: String,
        placeholder: String,
        style: Value,
        multiline: bool,
        cx: &mut Context<Self>,
    ) {
        if self.placeholder != placeholder {
            self.placeholder = placeholder;
        }
        if self.multiline != multiline {
            self.multiline = multiline;
            cx.notify();
        }
        if self.style != style {
            self.style = style;
            cx.notify();
        }

        //
        // An active IME composition owns the value until it commits. The view
        // still describes the pre-composition text, so do not clobber it.
        if self.marked_range.is_some() {
            return;
        }
        if self.value != value {
            self.value = value;
            self.cursor = self.cursor.min(self.value.len());
            self.anchor = self.anchor.min(self.value.len());
            self.align_cursor();
            cx.notify();
        }
    }

    fn align_cursor(&mut self) {
        while self.cursor > 0 && !self.value.is_char_boundary(self.cursor) {
            self.cursor -= 1;
        }
        while self.anchor > 0 && !self.value.is_char_boundary(self.anchor) {
            self.anchor -= 1;
        }
        self.cursor = self.cursor.min(self.value.len());
        self.anchor = self.anchor.min(self.value.len());
    }

    fn selection(&self) -> Option<(usize, usize)> {
        if self.cursor == self.anchor {
            None
        } else {
            Some((self.cursor.min(self.anchor), self.cursor.max(self.anchor)))
        }
    }

    /// True while an IME composition is active, or immediately after it
    /// commits. Enter belongs to the IME in that window, not to the field.
    fn ime_has_enter(&self) -> bool {
        self.marked_range.is_some()
            || self
                .ime_commit_at
                .map(|at| at.elapsed() < Duration::from_millis(250))
                .unwrap_or(false)
    }

    fn byte_from_utf16(&self, offset: usize) -> usize {
        let mut utf16_count = 0;
        let mut byte = 0;
        for ch in self.value.chars() {
            if utf16_count >= offset {
                break;
            }
            utf16_count += ch.len_utf16();
            byte += ch.len_utf8();
        }
        byte.min(self.value.len())
    }

    fn utf16_from_byte(&self, offset: usize) -> usize {
        self.value[..offset.min(self.value.len())]
            .chars()
            .map(char::len_utf16)
            .sum()
    }

    fn range_from_utf16(&self, range: &Range<usize>) -> Range<usize> {
        self.byte_from_utf16(range.start)..self.byte_from_utf16(range.end)
    }

    fn range_to_utf16(&self, range: &Range<usize>) -> Range<usize> {
        self.utf16_from_byte(range.start)..self.utf16_from_byte(range.end)
    }

    /// Normalizes platform text for this input. Single-line fields reject a
    /// bare newline (Enter submits instead) and map embedded ones to spaces.
    fn sanitize(&self, text: &str) -> Option<String> {
        let newline_only = !text.is_empty()
            && text.chars().all(|ch| ch == '\n' || ch == '\r');
        if !text.is_empty() {
            if newline_only {
                return if self.multiline {
                    Some("\n".to_owned())
                } else {
                    None
                };
            }
        }
        let mut out = String::with_capacity(text.len());
        for ch in text.chars() {
            match ch {
                '\r' | '\n' => out.push(if self.multiline { '\n' } else { ' ' }),
                ch if ch.is_control() => {}
                ch => out.push(ch),
            }
        }
        Some(out)
    }

    fn replace_range(&mut self, range: Range<usize>, text: &str, cx: &mut Context<Self>) {
        let start = range.start.min(self.value.len());
        let end = range.end.min(self.value.len());
        let start = self.snap_boundary(start);
        let end = self.snap_boundary(end.max(start));
        let mut value = self.value.clone();
        value.replace_range(start..end, text);
        self.value = value;
        self.cursor = start + text.len();
        self.anchor = self.cursor;
        self.marked_range = None;
        self.after_edit(cx);
    }

    fn snap_boundary(&self, position: usize) -> usize {
        let mut position = position.min(self.value.len());
        while position > 0 && !self.value.is_char_boundary(position) {
            position -= 1;
        }
        position
    }

    fn font_size(&self) -> f32 {
        self.style
            .get("fontSize")
            .and_then(|v| v.as_f64())
            .map(|v| v as f32)
            .unwrap_or(13.0)
    }

    fn line_height(&self) -> f32 {
        if let Some(height) = self.style.get("lineHeight").and_then(|v| v.as_f64()) {
            return height as f32;
        }
        if self.style.get("fontSize").is_some() {
            return self.font_size() * 1.3;
        }
        18.0
    }

    fn style_length(&self, key: &str) -> f32 {
        self.style
            .get(key)
            .and_then(|v| v.as_f64())
            .map(|v| v as f32)
            .unwrap_or(0.0)
    }

    fn padding(&self) -> (f32, f32, f32, f32) {
        let base = self.style_length("padding");
        let x = {
            let v = self.style_length("paddingX");
            if v > 0.0 { v } else { base }
        };
        let y = {
            let v = self.style_length("paddingY");
            if v > 0.0 { v } else { base }
        };
        let left = {
            let v = self.style_length("paddingLeft");
            if v > 0.0 { v } else { x }
        };
        let top = {
            let v = self.style_length("paddingTop");
            if v > 0.0 { v } else { y }
        };
        (left, top, x, y)
    }

    /// Maps a window point to a byte offset. The text is shaped with the same
    /// metrics the element renders with, including wrapping for the editor.
    fn index_for_point(
        &self,
        position: gpui::Point<gpui::Pixels>,
        window: &Window,
    ) -> Option<usize> {
        let bounds = self.last_bounds?;
        let (pad_left, pad_top, pad_x, _) = self.padding();
        let local_x = f32::from(position.x) - f32::from(bounds.origin.x) - pad_left;
        let local_y = f32::from(position.y) - f32::from(bounds.origin.y) - pad_top;
        let width = (f32::from(bounds.size.width) - pad_x * 2.0).max(1.0);
        let font_size = self.font_size();
        let line_height = self.line_height();
        let run = gpui::TextRun {
            len: self.value.len(),
            font: gpui::font(".SystemUIFont"),
            color: rgb(0xededed).into(),
            background_color: None,
            underline: None,
            strikethrough: None,
        };
        let wrap = if self.multiline { Some(px(width)) } else { None };
        let lines = window
            .text_system()
            .shape_text(
                SharedString::from(self.value.clone()),
                px(font_size),
                &[run],
                wrap,
                None,
            )
            .ok()?;
        let mut top = 0.0;
        let mut line_start = 0usize;
        for line in lines.iter() {
            let height = f32::from(line.size(px(line_height)).height);
            if local_y < top + height {
                let point = gpui::point(px(local_x), px(local_y - top));
                let index = line
                    .closest_index_for_position(point, px(line_height))
                    .unwrap_or_else(|index| index);
                return Some((line_start + index).min(self.value.len()));
            }
            top += height;
            line_start += line.len() + 1;
        }
        Some(self.value.len())
    }

    fn select_to_point(
        &mut self,
        position: gpui::Point<gpui::Pixels>,
        window: &Window,
        cx: &mut Context<Self>,
    ) {
        if let Some(index) = self.index_for_point(position, window) {
            self.set_cursor(index, true);
            cx.notify();
        }
    }

    fn record(&mut self) {
        self.undo
            .push((self.value.clone(), self.cursor, self.anchor));
        if self.undo.len() > 100 {
            self.undo.remove(0);
        }
        self.redo.clear();
    }

    fn set_cursor(&mut self, position: usize, extend: bool) {
        self.cursor = position.min(self.value.len());
        self.align_cursor();
        if !extend {
            self.anchor = self.cursor;
        }
    }

    fn line_start(&self, position: usize) -> usize {
        self.value[..position]
            .rfind('\n')
            .map(|index| index + 1)
            .unwrap_or(0)
    }

    fn line_end(&self, position: usize) -> usize {
        self.value[position..]
            .find('\n')
            .map(|index| position + index)
            .unwrap_or(self.value.len())
    }

    fn move_up(&mut self, extend: bool) {
        let start = self.line_start(self.cursor);
        if start == 0 {
            self.set_cursor(0, extend);
            return;
        }
        let column = self.cursor - start;
        let previous_start = self.line_start(start - 1);
        let previous_end = self.line_end(previous_start);
        self.set_cursor((previous_start + column).min(previous_end), extend);
    }

    fn move_down(&mut self, extend: bool) {
        let end = self.line_end(self.cursor);
        if end >= self.value.len() {
            self.set_cursor(self.value.len(), extend);
            return;
        }
        let column = self.cursor - self.line_start(self.cursor);
        let next_start = end + 1;
        let next_end = self.line_end(next_start);
        self.set_cursor((next_start + column).min(next_end), extend);
    }

    fn after_edit(&mut self, cx: &mut Context<Self>) {
        self.align_cursor();
        let selected = match self.selection() {
            Some((start, end)) => self.value[start..end].to_owned(),
            None => String::new(),
        };
        let lines = self.value.matches('\n').count() + 1;
        dispatch_event(
            self.window_id,
            &self.id,
            "change",
            json!({
                "value": self.value,
                "cursor": self.cursor,
                "anchor": self.anchor,
                "selected": selected,
                "lines": lines,
            }),
        );
        cx.notify();
        request_root_notify(cx, self.window_id);
    }

    fn insert(&mut self, text: &str, cx: &mut Context<Self>) {
        let Some(text) = self.sanitize(text) else {
            return;
        };
        if text.is_empty() {
            return;
        }
        let (start, end) = self.selection().unwrap_or((self.cursor, self.cursor));
        self.record();
        self.replace_range(start..end, &text, cx);
    }

    fn backspace(&mut self, cx: &mut Context<Self>) {
        if let Some((start, end)) = self.selection() {
            self.record();
            let mut value = self.value.clone();
            value.replace_range(start..end, "");
            self.value = value;
            self.cursor = start;
            self.anchor = start;
            self.after_edit(cx);
            return;
        }
        if self.cursor == 0 {
            return;
        }
        self.record();
        let mut value = self.value.clone();
        let previous = value[..self.cursor]
            .char_indices()
            .next_back()
            .map(|(index, _)| index)
            .unwrap_or(0);
        value.replace_range(previous..self.cursor, "");
        self.value = value;
        self.cursor = previous;
        self.anchor = previous;
        self.after_edit(cx);
    }

    fn delete(&mut self, cx: &mut Context<Self>) {
        if let Some((start, end)) = self.selection() {
            self.record();
            let mut value = self.value.clone();
            value.replace_range(start..end, "");
            self.value = value;
            self.cursor = start;
            self.anchor = start;
            self.after_edit(cx);
            return;
        }
        if self.cursor >= self.value.len() {
            return;
        }
        self.record();
        let mut value = self.value.clone();
        let next = value[self.cursor..]
            .char_indices()
            .nth(1)
            .map(|(index, _)| self.cursor + index)
            .unwrap_or(value.len());
        value.replace_range(self.cursor..next, "");
        self.value = value;
        self.after_edit(cx);
    }

    fn move_left(&mut self, extend: bool) {
        if let Some((start, _)) = self.selection() {
            if !extend {
                self.set_cursor(start, false);
                return;
            }
        }
        if self.cursor == 0 {
            return;
        }
        let previous = self.value[..self.cursor]
            .char_indices()
            .next_back()
            .map(|(index, _)| index)
            .unwrap_or(0);
        self.set_cursor(previous, extend);
    }

    fn move_right(&mut self, extend: bool) {
        if let Some((_, end)) = self.selection() {
            if !extend {
                self.set_cursor(end, false);
                return;
            }
        }
        if self.cursor >= self.value.len() {
            return;
        }
        let next = self.value[self.cursor..]
            .char_indices()
            .nth(1)
            .map(|(index, _)| self.cursor + index)
            .unwrap_or(self.value.len());
        self.set_cursor(next, extend);
    }

    fn undo_edit(&mut self, cx: &mut Context<Self>) {
        if let Some((value, cursor, anchor)) = self.undo.pop() {
            self.redo
                .push((self.value.clone(), self.cursor, self.anchor));
            self.value = value;
            self.cursor = cursor;
            self.anchor = anchor;
            self.after_edit(cx);
        }
    }

    fn redo_edit(&mut self, cx: &mut Context<Self>) {
        if let Some((value, cursor, anchor)) = self.redo.pop() {
            self.undo
                .push((self.value.clone(), self.cursor, self.anchor));
            self.value = value;
            self.cursor = cursor;
            self.anchor = anchor;
            self.after_edit(cx);
        }
    }

    fn selected_text(&self) -> Option<String> {
        self.selection()
            .map(|(start, end)| self.value[start..end].to_owned())
    }

    fn key(&mut self, event: &KeyDownEvent, _window: &mut Window, cx: &mut Context<Self>) {
        let modifiers = event.keystroke.modifiers;
        let command = modifiers.platform || modifiers.control;
        let extend = modifiers.shift;
        match event.keystroke.key.as_str() {
            "backspace" => self.backspace(cx),
            "delete" => self.delete(cx),
            "left" => self.move_left(extend),
            "right" => self.move_right(extend),
            "up" => self.move_up(extend),
            "down" => self.move_down(extend),
            "home" => {
                let position = if command {
                    0
                } else {
                    self.line_start(self.cursor)
                };
                self.set_cursor(position, extend);
            }
            "end" => {
                let position = if command {
                    self.value.len()
                } else {
                    self.line_end(self.cursor)
                };
                self.set_cursor(position, extend);
            }
            "pageup" => {
                for _ in 0..10 {
                    self.move_up(extend);
                }
            }
            "pagedown" => {
                for _ in 0..10 {
                    self.move_down(extend);
                }
            }
            "enter" | "return" => {
                if self.ime_has_enter() {

                    //
                    // Enter is confirming an IME candidate; the input handler
                    // already committed it and a newline or submit would be
                    // wrong.
                } else if command || !self.multiline {
                    dispatch_event(
                        self.window_id,
                        &self.id,
                        "submit",
                        json!({ "value": self.value }),
                    );
                    request_root_notify(cx, self.window_id);

                    //
                    // A single-line field must not also receive the newline
                    // as text.
                    cx.stop_propagation();
                } else {
                    self.insert("\n", cx);
                    cx.stop_propagation();
                }
            }
            "a" if command => {
                self.anchor = 0;
                self.cursor = self.value.len();
            }
            "c" if command => {
                let text = self
                    .selected_text()
                    .unwrap_or_else(|| self.value.clone());
                cx.write_to_clipboard(ClipboardItem::new_string(text));
            }
            "x" if command => {
                let text = self
                    .selected_text()
                    .unwrap_or_else(|| self.value.clone());
                cx.write_to_clipboard(ClipboardItem::new_string(text));
                if self.selection().is_some() {
                    self.backspace(cx);
                }
            }
            "v" if command => {
                if let Some(item) = cx.read_from_clipboard() {
                    if let Some(text) = item.text() {
                        self.insert(&text, cx);
                    }
                }
            }
            "z" if command => {
                if modifiers.shift {
                    self.redo_edit(cx);
                } else {
                    self.undo_edit(cx);
                }
            }
            "y" if command => self.redo_edit(cx),
            _ => {

                //
                // Printable text arrives through the element input handler,
                // which is what gives us proper IME composition. Handling
                // `key_char` here as well would insert every character twice.
            }
        }
        cx.notify();
    }
}

impl EntityInputHandler for TextInput {
    fn text_for_range(
        &mut self,
        range_utf16: Range<usize>,
        adjusted_range: &mut Option<Range<usize>>,
        _window: &mut Window,
        _cx: &mut Context<Self>,
    ) -> Option<String> {
        let range = self.range_from_utf16(&range_utf16);
        *adjusted_range = Some(self.range_to_utf16(&range));
        Some(self.value[range].to_owned())
    }

    fn selected_text_range(
        &mut self,
        _ignore_disabled_input: bool,
        _window: &mut Window,
        _cx: &mut Context<Self>,
    ) -> Option<UTF16Selection> {
        let (start, end) = self.selection().unwrap_or((self.cursor, self.cursor));
        Some(UTF16Selection {
            range: self.range_to_utf16(&(start..end)),
            reversed: self.cursor < self.anchor,
        })
    }

    fn marked_text_range(
        &self,
        _window: &mut Window,
        _cx: &mut Context<Self>,
    ) -> Option<Range<usize>> {
        self.marked_range
            .as_ref()
            .map(|range| self.range_to_utf16(range))
    }

    fn unmark_text(&mut self, _window: &mut Window, cx: &mut Context<Self>) {
        if self.marked_range.take().is_some() {
            self.ime_commit_at = Some(Instant::now());
            self.after_edit(cx);
        }
    }

    fn replace_text_in_range(
        &mut self,
        range_utf16: Option<Range<usize>>,
        text: &str,
        _window: &mut Window,
        cx: &mut Context<Self>,
    ) {
        let Some(text) = self.sanitize(text) else {
            return;
        };
        let range = range_utf16
            .as_ref()
            .map(|range| self.range_from_utf16(range))
            .or(self.marked_range.clone())
            .or_else(|| self.selection().map(|(start, end)| start..end))
            .unwrap_or(self.cursor..self.cursor);

        //
        // A commit that ends an IME composition already has its undo entry
        // from the start of the composition.
        if self.marked_range.is_none() {
            self.record();
        } else {
            self.ime_commit_at = Some(Instant::now());
        }
        self.replace_range(range, &text, cx);
    }

    fn replace_and_mark_text_in_range(
        &mut self,
        range_utf16: Option<Range<usize>>,
        new_text: &str,
        new_selected_range_utf16: Option<Range<usize>>,
        _window: &mut Window,
        cx: &mut Context<Self>,
    ) {
        let Some(text) = self.sanitize(new_text) else {
            return;
        };
        let range = range_utf16
            .as_ref()
            .map(|range| self.range_from_utf16(range))
            .or(self.marked_range.clone())
            .or_else(|| self.selection().map(|(start, end)| start..end))
            .unwrap_or(self.cursor..self.cursor);
        let start = self.snap_boundary(range.start.min(self.value.len()));
        let end = self.snap_boundary(range.end.min(self.value.len()).max(start));

        if self.marked_range.is_none() {
            self.record();
        }
        let mut value = self.value.clone();
        value.replace_range(start..end, &text);
        self.value = value;
        if text.is_empty() {
            self.marked_range = None;
        } else {
            self.marked_range = Some(start..start + text.len());
        }
        let utf16_in_text = |offset: usize| -> usize {
            let mut utf16_count = 0;
            let mut byte = 0;
            for ch in text.chars() {
                if utf16_count >= offset {
                    break;
                }
                utf16_count += ch.len_utf16();
                byte += ch.len_utf8();
            }
            byte.min(text.len())
        };
        self.cursor = new_selected_range_utf16
            .as_ref()
            .map(|range| {
                let from = utf16_in_text(range.start);
                let to = utf16_in_text(range.end);
                start + if to > from { to } else { from }
            })
            .unwrap_or(start + text.len());
        self.cursor = self.snap_boundary(self.cursor);
        self.anchor = self.cursor;

        //
        // Composition is not a committed edit: repaint, but no `change` event
        // until the platform commits or unmarks the text.
        cx.notify();
    }

    fn bounds_for_range(
        &mut self,
        range_utf16: Range<usize>,
        element_bounds: Bounds<gpui::Pixels>,
        window: &mut Window,
        _cx: &mut Context<Self>,
    ) -> Option<Bounds<gpui::Pixels>> {
        let byte_range = self.range_from_utf16(&range_utf16);
        let (pad_left, pad_top, pad_x, _) = self.padding();
        let width = (f32::from(element_bounds.size.width) - pad_x * 2.0).max(1.0);
        let font_size = self.font_size();
        let line_height = self.line_height();
        let run = gpui::TextRun {
            len: self.value.len(),
            font: gpui::font(".SystemUIFont"),
            color: rgb(0xededed).into(),
            background_color: None,
            underline: None,
            strikethrough: None,
        };
        let wrap = if self.multiline { Some(px(width)) } else { None };
        let lines = window
            .text_system()
            .shape_text(
                SharedString::from(self.value.clone()),
                px(font_size),
                &[run],
                wrap,
                None,
            )
            .ok()?;
        let mut top = 0.0;
        let mut line_start = 0usize;
        for line in lines.iter() {
            let line_end = line_start + line.len();
            let height = f32::from(line.size(px(line_height)).height);
            if byte_range.start <= line_end {
                let local_index = byte_range.start.saturating_sub(line_start).min(line.len());
                let position = line
                    .position_for_index(local_index, px(line_height))
                    .unwrap_or_else(|| gpui::point(px(0.0), px(0.0)));
                let origin = gpui::point(
                    element_bounds.origin.x + px(pad_left) + position.x,
                    element_bounds.origin.y + px(pad_top) + px(top) + position.y,
                );
                return Some(Bounds::new(
                    origin,
                    gpui::size(px(1.0), px(line_height)),
                ));
            }
            top += height;
            line_start = line_end + 1;
        }
        Some(element_bounds)
    }

    fn character_index_for_point(
        &mut self,
        point: gpui::Point<gpui::Pixels>,
        window: &mut Window,
        _cx: &mut Context<Self>,
    ) -> Option<usize> {
        self.index_for_point(point, window)
            .map(|index| self.utf16_from_byte(index))
    }
}

impl Render for TextInput {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let focused = self.focus.is_focused(window);
        let empty = self.value.is_empty();
        let text = if empty && !focused {
            self.placeholder.clone()
        } else {
            self.value.clone()
        };
        let color = if empty && !focused {
            rgb(0x71717a)
        } else {
            rgb(0xededed)
        };
        let selection = self.selection();
        let marked = self.marked_range.clone();
        let show_caret = focused && selection.is_none() && marked.is_none();
        let shown = if show_caret {
            let mut out = String::new();
            for (index, ch) in self.value.char_indices() {
                if index == self.cursor.min(self.value.len()) {
                    out.push('▏');
                }
                out.push(ch);
            }
            if self.cursor >= self.value.len() {
                out.push('▏');
            }
            out
        } else {
            text
        };
        let mut el: Stateful<gpui::Div> = div()
            .id(ElementId::Name(format!("{}|{}", self.window_id, self.id).into()))
            .track_focus(&self.focus)
            .cursor(CursorStyle::IBeam)
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|this, event: &MouseDownEvent, window, cx| {
                    window.focus(&this.focus, cx);
                    let index = this
                        .index_for_point(event.position, window)
                        .unwrap_or_else(|| this.value.len());
                    this.set_cursor(index, event.modifiers.shift);
                    this.is_selecting = true;
                    cx.notify();
                }),
            )
            .on_mouse_up(
                MouseButton::Left,
                cx.listener(|this, _: &MouseUpEvent, _window, cx| {
                    if this.is_selecting {
                        this.is_selecting = false;
                        cx.notify();
                    }
                }),
            )
            .on_mouse_move(
                cx.listener(|this, event: &MouseMoveEvent, window, cx| {
                    if this.is_selecting {
                        this.select_to_point(event.position, window, cx);
                    }
                }),
            )
            .on_key_down(cx.listener(|this, event, window, cx| {
                this.key(event, window, cx);
            }))
            .text_size(px(13.0))
            .line_height(px(18.0))
            .text_color(color);
        if self.multiline {
            el = el
                .flex_col()
                .items_start()
                .w_full()
                .min_h(px(72.0))
                .whitespace_normal();
        } else {
            el = el
                .flex_row()
                .items_center()
                .whitespace_nowrap();
        }
        el = apply_style(el, &self.style, false);

        //
        // Paint-time input handler: IME composition, character indexing and
        // bounds for the candidate window all go through GPUI's platform
        // input path. While a drag selection is active, also capture moves
        // that leave the editor by registering window-level listeners.
        let entity = cx.entity();
        let capture = entity.clone();
        let focus = self.focus.clone();
        let overlay = div()
            .absolute()
            .top(px(0.0))
            .left(px(0.0))
            .w_full()
            .h_full()
            .child(
                canvas(
                    move |_, _, _| (),
                    move |bounds, _, window, cx| {
                        window.handle_input(
                            &focus,
                            ElementInputHandler::new(bounds, capture.clone()),
                            cx,
                        );
                        capture.update(cx, |input, _cx| {
                            input.last_bounds = Some(bounds);
                        });
                        if !capture.read(cx).is_selecting {
                            return;
                        }
                        let moving = capture.clone();
                        window.on_mouse_event(
                            move |event: &MouseMoveEvent, phase, window, cx| {
                                if !matches!(phase, DispatchPhase::Bubble) {
                                    return;
                                }
                                let index = moving
                                    .read(cx)
                                    .index_for_point(event.position, window);
                                if let Some(index) = index {
                                    moving.update(cx, |input, cx| {
                                        input.set_cursor(index, true);
                                        cx.notify();
                                    });
                                }
                            },
                        );
                        let releasing = capture.clone();
                        window.on_mouse_event(
                            move |_: &MouseUpEvent, phase, _window, cx| {
                                if !matches!(phase, DispatchPhase::Bubble) {
                                    return;
                                }
                                releasing.update(cx, |input, cx| {
                                    if input.is_selecting {
                                        input.is_selecting = false;
                                        cx.notify();
                                    }
                                });
                            },
                        );
                    },
                )
                .size_full(),
            );
        el = el.child(overlay);

        let mut highlights: Vec<(Range<usize>, HighlightStyle)> = Vec::new();
        if focused {
            if let Some((start, end)) = selection {
                highlights.push((
                    start..end,
                    HighlightStyle {
                        background_color: Some(rgba(0x7c9cff66).into()),
                        ..Default::default()
                    },
                ));
            }
            if let Some(range) = marked {
                highlights.push((
                    range,
                    HighlightStyle {
                        underline: Some(UnderlineStyle::default()),
                        ..Default::default()
                    },
                ));
            }
        }
        if highlights.is_empty() {
            el.child(SharedString::from(shown))
        } else {
            el.child(StyledText::new(shown).with_highlights(highlights))
        }
    }
}

struct Root {
    window_id: u64,
    focus: FocusHandle,
    focused: bool,
    inputs: HashMap<String, Entity<TextInput>>,
    last_focused: String,
    last_bounds: Option<Bounds<gpui::Pixels>>,
    last_active: bool,
    close_registered: bool,
}

impl Root {
    fn new(window_id: u64, cx: &mut Context<Self>) -> Self {
        Self {
            window_id,
            focus: cx.focus_handle(),
            focused: false,
            inputs: HashMap::new(),
            last_focused: String::new(),
            last_bounds: None,
            last_active: true,
            close_registered: false,
        }
    }
}

impl Render for Root {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let window_id = self.window_id;
        let _guard = WindowCtx::enter(window_id);
        ROOTS.with(|roots| {
            roots
                .borrow_mut()
                .insert(window_id, cx.entity_id().as_u64());
        });
        if !self.focused {
            self.focused = true;
            window.focus(&self.focus, cx);
        }
        if !self.close_registered {
            self.close_registered = true;
            window.on_window_should_close(cx, move |_window, _cx| {
                let _guard = WindowCtx::enter(window_id);
                dispatch_event(window_id, "", "closeRequest", json!({}));
                let vetoed = CLOSE_VETO.with(|set| set.borrow().contains(&window_id));
                if vetoed {
                    return false;
                }
                dispatch_event(window_id, "", "close", json!({}));
                true
            });
        }
        let json_text = call_view(window_id);
        let tree: Value = serde_json::from_str(&json_text).unwrap_or_else(|_| json!({}));
        sync_inputs(window_id, &tree, &mut self.inputs, cx);
        let mut element: Stateful<gpui::Div> = div()
            .id(ElementId::Name(format!("{}|root", window_id).into()))
            .size_full()
            .text_size(px(16.0))
            .text_color(rgb(0xededed))
            .whitespace_normal();
        if let Some(style) = tree.get("style") {
            element = apply_style(element, style, false);
        }
        let mut seen_focus: HashSet<String> = HashSet::new();
        let mut focused_now: Option<String> = None;
        if let Some(children) = tree.get("children").and_then(|v| v.as_array()) {
            for child in children {
                if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                    let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                    element = element.child(SharedString::from(text.to_owned()));
                } else {
                    element = element.child(build_node(
                        child,
                        window_id,
                        &self.inputs,
                        window,
                        cx,
                        &mut focused_now,
                    ));
                }
                collect_focus_ids(child, &mut seen_focus);
            }
        }
        FOCUS.with(|map| {
            map.borrow_mut()
                .retain(|(id, key), _| *id != window_id || seen_focus.contains(key));
        });
        let focus = self.focus.clone();
        element = element
            .track_focus(&focus)
            .on_key_down(move |event, window, cx| {
                let _guard = WindowCtx::enter(window_id);
                if event.keystroke.key == "tab" && !event.keystroke.modifiers.platform {
                    if event.keystroke.modifiers.shift {
                        window.focus_prev(cx);
                    } else {
                        window.focus_next(cx);
                    }
                }
                dispatch_event(
                    window_id,
                    "0",
                    "keyDown",
                    json!({
                        "key": event.keystroke.key,
                        "keyChar": event.keystroke.key_char,
                        "isHeld": event.is_held,
                        "modifiers": modifier_json(&event.keystroke.modifiers),
                    }),
                );
                drain_actions(window_id, window, cx);
                request_root_notify(cx, window_id);
            })
            .on_key_up(move |event, window, cx| {
                let _guard = WindowCtx::enter(window_id);
                dispatch_event(
                    window_id,
                    "0",
                    "keyUp",
                    json!({
                        "key": event.keystroke.key,
                        "keyChar": event.keystroke.key_char,
                        "modifiers": modifier_json(&event.keystroke.modifiers),
                    }),
                );
                drain_actions(window_id, window, cx);
                request_root_notify(cx, window_id);
            });
        drain_actions(window_id, window, cx);

        //
        // Report focus changes with a `focus`/`blur` event on the node id.
        let focused_id = focused_now.unwrap_or_default();
        if focused_id != self.last_focused {
            let previous = std::mem::replace(&mut self.last_focused, focused_id.clone());
            FOCUSED_ID.with(|map| {
                map.borrow_mut().insert(window_id, focused_id.clone());
            });
            if !previous.is_empty() {
                dispatch_event(window_id, &previous, "blur", json!({}));
            }
            if !focused_id.is_empty() {
                dispatch_event(
                    window_id,
                    &focused_id,
                    "focus",
                    json!({ "focusedId": focused_id, "key": "", "keyChar": "" }),
                );
            }
            cx.notify();
        }

        //
        // Report window bounds and activation changes, and record state the
        // geometry accessors return.
        let bounds = window.bounds();
        let first_bounds = WINDOW_STATE.with(|states| {
            states
                .borrow()
                .get(&window_id)
                .map(|state| state.bounds.is_none())
                .unwrap_or(true)
        });
        WINDOW_STATE.with(|states| {
            if let Some(state) = states.borrow_mut().get_mut(&window_id) {
                state.bounds = Some(bounds);
                state.active = window.is_window_active();
                state.fullscreen = window.is_fullscreen();
                state.maximized = window.is_maximized();
                state.scale = window.scale_factor();
            }
        });
        refresh_capture_metrics(window_id, window);
        if let Some(previous) = self.last_bounds {
            if previous.size != bounds.size {
                dispatch_event(
                    window_id,
                    "",
                    "resize",
                    json!({
                        "width": f32::from(bounds.size.width),
                        "height": f32::from(bounds.size.height),
                    }),
                );
            }
            if previous.origin != bounds.origin {
                dispatch_event(
                    window_id,
                    "",
                    "moved",
                    json!({
                        "x": f32::from(bounds.origin.x),
                        "y": f32::from(bounds.origin.y),
                    }),
                );
            }
            if previous.size != bounds.size || previous.origin != bounds.origin {
                cx.notify();
            }
        }
        self.last_bounds = Some(bounds);
        if first_bounds {
            cx.notify();
        }
        let active = window.is_window_active();
        if active != self.last_active {
            self.last_active = active;
            dispatch_event(window_id, "", if active { "focus" } else { "blur" }, json!({}));
            cx.notify();
        }
        element
    }
}

fn collect_focus_ids(node: &Value, seen: &mut HashSet<String>) {
    let kind = node.get("kind").and_then(|v| v.as_str()).unwrap_or("");
    if kind == "input" || kind == "editor" {
        if let Some(id) = node.get("id").and_then(|v| v.as_str()) {
            if !id.is_empty() {
                seen.insert(id.to_owned());
            }
        }
    }
    if let Some(style) = node.get("style").and_then(|v| v.as_object()) {
        if style.get("focusable").and_then(|v| v.as_bool()) == Some(true) {
            if let Some(id) = node.get("id").and_then(|v| v.as_str()) {
                seen.insert(id.to_owned());
            }
        }
    }
    if let Some(children) = node.get("children").and_then(|v| v.as_array()) {
        for child in children {
            collect_focus_ids(child, seen);
        }
    }
}

fn sync_inputs(
    window_id: u64,
    node: &Value,
    inputs: &mut HashMap<String, Entity<TextInput>>,
    cx: &mut Context<Root>,
) {
    let node_kind = node.get("kind").and_then(|v| v.as_str());
    if node_kind == Some("input") || node_kind == Some("editor") {
        let multiline = node_kind == Some("editor");
        let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
        let value = node.get("value").and_then(|v| v.as_str()).unwrap_or("").to_owned();
        let placeholder = node
            .get("placeholder")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_owned();
        let style = node.get("style").cloned().unwrap_or_else(|| json!({}));
        let entity = inputs.entry(id.clone()).or_insert_with(|| {
            cx.new(|cx| {
                TextInput::new(
                    window_id,
                    id.clone(),
                    value.clone(),
                    placeholder.clone(),
                    style.clone(),
                    multiline,
                    cx,
                )
            })
        });
        entity.update(cx, |input, cx| {
            input.sync(value, placeholder, style, multiline, cx)
        });
        EDITORS.with(|map| {
            map.borrow_mut()
                .insert((window_id, id.clone()), entity.clone());
        });
    }
    if let Some(children) = node.get("children").and_then(|v| v.as_array()) {
        for child in children {
            sync_inputs(window_id, child, inputs, cx);
        }
    }
}

actions!(
    gpui_shim,
    [
        Menu0, Menu1, Menu2, Menu3, Menu4, Menu5, Menu6, Menu7, Menu8, Menu9, Menu10, Menu11,
        Menu12, Menu13, Menu14, Menu15, Menu16, Menu17, Menu18, Menu19, Menu20, Menu21, Menu22,
        Menu23, Menu24, Menu25, Menu26, Menu27, Menu28, Menu29, Menu30, Menu31,
        KeyAction0, KeyAction1, KeyAction2, KeyAction3, KeyAction4, KeyAction5, KeyAction6,
        KeyAction7, KeyAction8, KeyAction9, KeyAction10, KeyAction11, KeyAction12,
        KeyAction13, KeyAction14, KeyAction15, KeyAction16, KeyAction17, KeyAction18,
        KeyAction19, KeyAction20, KeyAction21, KeyAction22, KeyAction23, KeyAction24,
        KeyAction25, KeyAction26, KeyAction27, KeyAction28, KeyAction29, KeyAction30,
        KeyAction31, KeyAction32, KeyAction33, KeyAction34, KeyAction35, KeyAction36,
        KeyAction37, KeyAction38, KeyAction39, KeyAction40, KeyAction41, KeyAction42,
        KeyAction43, KeyAction44, KeyAction45, KeyAction46, KeyAction47, KeyAction48,
        KeyAction49, KeyAction50, KeyAction51, KeyAction52, KeyAction53, KeyAction54,
        KeyAction55, KeyAction56, KeyAction57, KeyAction58, KeyAction59, KeyAction60,
        KeyAction61, KeyAction62, KeyAction63, Quit,
    ]
);

fn menu_action(index: usize) -> Box<dyn GpuiAction> {
    match index {
        0 => Box::new(Menu0),
        1 => Box::new(Menu1),
        2 => Box::new(Menu2),
        3 => Box::new(Menu3),
        4 => Box::new(Menu4),
        5 => Box::new(Menu5),
        6 => Box::new(Menu6),
        7 => Box::new(Menu7),
        8 => Box::new(Menu8),
        9 => Box::new(Menu9),
        10 => Box::new(Menu10),
        11 => Box::new(Menu11),
        12 => Box::new(Menu12),
        13 => Box::new(Menu13),
        14 => Box::new(Menu14),
        15 => Box::new(Menu15),
        16 => Box::new(Menu16),
        17 => Box::new(Menu17),
        18 => Box::new(Menu18),
        19 => Box::new(Menu19),
        20 => Box::new(Menu20),
        21 => Box::new(Menu21),
        22 => Box::new(Menu22),
        23 => Box::new(Menu23),
        24 => Box::new(Menu24),
        25 => Box::new(Menu25),
        26 => Box::new(Menu26),
        27 => Box::new(Menu27),
        28 => Box::new(Menu28),
        29 => Box::new(Menu29),
        30 => Box::new(Menu30),
        _ => Box::new(Menu31),
    }
}

#[allow(dead_code)]
fn key_action(index: usize) -> Box<dyn GpuiAction> {
    match index {
        0 => Box::new(KeyAction0),
        1 => Box::new(KeyAction1),
        2 => Box::new(KeyAction2),
        3 => Box::new(KeyAction3),
        4 => Box::new(KeyAction4),
        5 => Box::new(KeyAction5),
        6 => Box::new(KeyAction6),
        7 => Box::new(KeyAction7),
        8 => Box::new(KeyAction8),
        9 => Box::new(KeyAction9),
        10 => Box::new(KeyAction10),
        11 => Box::new(KeyAction11),
        12 => Box::new(KeyAction12),
        13 => Box::new(KeyAction13),
        14 => Box::new(KeyAction14),
        15 => Box::new(KeyAction15),
        16 => Box::new(KeyAction16),
        17 => Box::new(KeyAction17),
        18 => Box::new(KeyAction18),
        19 => Box::new(KeyAction19),
        20 => Box::new(KeyAction20),
        21 => Box::new(KeyAction21),
        22 => Box::new(KeyAction22),
        23 => Box::new(KeyAction23),
        24 => Box::new(KeyAction24),
        25 => Box::new(KeyAction25),
        26 => Box::new(KeyAction26),
        27 => Box::new(KeyAction27),
        28 => Box::new(KeyAction28),
        29 => Box::new(KeyAction29),
        30 => Box::new(KeyAction30),
        31 => Box::new(KeyAction31),
        32 => Box::new(KeyAction32),
        33 => Box::new(KeyAction33),
        34 => Box::new(KeyAction34),
        35 => Box::new(KeyAction35),
        36 => Box::new(KeyAction36),
        37 => Box::new(KeyAction37),
        38 => Box::new(KeyAction38),
        39 => Box::new(KeyAction39),
        40 => Box::new(KeyAction40),
        41 => Box::new(KeyAction41),
        42 => Box::new(KeyAction42),
        43 => Box::new(KeyAction43),
        44 => Box::new(KeyAction44),
        45 => Box::new(KeyAction45),
        46 => Box::new(KeyAction46),
        47 => Box::new(KeyAction47),
        48 => Box::new(KeyAction48),
        49 => Box::new(KeyAction49),
        50 => Box::new(KeyAction50),
        51 => Box::new(KeyAction51),
        52 => Box::new(KeyAction52),
        53 => Box::new(KeyAction53),
        54 => Box::new(KeyAction54),
        55 => Box::new(KeyAction55),
        56 => Box::new(KeyAction56),
        57 => Box::new(KeyAction57),
        58 => Box::new(KeyAction58),
        59 => Box::new(KeyAction59),
        60 => Box::new(KeyAction60),
        61 => Box::new(KeyAction61),
        62 => Box::new(KeyAction62),
        _ => Box::new(KeyAction63),
    }
}

thread_local! {
    static KEY_NAMES: RefCell<HashMap<usize, String>> = RefCell::new(HashMap::new());
}

fn valid_stroke(cx: &App, stroke: &str) -> bool {
    gpui::Keystroke::parse_with_os(stroke, cx.platform_info().os).is_ok()
}

/// Parses `cmd-s=save; cmd-o=open` into `(slot, name, stroke)` triples.
fn parse_key_spec(cx: &App, spec: &str) -> Vec<(usize, String, String)> {
    let mut result = Vec::new();
    for entry in spec.split(';') {
        let entry = entry.trim();
        let Some((stroke, name)) = entry.split_once('=') else {
            continue;
        };
        let stroke = stroke.trim();
        let name = name.trim();
        if stroke.is_empty() || name.is_empty() || !valid_stroke(cx, stroke) {
            continue;
        }
        let existing = KEY_NAMES.with(|names| {
            names
                .borrow()
                .iter()
                .find(|(_, value)| value.as_str() == name)
                .map(|(slot, _)| *slot)
        });
        let slot = match existing {
            Some(slot) => slot,
            None => {
                let used = KEY_NAMES.with(|names| names.borrow().keys().copied().max());
                let next = used.map(|slot| slot + 1).unwrap_or(0);
                if next >= 64 {
                    continue;
                }
                next
            }
        };
        KEY_NAMES.with(|names| {
            names.borrow_mut().insert(slot, name.to_owned());
        });
        result.push((slot, name.to_owned(), stroke.to_owned()));
    }
    result
}
macro_rules! menu_action_binding {
    ($cx:expr, $slot:expr, $stroke:expr; $($ty:ident => $index:expr),* $(,)?) => {
        match $slot {
            $($index => KeyBinding::load($stroke, Box::new($ty), None, false, None, $cx).ok(),)*
            _ => None,
        }
    };
}

/// A key binding for a menu item slot. Menu slots are 0..32.
fn menu_binding(cx: &App, slot: usize, stroke: &str) -> Option<KeyBinding> {
    menu_action_binding!(
        cx, slot, stroke;
        Menu0 => 0, Menu1 => 1, Menu2 => 2, Menu3 => 3, Menu4 => 4, Menu5 => 5,
        Menu6 => 6, Menu7 => 7, Menu8 => 8, Menu9 => 9, Menu10 => 10, Menu11 => 11,
        Menu12 => 12, Menu13 => 13, Menu14 => 14, Menu15 => 15, Menu16 => 16,
        Menu17 => 17, Menu18 => 18, Menu19 => 19, Menu20 => 20, Menu21 => 21,
        Menu22 => 22, Menu23 => 23, Menu24 => 24, Menu25 => 25, Menu26 => 26,
        Menu27 => 27, Menu28 => 28, Menu29 => 29, Menu30 => 30, Menu31 => 31
    )
}

macro_rules! key_action_binding {
    ($cx:expr, $slot:expr, $stroke:expr; $($ty:ident => $index:expr),* $(,)?) => {
        match $slot {
            $($index => KeyBinding::load($stroke, Box::new($ty), None, false, None, $cx).ok(),)*
            _ => None,
        }
    };
}

macro_rules! scoped_key_action_binding {
    ($cx:expr, $slot:expr, $stroke:expr, $context:expr; $($ty:ident => $index:expr),* $(,)?) => {
        match $slot {
            $($index => {
                let predicate = gpui::KeyBindingContextPredicate::parse($context)
                    .ok()
                    .map(Rc::new);
                KeyBinding::load($stroke, Box::new($ty), predicate, false, None, $cx).ok()
            },)*
            _ => None,
        }
    };
}

/// A focus-context-scoped key binding. The context comes from the focused
/// node's `keyContext` style, so the same stroke can mean different actions.
fn scoped_key_binding(
    cx: &App,
    slot: usize,
    stroke: &str,
    context: &str,
) -> Option<KeyBinding> {
    scoped_key_action_binding!(
        cx, slot, stroke, context;
        KeyAction0 => 0, KeyAction1 => 1, KeyAction2 => 2, KeyAction3 => 3,
        KeyAction4 => 4, KeyAction5 => 5, KeyAction6 => 6, KeyAction7 => 7,
        KeyAction8 => 8, KeyAction9 => 9, KeyAction10 => 10, KeyAction11 => 11,
        KeyAction12 => 12, KeyAction13 => 13, KeyAction14 => 14, KeyAction15 => 15,
        KeyAction16 => 16, KeyAction17 => 17, KeyAction18 => 18, KeyAction19 => 19,
        KeyAction20 => 20, KeyAction21 => 21, KeyAction22 => 22, KeyAction23 => 23,
        KeyAction24 => 24, KeyAction25 => 25, KeyAction26 => 26, KeyAction27 => 27,
        KeyAction28 => 28, KeyAction29 => 29, KeyAction30 => 30, KeyAction31 => 31,
        KeyAction32 => 32, KeyAction33 => 33, KeyAction34 => 34, KeyAction35 => 35,
        KeyAction36 => 36, KeyAction37 => 37, KeyAction38 => 38, KeyAction39 => 39,
        KeyAction40 => 40, KeyAction41 => 41, KeyAction42 => 42, KeyAction43 => 43,
        KeyAction44 => 44, KeyAction45 => 45, KeyAction46 => 46, KeyAction47 => 47,
        KeyAction48 => 48, KeyAction49 => 49, KeyAction50 => 50, KeyAction51 => 51,
        KeyAction52 => 52, KeyAction53 => 53, KeyAction54 => 54, KeyAction55 => 55,
        KeyAction56 => 56, KeyAction57 => 57, KeyAction58 => 58, KeyAction59 => 59,
        KeyAction60 => 60, KeyAction61 => 61, KeyAction62 => 62, KeyAction63 => 63,
    )
}

/// A key binding for a named app action slot. Slots are 0..64.
fn key_binding(cx: &App, slot: usize, stroke: &str) -> Option<KeyBinding> {
    key_action_binding!(
        cx, slot, stroke;
        KeyAction0 => 0, KeyAction1 => 1, KeyAction2 => 2, KeyAction3 => 3,
        KeyAction4 => 4, KeyAction5 => 5, KeyAction6 => 6, KeyAction7 => 7,
        KeyAction8 => 8, KeyAction9 => 9, KeyAction10 => 10, KeyAction11 => 11,
        KeyAction12 => 12, KeyAction13 => 13, KeyAction14 => 14, KeyAction15 => 15,
        KeyAction16 => 16, KeyAction17 => 17, KeyAction18 => 18, KeyAction19 => 19,
        KeyAction20 => 20, KeyAction21 => 21, KeyAction22 => 22, KeyAction23 => 23,
        KeyAction24 => 24, KeyAction25 => 25, KeyAction26 => 26, KeyAction27 => 27,
        KeyAction28 => 28, KeyAction29 => 29, KeyAction30 => 30, KeyAction31 => 31,
        KeyAction32 => 32, KeyAction33 => 33, KeyAction34 => 34, KeyAction35 => 35,
        KeyAction36 => 36, KeyAction37 => 37, KeyAction38 => 38, KeyAction39 => 39,
        KeyAction40 => 40, KeyAction41 => 41, KeyAction42 => 42, KeyAction43 => 43,
        KeyAction44 => 44, KeyAction45 => 45, KeyAction46 => 46, KeyAction47 => 47,
        KeyAction48 => 48, KeyAction49 => 49, KeyAction50 => 50, KeyAction51 => 51,
        KeyAction52 => 52, KeyAction53 => 53, KeyAction54 => 54, KeyAction55 => 55,
        KeyAction56 => 56, KeyAction57 => 57, KeyAction58 => 58, KeyAction59 => 59,
        KeyAction60 => 60, KeyAction61 => 61, KeyAction62 => 62, KeyAction63 => 63
    )
}

fn menu_from_json(cx: &App, value: &Value, bindings: &mut Vec<KeyBinding>) -> Menu {
    let name = value
        .get("name")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_owned();
    let mut items = Vec::new();
    if let Some(list) = value.get("items").and_then(|v| v.as_array()) {
        for item in list {
            match item.get("type").and_then(|v| v.as_str()) {
                Some("separator") => items.push(MenuItem::separator()),
                Some("submenu") => {
                    if let Some(menu) = item.get("menu") {
                        items.push(MenuItem::submenu(menu_from_json(cx, menu, bindings)));
                    }
                }
                Some("services") => {
                    items.push(MenuItem::os_submenu(
                        SharedString::from(
                            item.get("label")
                                .and_then(|v| v.as_str())
                                .unwrap_or("Services")
                                .to_owned(),
                        ),
                        SystemMenuType::Services,
                    ));
                }
                _ => {
                    let label = item.get("label").and_then(|v| v.as_str()).unwrap_or("");
                    let index = item.get("id").and_then(|v| v.as_u64()).unwrap_or(0) as usize;
                    if let Some(keys) = item.get("keys").and_then(|v| v.as_str()) {
                        if valid_stroke(cx, keys) {
                            if let Some(binding) = menu_binding(cx, index, keys) {
                                bindings.push(binding);
                            }
                        }
                    }
                    let checked = item.get("checked").and_then(|v| v.as_bool()).unwrap_or(false);
                    let disabled = item.get("disabled").and_then(|v| v.as_bool()).unwrap_or(false);
                    items.push(MenuItem::Action {
                        name: SharedString::from(label.to_owned()),
                        action: menu_action(index),
                        os_action: None,
                        checked,
                        disabled,
                    });
                }
            }
        }
    }
    Menu {
        name: name.into(),
        items,
        disabled: false,
    }
}

macro_rules! menu_listeners {
    ($cx:expr; $($ty:ident => $index:expr),* $(,)?) => {
        $(
            $cx.on_action(move |_: &$ty, cx: &mut App| {
                let window_id = active_window_id(cx);
                let _guard = WindowCtx::enter(window_id);
                dispatch_event(window_id, "", "menu", json!({ "menuId": $index }));
                request_root_notify(cx, window_id);
            });
        )*
    };
}

macro_rules! key_listeners {
    ($cx:expr; $($ty:ident => $index:expr),* $(,)?) => {
        $(
            $cx.on_action(move |_: &$ty, cx: &mut App| {
                let name = KEY_NAMES.with(|names| {
                    names.borrow().get(&$index).cloned().unwrap_or_default()
                });
                if name.is_empty() {
                    return;
                }
                let window_id = active_window_id(cx);
                let _guard = WindowCtx::enter(window_id);
                dispatch_event(
                    window_id,
                    "",
                    "keyAction",
                    json!({ "name": name }),
                );
                request_root_notify(cx, window_id);
            });
        )*
    };
}

fn with_target<R>(
    cx: &mut App,
    target: u64,
    current: u64,
    window: &mut Window,
    f: impl FnOnce(&mut Window, &mut App) -> R,
) -> Option<R> {
    if target == current {
        Some(f(window, cx))
    } else {
        WINDOWS.with(|map| map.borrow().get(&target).copied()).and_then(|handle| {
            handle.update(cx, |_view, w, cx| f(w, cx)).ok()
        })
    }
}

fn drain_actions(window_id: u64, window: &mut Window, cx: &mut App) {
    let actions = QUEUE.with(|queue| std::mem::take(&mut *queue.borrow_mut()));
    for action in actions {
        match action {
            Action::OpenWindow(value) => {
                cx.defer(move |cx| {
                    let _ = open_window_value(cx, &value);
                });
            }
            Action::SetTitle(target, title) => {
                let text = title.clone();
                with_target(cx, target, window_id, window, |w, _cx| {
                    w.set_window_title(&text);
                });
                WINDOW_STATE.with(|states| {
                    if let Some(state) = states.borrow_mut().get_mut(&target) {
                        state.title = title;
                    }
                });
            }
            Action::Activate(target) => {
                with_target(cx, target, window_id, window, |w, _cx| w.activate_window());
            }
            Action::Zoom(target) => {
                with_target(cx, target, window_id, window, |w, _cx| w.zoom_window());
            }
            Action::StartWindowMove(target) => {
                with_target(cx, target, window_id, window, |w, _cx| w.start_window_move());
            }
            Action::StartWindowResize(target, edge) => {
                let edge = match edge {
                    0 => gpui::ResizeEdge::Top,
                    1 => gpui::ResizeEdge::TopRight,
                    2 => gpui::ResizeEdge::Right,
                    3 => gpui::ResizeEdge::BottomRight,
                    4 => gpui::ResizeEdge::Bottom,
                    5 => gpui::ResizeEdge::BottomLeft,
                    6 => gpui::ResizeEdge::Left,
                    _ => gpui::ResizeEdge::TopLeft,
                };
                with_target(cx, target, window_id, window, |w, _cx| w.start_window_resize(edge));
            }
            Action::SetWindowEdited(target, edited) => {
                with_target(cx, target, window_id, window, |w, _cx| {
                    w.set_window_edited(edited)
                });
            }
            Action::Minimize(target) => {
                with_target(cx, target, window_id, window, |w, _cx| w.minimize_window());
                WINDOW_STATE.with(|states| {
                    if let Some(state) = states.borrow_mut().get_mut(&target) {
                        state.minimized = true;
                    }
                });
            }
            Action::Fullscreen(target) => {
                with_target(cx, target, window_id, window, |w, _cx| w.toggle_fullscreen());
            }
            Action::SetFullscreen(target, wanted) => {
                with_target(cx, target, window_id, window, |w, _cx| {
                    if w.is_fullscreen() != wanted {
                        w.toggle_fullscreen();
                    }
                });
            }
            Action::SetMinimized(target, wanted) => {
                with_target(cx, target, window_id, window, |w, _cx| {
                    if wanted {
                        w.minimize_window();
                    } else {
                        w.activate_window();
                    }
                });
                WINDOW_STATE.with(|states| {
                    if let Some(state) = states.borrow_mut().get_mut(&target) {
                        state.minimized = wanted;
                    }
                });
            }
            Action::SetMaximized(target, wanted) => {
                with_target(cx, target, window_id, window, |w, _cx| {
                    if w.is_maximized() != wanted {
                        w.zoom_window();
                    }
                });
            }
            Action::Resize(target, width, height) => {
                with_target(cx, target, window_id, window, |w, _cx| {
                    w.resize(size(px(width), px(height)));
                });
            }
            Action::Close(target) => {
                CLOSE_VETO.with(|set| {
                    set.borrow_mut().remove(&target);
                });
                with_target(cx, target, window_id, window, |w, _cx| w.remove_window());
            }
            Action::Quit => cx.quit(),
            Action::After(target, ms, timer_id) => {
                let id = timer_id;
                let task = window.spawn(cx, async move |cx| {
                    Timer::after(Duration::from_millis(ms)).await;
                    dispatch_event(
                        target,
                        "",
                        "timer",
                        json!({ "timerId": id, "timerKind": "after" }),
                    );
                    let _ = cx.update(|_window, cx| request_root_notify(cx, target));
                });
                std::mem::forget(task);
            }
            Action::SetMenus(value) => {
                if let Some(menus) = value.get("menus").and_then(|v| v.as_array()) {
                    let mut bindings = Vec::new();
                    let parsed: Vec<Menu> = menus
                        .iter()
                        .map(|menu| menu_from_json(cx, menu, &mut bindings))
                        .collect();
                    if !bindings.is_empty() {
                        cx.bind_keys(bindings);
                    }
                    cx.set_menus(parsed);
                }
            }
            Action::BindKeys(spec) => {
                let mut bindings = Vec::new();
                for (slot, _name, stroke) in parse_key_spec(cx, &spec) {
                    if let Some(binding) = key_binding(cx, slot, &stroke) {
                        bindings.push(binding);
                    }
                }
                if !bindings.is_empty() {
                    cx.bind_keys(bindings);
                }
            }
            Action::BindKeysScoped(spec, context) => {
                if gpui::KeyBindingContextPredicate::parse(&context).is_err() {
                    continue;
                }
                let mut bindings = Vec::new();
                for (slot, _name, stroke) in parse_key_spec(cx, &spec) {
                    if let Some(binding) = scoped_key_binding(cx, slot, &stroke, &context) {
                        bindings.push(binding);
                    }
                }
                if !bindings.is_empty() {
                    cx.bind_keys(bindings);
                }
            }
            Action::Prompt(target, value) => {
                enqueue_prompt(target, pending_prompt(&value));
                with_target(cx, target, window_id, window, |w, cx| {
                    show_next_prompt(target, w, cx);
                });
            }
            Action::PromptForPaths(target, value) => {
                let request_id = value
                    .get("requestId")
                    .and_then(|v| v.as_i64())
                    .unwrap_or(0);
                let options = PathPromptOptions {
                    files: value
                        .get("files")
                        .and_then(|v| v.as_bool())
                        .unwrap_or(true),
                    directories: value
                        .get("directories")
                        .and_then(|v| v.as_bool())
                        .unwrap_or(false),
                    multiple: value
                        .get("multiple")
                        .and_then(|v| v.as_bool())
                        .unwrap_or(false),
                    prompt: value
                        .get("prompt")
                        .and_then(|v| v.as_str())
                        .map(|s| SharedString::from(s.to_owned())),
                };
                with_target(cx, target, window_id, window, |w, cx| {
                    let receiver = cx.prompt_for_paths(options);
                    let task = w.spawn(cx, async move |cx| {
                        let paths: Option<Vec<String>> = match receiver.await {
                            Ok(Ok(Some(paths))) => Some(
                                paths
                                    .into_iter()
                                    .map(|path| path.to_string_lossy().into_owned())
                                    .collect(),
                            ),
                            _ => None,
                        };
                        let (kind, detail) = path_prompt_json(target, request_id, paths);
                        let _ = cx.update(|_window, cx| {
                            dispatch_event(target, "", &kind, detail);
                            request_root_notify(cx, target);
                        });
                    });
                    std::mem::forget(task);
                });
            }
            Action::PromptForNewPath(target, value) => {
                let request_id = value
                    .get("requestId")
                    .and_then(|v| v.as_i64())
                    .unwrap_or(0);
                let directory = value
                    .get("directory")
                    .and_then(|v| v.as_str())
                    .filter(|s| !s.is_empty())
                    .map(std::path::PathBuf::from)
                    .or_else(|| std::env::current_dir().ok())
                    .unwrap_or_else(|| std::path::PathBuf::from("."));
                let suggested = value
                    .get("suggestedName")
                    .and_then(|v| v.as_str())
                    .map(|s| s.to_owned());
                with_target(cx, target, window_id, window, |w, cx| {
                    let receiver =
                        cx.prompt_for_new_path(&directory, suggested.as_deref());
                    let task = w.spawn(cx, async move |cx| {
                        let result = receiver.await.ok().and_then(|r| r.ok());
                        let (path, cancelled) = match result {
                            Some(Some(path)) => {
                                (Some(path.to_string_lossy().into_owned()), false)
                            }
                            _ => (None, true),
                        };
                        let _ = cx.update(|_window, cx| {
                            dispatch_event(
                                target,
                                "",
                                "newPath",
                                json!({
                                    "requestId": request_id,
                                    "path": path.clone().unwrap_or_default(),
                                    "cancelled": cancelled,
                                }),
                            );
                            request_root_notify(cx, target);
                        });
                    });
                    std::mem::forget(task);
                });
            }
            Action::Focus(target, id) => {
                let handle = FOCUS.with(|map| map.borrow().get(&(target, id)).cloned());
                if let Some(handle) = handle {
                    with_target(cx, target, window_id, window, |w, cx| w.focus(&handle, cx));
                }
            }
            Action::FocusNext(target) => {
                with_target(cx, target, window_id, window, |w, cx| w.focus_next(cx));
            }
            Action::FocusPrevious(target) => {
                with_target(cx, target, window_id, window, |w, cx| w.focus_prev(cx));
            }
            Action::Blur(target) => {
                with_target(cx, target, window_id, window, |w, cx| w.blur(cx));
            }
            Action::ScrollTo(target, id, x, y) => {
                let handle = SCROLL.with(|map| map.borrow().get(&(target, id.clone())).cloned());
                if let Some(handle) = handle {
                    let max = handle.max_offset();
                    let x = x.clamp(0.0, f32::from(max.x).max(0.0));
                    let y = y.clamp(0.0, f32::from(max.y).max(0.0));
                    handle.set_offset(point(px(-x), px(-y)));
                    with_target(cx, target, window_id, window, |w, _cx| {
                        let target = target;
                        w.on_next_frame(move |_window, cx| request_root_notify(cx, target));
                    });
                }
            }
            Action::ListScrollTo(target, id, index) => {
                let handle =
                    LIST_SCROLL.with(|map| map.borrow().get(&(target, id.clone())).cloned());
                if let Some(handle) = handle {
                    let count = LIST_COUNT.with(|map| {
                        map.borrow()
                            .get(&(target, id.clone()))
                            .copied()
                            .unwrap_or(0)
                    });
                    let state = handle.0.borrow();
                    let row_height = list_row_height(&state, count);
                    let max_y = f32::from(state.base_handle.max_offset().y).max(0.0);
                    let y = (index as f32 * row_height).min(max_y);
                    state.base_handle.set_offset(point(px(0.0), px(-y)));
                }
            }
            Action::EditorUndo(target, id) => {
                let entity = EDITORS.with(|map| map.borrow().get(&(target, id)).cloned());
                if let Some(entity) = entity {
                    entity.update(cx, |input, cx| input.undo_edit(cx));
                }
            }
            Action::EditorRedo(target, id) => {
                let entity = EDITORS.with(|map| map.borrow().get(&(target, id)).cloned());
                if let Some(entity) = entity {
                    entity.update(cx, |input, cx| input.redo_edit(cx));
                }
            }
            Action::Tick(target, id, ms, generation) => {
                let key = (target, id);
                TICK_GEN.with(|map| {
                    map.borrow_mut().insert(key, generation);
                });
                let task = window.spawn(cx, async move |cx| {
                    loop {
                        Timer::after(Duration::from_millis(ms.max(1.0) as u64)).await;
                        let current =
                            TICK_GEN.with(|map| map.borrow().get(&key).copied());
                        if current != Some(generation) {
                            break;
                        }
                        dispatch_event(
                            target,
                            "",
                            "timer",
                            json!({ "timerId": id, "timerKind": "tick" }),
                        );
                        let _ = cx.update(|_window, cx| request_root_notify(cx, target));
                    }
                });
                std::mem::forget(task);
            }
            Action::TickStop(target, id) => {
                TICK_GEN.with(|map| {
                    map.borrow_mut().remove(&(target, id));
                });
            }
            Action::Delay(target, id, ms, generation) => {
                let key = (target, id);
                DELAY_GEN.with(|map| {
                    map.borrow_mut().insert(key, generation);
                });
                let task = window.spawn(cx, async move |cx| {
                    Timer::after(Duration::from_millis(ms.max(1.0) as u64)).await;
                    let current = DELAY_GEN.with(|map| map.borrow().get(&key).copied());
                    if current != Some(generation) {
                        return;
                    }
                    DELAY_GEN.with(|map| {
                        map.borrow_mut().remove(&key);
                    });
                    let _ = cx.update(|_window, cx| {
                        dispatch_event(
                            target,
                            "",
                            "timer",
                            json!({ "timerId": id, "timerKind": "delay" }),
                        );
                        request_root_notify(cx, target);
                    });
                });
                std::mem::forget(task);
            }
            Action::DelayCancel(target, id) => {
                DELAY_GEN.with(|map| {
                    map.borrow_mut().remove(&(target, id));
                });
            }
            Action::AnimationStart(target, id, duration_ms, easing_name, generation) => {
                let clock = Rc::new(RefCell::new(AnimClock {
                    start: Instant::now(),
                    duration_ms: duration_ms.max(1.0),
                    easing: easing_name,
                    paused: false,
                    elapsed_at_pause: 0.0,
                    phase: 0.0,
                    state: "running".to_owned(),
                    generation,
                    running: true,
                }));
                ANIM_CLOCKS.with(|map| {
                    map.borrow_mut().insert((target, id), clock.clone());
                });
                let task = window.spawn(cx, async move |cx| {
                    loop {
                        Timer::after(Duration::from_millis(16)).await;
                        let current =
                            ANIM_CLOCKS.with(|map| map.borrow().get(&(target, id)).cloned());
                        let Some(current) = current else {
                            break;
                        };
                        let mut finished = false;
                        {
                            let mut state = current.borrow_mut();
                            if state.generation != generation || !state.running {
                                break;
                            }
                            if !state.paused {
                                let elapsed =
                                    state.start.elapsed().as_secs_f32() * 1000.0;
                                state.phase =
                                    (elapsed / state.duration_ms).clamp(0.0, 1.0);
                                if state.phase >= 1.0 {
                                    state.state = "done".to_owned();
                                    state.running = false;
                                    finished = true;
                                }
                            }
                        }
                        let _ =
                            cx.update(|_window, cx| request_root_notify(cx, target));
                        if finished {
                            dispatch_event(
                                target,
                                "",
                                "timer",
                                json!({ "timerId": id, "timerKind": "animation" }),
                            );
                            break;
                        }
                    }
                });
                std::mem::forget(task);
            }
            Action::AnimationPause(target, id) => {
                let clock =
                    ANIM_CLOCKS.with(|map| map.borrow().get(&(target, id)).cloned());
                if let Some(clock) = clock {
                    let mut state = clock.borrow_mut();
                    if state.running && !state.paused {
                        state.elapsed_at_pause =
                            state.start.elapsed().as_secs_f32() * 1000.0;
                        state.paused = true;
                        state.state = "paused".to_owned();
                    }
                }
            }
            Action::AnimationResume(target, id) => {
                let clock =
                    ANIM_CLOCKS.with(|map| map.borrow().get(&(target, id)).cloned());
                if let Some(clock) = clock {
                    let mut state = clock.borrow_mut();
                    if state.running && state.paused {
                        state.start = Instant::now()
                            - Duration::from_secs_f32(state.elapsed_at_pause / 1000.0);
                        state.paused = false;
                        state.state = "running".to_owned();
                    }
                }
            }
            Action::AnimationStop(target, id) => {
                let clock =
                    ANIM_CLOCKS.with(|map| map.borrow().get(&(target, id)).cloned());
                if let Some(clock) = clock {
                    let mut state = clock.borrow_mut();
                    state.running = false;
                    state.state = "stopped".to_owned();
                }
            }
            Action::ReadClipboard(target) => {
                let text = cx
                    .read_from_clipboard()
                    .and_then(|item| item.text())
                    .unwrap_or_default();
                CLIPBOARD.with(|slot| {
                    *slot.borrow_mut() = text.clone();
                });
                dispatch_event(target, "", "clipboard", json!({ "text": text }));
                request_root_notify(cx, target);
            }
            Action::WriteClipboard(text) => {
                cx.write_to_clipboard(ClipboardItem::new_string(text.clone()));
                CLIPBOARD.with(|slot| {
                    *slot.borrow_mut() = text;
                });
            }
        }
    }
    refresh_displays(cx);
}

struct FsAssets;

impl AssetSource for FsAssets {
    fn load(&self, path: &str) -> gpui::Result<Option<Cow<'static, [u8]>>> {
        let direct = std::path::PathBuf::from(path);
        let beside_repo = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../..")
            .join(path);
        for candidate in [direct, beside_repo] {
            if let Ok(bytes) = std::fs::read(candidate) {
                return Ok(Some(Cow::Owned(bytes)));
            }
        }
        Ok(None)
    }

    fn list(&self, _path: &str) -> gpui::Result<Vec<SharedString>> {
        Ok(Vec::new())
    }
}

fn window_options_from_json(value: &Value, title: &str, width: f32, height: f32) -> (WindowOptions, Option<gpui::Point<gpui::Pixels>>) {
    let mut options = WindowOptions::default();
    let mut origin = None;
    if let (Some(x), Some(y)) = (
        value.get("x").and_then(|v| v.as_f64()),
        value.get("y").and_then(|v| v.as_f64()),
    ) {
        origin = Some(point(px(x as f32), px(y as f32)));
    }
    options.window_bounds = origin.map(|origin| {
        WindowBounds::Windowed(Bounds {
            origin,
            size: size(px(width), px(height)),
        })
    });
    options.kind = match value.get("kind").and_then(|v| v.as_str()) {
        Some("popup") => WindowKind::PopUp,
        Some("floating") => WindowKind::Floating,
        Some("dialog") => WindowKind::Dialog,
        _ => WindowKind::Normal,
    };
    let traffic_light_position = match (
        value.get("trafficLightX").and_then(|v| v.as_f64()),
        value.get("trafficLightY").and_then(|v| v.as_f64()),
    ) {
        (Some(x), Some(y)) => Some(point(px(x as f32), px(y as f32))),
        _ => None,
    };
    let titlebar = value
        .get("titlebar")
        .and_then(|v| v.as_str())
        .unwrap_or("normal");
    options.titlebar = match titlebar {
        "hidden" => None,
        "transparent" => Some(TitlebarOptions {
            title: Some(title.to_owned().into()),
            appears_transparent: true,
            traffic_light_position,
        }),
        _ => Some(TitlebarOptions {
            title: Some(title.to_owned().into()),
            appears_transparent: false,
            traffic_light_position,
        }),
    };
    if let Some(v) = value.get("appOwnsTitlebarDrag").and_then(|v| v.as_bool()) {
        options.app_owns_titlebar_drag = v;
    }
    if let Some(v) = value.get("tabbingIdentifier").and_then(|v| v.as_str()) {
        options.tabbing_identifier = if v.is_empty() { None } else { Some(v.to_owned()) };
    }
    if let Some(v) = value.get("displayId").and_then(|v| v.as_u64()) {
        options.display_id = Some(gpui::DisplayId::new(v));
    }
    if let Some(v) = value.get("useDisplayP3").and_then(|v| v.as_bool()) {
        options.use_display_p3 = v;
    }
    let interval = |key: &str| -> Option<Option<std::time::Duration>> {
        match value.get(key) {
            Some(Value::Null) => Some(None),
            Some(v) => v
                .as_f64()
                .map(|ms| Some(std::time::Duration::from_secs_f64(ms / 1000.0))),
            None => None,
        }
    };
    if let Some(v) = interval("inactiveFrameInterval") {
        options.inactive_frame_interval = v;
    }
    if let Some(v) = interval("lowPowerFrameInterval") {
        options.low_power_frame_interval = v;
    }
    if let Some(v) = interval("thermalFrameInterval") {
        options.thermal_frame_interval = v;
    }
    if let Some(v) = value.get("focus").and_then(|v| v.as_bool()) {
        options.focus = v;
    }
    if let Some(v) = value.get("show").and_then(|v| v.as_bool()) {
        options.show = v;
    }
    if let Some(v) = value.get("movable").and_then(|v| v.as_bool()) {
        options.is_movable = v;
    }
    if let Some(v) = value.get("resizable").and_then(|v| v.as_bool()) {
        options.is_resizable = v;
    }
    if let Some(v) = value.get("minimizable").and_then(|v| v.as_bool()) {
        options.is_minimizable = v;
    }
    if let (Some(w), Some(h)) = (
        value.get("minWidth").and_then(|v| v.as_f64()),
        value.get("minHeight").and_then(|v| v.as_f64()),
    ) {
        options.window_min_size = Some(size(px(w as f32), px(h as f32)));
    }
    if let Some(v) = value.get("background").and_then(|v| v.as_str()) {
        options.window_background = match v {
            "transparent" => WindowBackgroundAppearance::Transparent,
            "blurred" => WindowBackgroundAppearance::Blurred,
            "mica" => WindowBackgroundAppearance::MicaBackdrop,
            "micaAlt" => WindowBackgroundAppearance::MicaAltBackdrop,
            _ => WindowBackgroundAppearance::Opaque,
        };
    }
    if let Some(v) = value.get("appId").and_then(|v| v.as_str()) {
        options.app_id = Some(v.to_owned());
    }
    if let Some(v) = value.get("decorations").and_then(|v| v.as_str()) {
        options.window_decorations = Some(match v {
            "client" => WindowDecorations::Client,
            _ => WindowDecorations::Server,
        });
    }
    (options, origin)
}

fn open_window_value(cx: &mut App, value: &Value) -> u64 {
    let title = value
        .get("title")
        .and_then(|v| v.as_str())
        .unwrap_or("MoonBit GPUI")
        .to_owned();
    let width = value.get("width").and_then(|v| v.as_f64()).unwrap_or(1100.0) as f32;
    let height = value.get("height").and_then(|v| v.as_f64()).unwrap_or(760.0) as f32;
    let tag = value
        .get("tag")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_owned();
    let (mut options, origin) = window_options_from_json(value, &title, width, height);
    if origin.is_none() {
        let bounds = Bounds::centered(None, size(px(width), px(height)), cx);
        options.window_bounds = Some(WindowBounds::Windowed(bounds));
    }
    let window_id = allocate_window_id();
    WINDOW_TAGS.with(|tags| {
        tags.borrow_mut().insert(window_id, tag);
    });
    WINDOW_STATE.with(|states| {
        states.borrow_mut().insert(
            window_id,
            WindowState {
                title: title.clone(),
                ..Default::default()
            },
        );
    });
    let open_task = cx.open_window(options, move |window, cx| {
        let handle = window.window_handle();
        WINDOWS.with(|windows| {
            windows.borrow_mut().insert(window_id, handle);
        });
        cx.new(move |cx| Root::new(window_id, cx))
    });
    // Surface window-creation failures instead of dropping them silently.
    cx.spawn(async move |_cx| {
        if let Err(error) = open_task.await {
            eprintln!("[gpui] failed to open window: {error:#}");
        }
    })
    .detach();
    window_id
}

fn start_application(
    options_json: Value,
    title: String,
    width: f32,
    height: f32,
    view: ViewFn,
    view_data: *mut c_void,
    event: EventFn,
    event_data: *mut c_void,
) -> i32 {
    let _ = (title, width, height);
    VIEW.with(|slot| slot.set(Some((view, view_data))));
    EVENT.with(|slot| slot.set(Some((event, event_data))));
    gpui_platform::application()
        .with_assets(FsAssets)
        .run(move |cx: &mut App| {
            menu_listeners!(
                cx;
                Menu0 => 0, Menu1 => 1, Menu2 => 2, Menu3 => 3, Menu4 => 4, Menu5 => 5,
                Menu6 => 6, Menu7 => 7, Menu8 => 8, Menu9 => 9, Menu10 => 10, Menu11 => 11,
                Menu12 => 12, Menu13 => 13, Menu14 => 14, Menu15 => 15, Menu16 => 16,
                Menu17 => 17, Menu18 => 18, Menu19 => 19, Menu20 => 20, Menu21 => 21,
                Menu22 => 22, Menu23 => 23, Menu24 => 24, Menu25 => 25, Menu26 => 26,
                Menu27 => 27, Menu28 => 28, Menu29 => 29, Menu30 => 30, Menu31 => 31,
            );
            key_listeners!(
                cx;
                KeyAction0 => 0, KeyAction1 => 1, KeyAction2 => 2, KeyAction3 => 3,
                KeyAction4 => 4, KeyAction5 => 5, KeyAction6 => 6, KeyAction7 => 7,
                KeyAction8 => 8, KeyAction9 => 9, KeyAction10 => 10, KeyAction11 => 11,
                KeyAction12 => 12, KeyAction13 => 13, KeyAction14 => 14, KeyAction15 => 15,
                KeyAction16 => 16, KeyAction17 => 17, KeyAction18 => 18, KeyAction19 => 19,
                KeyAction20 => 20, KeyAction21 => 21, KeyAction22 => 22, KeyAction23 => 23,
                KeyAction24 => 24, KeyAction25 => 25, KeyAction26 => 26, KeyAction27 => 27,
                KeyAction28 => 28, KeyAction29 => 29, KeyAction30 => 30, KeyAction31 => 31,
                KeyAction32 => 32, KeyAction33 => 33, KeyAction34 => 34, KeyAction35 => 35,
                KeyAction36 => 36, KeyAction37 => 37, KeyAction38 => 38, KeyAction39 => 39,
                KeyAction40 => 40, KeyAction41 => 41, KeyAction42 => 42, KeyAction43 => 43,
                KeyAction44 => 44, KeyAction45 => 45, KeyAction46 => 46, KeyAction47 => 47,
                KeyAction48 => 48, KeyAction49 => 49, KeyAction50 => 50, KeyAction51 => 51,
                KeyAction52 => 52, KeyAction53 => 53, KeyAction54 => 54, KeyAction55 => 55,
                KeyAction56 => 56, KeyAction57 => 57, KeyAction58 => 58, KeyAction59 => 59,
                KeyAction60 => 60, KeyAction61 => 61, KeyAction62 => 62, KeyAction63 => 63,
            );
            // Default quit shortcut: ⌘Q quits the app, like every Mac app.
            // Apps can override this by binding their own `cmd-q` (later
            // registrations win at equal specificity) — e.g. to show an
            // "unsaved changes" flow first.
            cx.bind_keys([KeyBinding::new("cmd-q", Quit, None)]);
            cx.on_action(|_: &Quit, cx: &mut App| {
                cx.quit();
            });
            cx.on_window_closed(|cx, _window_id| {
                if cx.windows().is_empty() {
                    cx.quit();
                }
            })
            .detach();
            open_window_value(cx, &options_json);
            cx.activate(true);
        });
    0
}

fn png_dimensions(bytes: &[u8]) -> Option<(u32, u32)> {
    if bytes.len() < 24 {
        return None;
    }
    if !bytes.starts_with(&[0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a]) {
        return None;
    }
    if &bytes[12..16] != b"IHDR" {
        return None;
    }
    let width = u32::from_be_bytes([bytes[16], bytes[17], bytes[18], bytes[19]]);
    let height = u32::from_be_bytes([bytes[20], bytes[21], bytes[22], bytes[23]]);
    if width == 0 || height == 0 {
        return None;
    }
    Some((width, height))
}

#[cfg(target_os = "macos")]
fn capture_window_png_impl(path: &str) -> Value {
    let id = current_window();
    let metrics = WINDOW_CAPTURE.with(|map| {
        let map = map.borrow();
        map.get(&id).copied().or_else(|| {
            if id == 0 && map.len() == 1 {
                map.values().next().copied()
            } else {
                None
            }
        })
    });
    let Some(metrics) = metrics else {
        return json!({
            "ok": false,
            "error": "no active GPUI window to capture",
        });
    };
    let _ = std::fs::remove_file(path);
    let status = match std::process::Command::new("screencapture")
        .arg("-l")
        .arg(metrics.window_number.to_string())
        .arg("-o")
        .arg("-x")
        .arg(path)
        .status()
    {
        Ok(status) => status,
        Err(error) => {
            return json!({
                "ok": false,
                "error": format!("failed to run screencapture: {error}"),
            });
        }
    };
    if !status.success() {
        return json!({
            "ok": false,
            "error": format!("screencapture exited with {status}"),
        });
    }
    let bytes = match std::fs::read(path) {
        Ok(bytes) => bytes,
        Err(error) => {
            return json!({
                "ok": false,
                "error": format!("failed to read captured PNG: {error}"),
            });
        }
    };
    let Some((width, height)) = png_dimensions(&bytes) else {
        return json!({
            "ok": false,
            "error": "screencapture did not produce a valid PNG",
        });
    };
    let scale = if metrics.scale > 0.0 {
        metrics.scale
    } else {
        1.0
    };
    let mut content_origin_y = (height as f64) / scale - metrics.content_height;
    if content_origin_y < 0.0 {
        content_origin_y = metrics.titlebar_height;
    }
    if content_origin_y < 0.0 {
        content_origin_y = 0.0;
    }
    let content_origin_x = metrics.content_origin_x.max(0.0);
    json!({
        "ok": true,
        "width": width as i64,
        "height": height as i64,
        "scale": scale,
        "contentOriginX": content_origin_x,
        "contentOriginY": content_origin_y,
    })
}

#[cfg(not(target_os = "macos"))]
fn capture_window_png_impl(_path: &str) -> Value {
    json!({
        "ok": false,
        "error": "capture_window_png is only implemented on macOS",
    })
}

#[no_mangle]
pub extern "C" fn gpui_capture_window_png(path: *const u8) -> *mut u8 {
    let path = bytes_string(path);
    let response = if path.is_empty() {
        json!({
            "ok": false,
            "error": "capture_window_png requires a file path",
        })
    } else {
        capture_window_png_impl(&path)
    };
    make_mbt_bytes(&response.to_string())
}

#[no_mangle]
pub extern "C" fn gpui_run(
    title: *const c_char,
    width: f64,
    height: f64,
    view: ViewFn,
    view_data: *mut c_void,
    event: EventFn,
    event_data: *mut c_void,
) -> i32 {
    let title = if title.is_null() {
        "MoonBit GPUI".to_owned()
    } else {
        unsafe { CStr::from_ptr(title) }.to_string_lossy().into_owned()
    };
    start_application(
        json!({}),
        title,
        width as f32,
        height as f32,
        view,
        view_data,
        event,
        event_data,
    )
}

#[no_mangle]
pub extern "C" fn gpui_run_with_options(
    options: *const u8,
    view: ViewFn,
    view_data: *mut c_void,
    event: EventFn,
    event_data: *mut c_void,
) -> i32 {
    let parsed: Value =
        serde_json::from_str(&bytes_string(options)).unwrap_or_else(|_| json!({}));
    let title = parsed
        .get("title")
        .and_then(|v| v.as_str())
        .unwrap_or("MoonBit GPUI")
        .to_owned();
    let width = parsed.get("width").and_then(|v| v.as_f64()).unwrap_or(1100.0) as f32;
    let height = parsed.get("height").and_then(|v| v.as_f64()).unwrap_or(760.0) as f32;
    start_application(parsed, title, width, height, view, view_data, event, event_data)
}

#[no_mangle]
pub extern "C" fn gpui_register_rows(cb: RowsFn, data: *mut c_void) {
    ROWS.with(|slot| slot.set(Some((cb, data))));
}

#[no_mangle]
pub extern "C" fn gpui_notify() {}

#[no_mangle]
pub extern "C" fn gpui_open_window(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    QUEUE.with(|queue| queue.borrow_mut().push(Action::OpenWindow(parsed)));
}

#[no_mangle]
pub extern "C" fn gpui_window_id() -> i64 {
    current_window() as i64
}

#[no_mangle]
pub extern "C" fn gpui_window_tag() -> *mut u8 {
    let id = current_window();
    let tag = WINDOW_TAGS.with(|tags| tags.borrow().get(&id).cloned().unwrap_or_default());
    make_mbt_bytes(&tag)
}

/// ABI revision of this shim. Bump it whenever the C ABI surface changes
/// in a backwards-incompatible way. See ABI.md.
#[no_mangle]
pub extern "C" fn gpui_abi_version() -> i32 {
    1
}

/// The gpui crate version this shim is built against. Keep in sync with
/// Cargo.toml.
#[no_mangle]
pub extern "C" fn gpui_gpui_version() -> *mut u8 {
    make_mbt_bytes(GPUUTIL_GPUI_VERSION)
}

#[no_mangle]
pub extern "C" fn gpui_window_state() -> *mut u8 {
    let id = current_window();
    let text = WINDOW_STATE.with(|states| {
        let states = states.borrow();
        let state = states.get(&id).cloned().unwrap_or_default();
        let (x, y, width, height) = state
            .bounds
            .map(|bounds| {
                (
                    f32::from(bounds.origin.x),
                    f32::from(bounds.origin.y),
                    f32::from(bounds.size.width),
                    f32::from(bounds.size.height),
                )
            })
            .unwrap_or((0.0, 0.0, 0.0, 0.0));
        json!({
            "id": id,
            "tag": WINDOW_TAGS.with(|tags| tags.borrow().get(&id).cloned().unwrap_or_default()),
            "x": x,
            "y": y,
            "width": width,
            "height": height,
            "scale": state.scale,
            "active": state.active,
            "fullscreen": state.fullscreen,
            "minimized": state.minimized,
            "maximized": state.maximized,
            "title": state.title,
        })
        .to_string()
    });
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_set_title(title: *const u8) {
    let title = bytes_string(title);
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue.borrow_mut().push(Action::SetTitle(window_id, title))
    });
}

#[no_mangle]
pub extern "C" fn gpui_minimize() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Minimize(window_id)));
}

#[no_mangle]
pub extern "C" fn gpui_toggle_fullscreen() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Fullscreen(window_id)));
}

#[no_mangle]
pub extern "C" fn gpui_set_fullscreen(value: i32) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::SetFullscreen(window_id, value != 0))
    });
}

#[no_mangle]
pub extern "C" fn gpui_set_minimized(value: i32) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::SetMinimized(window_id, value != 0))
    });
}

/// Bring the current window to the front and give it keyboard focus.
#[no_mangle]
pub extern "C" fn gpui_activate() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Activate(window_id)));
}

/// Perform the platform "zoom" (macOS traffic-light green button) on the
/// current window.
#[no_mangle]
pub extern "C" fn gpui_zoom_window() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Zoom(window_id)));
}

/// When `value` is non-zero, OS-initiated close requests on the current
/// window are refused and a `closeRequest` event is dispatched instead.
/// Call `gpui_close_window` to close programmatically. Clear with `0`.
#[no_mangle]
pub extern "C" fn gpui_set_close_veto(value: i32) {
    let window_id = current_window();
    CLOSE_VETO.with(|set| {
        if value != 0 {
            set.borrow_mut().insert(window_id);
        } else {
            set.borrow_mut().remove(&window_id);
        }
    });
}

/// Begin a platform window move drag (for custom titlebars).
#[no_mangle]
pub extern "C" fn gpui_start_window_move() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::StartWindowMove(window_id)));
}

/// Begin a platform window resize drag from the given edge.
/// 0=Top 1=TopRight 2=Right 3=BottomRight 4=Bottom 5=BottomLeft 6=Left 7=TopLeft
#[no_mangle]
pub extern "C" fn gpui_start_window_resize(edge: i32) {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::StartWindowResize(window_id, edge)));
}

/// Mark the window's document as edited (macOS shows the dot in the close button).
#[no_mangle]
pub extern "C" fn gpui_set_window_edited(value: i32) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::SetWindowEdited(window_id, value != 0))
    });
}

#[no_mangle]
pub extern "C" fn gpui_set_maximized(value: i32) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::SetMaximized(window_id, value != 0))
    });
}

#[no_mangle]
pub extern "C" fn gpui_resize(width: f64, height: f64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::Resize(window_id, width as f32, height as f32))
    });
}

#[no_mangle]
pub extern "C" fn gpui_set_bounds(_x: f64, _y: f64, width: f64, height: f64) {
    // gpui 0.3 has no public position setter after a window exists.
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::Resize(window_id, width as f32, height as f32))
    });
}

#[no_mangle]
pub extern "C" fn gpui_close_window() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Close(window_id)));
}

#[no_mangle]
pub extern "C" fn gpui_close_window_id(id: i64) {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Close(id as u64)));
}

#[no_mangle]
pub extern "C" fn gpui_quit() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Quit));
}

#[no_mangle]
pub extern "C" fn gpui_after(ms: u64, timer_id: i64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::After(window_id, ms, timer_id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_set_menus(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    QUEUE.with(|queue| queue.borrow_mut().push(Action::SetMenus(parsed)));
}

#[no_mangle]
pub extern "C" fn gpui_bind_keys(value: *const u8) {
    let spec = bytes_string(value);
    QUEUE.with(|queue| queue.borrow_mut().push(Action::BindKeys(spec)));
}

#[no_mangle]
pub extern "C" fn gpui_bind_keys_scoped(value: *const u8, context: *const u8) {
    let spec = bytes_string(value);
    let context = bytes_string(context);
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::BindKeysScoped(spec, context))
    });
}

#[no_mangle]
pub extern "C" fn gpui_prompt(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue.borrow_mut().push(Action::Prompt(window_id, parsed))
    });
}

#[no_mangle]
pub extern "C" fn gpui_prompt_for_paths(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::PromptForPaths(window_id, parsed))
    });
}

#[no_mangle]
pub extern "C" fn gpui_prompt_for_new_path(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::PromptForNewPath(window_id, parsed))
    });
}

#[no_mangle]
pub extern "C" fn gpui_focus(id: *const u8) {
    let id = bytes_string(id);
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue.borrow_mut().push(Action::Focus(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_focus_next() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::FocusNext(window_id)));
}

#[no_mangle]
pub extern "C" fn gpui_focus_previous() {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::FocusPrevious(window_id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_blur() {
    let window_id = current_window();
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Blur(window_id)));
}

#[no_mangle]
pub extern "C" fn gpui_focused_id() -> *mut u8 {
    let window_id = current_window();
    let id = FOCUSED_ID.with(|map| {
        map.borrow()
            .get(&window_id)
            .cloned()
            .unwrap_or_default()
    });
    make_mbt_bytes(&id)
}

#[no_mangle]
pub extern "C" fn gpui_scroll_to(id: *const u8, x: f64, y: f64) {
    let id = bytes_string(id);
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::ScrollTo(window_id, id, x as f32, y as f32))
    });
}

#[no_mangle]
pub extern "C" fn gpui_scroll_index(id: *const u8, index: i32) {
    let id = bytes_string(id);
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::ListScrollTo(window_id, id, index.max(0) as usize))
    });
}

#[no_mangle]
pub extern "C" fn gpui_editor_undo(id: *const u8) {
    let id = bytes_string(id);
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::EditorUndo(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_editor_redo(id: *const u8) {
    let id = bytes_string(id);
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::EditorRedo(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_tick(id: i64, ms: f64) {
    let window_id = current_window();
    let generation = animation_generation();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::Tick(window_id, id, ms as f32, generation))
    });
}

#[no_mangle]
pub extern "C" fn gpui_tick_stop(id: i64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::TickStop(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_delay(id: i64, ms: f64) {
    let window_id = current_window();
    let generation = animation_generation();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::Delay(window_id, id, ms as f32, generation))
    });
}

#[no_mangle]
pub extern "C" fn gpui_delay_cancel(id: i64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::DelayCancel(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_animation(id: i64, ms: f64, easing_name: *const u8) {
    let window_id = current_window();
    let easing_name = bytes_string(easing_name);
    let generation = animation_generation();
    QUEUE.with(|queue| {
        queue.borrow_mut().push(Action::AnimationStart(
            window_id,
            id,
            ms as f32,
            easing_name,
            generation,
        ))
    });
}

#[no_mangle]
pub extern "C" fn gpui_animation_pause(id: i64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::AnimationPause(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_animation_resume(id: i64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::AnimationResume(window_id, id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_animation_stop(id: i64) {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::AnimationStop(window_id, id))
    });
}

fn animation_clock(id: i64) -> Option<Rc<RefCell<AnimClock>>> {
    let window_id = current_window();
    ANIM_CLOCKS.with(|map| map.borrow().get(&(window_id, id)).cloned())
}

#[no_mangle]
pub extern "C" fn gpui_animation_phase(id: i64) -> f64 {
    match animation_clock(id) {
        Some(clock) => {
            let state = clock.borrow();
            easing_value(&state.easing, state.phase) as f64
        }
        None => 0.0,
    }
}

#[no_mangle]
pub extern "C" fn gpui_animation_state(id: i64) -> *mut u8 {
    let text = match animation_clock(id) {
        Some(clock) => {
            let state = clock.borrow();
            json!({
                "phase": easing_value(&state.easing, state.phase),
                "raw": state.phase,
                "state": state.state,
                "running": state.running,
            })
            .to_string()
        }
        None => json!({
            "phase": 0.0,
            "raw": 0.0,
            "state": "idle",
            "running": false,
        })
        .to_string(),
    };
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_easing_at(name: *const u8, t: f64) -> f64 {
    easing_value(&bytes_string(name), t as f32) as f64
}

#[no_mangle]
pub extern "C" fn gpui_read_clipboard() -> *mut u8 {
    let text = CLIPBOARD.with(|slot| slot.borrow().clone());
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_request_clipboard() {
    let window_id = current_window();
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::ReadClipboard(window_id))
    });
}

#[no_mangle]
pub extern "C" fn gpui_write_clipboard(value: *const u8) {
    let text = bytes_string(value);
    QUEUE.with(|queue| queue.borrow_mut().push(Action::WriteClipboard(text)));
}

#[no_mangle]
pub extern "C" fn gpui_displays() -> *mut u8 {
    let text = DISPLAYS.with(|slot| json!(slot.borrow().clone()).to_string());
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_primary_display() -> *mut u8 {
    let text = PRIMARY_DISPLAY.with(|slot| slot.borrow().to_string());
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_scroll_offset(id: *const u8) -> *mut u8 {
    let id = bytes_string(id);
    let window_id = current_window();
    let offset = SCROLL.with(|map| map.borrow().get(&(window_id, id)).cloned());
    let text = match offset {
        Some(handle) => {
            let offset = handle.offset();
            json!({
                "x": -f32::from(offset.x),
                "y": -f32::from(offset.y),
            })
            .to_string()
        }
        None => json!({ "x": 0.0, "y": 0.0 }).to_string(),
    };
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_scroll_extent(id: *const u8) -> *mut u8 {
    let id = bytes_string(id);
    let window_id = current_window();
    let handle = SCROLL.with(|map| map.borrow().get(&(window_id, id)).cloned());
    let text = match handle {
        Some(handle) => {
            let max = handle.max_offset();
            let bounds = handle.bounds();
            let offset = handle.offset();
            let view_width = f32::from(bounds.size.width).max(0.0);
            let view_height = f32::from(bounds.size.height).max(0.0);
            let max_x = f32::from(max.x).max(0.0);
            let max_y = f32::from(max.y).max(0.0);
            json!({
                "x": -f32::from(offset.x),
                "y": -f32::from(offset.y),
                "viewWidth": view_width,
                "viewHeight": view_height,
                "contentWidth": view_width + max_x,
                "contentHeight": view_height + max_y,
                "maxX": max_x,
                "maxY": max_y,
            })
            .to_string()
        }
        None => json!({
            "x": 0.0,
            "y": 0.0,
            "viewWidth": 0.0,
            "viewHeight": 0.0,
            "contentWidth": 0.0,
            "contentHeight": 0.0,
            "maxX": 0.0,
            "maxY": 0.0,
        })
        .to_string(),
    };
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_node_bounds(id: *const u8) -> *mut u8 {
    let id = bytes_string(id);
    let window_id = current_window();
    let bounds = NODE_BOUNDS.with(|map| map.borrow().get(&(window_id, id)).copied());
    let text = match bounds {
        Some(bounds) => json!({
            "x": f32::from(bounds.origin.x),
            "y": f32::from(bounds.origin.y),
            "w": f32::from(bounds.size.width),
            "h": f32::from(bounds.size.height),
        })
        .to_string(),
        None => json!({ "x": 0.0, "y": 0.0, "w": 0.0, "h": 0.0 }).to_string(),
    };
    make_mbt_bytes(&text)
}

#[no_mangle]
pub extern "C" fn gpui_list_offset(id: *const u8) -> *mut u8 {
    let id = bytes_string(id);
    let window_id = current_window();
    let handle = LIST_SCROLL.with(|map| map.borrow().get(&(window_id, id.clone())).cloned());
    let text = match handle {
        Some(handle) => {
            let state = handle.0.borrow();
            let offset = state.base_handle.offset();
            let count = LIST_COUNT.with(|map| {
                map.borrow()
                    .get(&(window_id, id))
                    .copied()
                    .unwrap_or(0)
            });
            let row_height = list_row_height(&state, count);
            let index = ((-f32::from(offset.y)) / row_height).floor().max(0.0) as usize;
            json!({
                "x": f32::from(offset.x),
                "y": f32::from(offset.y),
                "index": index,
            })
            .to_string()
        }
        None => json!({ "x": 0.0, "y": 0.0, "index": 0 }).to_string(),
    };
    make_mbt_bytes(&text)
}
