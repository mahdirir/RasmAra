// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Pure layout/hit-test checks: none of these tests submit draw commands, so
// they run without gfx.setup() or a window.
module ui

fn test_ui_rect_contains() {
	assert rect_contains(10, 10, 10, 10, 20, 20)
	assert rect_contains(29.9, 29.9, 10, 10, 20, 20)
	assert !rect_contains(30, 15, 10, 10, 20, 20)
	assert !rect_contains(15, 30, 10, 10, 20, 20)
	assert !rect_contains(9.9, 15, 10, 10, 20, 20)
	assert !rect_contains(15, 15, 10, 10, 0, 20)
	assert !rect_contains(15, 15, 10, 10, 20, -1)
}

fn test_ui_click_arbitration() {
	first := resolve_hit(15, 15, 10, 10, 20, 20, 1, true, 0, 0, false)
	assert first.hovered
	assert first.clicked
	assert first.hot_id == 1
	assert first.active_id == 1
	assert first.consumed

	second := resolve_hit(15, 15, 10, 10, 20, 20, 2, true, first.hot_id, first.active_id, first.consumed)
	assert second.hovered
	assert !second.clicked
	assert second.hot_id == 2
	assert second.active_id == 1
	assert second.consumed

	outside := resolve_hit(40, 40, 10, 10, 20, 20, 3, true, 2, 1, false)
	assert !outside.hovered
	assert !outside.clicked
	assert outside.hot_id == 2
}

fn test_ui_frame_state_reset() {
	mut u := Ui{}
	u.set_input(15, 15, true)
	u.hot_id = 7
	u.active_id = 8
	u.click_consumed = true
	u.widget_counter = 9
	u.id_stack << 'panel'
	frame := u.frame_index

	u.begin(5, 6)
	assert u.cursor_x == 5
	assert u.cursor_y == 6
	assert u.hot_id == 0
	assert u.active_id == 0
	assert !u.click_consumed
	assert u.widget_counter == 0
	assert u.id_stack.len == 0
	assert u.frame_index == frame + 1
	// input set before begin() belongs to this frame
	assert u.mouse_clicked
	u.end()
	assert !u.mouse_clicked
	assert !u.click_consumed
}

fn test_ui_stable_ids() {
	mut u := Ui{}
	u.begin(0, 0)
	a1 := u.next_id()
	b1 := u.next_id()
	u.begin(0, 0)
	a2 := u.next_id()
	b2 := u.next_id()
	assert a1 == a2
	assert b1 == b2
	assert a1 != b1

	u.begin(0, 0)
	u.push_id('panel')
	scoped := u.next_id()
	u.pop_id()
	plain := u.next_id()
	u.push_id('other')
	other := u.next_id()
	u.pop_id()
	assert scoped != plain
	assert scoped != other
	assert u.id_stack.len == 0
}

fn test_ui_slider_value_mapping() {
	assert slider_value(10, 10, 120, 8, 0, 1) == 0
	assert slider_value(130, 10, 120, 8, 0, 1) == 1
	assert slider_value(-100, 10, 120, 8, 0, 1) == 0
	assert slider_value(500, 10, 120, 8, 0, 1) == 1
	mid := slider_value(70, 10, 120, 8, 0, 100)
	assert mid == 50
	offset := slider_value(10, 10, 120, 8, 10, 20)
	assert offset == 10
}

fn test_ui_container_children() {
	mut c := Container{
		x:       10
		y:       20
		padding: 5
	}
	x, y := container_origin(&c)
	assert x == 15
	assert y == 25
	c.add(Label{ text: 'child', x: 15, y: 25 })
	assert c.children.len == 1
}
