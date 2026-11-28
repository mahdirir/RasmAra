// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.shadows provides directional shadow-map generation (depth pass).
module shadows

import sokol.gfx
import rasmara.mesh
import rasmara.maths
import rasmara.scene

#include "@VMODROOT/shader/glsl/shadow_depth.h"

fn C.shadow_depth_shader_desc(gfx.Backend) &gfx.ShaderDesc

// ShadowMap holds a depth render target, a filterable depth-in-R color target
// that shaders sample, and the light-space matrix.
pub struct ShadowMap {
pub mut:
	target       gfx.Image
	color_target gfx.Image
	sampler      gfx.Sampler
	light_space  maths.Mat4
	width        int = 1024
	height       int = 1024
}

// light_space_matrix builds an orthographic light-space matrix for a directional light.
pub fn light_space_matrix(light_dir maths.Vec3, center maths.Vec3, scene_radius f32) maths.Mat4 {
	dir := light_dir.normalized()
	eye := center - dir.scale(scene_radius * 2.0)
	view := maths.look_at(eye, center, maths.Vec3{0, 1, 0})
	proj := maths.ortho(-scene_radius, scene_radius, -scene_radius, scene_radius, 0.1, scene_radius * 4.0)
	return proj.mul(view)
}

// create_shadow_map allocates a depth shadow-map render target.
pub fn create_shadow_map(width int, height int) ShadowMap {
	mut tex_desc := gfx.ImageDesc{}
	unsafe { vmemset(&tex_desc, 0, int(sizeof(tex_desc))) }
	tex_desc.width = width
	tex_desc.height = height
	tex_desc.render_target = true
	tex_desc.pixel_format = .depth
	tex_desc.label = c'shadow-map'
	tex := gfx.make_image(&tex_desc)

	// depth textures need a comparison sampler on some backends; store
	// gl_FragCoord.z in a regular RGBA8 target so pbr can sample it freely
	mut color_desc := gfx.ImageDesc{}
	unsafe { vmemset(&color_desc, 0, int(sizeof(color_desc))) }
	color_desc.width = width
	color_desc.height = height
	color_desc.render_target = true
	color_desc.pixel_format = .rgba8
	color_desc.label = c'shadow-map-depth-color'
	color_img := gfx.make_image(&color_desc)

	mut samp_desc := gfx.SamplerDesc{}
	unsafe { vmemset(&samp_desc, 0, int(sizeof(samp_desc))) }
	samp_desc.min_filter = .linear
	samp_desc.mag_filter = .linear
	samp_desc.wrap_u = .clamp_to_edge
	samp_desc.wrap_v = .clamp_to_edge
	samp := gfx.make_sampler(&samp_desc)

	return ShadowMap{
		target:       tex
		color_target: color_img
		sampler:      samp
		width:        width
		height:       height
	}
}

// render_shadow_map renders scene depth from the light into sm.target.
pub fn render_shadow_map(mut sm ShadowMap, s &scene.Scene, light_index int, ready bool) {
	if !ready {
		return
	}
	light := if s.lights.len > light_index {
		s.lights[light_index]
	} else {
		scene.Light{ direction: maths.Vec3{0, -1, -1} }
	}
	center := if !isnil(s.root) { s.root.position } else { maths.Vec3{} }
	sm.light_space = light_space_matrix(light.direction, center, 10.0)

	shader := gfx.make_shader(voidptr(C.shadow_depth_shader_desc(gfx.query_backend())))
	mut pd := gfx.PipelineDesc{}
	unsafe { vmemset(&pd, 0, int(sizeof(pd))) }
	pd.shader = shader
	pd.layout.attrs[0].format = .float3
	pd.layout.buffers[0].stride = int(sizeof(f32) * 3)
	// mesh indices are u32 (4 bytes each)
	pd.index_type = .uint32
	pd.depth.write_enabled = true
	pd.depth.compare = .less_equal
	pd.depth.pixel_format = .depth
	pd.colors[0].pixel_format = .rgba8
	pd.label = c'shadow-depth'
	pipeline := gfx.make_pipeline(&pd)

	mut att_desc := gfx.AttachmentsDesc{}
	unsafe { vmemset(&att_desc, 0, int(sizeof(att_desc))) }
	att_desc.colors[0].image = sm.color_target
	att_desc.depth_stencil.image = sm.target
	attachments := gfx.make_attachments(&att_desc)

	// white = far depth in the color shadow map, so outside geometry is lit
	mut pass_action := gfx.create_clear_pass_action(1.0, 1.0, 1.0, 1.0)
	pass_action.depth.clear_value = 1.0

	pass := gfx.Pass{ action: pass_action, attachments: attachments }
	gfx.begin_pass(&pass)
	gfx.apply_pipeline(pipeline)

	for m in s.models {
		if isnil(m.mesh) {
			continue
		}
		model_m := if !isnil(m.node) { m.node.world_transform() } else { maths.identity() }
		mvp := sm.light_space.mul(model_m)

		vbuf := make_shadow_buffer(m.mesh)
		ibuf := make_shadow_index(m.mesh)
		mut bind := gfx.Bindings{}
		unsafe { vmemset(&bind, 0, int(sizeof(bind))) }
		bind.vertex_buffers[0] = vbuf
		bind.index_buffer = ibuf

		mut vs := gfx.Range{}
		mut light_mvp := [16]f32{}
		for i in 0 .. 16 { light_mvp[i] = mvp.m[i] }
		vs = gfx.Range{ ptr: unsafe { &light_mvp[0] }, size: uint(16 * 4) }
		gfx.apply_uniforms(.vs, 0, vs)

		gfx.apply_bindings(&bind)
		gfx.draw(0, m.mesh.indices.len, 1)
		gfx.destroy_buffer(vbuf)
		gfx.destroy_buffer(ibuf)
	}
	gfx.end_pass()

	// attachments/shader/pipeline pools are finite: release them every frame
	// instead of leaking one of each per shadow pass
	gfx.destroy_attachments(attachments)
	gfx.destroy_pipeline(pipeline)
	gfx.destroy_shader(shader)
}

fn make_shadow_buffer(m &mesh.Mesh) gfx.Buffer {
	mut data := []f32{cap: m.vertices.len * 3}
	for v in m.vertices {
		data << v.x
		data << v.y
		data << v.z
	}
	mut bd := gfx.BufferDesc{}
	unsafe { vmemset(&bd, 0, int(sizeof(bd))) }
	bd.type = .vertexbuffer
	bd.size = uint(data.len * 4)
	bd.data = gfx.Range{ ptr: data.data, size: uint(data.len * 4) }
	return gfx.make_buffer(&bd)
}

fn make_shadow_index(m &mesh.Mesh) gfx.Buffer {
	mut bd := gfx.BufferDesc{}
	unsafe { vmemset(&bd, 0, int(sizeof(bd))) }
	bd.type = .indexbuffer
	bd.size = uint(m.indices.len * 4)
	bd.data = gfx.Range{ ptr: m.indices.data, size: uint(m.indices.len * 4) }
	return gfx.make_buffer(&bd)
}
