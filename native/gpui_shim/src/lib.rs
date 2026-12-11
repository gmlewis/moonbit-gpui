// GPUI C ABI for MoonBit.
//
// MoonBit describes its UI as a JSON tree once per frame. This shim parses
// that tree, builds real GPUI elements, and sends input events back as JSON.
// The callback boundary uses MoonBit `Bytes` objects (moonbit_make_bytes).

use std::borrow::Cow;
use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::ffi::{c_char, c_void, CStr};
use std::slice;
use std::time::Duration;

use gpui::prelude::*;
use gpui::{
    canvas, div, img, point, px, quad, relative, rgb, rgba, size, transparent_black,
    AlignItems, AlignSelf, AnyElement, App, Application, AssetSource, Bounds, ClickEvent, Context,
    CursorStyle, ElementId, Entity, EntityId, FocusHandle, FontWeight, Hsla,
    InteractiveElement, IntoElement, KeyDownEvent, Length, MouseButton, ParentElement,
    Render, ScrollDelta, SharedString, Stateful, StatefulInteractiveElement, Styled, Timer,
    TitlebarOptions, Window, WindowBounds, WindowOptions,
};
use serde_json::{json, Value};

type ViewFn = extern "C" fn(*mut c_void) -> *mut u8;
type EventFn = extern "C" fn(*mut c_void, *mut u8);

extern "C" {
    fn moonbit_make_bytes(len: i32, init: i32) -> *mut u8;
    fn moonbit_decref(obj: *mut c_void);
}

thread_local! {
    static VIEW: Cell<Option<(ViewFn, *mut c_void)>> = const { Cell::new(None) };
    static EVENT: Cell<Option<(EventFn, *mut c_void)>> = const { Cell::new(None) };
    static ROOT: Cell<Option<u64>> = const { Cell::new(None) };
    static QUEUE: RefCell<Vec<Action>> = const { RefCell::new(Vec::new()) };
}

