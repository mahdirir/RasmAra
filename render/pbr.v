// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render pbr: forward PBR (Cook-Torrance metallic-roughness) renderer.
// Shader generated with `v shader shader/glsl/pbr.glsl`.
module render

import sokol.gfx
import rasmara.mesh
import rasmara.maths
import rasmara.scene
import rasmara.shadows

#include "@VMODROOT/shader/glsl/pbr.h"

fn C.pbr_shader_desc(gfx.Backend) &gfx.ShaderDesc

@[typedef]
pub struct C.vs_params_t {
pub mut:
	mvp       [16]f32
	model     [16]f32
	light_mvp [16]f32
}

@[typedef]
pub struct C.fs_params_t {
pub mut:
	camera_pos  [3]f32
	_pad12      [4]u8
	base_color  [4]f32
	material    [4]f32
	ambient     [3]f32
	_pad60      [4]u8
	emissive    [3]f32
	num_lights  int
	light_dir   [4][4]f32
	light_color [4][4]f32
}

const pbr_stride = int(sizeof(f32) * 8)
const max_lights = 4

// render_scene_pbr renders a scene with PBR. (call inside a gfx pass)
pub fn render_scene_pbr(s &scene.Scene, aspect f32, ready bool) {
	pbr_pass(s, aspect, ready, gfx.Image{}, maths.identity(), false)
}

// render_scene_pbr_with_shadow renders a PBR pass sampling the directional
// shadow map produced by rasmara.shadows. Call it inside the main render pass
// (run shadows.render_shadow_map before begin_pass: it owns its own pass).
pub fn render_scene_pbr_with_shadow(sm &shadows.ShadowMap, s &scene.Scene, aspect f32, ready bool) {
	pbr_pass(s, aspect, ready, sm.color_target, sm.light_space, true)
}

