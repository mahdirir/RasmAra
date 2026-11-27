// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Phase 2 example: immediate-mode 2D drawing via rasmara.draw2d.
module main

import rasmara.window
import rasmara.draw2d
import rasmara.core
import sokol.gfx
import sokol.sapp

struct App {
mut:
	draw draw2d.Draw2D
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.draw = draw2d.Draw2D{ width: 640, height: 480 }
	app.draw.setup()
	app.draw.clear(core.Color{20, 24, 32, 255})
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	mut d := &app.draw
	d.begin()
	d.clear(core.Color{20, 24, 32, 255})
	d.rect(80, 60, 200, 140, core.Color{255, 80, 80, 220})
	d.rect_lines(80, 60, 200, 140, 2, core.Color{255, 255, 255, 255})
	d.triangle(320, 120, 420, 300, 220, 300, core.Color{80, 200, 255, 220})
	d.circle(500, 120, 60, core.Color{255, 200, 60, 220})
	d.line(40, 400, 600, 400, 2, core.Color{120, 255, 120, 255})
	d.end()
}

fn cleanup(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	_ = app
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - draw2d (Phase 2)', width: 640, height: 480 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
