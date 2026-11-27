// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render renders a scene with sgl (forward, unlit). (P3/P4: PBR, deferred)
module render

import sokol.gfx
import sokol.sgl
import rasmara.scene
import rasmara.mesh

// render_scene renders all models' meshes with sgl using the scene camera.
// Call inside an active gfx pass after sgl.setup().
pub fn render_scene(s &scene.Scene, aspect f32) {
	_ = gfx.is_valid()
	sgl.defaults()
	sgl.matrix_mode_projection()
	sgl.load_matrix(s.camera.proj_matrix(aspect).to_slice())
	sgl.matrix_mode_modelview()
	sgl.load_matrix(s.camera.view_matrix().to_slice())

	for m in s.models {
		if isnil(m.mesh) {
			continue
		}
		if !isnil(m.node) {
			wt := m.node.world_transform()
			sgl.push_matrix()
			sgl.mult_matrix(wt.to_slice())
		}
		draw_mesh_sgl(m.mesh)
		if !isnil(m.node) {
			sgl.pop_matrix()
		}
	}
}

fn draw_mesh_sgl(m &mesh.Mesh) {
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