enum Action {
    SetTitle(String),
    Minimize,
    Fullscreen,
    Close,
    Quit,
    After(u64, i64),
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

fn apply_style<T>(mut el: T, style: &Value) -> T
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
        if v == "pointer" {
            el = el.cursor(CursorStyle::PointingHand);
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

fn build_node(
    node: &Value,
    inputs: &HashMap<String, Entity<TextInput>>,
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
                el = apply_style(el, style);
            }
            el.child(img(src).size_full()).into_any_element()
        }
        "element" if node.get("tag").and_then(|v| v.as_str()) == Some("canvas") => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let ops = node.get("data").cloned().unwrap_or_else(|| json!([]));
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(id.into()))
                .flex_col()
                .overflow_hidden();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style);
            }
            let painted = canvas(
                move |_, _, _| (),
                move |bounds, _, window, _| {
                    let width = f32::from(bounds.size.width);
                    let height = f32::from(bounds.size.height);
                    let origin_x = f32::from(bounds.origin.x);
                    let origin_y = f32::from(bounds.origin.y);
                    if let Some(ops) = ops.as_array() {
                        for op in ops {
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
                            if op.get("type").and_then(|v| v.as_str()) == Some("circle") {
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
                            let quad_bounds = Bounds {
                                origin: point(
                                    px(origin_x + width * fx),
                                    px(origin_y + height * fy),
                                ),
                                size: size(px(width * fw), px(height * fh)),
                            };
                            let corner = px(
                                radius * (width * fw).min(height * fh),
                            );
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
            div()
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal()
                .child(SharedString::from(text.to_owned()))
                .into_any_element()
        }
        _ => {
            let id = node.get("id").and_then(|v| v.as_str()).unwrap_or("").to_owned();
            let mut el: Stateful<gpui::Div> = div()
                .id(ElementId::Name(id.clone().into()))
                .text_size(px(16.0))
                .line_height(px(22.0))
                .text_color(rgb(0xededed))
                .whitespace_normal();
            if let Some(style) = node.get("style") {
                el = apply_style(el, style);
            }
            if let Some(children) = node.get("children").and_then(|v| v.as_array()) {
                for child in children {
                    if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                        let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                        el = el.child(SharedString::from(text.to_owned()));
                    } else {
                        el = el.child(build_node(child, inputs));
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
                        _ => {}
                    }
                }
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
}

impl TextInput {
    fn new(
        id: String,
        value: String,
        placeholder: String,
        style: Value,
        cx: &mut Context<Self>,
    ) -> Self {
        Self {
            id,
            value,
            placeholder,
            style,
            focus: cx.focus_handle(),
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
            cx.notify();
        }
    }

    fn edit(&mut self, value: String, cx: &mut Context<Self>) {
        if self.value == value {
            return;
        }
        self.value = value;
        dispatch_event(&self.id, "change", json!({ "value": self.value }));
        cx.notify();
        request_root_notify(cx);
    }

    fn key(&mut self, event: &KeyDownEvent, _window: &mut Window, cx: &mut Context<Self>) {
        let modifiers = event.keystroke.modifiers;
        match event.keystroke.key.as_str() {
            "backspace" => {
                let mut value = self.value.clone();
                value.pop();
                self.edit(value, cx);
            }
            "enter" | "return" => {
                dispatch_event(&self.id, "submit", json!({ "value": self.value }));
                request_root_notify(cx);
            }
            _ => {
                if !modifiers.control && !modifiers.platform {
                    if let Some(ch) = event.keystroke.key_char.as_ref() {
                        let mut value = self.value.clone();
                        value.push_str(ch);
                        self.edit(value, cx);
                    }
                }
            }
        }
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
        let shown = format!("{}{}", text, if focused { "▏" } else { "" });
        let mut el: Stateful<gpui::Div> = div()
            .id(ElementId::Name(self.id.clone().into()))
            .flex_row()
            .items_center()
            .track_focus(&self.focus)
            .on_mouse_down(MouseButton::Left, cx.listener(|this, _, window, cx| {
                window.focus(&this.focus);
                cx.notify();
            }))
            .on_key_down(cx.listener(|this, event, window, cx| {
                this.key(event, window, cx);
            }))
            .text_size(px(13.0))
            .line_height(px(18.0))
            .text_color(color)
            .whitespace_nowrap();
        el = apply_style(el, &self.style);
        el.child(SharedString::from(shown))
    }
}

struct Root {
    focus: FocusHandle,
    focused: bool,
    inputs: HashMap<String, Entity<TextInput>>,
}

impl Render for Root {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        ROOT.with(|root| root.set(Some(cx.entity_id().as_u64())));
        if !self.focused {
            self.focused = true;
            window.focus(&self.focus);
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
            element = apply_style(element, style);
        }
        if let Some(children) = tree.get("children").and_then(|v| v.as_array()) {
            for child in children {
                if child.get("kind").and_then(|v| v.as_str()) == Some("text") {
                    let text = child.get("value").and_then(|v| v.as_str()).unwrap_or("");
                    element = element.child(SharedString::from(text.to_owned()));
                } else {
                    element = element.child(build_node(child, &self.inputs));
                }
            }
        }
        let focus = self.focus.clone();
        element = element
            .track_focus(&focus)
            .on_key_down(move |event, window, cx| {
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
        element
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
    VIEW.with(|slot| slot.set(Some((view, view_data))));
    EVENT.with(|slot| slot.set(Some((event, event_data))));
    let width = width as f32;
    let height = height as f32;
    Application::new()
        .with_assets(FsAssets)
        .run(move |cx: &mut App| {
        let bounds = Bounds::centered(None, size(px(width), px(height)), cx);
        let _ = cx.open_window(
            WindowOptions {
                window_bounds: Some(WindowBounds::Windowed(bounds)),
                titlebar: Some(TitlebarOptions {
                    title: Some(title.clone().into()),
                    ..Default::default()
                }),
                ..Default::default()
            },
            |_, cx| {
                cx.new(|cx| Root {
                    focus: cx.focus_handle(),
                    focused: false,
                    inputs: HashMap::new(),
                })
            },
        );
        cx.activate(true);
    });
    0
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
