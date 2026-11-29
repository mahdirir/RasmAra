// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.ui provides an immediate-mode UI on top of draw2d. Widget state is
// owned by Ui: begin() clears the per-frame hot/active state, set_input()
// supplies the mouse, and end() consumes the click. Drawing uses draw2d
// primitives; an optional text hook renders glyphs because rasmara.text only
// exposes measurement/layout, not rasterisation.
module ui

import rasmara.core
import rasmara.draw2d
import rasmara.text as rtext

// TextDrawer renders one label at the given screen position. user_data is
// passed through unchanged so the caller can keep its own glyph renderer.
pub type TextDrawer = fn (text string, x f32, y f32, color core.Color, user_data voidptr)

// WidgetHit is the pure result of resolving one widget's hit test. Keeping it
// separate from drawing makes click arbitration testable without a GPU.
pub struct WidgetHit {
pub mut:
	hovered   bool
	clicked   bool
	hot_id    u64
	active_id u64
	consumed  bool
}

// Ui holds the immediate-mode layout cursor, input and transient widget state.
pub struct Ui {
pub mut:
	draw draw2d.Draw2D
	// input
	mouse_x       f32
	mouse_y       f32
	mouse_clicked bool
	// layout cursor
	cursor_x f32
	cursor_y f32
	spacing  f32 = 4
	padding  f32 = 8
	// hot/active widget ids
	hot_id       u64
	active_id    u64
	last_clicked u64
	id_stack     []string
	// arbitration + frame bookkeeping
	click_consumed bool
	widget_counter u32
	frame_index    u64
	// colors
	bg_color     core.Color = core.Color{40, 44, 52, 230}
	text_color   core.Color = core.Color{230, 230, 230, 255}
	hover_color  core.Color = core.Color{70, 76, 88, 255}
	active_color core.Color = core.Color{90, 100, 120, 255}
	// optional text integration
	text_renderer  ?rtext.TextRenderer
	text_drawer    TextDrawer = unsafe { nil }
	text_user_data voidptr    = unsafe { nil }
}

// begin starts a UI frame at the given position and clears all transient
// widget state. Mouse input set before begin() is retained for this frame.
pub fn (mut u Ui) begin(x f32, y f32) {
	u.cursor_x = x
	u.cursor_y = y
	u.hot_id = 0
	u.active_id = 0
	u.id_stack.clear()
	u.click_consumed = false
	u.widget_counter = 0
	u.frame_index++
}

// end finishes a frame: the click is consumed so it cannot be handled twice,
// and the id namespace is unwound even if a widget forgot to pop it.
pub fn (mut u Ui) end() {
	u.mouse_clicked = false
	u.click_consumed = false
	u.id_stack.clear()
}

// set_input feeds mouse position and click state into the UI.
pub fn (mut u Ui) set_input(mx f32, my f32, clicked bool) {
	u.mouse_x = mx
	u.mouse_y = my
	u.mouse_clicked = clicked
}

// set_text_renderer enables measured text widths for labels and buttons.
pub fn (mut u Ui) set_text_renderer(renderer rtext.TextRenderer) {
	u.text_renderer = renderer
}

// set_text_drawer installs the glyph renderer used by label-like widgets.
// Pass unsafe { nil } with nil user_data to disable glyph drawing.
pub fn (mut u Ui) set_text_drawer(drawer TextDrawer, user_data voidptr) {
	u.text_drawer = drawer
	u.text_user_data = user_data
}

// push_id namespaces widget ids so two containers with the same child label
// do not fight over hot/active state.
pub fn (mut u Ui) push_id(id string) {
	u.id_stack << id
}

// pop_id removes the most recent id namespace pushed by push_id.
pub fn (mut u Ui) pop_id() {
	if u.id_stack.len > 0 {
		u.id_stack = u.id_stack[..u.id_stack.len - 1]
	}
}

// rect_contains reports whether (mx, my) is inside the half-open rectangle.
// The exclusive right/bottom edge prevents a click on a shared border from
// selecting both widgets.
fn rect_contains(mx f32, my f32, x f32, y f32, w f32, h f32) bool {
	if w <= 0 || h <= 0 {
		return false
	}
	return mx >= x && mx < x + w && my >= y && my < y + h
}

// hit_test reports whether the current mouse position is inside a rectangle.
fn (u &Ui) hit_test(x f32, y f32, w f32, h f32) bool {
	return rect_contains(u.mouse_x, u.mouse_y, x, y, w, h)
}

// resolve_hit computes hot/active state for one widget without drawing. Only
// the first hovered widget of a frame may consume the click.
fn resolve_hit(mx f32, my f32, x f32, y f32, w f32, h f32, id u64, mouse_clicked bool, hot u64, active u64, consumed bool) WidgetHit {
	hovered := rect_contains(mx, my, x, y, w, h)
	mut result := WidgetHit{
		hovered:   hovered
		hot_id:    hot
		active_id: active
		consumed:  consumed
	}
	if hovered {
		result.hot_id = id
	}
	if hovered && mouse_clicked && !consumed {
		result.clicked = true
		result.active_id = id
		result.consumed = true
	}
	return result
}

