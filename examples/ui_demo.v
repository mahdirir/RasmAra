// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
module main

import rasmara.window
import rasmara.draw2d
import rasmara.ui
import rasmara.core
import sokol.gfx
import sokol.sapp

struct App {
mut:
	draw       draw2d.Draw2D
	ui         ui.Ui
	flag       bool
	slider_val f32 = 0.5
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.draw = draw2d.Draw2D{ width: 640, height: 480 }
	app.draw.setup()
	app.ui = ui.Ui{ draw: app.draw }
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	d := &app.draw
	d.begin()
	d.clear(core.Color{30, 32, 40, 255})
	app.ui.set_input(100, 100, false)
	app.ui.begin(20, 20)
	app.ui.label('RasmAra UI (Phase 6)')
	app.ui.separator()
	_ = app.ui.button('Click me')
	app.ui.checkbox('Enable feature', &app.flag)
	app.ui.slider('Volume', &app.slider_val, 0.0, 1.0)
	app.ui.end()
	d.end()
}

fn cleanup(_user_data voidptr) {
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - ui (Phase 6)', width: 640, height: 480 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
