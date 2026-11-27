// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Phase 3 example: a rotating 3D cube using rasmara.maths camera matrices
// and sokol's simple graphics layer (sgl).
module main

import rasmara.window
import rasmara.maths
import rasmara.mesh
import sokol.gfx
import sokol.sapp
import sokol.sgl

struct App {
mut:
	pass_action gfx.PassAction
	angle       f32
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	sgl_desc := sgl.Desc{}
	sgl.setup(&sgl_desc)
	app.pass_action = gfx.create_clear_pass_action(0.08, 0.1, 0.16, 1.0)
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	app.angle += 1.0
	w := sapp.width()
	h := sapp.height()
	aspect := f32(w) / f32(h)

	cam := maths.look_at(maths.Vec3{0, 2, 5}, maths.Vec3{0, 0, 0}, maths.Vec3{0, 1, 0})
	proj := maths.perspective(60.0, aspect, 0.1, 100.0)

	sgl.defaults()
	sgl.matrix_mode_projection()
	sgl.load_matrix(proj.to_slice())
	sgl.matrix_mode_modelview()
	sgl.load_matrix(cam.to_slice())

	// rotate the cube
	sgl.rotate(app.angle * 0.0174533, 0, 1, 0)
	sgl.rotate(app.angle * 0.011, 1, 0, 0)

	// draw cube as 12 triangles (6 faces * 2)
	m := mesh.gen_mesh_cube(maths.Vec3{1.5, 1.5, 1.5})
	sgl.c4b(220, 120, 80, 255)
	draw_mesh(m)

	pass := sapp.create_default_pass(app.pass_action)
	gfx.begin_pass(&pass)
	sgl.draw()
	gfx.end_pass()
	gfx.commit()
}

fn draw_mesh(m mesh.Mesh) {
	// indices are triangles
	mut i := 0
	for i < m.indices.len {
		a := int(m.indices[i])
		b := int(m.indices[i + 1])
		c := int(m.indices[i + 2])
		va := m.vertices[a]
		vb := m.vertices[b]
		vc := m.vertices[c]
		sgl.begin_triangles()
		sgl.v3f(va.x, va.y, va.z)
		sgl.v3f(vb.x, vb.y, vb.z)
		sgl.v3f(vc.x, vc.y, vc.z)
		sgl.end()
		i += 3
	}
}

fn cleanup(_user_data voidptr) {
	sgl.shutdown()
	gfx.shutdown()
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - cube3d (Phase 3)', width: 800, height: 600 },
		window.AppCallbacks{ init: init, frame: frame, cleanup: cleanup },
		app,
	)
}
