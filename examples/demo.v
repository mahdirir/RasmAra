// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Kitchen-sink demo: 3D scene graph + Draw2D UI overlay + audio device init.
module main

import rasmara.window
import rasmara.draw2d
import rasmara.scene
import rasmara.mesh
import rasmara.maths
import rasmara.core
import rasmara.audio
import sokol.gfx
import sokol.sapp
import sokol.sgl

struct App {
mut:
	draw      draw2d.Draw2D
	scene     scene.Scene
	audio_dev audio.AudioDevice
	frame     int
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.draw = draw2d.Draw2D{ width: 800, height: 600 }
	app.draw.setup()
	app.scene = scene.new_scene()
	// add a cube node
	mut cube_node := scene.new_node('cube')
	mut m := mesh.gen_mesh_cube(maths.Vec3{1.0, 1.0, 1.0})
	_ = m
	app.scene.root.add(mut cube_node)
	app.scene.lights << scene.Light{ direction: maths.Vec3{0, -1, -1} }
	app.scene.camera = scene.new_camera3d(maths.Vec3{0, 2, 5}, maths.Vec3{0, 0, 0})
	app.audio_dev = audio.new_audio_device(44100, 2)
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	app.frame++
	w := sapp.width()
	h := sapp.height()
	// 3D part (sgl directly for simplicity)
	sgl.defaults()
	sgl.matrix_mode_projection()
	sgl.load_matrix(app.scene.camera.proj_matrix(f32(w) / f32(h)).to_slice())
	sgl.matrix_mode_modelview()
	sgl.load_matrix(app.scene.camera.view_matrix().to_slice())
	sgl.rotate(f32(app.frame) * 0.5, 0, 1, 0)
	sgl.c4b(200, 120, 90, 255)
	draw_cube_sgl(1.0)

	// 2D overlay
	mut d := &app.draw
	d.begin()
	d.width = w
	d.height = h
	// background for overlay (draw after 3D would normally use separate pass; keep simple)
	d.rect(10, 10, 200, 30, core.Color{20, 24, 32, 220})
	d.end()
}

fn draw_cube_sgl(size f32) {
	h := size / 2.0
	// simple triangle list cube
	faces := [
		// front
		[-h, -h, h, h, -h, h, h, h, h, -h, -h, h, h, h, h, -h, h, h],
	]
	sgl.begin_triangles()
	// just draw one face + reuse sgl cube via triangles; keep minimal
	// front
	sgl.v3f(-h, -h, h)
	sgl.v3f(h, -h, h)
	sgl.v3f(h, h, h)
	sgl.v3f(-h, -h, h)
	sgl.v3f(h, h, h)
	sgl.v3f(-h, h, h)
	sgl.end()
	_ = faces
}

fn cleanup(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	app.audio_dev.shutdown()
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - demo', width: 800, height: 600 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