// next_id derives a frame-stable id from the id stack and widget order.
fn (mut u Ui) next_id() u64 {
	mut hash := u64(14695981039346656037)
	for part in u.id_stack {
		for b in part.bytes() {
			hash = (hash ^ u64(b)) * u64(1099511628211)
		}
	}
	count := u.widget_counter
	u.widget_counter++
	for i in 0 .. 4 {
		byte := u8((count >> u32(i * 8)) & 0xff)
		hash = (hash ^ u64(byte)) * u64(1099511628211)
	}
	return hash
}

// apply_hit copies the result of resolve_hit back into the frame state.
fn (mut u Ui) apply_hit(hit WidgetHit) {
	u.hot_id = hit.hot_id
	u.active_id = hit.active_id
	u.click_consumed = hit.consumed
}

// text_width measures a label with the configured renderer, falling back to
// a fixed advance when no font is installed.
fn (u &Ui) text_width(s string) f32 {
	if renderer := u.text_renderer {
		width, _ := renderer.measure(s)
		if width > 0 {
			return width
		}
	}
	return f32(s.len) * 8
}

// draw_text invokes the optional glyph renderer.
fn (u &Ui) draw_text(s string, x f32, y f32, color core.Color) {
	if u.text_drawer != unsafe { nil } {
		u.text_drawer(s, x, y, color, u.text_user_data)
	}
}

// label draws a text label and advances the cursor.
pub fn (mut u Ui) label(text string) {
	width := u.text_width(text)
	u.draw.rect(u.cursor_x, u.cursor_y, width + 4, 16, core.Color{0, 0, 0, 0})
	u.draw_text(text, u.cursor_x + 2, u.cursor_y, u.text_color)
	u.cursor_y += 18
}

// button draws a button sized to its text and reports whether the click hit it.
pub fn (mut u Ui) button(text string) bool {
	return u.button_at_width(text, u.text_width(text) + 16, 24)
}

// checkbox draws a checkbox bound to value and reports whether it toggled.
pub fn (mut u Ui) checkbox(label string, value &bool) bool {
	id := u.next_id()
	box := f32(16)
	x := u.cursor_x
	y := u.cursor_y
	hit := resolve_hit(u.mouse_x, u.mouse_y, x, y, box, box, id, u.mouse_clicked, u.hot_id, u.active_id, u.click_consumed)
	u.apply_hit(hit)
	if hit.clicked {
		unsafe { *value = !*value }
		u.last_clicked = id
	}
	color := if u.active_id == id {
		u.active_color
	} else if u.hot_id == id {
		u.hover_color
	} else {
		u.bg_color
	}
	u.draw.rect(x, y, box, box, color)
	u.draw.rect_lines(x, y, box, box, 1, core.Color{120, 120, 130, 255})
	if *value {
		u.draw.line(x + 3, y + 8, x + 7, y + 12, 1, u.text_color)
		u.draw.line(x + 7, y + 12, x + 13, y + 3, 1, u.text_color)
	}
	u.draw_text(label, x + box + 6, y + 1, u.text_color)
	u.cursor_y += box + u.spacing
	return hit.clicked
}

// clamp01 constrains a slider parameter to [0, 1].
fn clamp01(t f32) f32 {
	if t < 0 {
		return 0
	}
	if t > 1 {
		return 1
	}
	return t
}

// slider_value maps a mouse x on the track to a value in [min_val, max_val].
// It is pure so the knob mapping can be verified without rendering.
fn slider_value(mouse_x f32, x f32, bar_w f32, knob_w f32, min_val f32, max_val f32) f32 {
	travel := bar_w - knob_w
	if travel <= 0 {
		return min_val
	}
	t := clamp01((mouse_x - x - knob_w / 2) / travel)
	return min_val + t * (max_val - min_val)
}

// slider draws a slider bound to value over an inclusive range and reports
// whether the click changed the value.
pub fn (mut u Ui) slider(label string, value &f32, min_val f32, max_val f32) bool {
	id := u.next_id()
	bar_w := f32(120)
	bar_h := f32(8)
	knob_w := f32(8)
	track_y := u.cursor_y + 4
	x := u.cursor_x
	hit := resolve_hit(u.mouse_x, u.mouse_y, x, track_y - 2, bar_w, bar_h + 4, id, u.mouse_clicked, u.hot_id, u.active_id, u.click_consumed)
	u.apply_hit(hit)
	range := max_val - min_val
	mut t := f32(0)
	if range > 0 {
		t = clamp01((unsafe { *value } - min_val) / range)
	}
	mut changed := false
	if hit.clicked && range > 0 {
		// The knob centre travels from x+knob_w/2 to x+bar_w-knob_w/2, so
		// invert that mapping instead of using raw mouse_x across the track.
		next := slider_value(u.mouse_x, x, bar_w, knob_w, min_val, max_val)
		if next != unsafe { *value } {
			unsafe { *value = next }
			changed = true
		}
		u.last_clicked = id
	}
	color := if u.active_id == id {
		u.active_color
	} else if u.hot_id == id {
		u.hover_color
	} else {
		core.Color{60, 64, 72, 255}
	}
	u.draw.rect(x, track_y, bar_w, bar_h, color)
	knob_x := x + t * (bar_w - knob_w)
	u.draw.rect(knob_x, track_y - 2, knob_w, bar_h + 4, u.active_color)
	u.draw_text(label, x + bar_w + 6, u.cursor_y + 1, u.text_color)
	u.cursor_y += bar_h + u.spacing + 8
	return changed
}

