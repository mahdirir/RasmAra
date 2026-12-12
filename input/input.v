// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.input provides keyboard/mouse state queries.
module input

import sokol.sapp

// Key is an alias for sokol's virtual key code.
pub type Key = sapp.KeyCode

// MouseButton is an alias for sokol's mouse button.
pub type MouseButton = sapp.MouseButton

// InputState tracks keyboard and mouse state across frames.
pub struct InputState {
pub mut:
	keys_down      map[Key]bool
	keys_pressed   map[Key]bool
	keys_released  map[Key]bool
	mouse_buttons  map[MouseButton]bool
	mouse_pressed  map[MouseButton]bool
	mouse_released map[MouseButton]bool
	mouse_x        f32
	mouse_y        f32
	mouse_dx       f32
	mouse_dy       f32
	scroll_x       f32
	scroll_y       f32
}

// new_input_state creates an empty input state.
pub fn new_input_state() InputState {
	return InputState{
		keys_down:      map[Key]bool{}
		keys_pressed:   map[Key]bool{}
		keys_released:  map[Key]bool{}
		mouse_buttons:  map[MouseButton]bool{}
		mouse_pressed:  map[MouseButton]bool{}
		mouse_released: map[MouseButton]bool{}
	}
}

// update feeds a window event into the state.
pub fn (mut i InputState) update(e &sapp.Event) {
	match e.type {
		.key_down {
			k := e.key_code
			if !i.keys_down[k] {
				i.keys_pressed[k] = true
			}
			i.keys_down[k] = true
		}
		.key_up {
			k := e.key_code
			i.keys_down[k] = false
			i.keys_released[k] = true
		}
		.mouse_down {
			b := e.mouse_button
			if !i.mouse_buttons[b] {
				i.mouse_pressed[b] = true
			}
			i.mouse_buttons[b] = true
		}
		.mouse_up {
			b := e.mouse_button
			i.mouse_buttons[b] = false
			i.mouse_released[b] = true
		}
		.mouse_move {
			i.mouse_x = e.mouse_x
			i.mouse_y = e.mouse_y
			i.mouse_dx += e.mouse_dx
			i.mouse_dy += e.mouse_dy
		}
		.mouse_scroll {
			i.scroll_x += e.scroll_x
			i.scroll_y += e.scroll_y
		}
		else {}
	}
	// sokol keeps the current pointer position valid in most events.
	i.mouse_x = e.mouse_x
	i.mouse_y = e.mouse_y
}

// handle_event is an alias for update.
pub fn (mut i InputState) handle_event(e &sapp.Event) {
	i.update(e)
}

// begin_frame clears per-frame deltas and pressed/released flags.
// Call at the start of each frame, before processing events.
pub fn (mut i InputState) begin_frame() {
	i.keys_pressed.clear()
	i.keys_released.clear()
	i.mouse_pressed.clear()
	i.mouse_released.clear()
	i.mouse_dx = 0
	i.mouse_dy = 0
	i.scroll_x = 0
	i.scroll_y = 0
}

// end_frame is an alias for begin_frame (clears per-frame state).
pub fn (mut i InputState) end_frame() {
	i.begin_frame()
}

// key_down reports whether a key is currently held.
pub fn (i &InputState) key_down(k Key) bool {
	return i.keys_down[k]
}

// key_pressed reports whether a key was pressed this frame.
pub fn (i &InputState) key_pressed(k Key) bool {
	return i.keys_pressed[k]
}

// key_released reports whether a key was released this frame.
pub fn (i &InputState) key_released(k Key) bool {
	return i.keys_released[k]
}

// key_up is an alias for key_released.
pub fn (i &InputState) key_up(k Key) bool {
	return i.key_released(k)
}

// mouse_pos returns the current mouse position in pixels.
pub fn (i &InputState) mouse_pos() (f32, f32) {
	return i.mouse_x, i.mouse_y
}

// mouse_down reports whether a mouse button is currently held.
pub fn (i &InputState) mouse_down(b MouseButton) bool {
	return i.mouse_buttons[b]
}

// mouse_button_down is an alias for mouse_down.
pub fn (i &InputState) mouse_button_down(b MouseButton) bool {
	return i.mouse_down(b)
}

// mouse_pressed reports whether a mouse button was pressed this frame.
pub fn (i &InputState) mouse_pressed(b MouseButton) bool {
	return i.mouse_pressed[b]
}

// mouse_released reports whether a mouse button was released this frame.
pub fn (i &InputState) mouse_released(b MouseButton) bool {
	return i.mouse_released[b]
}

// mouse_delta returns accumulated mouse movement this frame.
pub fn (i &InputState) mouse_delta() (f32, f32) {
	return i.mouse_dx, i.mouse_dy
}

// scroll_delta returns accumulated scroll this frame.
pub fn (i &InputState) scroll_delta() (f32, f32) {
	return i.scroll_x, i.scroll_y
}
