// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render lit: forward Phong renderer with a custom sokol shader.
// Shader generated with `v shader shader/glsl/lit.glsl`.
module render

import sokol.gfx
import rasmara.mesh
import rasmara.maths
import rasmara.core
import rasmara.scene

#include "@VMODROOT/shader/glsl/lit.h"

fn C.lit_shader_desc(gfx.Backend) &gfx.ShaderDesc

@[typedef]
pub struct C.vs_params_t {
pub mut:
	mvp   [16]f32
	model [16]f32
}

@[typedef]
pub struct C.fs_params_t {
pub mut:
	light_dir   [3]f32
	_pad12      [4]u8
	light_color [3]f32
	_pad28      [4]u8
	camera_pos  [3]f32
	_pad44      [4]u8
	albedo      [4]f32
}

// Vertex layout for lit shader: pos(vec3) + normal(vec3) + uv(vec2).
const lit_stride = int(sizeof(f32) * 8)

// render_scene_lit renders a scene with Phong lighting. (call inside a gfx pass)
pub fn render_scene_lit(s &scene.Scene, aspect f32, device_ready bool) {
	if !device_ready {
		return
	}
	// Build pipeline once per call for simplicity (real impl caches it).
	shader := gfx.make_shader(voidptr(C.lit_shader_desc(gfx.query_backend())))
	mut pd := gfx.PipelineDesc{}
	unsafe { vmemset(&pd, 0, int(sizeof(pd))) }
	pd.shader = shader
	pd.layout.attrs[0].format = .float3 // pos
	pd.layout.attrs[1].format = .float3 // normal
	pd.layout.attrs[2].format = .float2 // uv
	pd.layout.attrs[0].offset = 0
	pd.layout.attrs[1].offset = 12
	pd.layout.attrs[2].offset = 24
	pd.layout.buffers[0].stride = lit_stride
	pd.depth.write_enabled = true
	pd.depth.compare = .less_equal
	pd.label = c'lit'
	pipeline := gfx.make_pipeline(&pd)
	gfx.apply_pipeline(pipeline)

	// view + proj
	cam := s.camera
	view := cam.view_matrix()
	proj := cam.proj_matrix(aspect)

	// lights
	light_dir := if s.lights.len > 0 { s.lights[0].direction } else { maths.Vec3{0, -1, -1} }
	light_color := if s.lights.len > 0 { s.lights[0].color } else { core.white }

	for m in s.models {
		if isnil(m.mesh) {
			continue
		}
		model_m := if !isnil(m.node) { m.node.world_transform() } else { maths.identity() }
		mvp := proj.mul(view).mul(model_m)

		// upload interleaved mesh
		vbuf := make_lit_buffer(m.mesh)

		mut bind := gfx.Bindings{}
		unsafe { vmemset(&bind, 0, int(sizeof(bind))) }
		bind.vertex_buffers[0] = vbuf
		bind.index_buffer = make_index_buffer(m.mesh)

		// vs_params
		mut vs := C.vs_params_t{}
		copy16(mut vs.mvp, mvp)
		copy16(mut vs.model, model_m)
		gfx.apply_uniforms(.vs, 0, gfx.Range{ ptr: &vs, size: uint(sizeof(vs)) })

		// fs_params
		mut fs := C.fs_params_t{}
		fs.light_dir[0] = light_dir.x
		fs.light_dir[1] = light_dir.y
		fs.light_dir[2] = light_dir.z
		fs.light_color[0] = f32(light_color.r) / 255.0
		fs.light_color[1] = f32(light_color.g) / 255.0
		fs.light_color[2] = f32(light_color.b) / 255.0
		fs.camera_pos[0] = cam.position.x
		fs.camera_pos[1] = cam.position.y
		fs.camera_pos[2] = cam.position.z
		fs.albedo[0] = 0.8
		fs.albedo[1] = 0.8
		fs.albedo[2] = 0.9
		fs.albedo[3] = 1.0
		gfx.apply_uniforms(.fs, 0, gfx.Range{ ptr: &fs, size: uint(sizeof(fs)) })

		gfx.apply_bindings(&bind)
		gfx.draw(0, m.mesh.indices.len, 1)

		// release temp buffers
		gfx.destroy_buffer(vbuf)
		gfx.destroy_buffer(bind.index_buffer)
	}
}

fn copy16(mut dst [16]f32, src maths.Mat4) {
	for i in 0 .. 16 {
		dst[i] = src.m[i]
	}
}

fn make_lit_buffer(m &mesh.Mesh) gfx.Buffer {
	// interleave pos + normal + uv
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
	bd.label = c'lit-vbuf'
	return gfx.make_buffer(&bd)
}

fn make_index_buffer(m &mesh.Mesh) gfx.Buffer {
	mut bd := gfx.BufferDesc{}
	unsafe { vmemset(&bd, 0, int(sizeof(bd))) }
	bd.size = uint(m.indices.len * 4)
	bd.data = gfx.Range{ ptr: m.indices.data, size: uint(m.indices.len * 4) }
	bd.label = c'lit-ibuf'
	return gfx.make_buffer(&bd)
}