fn pbr_pass(s &scene.Scene, aspect f32, ready bool, shadow_img gfx.Image, light_mvp maths.Mat4, use_shadow bool) {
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
	// mesh indices are u32 (4 bytes each)
	pd.index_type = .uint32
	pd.label = c'pbr'
	pipeline := gfx.make_pipeline(&pd)
	gfx.apply_pipeline(pipeline)

	// default 1x1 textures: white (albedo/metal/rough) + flat normal
	white_img := make_pbr_default_image([u8(255), 255, 255, 255]!)
	flat_img := make_pbr_default_image([u8(128), 128, 255, 255]!)
	mut smp_desc := gfx.SamplerDesc{}
	unsafe { vmemset(&smp_desc, 0, int(sizeof(smp_desc))) }
	pbr_smp := gfx.make_sampler(&smp_desc)

	cam := s.camera
	view := cam.view_matrix()
	proj := cam.proj_matrix(aspect)
	mvp_base := proj.mul(view)

	// gather lights (directional, up to max_lights)
	num_lights := if s.lights.len < max_lights { s.lights.len } else { max_lights }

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
		// texture slots: 0=shadow (depth in R), 1=albedo, 2=metal, 3=rough, 4=normal
		bind.fs.images[0] = if use_shadow { shadow_img } else { white_img }
		bind.fs.images[1] = white_img
		bind.fs.images[2] = white_img
		bind.fs.images[3] = white_img
		bind.fs.images[4] = flat_img
		for i in 0 .. 5 {
			bind.fs.samplers[i] = pbr_smp
		}

		// vs_params
		mut vs := C.vs_params_t{}
		copy16(mut vs.mvp, mvp)
		copy16(mut vs.model, model_m)
		copy16(mut vs.light_mvp, light_mvp)
		gfx.apply_uniforms(.vs, 0, gfx.Range{ ptr: &vs, size: uint(sizeof(vs)) })

		// fs_params
		mut fs := C.fs_params_t{}
		fs.camera_pos[0] = cam.position.x
		fs.camera_pos[1] = cam.position.y
		fs.camera_pos[2] = cam.position.z
		mat := m.material
		// material texture slots store sokol image ids (0 = default texture)
		if mat.albedo_tex != 0 {
			bind.fs.images[1] = gfx.Image{ id: u32(mat.albedo_tex) }
		}
		if mat.metallic_tex != 0 {
			bind.fs.images[2] = gfx.Image{ id: u32(mat.metallic_tex) }
		}
		if mat.roughness_tex != 0 {
			bind.fs.images[3] = gfx.Image{ id: u32(mat.roughness_tex) }
		}
		if mat.normal_tex != 0 {
			bind.fs.images[4] = gfx.Image{ id: u32(mat.normal_tex) }
		}
		fs.base_color[0] = f32(mat.albedo.r) / 255.0
		fs.base_color[1] = f32(mat.albedo.g) / 255.0
		fs.base_color[2] = f32(mat.albedo.b) / 255.0
		fs.base_color[3] = f32(mat.albedo.a) / 255.0
		fs.material[0] = mat.metallic
		fs.material[1] = mat.roughness
		fs.material[2] = mat.ao
		fs.material[3] = if use_shadow { f32(1) } else { f32(0) } // shadow map on/off
		fs.ambient[0] = 0.03
		fs.ambient[1] = 0.03
		fs.ambient[2] = 0.03
		fs.emissive[0] = f32(mat.emissive.r) / 255.0
		fs.emissive[1] = f32(mat.emissive.g) / 255.0
		fs.emissive[2] = f32(mat.emissive.b) / 255.0
		fs.num_lights = num_lights
		for i in 0 .. num_lights {
			l := s.lights[i]
			fs.light_dir[i][0] = l.direction.x
			fs.light_dir[i][1] = l.direction.y
			fs.light_dir[i][2] = l.direction.z
			fs.light_dir[i][3] = 0.0
			fs.light_color[i][0] = f32(l.color.r) / 255.0
			fs.light_color[i][1] = f32(l.color.g) / 255.0
			fs.light_color[i][2] = f32(l.color.b) / 255.0
			fs.light_color[i][3] = l.intensity
		}
		// default light if none
		if num_lights == 0 {
			fs.num_lights = 1
			fs.light_dir[0][0] = 0
			fs.light_dir[0][1] = -1
			fs.light_dir[0][2] = -1
			fs.light_color[0][0] = 1
			fs.light_color[0][1] = 1
			fs.light_color[0][2] = 1
			fs.light_color[0][3] = 1
		}
		gfx.apply_uniforms(.fs, 0, gfx.Range{ ptr: &fs, size: uint(sizeof(fs)) })

		gfx.apply_bindings(&bind)
		gfx.draw(0, m.mesh.indices.len, 1)

		gfx.destroy_buffer(vbuf)
		gfx.destroy_buffer(ibuf)
	}

	// sokol pools are finite: leaking one shader/pipeline/image per frame
	// exhausts them after a few dozen frames (then apply_uniforms asserts)
	gfx.destroy_image(white_img)
	gfx.destroy_image(flat_img)
	gfx.destroy_sampler(pbr_smp)
	gfx.destroy_pipeline(pipeline)
	gfx.destroy_shader(shader)
}

fn copy16(mut dst [16]f32, src maths.Mat4) {
	for i in 0 .. 16 {
		dst[i] = src.m[i]
	}
}

fn make_pbr_default_image(px [4]u8) gfx.Image {
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.width = 1
	desc.height = 1
	desc.pixel_format = .rgba8
	desc.data.subimage[0][0] = gfx.Range{ ptr: unsafe { &px[0] }, size: 4 }
	return gfx.make_image(&desc)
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
	bd.type = .vertexbuffer
	bd.size = uint(data.len * 4)
	bd.data = gfx.Range{ ptr: data.data, size: uint(data.len * 4) }
	return gfx.make_buffer(&bd)
}

fn make_index_buffer(m &mesh.Mesh) gfx.Buffer {
	mut bd := gfx.BufferDesc{}
	unsafe { vmemset(&bd, 0, int(sizeof(bd))) }
	bd.type = .indexbuffer
	bd.size = uint(m.indices.len * 4)
	bd.data = gfx.Range{ ptr: m.indices.data, size: uint(m.indices.len * 4) }
	return gfx.make_buffer(&bd)
}
