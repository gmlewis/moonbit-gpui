// GPUI C ABI for MoonBit.
//
// MoonBit describes its UI as a JSON tree once per frame. This shim parses
// that tree, builds real GPUI elements, and sends input events back as JSON.
// The callback boundary uses MoonBit `Bytes` objects (moonbit_make_bytes).

use std::borrow::Cow;
use std::cell::{Cell, RefCell};
use std::collections::{HashMap, HashSet};
use std::ffi::{c_char, c_void, CStr};
use std::rc::Rc;
use std::slice;
use std::time::Duration;

use gpui::prelude::*;
use gpui::{
    actions, canvas, div, img, linear_color_stop, linear_gradient, point, px, quad, relative, rgb,
    rgba, size, svg, transparent_black, uniform_list, Action as GpuiAction, AlignItems, AlignSelf, AnyElement,
    Animation, AnimationExt, App, Application, AssetSource, Bounds, ClipboardItem, ClickEvent, Context,
    CursorStyle, ElementId, Entity, EntityId, FocusHandle, FontWeight, Hsla, InteractiveElement,
    IntoElement, KeyDownEvent, Length, Menu, MenuItem, MouseButton, ParentElement, PromptButton,
    PromptLevel, Render, ScrollDelta, ScrollHandle, SharedString, Stateful,
    StatefulInteractiveElement, Styled, SystemMenuType, Timer, TitlebarOptions,
    UniformListScrollHandle, UniformListScrollState, Window, WindowBackgroundAppearance,
    WindowBounds, WindowDecorations,
    WindowOptions,
};
use serde_json::{json, Value};

type ViewFn = extern "C" fn(*mut c_void) -> *mut u8;
type EventFn = extern "C" fn(*mut c_void, *mut u8);
type RowsFn = extern "C" fn(*mut c_void, *mut u8, i32, i32) -> *mut u8;

extern "C" {
    fn moonbit_make_bytes(len: i32, init: i32) -> *mut u8;
    fn moonbit_decref(obj: *mut c_void);
}

