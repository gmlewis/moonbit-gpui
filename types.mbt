// Typed enumerations for the GPUI option surface.
//
// These replace the raw strings previously used for window options,
// easings, cursors and friends, so mistakes are compile-time errors
// instead of silent no-ops in the shim.
//
// The `as_str` methods return the exact wire values understood by the
// native shim; do not change them without a matching change in
// `native/gpui_shim`.

///|
/// The kind of window to open. Mirrors gpui's `WindowKind`.
/// `Dialog` shows a modal-style dialog window.
pub(all) enum WindowKind {
  Normal
  Popup
  Floating
  Dialog
}

///|
/// Serializes to the wire value understood by the shim.
pub fn WindowKind::as_str(self : WindowKind) -> String {
  match self {
    Normal => "normal"
    Popup => "popup"
    Floating => "floating"
    Dialog => "dialog"
  }
}

///|
/// Titlebar style. `Hidden` removes the titlebar entirely (custom chrome),
/// `Transparent` keeps the controls but hides the background (macOS).
pub(all) enum Titlebar {
  Normal
  Transparent
  Hidden
}

///|
/// Serializes to the wire value understood by the shim.
pub fn Titlebar::as_str(self : Titlebar) -> String {
  match self {
    Normal => "normal"
    Transparent => "transparent"
    Hidden => "hidden"
  }
}

///|
/// Window background appearance. `Mica` and `MicaAlt` are Windows-only;
/// other platforms ignore them. `Blurred` blurs whatever is behind the
/// window (macOS).
pub(all) enum WindowBackground {
  Opaque
  Transparent
  Blurred
  Mica
  MicaAlt
}

///|
/// Serializes to the wire value understood by the shim.
pub fn WindowBackground::as_str(self : WindowBackground) -> String {
  match self {
    Opaque => "opaque"
    Transparent => "transparent"
    Blurred => "blurred"
    Mica => "mica"
    MicaAlt => "micaAlt"
  }
}

///|
/// Client-side vs server-side window decorations (Linux only).
pub(all) enum WindowDecorations {
  Server
  Client
}

///|
/// Serializes to the wire value understood by the shim.
pub fn WindowDecorations::as_str(self : WindowDecorations) -> String {
  match self {
    Server => "server"
    Client => "client"
  }
}

///|
/// Severity of a native confirmation prompt.
pub(all) enum PromptLevel {
  Info
  Warning
  Critical
}

///|
/// Serializes to the wire value understood by the shim.
pub fn PromptLevel::as_str(self : PromptLevel) -> String {
  match self {
    Info => "info"
    Warning => "warning"
    Critical => "critical"
  }
}

///|
/// Named easing curves for animations and `easing_at`.
pub(all) enum Easing {
  Linear
  EaseIn
  EaseOut
  EaseInOut
}

///|
/// Serializes to the wire value understood by the shim.
pub fn Easing::as_str(self : Easing) -> String {
  match self {
    Linear => "linear"
    EaseIn => "easeIn"
    EaseOut => "easeOut"
    EaseInOut => "easeInOut"
  }
}

///|
/// Box shadow presets understood by the shim (`shadow`).
pub(all) enum Shadow {
  Sm
  Md
  Lg
  Xl
}

///|
/// Serializes to the wire value understood by the shim.
pub fn Shadow::as_str(self : Shadow) -> String {
  match self {
    Sm => "sm"
    Md => "md"
    Lg => "lg"
    Xl => "xl"
  }
}

///|
/// Mouse cursor styles. Mirrors gpui's `CursorStyle`; the serialized
/// values match the shim's table.
pub(all) enum Cursor {
  Arrow
  IBeam
  Crosshair
  ClosedHand
  OpenHand
  PointingHand
  ResizeLeft
  ResizeRight
  ResizeLeftRight
  ResizeUp
  ResizeDown
  ResizeUpDown
  ResizeUpLeftDownRight
  ResizeUpRightDownLeft
  ResizeColumn
  ResizeRow
  IBeamVerticalLayout
  OperationNotAllowed
  DragLink
  DragCopy
  ContextualMenu
}

///|
/// Serializes to the wire value understood by the shim.
pub fn Cursor::as_str(self : Cursor) -> String {
  match self {
    Arrow => "default"
    IBeam => "text"
    Crosshair => "crosshair"
    ClosedHand => "grabbing"
    OpenHand => "grab"
    PointingHand => "pointer"
    ResizeLeft => "resize-left"
    ResizeRight => "resize-right"
    ResizeLeftRight => "ew-resize"
    ResizeUp => "resize-up"
    ResizeDown => "resize-down"
    ResizeUpDown => "ns-resize"
    ResizeUpLeftDownRight => "nwse-resize"
    ResizeUpRightDownLeft => "nesw-resize"
    ResizeColumn => "col-resize"
    ResizeRow => "row-resize"
    IBeamVerticalLayout => "ibeam-vertical-layout"
    OperationNotAllowed => "not-allowed"
    DragLink => "drag-link"
    DragCopy => "drag-copy"
    ContextualMenu => "context-menu"
  }
}

///|
/// Line wrapping for text. Mirrors gpui's `WhiteSpace`.
pub(all) enum WhiteSpace {
  Normal
  Nowrap
}

///|
/// Serializes to the wire value understood by the shim.
pub fn WhiteSpace::as_str(self : WhiteSpace) -> String {
  match self {
    Normal => "normal"
    Nowrap => "nowrap"
  }
}

///|
/// Text alignment.
pub(all) enum TextAlign {
  Left
  Center
  Right
}