// separator draws a horizontal separator and advances the cursor.
pub fn (mut u Ui) separator() {
	u.draw.rect(u.cursor_x, u.cursor_y, 200, 1, core.Color{80, 80, 90, 255})
	u.cursor_y += u.spacing + 1
}

// ---- Retained mode (on-demand) ----

// Widget is a retained widget that renders itself into a Ui frame.
pub interface Widget {
	render(mut ui Ui)
}

// Button is a retained button with an optional click callback.
pub struct Button {
pub mut:
	text     string
	id       string
	x        f32
	y        f32
	w        f32   = 0 // 0 = size to text
	h        f32   = 24
	on_click fn () = unsafe { nil }
}

// render draws this widget at its position in the UI.
pub fn (b &Button) render(mut u Ui) {
	if b.id != '' {
		u.push_id(b.id)
	} else {
		u.push_id(b.text)
	}
	width := if b.w > 0 { b.w } else { u.text_width(b.text) + 16 }
	saved_x, saved_y := u.cursor_x, u.cursor_y
	u.cursor_x = b.x
	u.cursor_y = b.y
	clicked := u.button_at_width(b.text, width, b.h)
	u.cursor_x, u.cursor_y = saved_x, saved_y
	u.pop_id()
	if clicked && b.on_click != unsafe { nil } {
		b.on_click()
	}
}

// Label is a retained text label.
pub struct Label {
pub mut:
	text string
	id   string
	x    f32
	y    f32
}

// render draws this widget at its position in the UI.
pub fn (l &Label) render(mut u Ui) {
	if l.id != '' {
		u.push_id(l.id)
	} else {
		u.push_id(l.text)
	}
	saved_x, saved_y := u.cursor_x, u.cursor_y
	u.cursor_x = l.x
	u.cursor_y = l.y
	u.label(l.text)
	u.cursor_x, u.cursor_y = saved_x, saved_y
	u.pop_id()
}

// Container holds child widgets and lays them out from its own origin.
pub struct Container {
pub mut:
	children   []Widget
	x          f32
	y          f32
	id         string
	padding    f32 = 8
	min_height f32 = 0
}

// render draws children at the container origin and advances the parent
// cursor past the tallest child column.
pub fn (c &Container) render(mut u Ui) {
	saved_x := u.cursor_x
	origin_x, origin_y := container_origin(c)
	u.cursor_x = origin_x
	u.cursor_y = origin_y
	if c.id != '' {
		u.push_id(c.id)
	}
	for child in c.children {
		child.render(mut u)
	}
	if c.id != '' {
		u.pop_id()
	}
	mut used := u.cursor_y - c.y
	if used < c.min_height {
		used = c.min_height
	}
	u.cursor_x = saved_x
	u.cursor_y = c.y + used + c.padding + u.spacing
}

// add appends a child widget to the container.
pub fn (mut c Container) add(w Widget) {
	c.children << w
}

// container_origin returns the position of the first child. It is pure so the
// layout can be checked without rendering.
fn container_origin(c &Container) (f32, f32) {
	return c.x + c.padding, c.y + c.padding
}

// button_at_width draws a button with an explicit width and reports clicks.
// Retained widgets use it to keep their own bounds instead of the cursor.
pub fn (mut u Ui) button_at_width(text string, width f32, height f32) bool {
	id := u.next_id()
	x := u.cursor_x
	y := u.cursor_y
	hit := resolve_hit(u.mouse_x, u.mouse_y, x, y, width, height, id, u.mouse_clicked, u.hot_id, u.active_id, u.click_consumed)
	u.apply_hit(hit)
	color := if u.active_id == id {
		u.active_color
	} else if u.hot_id == id {
		u.hover_color
	} else {
		u.bg_color
	}
	u.draw.rect(x, y, width, height, color)
	u.draw.rect_lines(x, y, width, height, 1, core.Color{120, 120, 130, 255})
	u.draw_text(text, x + 8, y + 4, u.text_color)
	if hit.clicked {
		u.last_clicked = id
	}
	u.cursor_y += height + u.spacing
	return hit.clicked
}
