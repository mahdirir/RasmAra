// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
// Directional shadow map + shadowed PBR (light 0 casts shadows).
module main

import rasmara.window
import rasmara.scene
import rasmara.mesh
import rasmara.maths
import rasmara.render
import rasmara.shadows
import sokol.gfx
import sokol.sapp

struct App {
mut:
	scene       scene.Scene
	shadow      shadows.ShadowMap
	pass_action gfx.PassAction
	frame       int
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.pass_action = gfx.create_clear_pass_action(0.08, 0.1, 0.16, 1.0)
	app.scene = scene.new_scene()
	app.shadow = shadows.create_shadow_map(1024, 1024)

	// ground plane + cube, so the shadow is visible on the ground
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
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	app.frame++
	if app.scene.models.len > 1 && !isnil(app.scene.models[1].node) {
		mut node := app.scene.models[1].node
		node.rotation = maths.Vec3{0, f32(app.frame) * 0.5, 0}
	}
	// depth pass first: it begins and ends its own pass
	shadows.render_shadow_map(mut app.shadow, &app.scene, 0, true)

	w := sapp.width()
	h := sapp.height()
	pass := sapp.create_default_pass(app.pass_action)
	gfx.begin_pass(&pass)
	render.render_scene_pbr_with_shadow(&app.shadow, &app.scene, f32(w) / f32(h), true)
	gfx.end_pass()
	gfx.commit()
}

fn cleanup(_user_data voidptr) {
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - shadow3d', width: 800, height: 600 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
