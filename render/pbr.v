// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render pbr: forward PBR (Cook-Torrance metallic-roughness) renderer.
// Shader generated with `v shader shader/glsl/pbr.glsl`.
module render

import sokol.gfx
import rasmara.mesh
import rasmara.maths
import rasmara.core
import rasmara.scene

#include "@VMODROOT/shader/glsl/pbr.h"

fn C.pbr_shader_desc(gfx.Backend) &gfx.ShaderDesc

@[typedef]
pub struct C.vs_params_t {
pub mut:
	mvp   [16]f32
	model [16]f32
}

const pbr_stride = int(sizeof(f32) * 8)

// render_scene_pbr renders a scene with PBR. (call inside a gfx pass)
pub fn render_scene_pbr(s &scene.Scene, aspect f32, ready bool) {
	if !ready {
		return
	}
	shader := gfx.make_shader(voidptr(C.pbr_shader_desc(gfx.query_backend())))
	mut pd := gfx.PipelineDesc{}
	unsafe { vmemset(&pd, 0, int(sizeof(pd))) }
	pd.shader = shader
	pd.layout.attrs[0].format = .float3
	pd.layout.attrs[1].format = .float3
	pd.layout.attrs[2].format = .float2
	pd.layout.attrs[0].offset = 0
	pd.layout.attrs[1].offset = 12
	pd.layout.attrs[2].offset = 24
	pd.layout.buffers[0].stride = pbr_stride
	pd.depth.write_enabled = true
	pd.depth.compare = .less_equal
	pd.label = c'pbr'
	pipeline := gfx.make_pipeline(&pd)
	gfx.apply_pipeline(pipeline)

	cam := s.camera
	view := cam.view_matrix()
	proj := cam.proj_matrix(aspect)
	mvp_base := proj.mul(view)

	light_dir := if s.lights.len > 0 { s.lights[0].direction } else { maths.Vec3{0, -1, -1} }
	light_color := if s.lights.len > 0 { s.lights[0].color } else { core.white }

	for m in s.models {
		if isnil(m.mesh) {
			continue
		}
		model_m := if !isnil(m.node) { m.node.world_transform() } else { maths.identity() }
		mvp := mvp_base.mul(model_m)

		vbuf := make_pbr_buffer(m.mesh)
		ibuf := make_index_buffer(m.mesh)

		mut bind := gfx.Bindings{}
		unsafe { vmemset(&bind, 0, int(sizeof(bind))) }
		bind.vertex_buffers[0] = vbuf
		bind.index_buffer = ibuf

		// vs_params
		mut vs := C.vs_params_t{}
		copy16(mut vs.mvp, mvp)
		copy16(mut vs.model, model_m)
		gfx.apply_uniforms(.vs, 0, gfx.Range{ ptr: &vs, size: uint(sizeof(vs)) })

		// fs_params (24 floats, std140 layout)
		mut fs := [24]f32{}
		fs[0] = light_dir.x
		fs[1] = light_dir.y
		fs[2] = light_dir.z
		fs[4] = f32(light_color.r) / 255.0
		fs[5] = f32(light_color.g) / 255.0
		fs[6] = f32(light_color.b) / 255.0
		fs[8] = cam.position.x
		fs[9] = cam.position.y
		fs[10] = cam.position.z
		// base_color from material
		mat := m.material
		fs[12] = f32(mat.albedo.r) / 255.0
		fs[13] = f32(mat.albedo.g) / 255.0
		fs[14] = f32(mat.albedo.b) / 255.0
		fs[15] = f32(mat.albedo.a) / 255.0
		fs[16] = mat.metallic
		fs[17] = mat.roughness
		fs[18] = 1.0 // ao
		fs[20] = 0.03 // ambient
		fs[21] = 0.03
		fs[22] = 0.03
		gfx.apply_uniforms(.fs, 0, gfx.Range{ ptr: unsafe { &fs[0] }, size: uint(24 * 4) })

		gfx.apply_bindings(&bind)
		gfx.draw(0, m.mesh.indices.len, 1)

		gfx.destroy_buffer(vbuf)
		gfx.destroy_buffer(ibuf)
	}
}

fn copy16(mut dst [16]f32, src maths.Mat4) {
	for i in 0 .. 16 {
		dst[i] = src.m[i]
	}
}

fn make_pbr_buffer(m &mesh.Mesh) gfx.Buffer {
	n := m.vertices.len
	mut data := []f32{cap: n * 8}
	for i in 0 .. n {
		v := m.vertices[i]
		data << v.x
		data << v.y
		data << v.z
		if i < m.normals.len {
			nv := m.normals[i]
			data << nv.x
			data << nv.y
			data << nv.z
		} else {
			data << f32(0)
			data << f32(1)
			data << f32(0)
		}
		if i * 2 + 1 < m.uvs.len {
			data << m.uvs[i * 2]
			data << m.uvs[i * 2 + 1]
		} else {
			data << f32(0)
			data << f32(0)
		}
	}
	mut bd := gfx.BufferDesc{}
	unsafe { vmemset(&bd, 0, int(sizeof(bd))) }
	bd.size = uint(data.len * 4)
	bd.data = gfx.Range{ ptr: data.data, size: uint(data.len * 4) }
	return gfx.make_buffer(&bd)
}

fn make_index_buffer(m &mesh.Mesh) gfx.Buffer {
	mut bd := gfx.BufferDesc{}
	unsafe { vmemset(&bd, 0, int(sizeof(bd))) }
	bd.size = uint(m.indices.len * 4)
	bd.data = gfx.Range{ ptr: m.indices.data, size: uint(m.indices.len * 4) }
	return gfx.make_buffer(&bd)
}
