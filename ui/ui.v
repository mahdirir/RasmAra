// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.ui provides immediate-mode and retained-mode UI on top of Draw2D.
module ui

import rasmara.core
import rasmara.draw2d

// ---- Immediate mode ----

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
	hot_id    u64
	active_id u64
	id_stack  []u64
	// colors
	bg_color     core.Color = core.Color{40, 44, 52, 230}
	text_color   core.Color = core.Color{230, 230, 230, 255}
	hover_color  core.Color = core.Color{70, 76, 88, 255}
	active_color core.Color = core.Color{90, 100, 120, 255}
}

// begin starts a UI frame at the given position.
pub fn (mut u Ui) begin(x f32, y f32) {
	u.cursor_x = x
	u.cursor_y = y
	u.hot_id = 0
}

// end ends the current UI frame.
pub fn (mut u Ui) end() {
	// reset per-frame input
	u.mouse_clicked = false
}

// set_input feeds mouse position and click state into the UI.
pub fn (mut u Ui) set_input(mx f32, my f32, clicked bool) {
	u.mouse_x = mx
	u.mouse_y = my
	u.mouse_clicked = clicked
}

fn (u &Ui) in_rect(x f32, y f32, w f32, h f32) bool {
	return u.mouse_x >= x && u.mouse_x <= x + w && u.mouse_y >= y && u.mouse_y <= y + h
}

// label draws a text label.
pub fn (mut u Ui) label(text string) {
	u.draw.rect(u.cursor_x, u.cursor_y, f32(text.len * 8 + 4), 16, core.Color{0, 0, 0, 0})
	u.cursor_y += 18
}

// button draws a button and reports whether it was clicked.
pub fn (mut u Ui) button(text string) bool {
	w := f32(text.len * 8 + 16)
	h := f32(24)
	x := u.cursor_x
	y := u.cursor_y
	hovered := u.in_rect(x, y, w, h)
	color := if hovered { u.hover_color } else { u.bg_color }
	u.draw.rect(x, y, w, h, color)
	// border
	u.draw.rect_lines(x, y, w, h, 1, core.Color{120, 120, 130, 255})
	clicked := hovered && u.mouse_clicked
	if clicked {
		u.active_id = 0
	}
	u.cursor_y += h + u.spacing
	return clicked
}

// checkbox draws a checkbox bound to value.
pub fn (mut u Ui) checkbox(label string, value &bool) bool {
	box := f32(16)
	x := u.cursor_x
	y := u.cursor_y
	hovered := u.in_rect(x, y, box, box)
	if hovered && u.mouse_clicked {
		unsafe { *value = !*value }
	}
	color := if *value { u.active_color } else { u.bg_color }
	u.draw.rect(x, y, box, box, color)
	u.draw.rect_lines(x, y, box, box, 1, core.Color{120, 120, 130, 255})
	u.cursor_y += box + u.spacing
	return hovered && u.mouse_clicked
}

// slider draws a slider bound to value over the given range.
pub fn (mut u Ui) slider(label string, value &f32, min_val f32, max_val f32) bool {
	bar_w := f32(120)
	bar_h := f32(8)
	x := u.cursor_x
	y := u.cursor_y + 4
	// track
	u.draw.rect(x, y, bar_w, bar_h, core.Color{60, 64, 72, 255})
	// knob
	range := max_val - min_val
	if range == 0 {
		return false
	}
	cur := unsafe { *value }
	mut t := (cur - min_val) / range
	if t < 0 { t = 0 }
	if t > 1 { t = 1 }
	kx := x + t * (bar_w - 8)
	u.draw.rect(kx, y - 2, 8, bar_h + 4, u.active_color)
	changed := false
	if u.mouse_clicked && u.in_rect(x, y - 2, bar_w, bar_h + 4) {
		mut t2 := (u.mouse_x - x) / bar_w
		if t2 < 0 { t2 = 0 }
		if t2 > 1 { t2 = 1 }
		unsafe { *value = min_val + t2 * range }
		// changed = true (ignored for now)
	}
	u.cursor_y += bar_h + u.spacing + 8
	return changed
}

// separator draws a horizontal separator.
pub fn (mut u Ui) separator() {
	u.draw.rect(u.cursor_x, u.cursor_y, 200, 1, core.Color{80, 80, 90, 255})
	u.cursor_y += u.spacing + 1
}

// ---- Retained mode (on-demand) ----

pub interface Widget {
	render(mut ui Ui)
}

pub struct Button {
pub mut:
	text     string
	x        f32
	y        f32
	w        f32
	h        f32   = 24
	on_click fn () = unsafe { nil }
}

// render draws this widget at its position in the UI.
pub fn (mut b Button) render(mut u Ui) {
	u.cursor_x = b.x
	u.cursor_y = b.y
	if u.button(b.text) {
		if b.on_click != unsafe { nil } {
			b.on_click()
		}
	}
}

pub struct Label {
pub mut:
	text string
	x    f32
	y    f32
}

// render draws this widget at its position in the UI.
pub fn (mut l Label) render(mut u Ui) {
	u.cursor_x = l.x
	u.cursor_y = l.y
	u.label(l.text)
}

pub struct Container {
pub mut:
	children []Widget
	x        f32
	y        f32
}

// render draws this widget at its position in the UI.
pub fn (mut c Container) render(mut u Ui) {
	u.cursor_x = c.x
	u.cursor_y = c.y
	for mut child in c.children {
		child.render(mut u)
	}
}

// add appends a child widget to the container.
pub fn (mut c Container) add(w Widget) {
	c.children << w
}
