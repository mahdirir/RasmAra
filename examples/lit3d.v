// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
module main

import rasmara.window
import rasmara.scene
import rasmara.mesh
import rasmara.maths
import rasmara.render
import sokol.gfx
import sokol.sapp

struct App {
mut:
	scene       scene.Scene
	pass_action gfx.PassAction
	frame       int
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.pass_action = gfx.create_clear_pass_action(0.08, 0.1, 0.16, 1.0)
	app.scene = scene.new_scene()
	// add a cube model
	mut n := scene.new_node('cube')
	mut m := mesh.gen_mesh_cube(maths.Vec3{1.5, 1.5, 1.5})
	app.scene.root.add(mut n)
	app.scene.models << scene.Model{ mesh: &m, node: n }
	app.scene.lights << scene.Light{ direction: maths.Vec3{-0.5, -1, -1} }
	app.scene.camera = scene.new_camera3d(maths.Vec3{0, 2, 5}, maths.Vec3{0, 0, 0})
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	app.frame++
	// rotate cube
	if !isnil(app.scene.models[0].node) {
		mut node := app.scene.models[0].node
		node.rotation = maths.Vec3{0, f32(app.frame) * 0.5, 0}
	}
	w := sapp.width()
	h := sapp.height()
	pass := sapp.create_default_pass(app.pass_action)
	gfx.begin_pass(&pass)
	render.render_scene_pbr(&app.scene, f32(w) / f32(h), true)
	gfx.end_pass()
	gfx.commit()
}

fn cleanup(_user_data voidptr) {
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - lit3d', width: 800, height: 600 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
