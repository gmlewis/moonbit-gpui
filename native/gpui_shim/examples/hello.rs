use gpui::prelude::*;
use gpui::{div, px, rgb, size, App, Application, Bounds, Context, Render, Window, WindowBounds, WindowOptions};

struct Hello;
impl Render for Hello {
  fn render(&mut self, _w: &mut Window, _cx: &mut Context<Self>) -> impl IntoElement {
    div().flex().flex_col().size_full().bg(rgb(0x0b0b0d)).text_color(rgb(0xededed)).text_2xl()
      .items_center().justify_center()
      .child("Hello from pure Rust GPUI")
      .child(div().mt_4().bg(rgb(0x7c9cff)).rounded(px(8.0)).px(px(12.0)).py(px(6.0)).child("Button text"))
  }
}
fn main() {
  Application::new().run(|cx: &mut App| {
    let bounds = Bounds::centered(None, size(px(700.), px(480.)), cx);
    cx.open_window(WindowOptions { window_bounds: Some(WindowBounds::Windowed(bounds)), ..Default::default() },
      |_, cx| cx.new(|_| Hello)).unwrap();
    cx.activate(true);
  });
}
