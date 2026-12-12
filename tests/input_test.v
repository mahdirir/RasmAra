import rasmara.input
import sokol.sapp

fn test_input_key_down_and_pressed() {
	mut s := input.new_input_state()
	e := sapp.Event{ type: .key_down, key_code: .a, mouse_x: 0, mouse_y: 0 }
	s.update(&e)
	assert s.key_down(sapp.KeyCode.a)
	assert s.key_pressed(sapp.KeyCode.a)
	assert !s.key_released(sapp.KeyCode.a)
}

fn test_input_key_release() {
	mut s := input.new_input_state()
	e1 := sapp.Event{ type: .key_down, key_code: .a, mouse_x: 0, mouse_y: 0 }
	s.update(&e1)
	e2 := sapp.Event{ type: .key_up, key_code: .a, mouse_x: 0, mouse_y: 0 }
	s.update(&e2)
	assert !s.key_down(sapp.KeyCode.a)
	assert s.key_released(sapp.KeyCode.a)
}

fn test_input_pressed_cleared_by_begin_frame() {
	mut s := input.new_input_state()
	e := sapp.Event{ type: .key_down, key_code: .a, mouse_x: 0, mouse_y: 0 }
	s.update(&e)
	s.begin_frame()
	assert s.key_down(sapp.KeyCode.a)
	assert !s.key_pressed(sapp.KeyCode.a)
}

fn test_input_mouse_pos_and_button() {
	mut s := input.new_input_state()
	e := sapp.Event{ type: .mouse_move, mouse_x: 12.5, mouse_y: 34.0, mouse_dx: 1.0, mouse_dy: 2.0 }
	s.update(&e)
	x, y := s.mouse_pos()
	assert x == 12.5 && y == 34.0
	dx, dy := s.mouse_delta()
	assert dx == 1.0 && dy == 2.0
	b := sapp.Event{ type: .mouse_down, mouse_button: .left, mouse_x: 12.5, mouse_y: 34.0 }
	s.update(&b)
	assert s.mouse_down(sapp.MouseButton.left)
	assert s.mouse_pressed(sapp.MouseButton.left)
	assert s.mouse_button_down(sapp.MouseButton.left)
	u := sapp.Event{ type: .mouse_up, mouse_button: .left, mouse_x: 12.5, mouse_y: 34.0 }
	s.update(&u)
	assert !s.mouse_down(sapp.MouseButton.left)
	assert s.mouse_released(sapp.MouseButton.left)
}

fn test_input_scroll() {
	mut s := input.new_input_state()
	e := sapp.Event{ type: .mouse_scroll, scroll_x: 1.0, scroll_y: -2.0, mouse_x: 0, mouse_y: 0 }
	s.update(&e)
	sx, sy := s.scroll_delta()
	assert sx == 1.0 && sy == -2.0
	s.begin_frame()
	sx2, sy2 := s.scroll_delta()
	assert sx2 == 0 && sy2 == 0
}

fn test_input_handle_event_alias() {
	mut s := input.new_input_state()
	e := sapp.Event{ type: .key_down, key_code: .space, mouse_x: 0, mouse_y: 0 }
	s.handle_event(&e)
	assert s.key_down(sapp.KeyCode.space)
}
