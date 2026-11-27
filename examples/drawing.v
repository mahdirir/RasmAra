// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Phase 1 example: colored rectangles and lines using sokol's simple graphics
// layer (sgl) on top of RasmAra's window runner.
module main

import rasmara.window
import sokol.gfx
import sokol.sapp
import sokol.sgl

struct App {
mut:
	pass_action gfx.PassAction
}

fn init(user_data voidptr) {
	desc := sapp.create_desc()
	gfx.setup(&desc)
	sgl_desc := sgl.Desc{}
	sgl.setup(&sgl_desc)
	mut app := unsafe { &App(user_data) }
	app.pass_action = gfx.create_clear_pass_action(0.1, 0.1, 0.1, 1.0)
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	draw()
	pass := sapp.create_default_pass(app.pass_action)
	gfx.begin_pass(&pass)
	sgl.draw()
	gfx.end_pass()
	gfx.commit()
}

fn draw() {
	sgl.defaults()
	sgl.matrix_mode_projection()
	sgl.ortho(0.0, 640.0, 480.0, 0.0, -1.0, 1.0)
	sgl.c4b(255, 0, 0, 200)
	draw_filled_rect(120, 80, 200, 160)
	sgl.c4b(25, 150, 255, 200)
	draw_filled_rect(260, 160, 120, 120)
	sgl.c4b(255, 255, 255, 255)
	draw_hollow_rect(100, 60, 300, 220)
}

fn draw_filled_rect(x f32, y f32, w f32, h f32) {
	sgl.begin_quads()
	sgl.v2f(x, y)
	sgl.v2f(x + w, y)
	sgl.v2f(x + w, y + h)
	sgl.v2f(x, y + h)
	sgl.end()
}

fn draw_hollow_rect(x f32, y f32, w f32, h f32) {
	sgl.begin_line_strip()
	sgl.v2f(x, y)
	sgl.v2f(x + w, y)
	sgl.v2f(x + w, y + h)
	sgl.v2f(x, y + h)
	sgl.v2f(x, y)
	sgl.end()
}

fn cleanup(_user_data voidptr) {
	sgl.shutdown()
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{
			title:  'RasmAra - drawing (Phase 1)'
			width:  640
			height: 480
		},
		window.AppCallbacks{
			init:    init
			frame:   frame
			cleanup: cleanup
		},
		app,
	)
}