thread_local! {
    static VIEW: Cell<Option<(ViewFn, *mut c_void)>> = const { Cell::new(None) };
    static EVENT: Cell<Option<(EventFn, *mut c_void)>> = const { Cell::new(None) };
    static ROWS: Cell<Option<(RowsFn, *mut c_void)>> = const { Cell::new(None) };
    static ROOT: Cell<Option<u64>> = const { Cell::new(None) };
    static QUEUE: RefCell<Vec<Action>> = const { RefCell::new(Vec::new()) };
    static FOCUS: RefCell<HashMap<String, FocusHandle>> = RefCell::new(HashMap::new());
    static SCROLL: RefCell<HashMap<String, ScrollHandle>> = RefCell::new(HashMap::new());
    static LIST_SCROLL: RefCell<HashMap<String, UniformListScrollHandle>> =
        RefCell::new(HashMap::new());
    static LIST_COUNT: RefCell<HashMap<String, usize>> = RefCell::new(HashMap::new());
    static FOCUSED_ID: RefCell<String> = const { RefCell::new(String::new()) };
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
    SetTitle(String),
    Minimize,
    Fullscreen,
    Close,
    Quit,
    After(u64, i64),
    SetMenus(Value),
    Prompt(Value),
    Focus(String),
    FocusNext,
    FocusPrevious,
    Blur,
    ScrollTo(String, f32, f32),
    ListScrollTo(String, usize),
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

fn call_view() -> String {
    VIEW.with(|slot| match slot.get() {
        Some((f, data)) => {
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

fn call_rows(key: &str, start: usize, end: usize) -> String {
    ROWS.with(|slot| match slot.get() {
        Some((f, data)) => {
            let key_ptr = make_mbt_bytes(key);
            let ptr = f(data, key_ptr, start as i32, end as i32);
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
    EVENT.with(|slot| {
        if let Some((f, data)) = slot.get() {
            let ptr = make_mbt_bytes(json_text);
            f(data, ptr);
        }
    });
}

fn request_root_notify(cx: &mut App) {
    if let Some(id) = ROOT.with(|root| root.get()) {
        cx.notify(EntityId::from(id));
    }
}

fn color(value: &Value) -> Option<Hsla> {
    let text = value.as_str()?;
    let hex = text.trim_start_matches('#');
    let number = u32::from_str_radix(hex, 16).ok()?;
    if hex.len() == 8 {
        Some(rgba(number).into())
    } else {
        Some(rgb(number).into())
    }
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
        "none" => CursorStyle::None,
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

    if let Some(v) = s.get("display").and_then(|v| v.as_str()) {
        match v {
            "flex" => el = el.flex(),
            "grid" => el = el.grid(),
            "block" => el = el.block(),
            "none" => el = el.hidden(),
            _ => {}
        }
    }
    if let Some(v) = s.get("flexDirection").and_then(|v| v.as_str()) {
        match v {
            "row" => el = el.flex_row(),
            "row-reverse" => el = el.flex_row_reverse(),
            "column-reverse" => el = el.flex_col_reverse(),
            _ => el = el.flex_col(),
        }
    }
    if let Some(v) = s.get("flexWrap").and_then(|v| v.as_str()) {
        if v == "wrap" {
            el = el.flex_wrap();
        }
    }
    if let Some(v) = s.get("gap").and_then(definite) {
        el = el.gap(v);
    }
    if let Some(v) = s.get("rowGap").and_then(definite) {
        el = el.gap_y(v);
    }
    if let Some(v) = s.get("columnGap").and_then(definite) {
        el = el.gap_x(v);
    }
    if let Some(v) = s.get("justifyContent").and_then(|v| v.as_str()) {
        match v {
            "center" => el = el.justify_center(),
            "start" => el = el.justify_start(),
            "end" => el = el.justify_end(),
            "between" | "space-between" => el = el.justify_between(),
            "around" => el = el.justify_around(),
            _ => {}
        }
    }
    if let Some(v) = s.get("alignItems").and_then(|v| v.as_str()) {
        match v {
            "center" => el = el.items_center(),
            "start" => el = el.items_start(),
            "end" => el = el.items_end(),
            "stretch" => el.style().align_items = Some(AlignItems::Stretch),
            _ => {}
        }
    }
    if let Some(v) = s.get("width").and_then(length) {
        el = el.w(v);
    }
    if let Some(v) = s.get("height").and_then(length) {
        el = el.h(v);
    }
    if let Some(v) = s.get("minWidth").and_then(length) {
        el = el.min_w(v);
    }
    if let Some(v) = s.get("minHeight").and_then(length) {
        el = el.min_h(v);
    }
    if let Some(v) = s.get("maxWidth").and_then(length) {
        el = el.max_w(v);
    }
    if let Some(v) = s.get("maxHeight").and_then(length) {
        el = el.max_h(v);
    }
    if let Some(v) = s.get("padding").and_then(definite) {
        el = el.p(v);
    }
    if let Some(v) = s.get("paddingX").and_then(definite) {
        el = el.px(v);
    }
    if let Some(v) = s.get("paddingY").and_then(definite) {
        el = el.py(v);
    }
    if let Some(v) = s.get("paddingTop").and_then(definite) {
        el = el.pt(v);
    }
    if let Some(v) = s.get("paddingRight").and_then(definite) {
        el = el.pr(v);
    }
    if let Some(v) = s.get("paddingBottom").and_then(definite) {
        el = el.pb(v);
    }
    if let Some(v) = s.get("paddingLeft").and_then(definite) {
        el = el.pl(v);
    }
    if let Some(v) = s.get("margin").and_then(definite) {
        el = el.m(v);
    }
    if let Some(v) = s.get("marginX").and_then(definite) {
        el = el.mx(v);
    }
    if let Some(v) = s.get("marginY").and_then(definite) {
        el = el.my(v);
    }
    if let Some(v) = s.get("marginTop").and_then(definite) {
        el = el.mt(v);
    }
    if let Some(v) = s.get("marginRight").and_then(definite) {
        el = el.mr(v);
    }
    if let Some(v) = s.get("marginBottom").and_then(definite) {
        el = el.mb(v);
    }
    if let Some(v) = s.get("marginLeft").and_then(definite) {
        el = el.ml(v);
    }
    if let Some(v) = s.get("flexGrow").and_then(number) {
        el.style().flex_grow = Some(v);
    }
    if let Some(v) = s.get("flexShrink").and_then(number) {
        el.style().flex_shrink = Some(v);
    }
    if let Some(v) = s.get("flexBasis").and_then(length) {
        el = el.flex_basis(v);
    }
    if let Some(c) = s.get("backgroundColor").and_then(color) {
        el = el.bg(c);
    }
    if let Some(gradient) = s.get("backgroundGradient") {
        if let Some(g) = gradient.as_object() {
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
            el = el.bg(linear_gradient(
                angle,
                linear_color_stop(first.0, first.1),
                linear_color_stop(last.0, last.1),
            ));
        }
    }
    if let Some(c) = s.get("color").and_then(color) {
        el = el.text_color(c);
    }
    if let Some(c) = s.get("borderColor").and_then(color) {
        el = el.border_color(c);
    }
    if let Some(w) = s.get("borderWidth").and_then(number) {
        el = el.border(px(w));
        if s.get("borderStyle").and_then(|v| v.as_str()) == Some("dashed") {
            el = el.border_dashed();
        }
    }
    let side_keys = ["borderTopWidth", "borderRightWidth", "borderBottomWidth", "borderLeftWidth"];
    if side_keys.iter().any(|k| s.contains_key(*k)) {
        let base = s.get("borderWidth").and_then(number).unwrap_or(0.0);
        let side = |key: &str| -> gpui::AbsoluteLength {
            px(s.get(key).and_then(number).unwrap_or(base)).into()
        };
        el.style().border_widths = gpui::EdgesRefinement {
            top: Some(side("borderTopWidth")),
            right: Some(side("borderRightWidth")),
            bottom: Some(side("borderBottomWidth")),
            left: Some(side("borderLeftWidth")),
        };
    }
    if let Some(r) = s.get("borderRadius").and_then(|v| v.as_f64()) {
        el = el.rounded(px(r as f32));
    }
    if let Some(v) = s.get("shadow").and_then(|v| v.as_str()) {
        match v {
            "sm" => el = el.shadow_sm(),
            "md" => el = el.shadow_md(),
            "lg" => el = el.shadow_lg(),
            "xl" => el = el.shadow_xl(),
            _ => {}
        }
    }
    if let Some(v) = s.get("opacity").and_then(number) {
        el = el.opacity(v);
    }
    if let Some(v) = s.get("overflow").and_then(|v| v.as_str()) {
        if v == "hidden" {
            el = el.overflow_hidden();
        }
    }
    if let Some(v) = s.get("overflowY").and_then(|v| v.as_str()) {
        if v == "scroll" {
            el = el.overflow_y_scroll();
        } else if v == "hidden" {
            el = el.overflow_y_hidden();
        }
    }
    if let Some(v) = s.get("overflowX").and_then(|v| v.as_str()) {
        if v == "scroll" {
            el = el.overflow_x_scroll();
        } else if v == "hidden" {
            el = el.overflow_x_hidden();
        }
    }
    if let Some(v) = s.get("position").and_then(|v| v.as_str()) {
        match v {
            "absolute" => el = el.absolute(),
            "relative" => el = el.relative(),
            _ => {}
        }
    }
    for (key, method) in [("top", 0), ("right", 1), ("bottom", 2), ("left", 3)] {
        if let Some(v) = s.get(key).and_then(length) {
            el = match method {
                0 => el.top(v),
                1 => el.right(v),
                2 => el.bottom(v),
                _ => el.left(v),
            };
        }
    }
    if let Some(v) = s.get("fontSize").and_then(number) {
        el = el.text_size(px(v));
        if s.get("lineHeight").is_none() {
            el = el.line_height(px(v * 1.3));
        }
    }
    if let Some(v) = s.get("fontWeight").and_then(weight) {
        el = el.font_weight(v);
    }
    if let Some(v) = s.get("lineHeight").and_then(|v| v.as_f64()) {
        el = el.line_height(px(v as f32));
    }
    if let Some(v) = s.get("fontFamily").and_then(|v| v.as_str()) {
        el = el.font_family(SharedString::from(v.to_owned()));
    }
    if s.get("italic").and_then(|v| v.as_bool()) == Some(true) {
        el = el.italic();
    }
    if s.get("underline").and_then(|v| v.as_bool()) == Some(true) {
        el = el.underline();
    }
    if s.get("strikethrough").and_then(|v| v.as_bool()) == Some(true) {
        el = el.line_through();
    }
    if let Some(n) = s.get("lineClamp").and_then(|v| v.as_u64()) {
        el = el.line_clamp(n as usize);
    }
    if s.get("disableLigatures").and_then(|v| v.as_bool()) == Some(true) {
        el.text_style()
            .get_or_insert_with(Default::default)
            .font_features = Some(gpui::FontFeatures::disable_ligatures());
    }
    if let Some(v) = s.get("alignSelf").and_then(|v| v.as_str()) {
        el.style().align_self = match v {
            "center" => Some(AlignSelf::Center),
            "start" => Some(AlignSelf::Start),
            "end" => Some(AlignSelf::End),
            "stretch" => Some(AlignSelf::Stretch),
            _ => None,
        };
    }
    if let Some(v) = s.get("gridCols").and_then(|v| v.as_u64()) {
        el = el.grid();
        el.style().grid_cols = Some(v as u16);
    }
    if let Some(v) = s.get("aspectRatio").and_then(number) {
        el.style().aspect_ratio = Some(v);
    }
    if let Some(v) = s.get("textAlign").and_then(|v| v.as_str()) {
        match v {
            "center" => el = el.text_center(),
            "right" => el = el.text_right(),
            _ => {}
        }
    }
    if s.get("textEllipsis").and_then(|v| v.as_bool()) == Some(true) {
        el = el.text_ellipsis();
    }
    if let Some(v) = s.get("cursor").and_then(|v| v.as_str()) {
        el.style().mouse_cursor = Some(cursor_style(v));
    }
    if focused {
        if let Some(c) = s.get("focusRingColor").and_then(color) {
            let w = s.get("focusRingWidth").and_then(number).unwrap_or(2.0);
            el = el.border(px(w)).border_color(c);
        }
    }
    let hover_bg = s.get("hoverBackground").and_then(color);
    let hover_color = s.get("hoverColor").and_then(color);
    if hover_bg.is_some() || hover_color.is_some() {
        el = el.hover(move |mut style| {
            if let Some(c) = hover_bg {
                style = style.bg(c);
            }
            if let Some(c) = hover_color {
                style = style.text_color(c);
            }
            style
        });
    }
    if let Some(c) = s.get("activeBackground").and_then(color) {
        el = el.active(move |style| style.bg(c));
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

fn dispatch_event(id: &str, kind: &str, detail: Value) {
    let mut event = detail;
    if let Value::Object(map) = &mut event {
        map.insert("id".to_owned(), json!(id));
        map.insert("type".to_owned(), json!(kind));
    }
    dispatch(&event.to_string());
}

fn focus_handle_for(id: &str, cx: &mut App) -> FocusHandle {
    let existing = FOCUS.with(|map| map.borrow().get(id).cloned());
    if let Some(handle) = existing {
        return handle;
    }
    let handle = cx.focus_handle();
    FOCUS.with(|map| {
        map.borrow_mut().insert(id.to_owned(), handle.clone());
    });
    handle
}

fn scroll_handle_for(id: &str) -> ScrollHandle {
    let existing = SCROLL.with(|map| map.borrow().get(id).cloned());
    if let Some(handle) = existing {
        return handle;
    }
    let handle = ScrollHandle::new();
    SCROLL.with(|map| {
        map.borrow_mut().insert(id.to_owned(), handle.clone());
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

fn list_scroll_handle_for(id: &str) -> UniformListScrollHandle {
    let existing = LIST_SCROLL.with(|map| map.borrow().get(id).cloned());
    if let Some(handle) = existing {
        return handle;
    }
    let handle = UniformListScrollHandle::new();
    LIST_SCROLL.with(|map| {
        map.borrow_mut().insert(id.to_owned(), handle.clone());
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

fn animation_of(node: &Value) -> Option<Animation> {
    let spec = node.get("animation")?.as_object()?;
    let duration_ms = spec.get("durationMs").and_then(|v| v.as_f64()).unwrap_or(600.0);
    let pulse = spec.get("pulse").and_then(|v| v.as_bool()).unwrap_or(false);
    let ease = spec.get("easing").and_then(|v| v.as_str()).unwrap_or("linear");
    Some(Animation {
        duration: Duration::from_millis(duration_ms.max(1.0) as u64),
        oneshot: !pulse,
        easing: easing(ease),
    })
}

fn animation_bounds(node: &Value) -> (f32, f32) {
    let spec = node.get("animation").and_then(|v| v.as_object());
    match spec {
        Some(spec) => (
            spec.get("fromOpacity").and_then(|v| v.as_f64()).unwrap_or(0.0) as f32,
            spec.get("toOpacity").and_then(|v| v.as_f64()).unwrap_or(1.0) as f32,
        ),
        None => (0.0, 1.0),
    }
}

fn animation_is_pulse(node: &Value) -> bool {
    node.get("animation")
        .and_then(|v| v.as_object())
        .and_then(|spec| spec.get("pulse"))
        .and_then(|v| v.as_bool())
        .unwrap_or(false)
}

fn build_node(
    node: &Value,
    inputs: &HashMap<String, Entity<TextInput>>,
    window: &mut Window,
    cx: &mut App,
    focused_now: &mut Option<String>,
) -> AnyElement {
    match node.get("kind").and_then(|v| v.as_str()).unwrap_or("element") {
        "input" => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("");
            match inputs.get(id) {
                Some(entity) => entity.clone().into_any_element(),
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
            el.child(img(src).size_full()).into_any_element()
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
            let handle = list_scroll_handle_for(&key);
            LIST_COUNT.with(|map| {
                map.borrow_mut().insert(key.clone(), count);
            });
            let list = uniform_list(
                ElementId::Name(format!("{}|list", id).into()),
                count,
                move |range, window, cx| {
                    let rows = call_rows(&key, range.start, range.end);
                    let parsed: Value = serde_json::from_str(&rows).unwrap_or_else(|_| json!([]));
                    let mut out: Vec<AnyElement> = Vec::new();
                    let empty: HashMap<String, Entity<TextInput>> = HashMap::new();
                    let mut row_focus = None;
                    if let Some(items) = parsed.as_array() {
                        for item in items {
                            out.push(build_node(item, &empty, window, cx, &mut row_focus));
                        }
                    }
                    out
                },
            )
            .track_scroll(handle)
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
        "text" => {
            let text = node.get("value").and_then(|v| v.as_str()).unwrap_or("");
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(format!("t{}", text.len()).into()))
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style, false);
            }
            el.child(SharedString::from(text.to_owned())).into_any_element()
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
                let handle = focus_handle_for(&id, cx).tab_index(idx).tab_stop(stop);
                FOCUS.with(|map| {
                    map.borrow_mut().insert(id.clone(), handle.clone());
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
                .id(ElementId::Name(id.clone().into()))
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal();
            el = apply_style(el, &style, focused);
            if let Some(handle) = handle.as_ref() {
                el = el.track_focus(handle);
            }
            let scrolls = style.get("overflowY").and_then(|v| v.as_str()) == Some("scroll")
                || style.get("overflowX").and_then(|v| v.as_str()) == Some("scroll");
            if scrolls {
                let handle = scroll_handle_for(&id);
                el = el.track_scroll(&handle);
            }
            if let Some(children) = node.get("children").and_then(|v| v.as_array()) {
                for child in children {
                    if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                        let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                        el = el.child(SharedString::from(text.to_owned()));
                    } else {
                        el = el.child(build_node(child, inputs, window, cx, focused_now));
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
                                };
                                dispatch_event(
                                    &id,
                                    "click",
                                    json!({ "button": button, "x": x, "y": y, "clickCount": count, "modifiers": modifiers }),
                                );
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "mouseDown" => {
                            let id = id.clone();
                            el = el.on_mouse_down(MouseButton::Left, move |event, window, cx| {
                                dispatch_event(&id, "mouseDown", json!({
                                    "button": button_number(event.button),
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "mouseUp" => {
                            let id = id.clone();
                            el = el.on_mouse_up(MouseButton::Left, move |event, window, cx| {
                                dispatch_event(&id, "mouseUp", json!({
                                    "button": button_number(event.button),
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "mouseMove" => {
                            let id = id.clone();
                            el = el.on_mouse_move(move |event, window, cx| {
                                dispatch_event(&id, "mouseMove", json!({
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "hover" => {
                            let id = id.clone();
                            el = el.on_hover(move |hovered, window, cx| {
                                dispatch_event(&id, "hover", json!({ "hovered": hovered }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "scroll" => {
                            let id = id.clone();
                            el = el.on_scroll_wheel(move |event, window, cx| {
                                let (dx, dy) = match event.delta {
                                    ScrollDelta::Pixels(point) => (f32::from(point.x), f32::from(point.y)),
                                    ScrollDelta::Lines(point) => (point.x, point.y),
                                };
                                dispatch_event(&id, "scroll", json!({
                                    "deltaX": dx,
                                    "deltaY": dy,
                                    "x": f32::from(event.position.x),
                                    "y": f32::from(event.position.y),
                                    "modifiers": modifier_json(&event.modifiers),
                                }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "keyDown" => {
                            let id = id.clone();
                            el = el.on_key_down(move |event, window, cx| {
                                dispatch_event(&id, "keyDown", json!({
                                    "key": event.keystroke.key,
                                    "keyChar": event.keystroke.key_char,
                                    "isHeld": event.is_held,
                                    "modifiers": modifier_json(&event.keystroke.modifiers),
                                }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "keyUp" => {
                            let id = id.clone();
                            el = el.on_key_up(move |event, window, cx| {
                                dispatch_event(&id, "keyUp", json!({
                                    "key": event.keystroke.key,
                                    "keyChar": event.keystroke.key_char,
                                    "modifiers": modifier_json(&event.keystroke.modifiers),
                                }));
                                drain_actions(window, cx);
                                request_root_notify(cx);
                            });
                        }
                        "drop" => {
                            let id = id.clone();
                            el = el.on_drop(move |payload: &DragPayload, _window, cx| {
                                dispatch_event(
                                    &id,
                                    "drop",
                                    json!({ "payload": payload.0.clone() }),
                                );
                                request_root_notify(cx);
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
    id: String,
    value: String,
    placeholder: String,
    style: Value,
    focus: FocusHandle,
    cursor: usize,
}

impl TextInput {
    fn new(
        id: String,
        value: String,
        placeholder: String,
        style: Value,
        cx: &mut Context<Self>,
    ) -> Self {
        let cursor = value.len();
        Self {
            id,
            value,
            placeholder,
            style,
            focus: cx.focus_handle(),
            cursor,
        }
    }

    fn sync(
        &mut self,
        value: String,
        placeholder: String,
        style: Value,
        cx: &mut Context<Self>,
    ) {
        if self.placeholder != placeholder {
            self.placeholder = placeholder;
        }
        if self.style != style {
            self.style = style;
            cx.notify();
        }
        if self.value != value {
            self.value = value;
            self.cursor = self.cursor.min(self.value.len());
            self.align_cursor();
            cx.notify();
        }
    }

    fn align_cursor(&mut self) {
        while self.cursor > 0 && !self.value.is_char_boundary(self.cursor) {
            self.cursor -= 1;
        }
    }

    fn edit(&mut self, value: String, cx: &mut Context<Self>) {
        if self.value == value {
            return;
        }
        self.value = value;
        self.cursor = self.cursor.min(self.value.len());
        self.align_cursor();
        dispatch_event(&self.id, "change", json!({ "value": self.value }));
        cx.notify();
        request_root_notify(cx);
    }

    fn insert(&mut self, text: &str, cx: &mut Context<Self>) {
        let mut value = self.value.clone();
        value.insert_str(self.cursor, text);
        self.cursor += text.len();
        self.edit(value, cx);
    }

    fn backspace(&mut self, cx: &mut Context<Self>) {
        if self.cursor == 0 {
            return;
        }
        let mut value = self.value.clone();
        let prev = value[..self.cursor]
            .char_indices()
            .next_back()
            .map(|(i, _)| i)
            .unwrap_or(0);
        value.replace_range(prev..self.cursor, "");
        self.cursor = prev;
        self.edit(value, cx);
    }

    fn delete(&mut self, cx: &mut Context<Self>) {
        if self.cursor >= self.value.len() {
            return;
        }
        let mut value = self.value.clone();
        let next = value[self.cursor..]
            .char_indices()
            .nth(1)
            .map(|(i, _)| self.cursor + i)
            .unwrap_or(value.len());
        value.replace_range(self.cursor..next, "");
        self.edit(value, cx);
    }

    fn move_left(&mut self) {
        if self.cursor == 0 {
            return;
        }
        self.cursor = self.value[..self.cursor]
            .char_indices()
            .next_back()
            .map(|(i, _)| i)
            .unwrap_or(0);
    }

    fn move_right(&mut self) {
        if self.cursor >= self.value.len() {
            return;
        }
        self.cursor = self.value[self.cursor..]
            .char_indices()
            .nth(1)
            .map(|(i, _)| self.cursor + i)
            .unwrap_or(self.value.len());
    }

    fn key(&mut self, event: &KeyDownEvent, _window: &mut Window, cx: &mut Context<Self>) {
        let modifiers = event.keystroke.modifiers;
        let command = modifiers.platform || modifiers.control;
        match event.keystroke.key.as_str() {
            "backspace" => self.backspace(cx),
            "delete" => self.delete(cx),
            "left" => self.move_left(),
            "right" => self.move_right(),
            "home" => self.cursor = 0,
            "end" => self.cursor = self.value.len(),
            "enter" | "return" => {
                dispatch_event(&self.id, "submit", json!({ "value": self.value }));
                request_root_notify(cx);
            }
            "a" if command => {
                cx.notify();
            }
            "c" if command => {
                cx.write_to_clipboard(ClipboardItem::new_string(self.value.clone()));
            }
            "v" if command => {
                if let Some(item) = cx.read_from_clipboard() {
                    if let Some(text) = item.text() {
                        self.insert(&text, cx);
                    }
                }
            }
            _ => {
                if !command {
                    if let Some(ch) = event.keystroke.key_char.as_ref() {
                        self.insert(ch, cx);
                    }
                }
            }
        }
        cx.notify();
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
        let shown = if focused {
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
            .id(ElementId::Name(self.id.clone().into()))
            .flex_row()
            .items_center()
            .track_focus(&self.focus)
            .on_mouse_down(MouseButton::Left, cx.listener(|this, _, window, cx| {
                window.focus(&this.focus);
                this.cursor = this.value.len();
                cx.notify();
            }))
            .on_key_down(cx.listener(|this, event, window, cx| {
                this.key(event, window, cx);
            }))
            .text_size(px(13.0))
            .line_height(px(18.0))
            .text_color(color)
            .whitespace_nowrap();
        el = apply_style(el, &self.style, false);
        el.child(SharedString::from(shown))
    }
}

struct Root {
    focus: FocusHandle,
    focused: bool,
    inputs: HashMap<String, Entity<TextInput>>,
    last_focused: String,
    last_bounds: Option<Bounds<gpui::Pixels>>,
    last_active: bool,
    close_registered: bool,
}

impl Render for Root {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        ROOT.with(|root| root.set(Some(cx.entity_id().as_u64())));
        if !self.focused {
            self.focused = true;
            window.focus(&self.focus);
        }
        if !self.close_registered {
            self.close_registered = true;
            window.on_window_should_close(cx, move |_window, _cx| {
                dispatch_event("", "close", json!({}));
                true
            });
        }
        let json_text = call_view();
        let tree: Value = serde_json::from_str(&json_text).unwrap_or_else(|_| json!({}));
        sync_inputs(&tree, &mut self.inputs, cx);
        let mut element: Stateful<gpui::Div> = div()
            .id(ElementId::Name("root".into()))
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
                    element = element.child(build_node(child, &self.inputs, window, cx, &mut focused_now));
                }
                collect_focus_ids(child, &mut seen_focus);
            }
        }
        FOCUS.with(|map| {
            map.borrow_mut().retain(|key, _| seen_focus.contains(key));
        });
        let focus = self.focus.clone();
        element = element
            .track_focus(&focus)
            .on_key_down(move |event, window, cx| {
                if event.keystroke.key == "tab" && !event.keystroke.modifiers.platform {
                    if event.keystroke.modifiers.shift {
                        window.focus_prev();
                    } else {
                        window.focus_next();
                    }
                }
                dispatch_event(
                    "0",
                    "keyDown",
                    json!({
                        "key": event.keystroke.key,
                        "keyChar": event.keystroke.key_char,
                        "isHeld": event.is_held,
                        "modifiers": modifier_json(&event.keystroke.modifiers),
                    }),
                );
                drain_actions(window, cx);
                request_root_notify(cx);
            })
            .on_key_up(move |event, window, cx| {
                dispatch_event(
                    "0",
                    "keyUp",
                    json!({
                        "key": event.keystroke.key,
                        "keyChar": event.keystroke.key_char,
                        "modifiers": modifier_json(&event.keystroke.modifiers),
                    }),
                );
                drain_actions(window, cx);
                request_root_notify(cx);
            });
        drain_actions(window, cx);

        //
        // Report focus changes with a `focus`/`blur` event on the node id.
        let focused_id = focused_now.unwrap_or_default();
        if focused_id != self.last_focused {
            let previous = std::mem::replace(&mut self.last_focused, focused_id.clone());
            FOCUSED_ID.with(|id| *id.borrow_mut() = focused_id.clone());
            if !previous.is_empty() {
                dispatch_event(&previous, "blur", json!({}));
            }
            if !focused_id.is_empty() {
                dispatch_event(
                    &focused_id,
                    "focus",
                    json!({ "focusedId": focused_id, "key": "", "keyChar": "" }),
                );
            }
            cx.notify();
        }

        //
        // Report window bounds and activation changes.
        let bounds = window.bounds();
        if let Some(previous) = self.last_bounds {
            if previous.size != bounds.size {
                dispatch_event(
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
        let active = window.is_window_active();
        if active != self.last_active {
            self.last_active = active;
            dispatch_event("", if active { "focus" } else { "blur" }, json!({}));
            cx.notify();
        }
        element
    }
}

fn collect_focus_ids(node: &Value, seen: &mut HashSet<String>) {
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
    node: &Value,
    inputs: &mut HashMap<String, Entity<TextInput>>,
    cx: &mut Context<Root>,
) {
    if node.get("kind").and_then(|v| v.as_str()) == Some("input") {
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
                    id.clone(),
                    value.clone(),
                    placeholder.clone(),
                    style.clone(),
                    cx,
                )
            })
        });
        entity.update(cx, |input, cx| input.sync(value, placeholder, style, cx));
    }
    if let Some(children) = node.get("children").and_then(|v| v.as_array()) {
        for child in children {
            sync_inputs(child, inputs, cx);
        }
    }
}

actions!(
    gpui_shim,
    [
        Menu0, Menu1, Menu2, Menu3, Menu4, Menu5, Menu6, Menu7, Menu8, Menu9, Menu10, Menu11,
        Menu12, Menu13, Menu14, Menu15, Menu16, Menu17, Menu18, Menu19, Menu20, Menu21, Menu22,
        Menu23, Menu24, Menu25, Menu26, Menu27, Menu28, Menu29, Menu30, Menu31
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

fn menu_from_json(value: &Value) -> Menu {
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
                        items.push(MenuItem::submenu(menu_from_json(menu)));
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
                    items.push(MenuItem::Action {
                        name: SharedString::from(label.to_owned()),
                        action: menu_action(index),
                        os_action: None,
                    });
                }
            }
        }
    }
    Menu {
        name: name.into(),
        items,
    }
}

macro_rules! menu_listeners {
    ($cx:expr; $($ty:ident => $index:expr),* $(,)?) => {
        $(
            $cx.on_action(move |_: &$ty, cx: &mut App| {
                dispatch_event("", "menu", json!({ "menuId": $index }));
                request_root_notify(cx);
            });
        )*
    };
}

fn drain_actions(window: &mut Window, cx: &mut App) {
    let actions = QUEUE.with(|queue| std::mem::take(&mut *queue.borrow_mut()));
    for action in actions {
        match action {
            Action::SetTitle(title) => window.set_window_title(&title),
            Action::Minimize => window.minimize_window(),
            Action::Fullscreen => window.toggle_fullscreen(),
            Action::Close => window.remove_window(),
            Action::Quit => cx.quit(),
            Action::After(ms, timer_id) => {
                let id = timer_id;
                let task = window.spawn(cx, async move |cx| {
                    Timer::after(Duration::from_millis(ms)).await;
                    dispatch_event("", "timer", json!({ "timerId": id }));
                    let _ = cx.update(|_window, cx| request_root_notify(cx));
                });
                std::mem::forget(task);
            }
            Action::SetMenus(value) => {
                if let Some(menus) = value.get("menus").and_then(|v| v.as_array()) {
                    cx.set_menus(menus.iter().map(menu_from_json).collect());
                }
            }
            Action::Prompt(value) => {
                let level = match value.get("level").and_then(|v| v.as_str()) {
                    Some("warning") => PromptLevel::Warning,
                    Some("critical") => PromptLevel::Critical,
                    _ => PromptLevel::Info,
                };
                let message = value
                    .get("message")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_owned();
                let detail = value
                    .get("detail")
                    .and_then(|v| v.as_str())
                    .map(|s| s.to_owned());
                let prompt_id = value.get("promptId").and_then(|v| v.as_i64()).unwrap_or(0);
                let labels: Vec<String> = value
                    .get("buttons")
                    .and_then(|v| v.as_array())
                    .map(|list| {
                        list.iter()
                            .filter_map(|v| v.as_str().map(|s| s.to_owned()))
                            .collect()
                    })
                    .unwrap_or_else(|| vec!["OK".to_owned()]);
                let buttons: Vec<PromptButton> = labels
                    .iter()
                    .map(|l| PromptButton::new(SharedString::from(l.clone())))
                    .collect();
                let receiver = window.prompt(
                    level,
                    &message,
                    detail.as_deref(),
                    &buttons,
                    cx,
                );
                let task = window.spawn(cx, async move |cx| {
                    let answer = receiver.await.unwrap_or(usize::MAX);
                    let _ = cx.update(|_window, cx| {
                        dispatch_event(
                            "",
                            "prompt",
                            json!({ "promptId": prompt_id, "answer": answer }),
                        );
                        request_root_notify(cx);
                    });
                });
                std::mem::forget(task);
            }
            Action::Focus(id) => {
                let handle = FOCUS.with(|map| map.borrow().get(&id).cloned());
                if let Some(handle) = handle {
                    window.focus(&handle);
                }
            }
            Action::FocusNext => window.focus_next(),
            Action::FocusPrevious => window.focus_prev(),
            Action::Blur => window.blur(),
            Action::ScrollTo(id, x, y) => {
                if let Some(handle) = SCROLL.with(|map| map.borrow().get(&id).cloned()) {
                    let max = handle.max_offset();
                    let x = x.clamp(0.0, f32::from(max.width).max(0.0));
                    let y = y.clamp(0.0, f32::from(max.height).max(0.0));
                    handle.set_offset(point(px(-x), px(-y)));
                    window.on_next_frame(|_window, cx| request_root_notify(cx));
                }
            }
            Action::ListScrollTo(id, index) => {
                if let Some(handle) = LIST_SCROLL.with(|map| map.borrow().get(&id).cloned()) {
                    let count = LIST_COUNT.with(|map| map.borrow().get(&id).copied().unwrap_or(0));
                    let state = handle.0.borrow();
                    let row_height = list_row_height(&state, count);
                    let max_y = f32::from(state.base_handle.max_offset().height).max(0.0);
                    let y = (index as f32 * row_height).min(max_y);
                    state.base_handle.set_offset(point(px(0.0), px(-y)));
                }
            }
        }
    }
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
    let window = value.get("window").and_then(|v| v.as_object());
    let mut options = WindowOptions::default();
    let mut origin = None;
    if let Some(window) = window {
        if let (Some(x), Some(y)) = (
            window.get("x").and_then(|v| v.as_f64()),
            window.get("y").and_then(|v| v.as_f64()),
        ) {
            origin = Some(point(px(x as f32), px(y as f32)));
        }
    }
    options.window_bounds = origin.map(|origin| {
        WindowBounds::Windowed(Bounds {
            origin,
            size: size(px(width), px(height)),
        })
    });
    let titlebar = value
        .get("titlebar")
        .and_then(|v| v.as_str())
        .unwrap_or("normal");
    options.titlebar = match titlebar {
        "hidden" => None,
        "transparent" => Some(TitlebarOptions {
            title: Some(title.to_owned().into()),
            appears_transparent: true,
            traffic_light_position: None,
        }),
        _ => Some(TitlebarOptions {
            title: Some(title.to_owned().into()),
            appears_transparent: false,
            traffic_light_position: None,
        }),
    };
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
    VIEW.with(|slot| slot.set(Some((view, view_data))));
    EVENT.with(|slot| slot.set(Some((event, event_data))));
    let (mut window_options, origin) = window_options_from_json(&options_json, &title, width, height);
    Application::new()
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
            cx.on_window_closed(|cx| {
                if cx.windows().is_empty() {
                    cx.quit();
                }
            })
            .detach();
            if origin.is_none() {
                let bounds = Bounds::centered(None, size(px(width), px(height)), cx);
                window_options.window_bounds = Some(WindowBounds::Windowed(bounds));
            }
            let _ = cx.open_window(window_options, |_, cx| {
                cx.new(|cx| Root {
                    focus: cx.focus_handle(),
                    focused: false,
                    inputs: HashMap::new(),
                    last_focused: String::new(),
                    last_bounds: None,
                    last_active: true,
                    close_registered: false,
                })
            });
            cx.activate(true);
        });
    0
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
pub extern "C" fn gpui_set_title(title: *const u8) {
    let title = bytes_string(title);
    QUEUE.with(|queue| queue.borrow_mut().push(Action::SetTitle(title)));
}

#[no_mangle]
pub extern "C" fn gpui_minimize() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Minimize));
}

#[no_mangle]
pub extern "C" fn gpui_toggle_fullscreen() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Fullscreen));
}

#[no_mangle]
pub extern "C" fn gpui_close_window() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Close));
}

#[no_mangle]
pub extern "C" fn gpui_quit() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Quit));
}

#[no_mangle]
pub extern "C" fn gpui_after(ms: u64, timer_id: i64) {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::After(ms, timer_id)));
}

#[no_mangle]
pub extern "C" fn gpui_set_menus(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    QUEUE.with(|queue| queue.borrow_mut().push(Action::SetMenus(parsed)));
}

#[no_mangle]
pub extern "C" fn gpui_prompt(value: *const u8) {
    let parsed: Value = serde_json::from_str(&bytes_string(value)).unwrap_or_else(|_| json!({}));
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Prompt(parsed)));
}

#[no_mangle]
pub extern "C" fn gpui_focus(id: *const u8) {
    let id = bytes_string(id);
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Focus(id)));
}

#[no_mangle]
pub extern "C" fn gpui_focus_next() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::FocusNext));
}

#[no_mangle]
pub extern "C" fn gpui_focus_previous() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::FocusPrevious));
}

#[no_mangle]
pub extern "C" fn gpui_blur() {
    QUEUE.with(|queue| queue.borrow_mut().push(Action::Blur));
}

#[no_mangle]
pub extern "C" fn gpui_focused_id() -> *mut u8 {
    let id = FOCUSED_ID.with(|slot| slot.borrow().clone());
    make_mbt_bytes(&id)
}

#[no_mangle]
pub extern "C" fn gpui_scroll_to(id: *const u8, x: f64, y: f64) {
    let id = bytes_string(id);
    QUEUE.with(|queue| queue.borrow_mut().push(Action::ScrollTo(id, x as f32, y as f32)));
}

#[no_mangle]
pub extern "C" fn gpui_scroll_index(id: *const u8, index: i32) {
    let id = bytes_string(id);
    QUEUE.with(|queue| {
        queue
            .borrow_mut()
            .push(Action::ListScrollTo(id, index.max(0) as usize))
    });
}

#[no_mangle]
pub extern "C" fn gpui_scroll_offset(id: *const u8) -> *mut u8 {
    let id = bytes_string(id);
    let offset = SCROLL.with(|map| map.borrow().get(&id).cloned());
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
pub extern "C" fn gpui_list_offset(id: *const u8) -> *mut u8 {
    let id = bytes_string(id);
    let handle = LIST_SCROLL.with(|map| map.borrow().get(&id).cloned());
    let text = match handle {
        Some(handle) => {
            let state = handle.0.borrow();
            let offset = state.base_handle.offset();
            let count = LIST_COUNT.with(|map| map.borrow().get(&id).copied().unwrap_or(0));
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
