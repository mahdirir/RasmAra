// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
// Deferred shading: G-buffer pass + fullscreen lighting pass.
module main

import rasmara.window
import rasmara.scene
import os
import rasmara.mesh
import rasmara.maths
import rasmara.render
import sokol.gfx
import sokol.sapp

struct App {
mut:
	scene       scene.Scene
	deferred    render.DeferredRenderer
	pass_action gfx.PassAction
	frame       int
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.pass_action = gfx.create_clear_pass_action(0.08, 0.1, 0.16, 1.0)
	app.scene = scene.new_scene()

	mut ground := scene.new_node('ground')
	mut gm := mesh.gen_mesh_plane(6.0, 6.0, 1)
	app.scene.root.add(mut ground)
	app.scene.models << scene.Model{ mesh: &gm, node: ground }

	mut cube := scene.new_node('cube')
	mut cm := mesh.gen_mesh_cube(maths.Vec3{1.5, 1.5, 1.5})
	cube.position = maths.Vec3{0, 1, 0}
	app.scene.root.add(mut cube)
	app.scene.models << scene.Model{ mesh: &cm, node: cube }

	app.scene.lights << scene.Light{ direction: maths.Vec3{-0.5, -1, -1} }
	app.scene.camera = scene.new_camera3d(maths.Vec3{0, 3, 7}, maths.Vec3{0, 1, 0})
	app.deferred = render.make_deferred(sapp.width(), sapp.height())
	// optional Radiance .hdr environment for IBL
	env_path := os.getenv('RASMARA_ENV_HDR')
	if env_path != '' {
		app.deferred.set_env_hdr(env_path) or {
			eprintln('IBL environment: ${err.msg()}')
		}
	}
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	app.frame++
	if app.scene.models.len > 1 && !isnil(app.scene.models[1].node) {
		mut node := app.scene.models[1].node
		node.rotation = maths.Vec3{0, f32(app.frame) * 0.5, 0}
	}

	w := sapp.width()
	h := sapp.height()
	aspect := f32(w) / f32(h)
	app.deferred.ensure(w, h)

	// pass 1: geometry into the G-buffer (owns its own pass)
	app.deferred.render_gbuffer(&app.scene, aspect)

	// pass 2: fullscreen lighting into the swapchain
	pass := sapp.create_default_pass(app.pass_action)
	gfx.begin_pass(&pass)
	app.deferred.render_lights(&app.scene)
	gfx.end_pass()
	gfx.commit()
}

fn cleanup(_user_data voidptr) {
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - deferred', width: 800, height: 600 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
