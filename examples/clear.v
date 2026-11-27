// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Phase 1 example: a window that clears to an animated color, using
// RasmAra's window runner (rasmara.window) on top of sokol.
module main

import rasmara.window
import sokol.gfx
import sokol.sapp

struct App {
mut:
	action gfx.PassAction
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.action = gfx.create_clear_pass_action(1.0, 0.0, 0.0, 1.0)
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	g := f32(app.action.colors[0].clear_value.g + 0.01)
	app.action.colors[0].clear_value.g = if g > 1.0 { 0 } else { g }
	pass := sapp.create_default_pass(app.action)
	gfx.begin_pass(&pass)
	gfx.end_pass()
	gfx.commit()
}

fn cleanup(_user_data voidptr) {
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{
			title:  'RasmAra - clear (Phase 1)'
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
