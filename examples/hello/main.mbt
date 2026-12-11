// A tiny fluent-API smoke test.

///|
struct Counter {
  mut count : Int32
}

///|
fn main {
  let app : Counter = { count: 0, }
  @gpui.run(
    fn() {
      @gpui.div()
      .flex_col()
      .w_full()
      .h_full()
      .bg("#0b0b0d")
      .items_center()
      .justify_center()
      .gap(16)
      .child(
        @gpui.text_view("Count: " + app.count.to_string())
        .text_size(32)
        .text_color("#ededed"),
      )
      .child(
        @gpui.div()
        .px(16)
        .py(9)
        .bg("#7c9cff")
        .rounded(9)
        .cursor_pointer()
        .hover_bg("#a6e3fa")
        .active_bg("#89b4fa")
        .on_click(fn(_) { app.count = app.count + 1 })
        .child(@gpui.text("+1").text_color("#0b0b0d").font_weight(700)),
      )
    },
    fn(event) { println(event.kind() + " " + event.target()) },
    title="MoonBit GPUI counter",
    width=640,
    height=420,
  )
}