///|
/// Serializes to the wire value understood by the shim.
pub fn TextAlign::as_str(self : TextAlign) -> String {
  match self {
    Left => "left"
    Center => "center"
    Right => "right"
  }
}

///|
/// Cross-axis item alignment. Mirrors gpui's `AlignItems`; also used for
/// `align_self`.
pub(all) enum AlignItems {
  Start
  End
  FlexStart
  FlexEnd
  Center
  Baseline
  Stretch
}

///|
/// Serializes to the wire value understood by the shim.
pub fn AlignItems::as_str(self : AlignItems) -> String {
  match self {
    Start => "start"
    End => "end"
    FlexStart => "flex-start"
    FlexEnd => "flex-end"
    Center => "center"
    Baseline => "baseline"
    Stretch => "stretch"
  }
}

///|
/// Main-axis content distribution. Mirrors gpui's `AlignContent` (which is
/// also gpui's `JustifyContent`). Also used for `justify_content`.
pub(all) enum AlignContent {
  Start
  End
  FlexStart
  FlexEnd
  Center
  Stretch
  SpaceBetween
  SpaceAround
  SpaceEvenly
}

///|
/// Serializes to the wire value understood by the shim.
pub fn AlignContent::as_str(self : AlignContent) -> String {
  match self {
    Start => "start"
    End => "end"
    FlexStart => "flex-start"
    FlexEnd => "flex-end"
    Center => "center"
    Stretch => "stretch"
    SpaceBetween => "space-between"
    SpaceAround => "space-around"
    SpaceEvenly => "space-evenly"
  }
}

///|
/// Image scaling for `object_fit`. Mirrors gpui's `ObjectFit`.
pub(all) enum ObjectFit {
  Fill
  Contain
  Cover
  ScaleDown
  None_
}

///|
/// Serializes to the wire value understood by the shim.
pub fn ObjectFit::as_str(self : ObjectFit) -> String {
  match self {
    Fill => "fill"
    Contain => "contain"
    Cover => "cover"
    ScaleDown => "scale-down"
    None_ => "none"
  }
}

///|
/// Which mouse events `Node::on_mouse_window` should observe window-wide.
pub(all) enum MouseWindowKind {
  MouseMove
  MouseDown
  MouseUp
}

///|
/// Serializes to the wire value understood by the shim.
pub fn MouseWindowKind::as_str(self : MouseWindowKind) -> String {
  match self {
    MouseMove => "mouseMove"
    MouseDown => "mouseDown"
    MouseUp => "mouseUp"
  }
}

///|
/// Corner for `anchored` popups.
pub(all) enum Anchor {
  TopLeft
  TopRight
  BottomLeft
  BottomRight
}

///|
/// Serializes to the wire value understood by the shim.
pub fn Anchor::as_str(self : Anchor) -> String {
  match self {
    TopLeft => "topLeft"
    TopRight => "topRight"
    BottomLeft => "bottomLeft"
    BottomRight => "bottomRight"
  }
}

///|
/// Color space for gradients.
pub(all) enum ColorSpace {
  Srgb
  Oklab
}

///|
/// Serializes to the wire value understood by the shim.
pub fn ColorSpace::as_str(self : ColorSpace) -> String {
  match self {
    Srgb => "srgb"
    Oklab => "oklab"
  }
}

///|
/// Lifecycle state of a named animation clock, as reported by
/// `animation_state`.
pub(all) enum AnimationStateKind {
  Idle
  Running
  Paused
  Stopped
  Done
  /// The shim reported a state this binding does not know about.
  Unknown(String)
}

///|
/// The state of an animation clock: eased phase, raw phase and lifecycle.
pub struct AnimationState {
  /// Eased phase in 0..1.
  phase : Double
  /// Raw (uneased) phase in 0..1.
  raw : Double
  /// Lifecycle state of the clock.
  state : AnimationStateKind
  /// True while the clock is running (not paused, stopped or finished).
  running : Bool
}

///|
/// Parses the JSON document returned by the shim's `gpui_animation_state`.
pub fn AnimationState::from_json(json : @json.Json) -> AnimationState {
  match json {
    @json.Json::Object(fields) => {
      let state = match fields.get("state") {
        Some(@json.Json::String("running")) => AnimationStateKind::Running
        Some(@json.Json::String("paused")) => AnimationStateKind::Paused
        Some(@json.Json::String("stopped")) => AnimationStateKind::Stopped
        Some(@json.Json::String("done")) => AnimationStateKind::Done
        Some(@json.Json::String("idle")) => AnimationStateKind::Idle
        Some(@json.Json::String(other)) => AnimationStateKind::Unknown(other)
        _ => AnimationStateKind::Idle
      }
      {
        phase: double_field(fields, "phase"),
        raw: double_field(fields, "raw"),
        state,
        running: bool_field(fields, "running"),
      }
    }
    _ =>
      { phase: 0.0, raw: 0.0, state: AnimationStateKind::Idle, running: false, }
  }
}

///|
/// Edges of a window that can be used to initiate a resize drag.
pub(all) enum ResizeEdge {
  Top
  TopRight
  Right
  BottomRight
  Bottom
  BottomLeft
  Left
  TopLeft
}

///|
/// Numeric code understood by the shim (`gpui_start_window_resize`).
pub fn ResizeEdge::as_i32(self : ResizeEdge) -> Int32 {
  match self {
    Top => 0
    TopRight => 1
    Right => 2
    BottomRight => 3
    Bottom => 4
    BottomLeft => 5
    Left => 6
    TopLeft => 7
  }
}
