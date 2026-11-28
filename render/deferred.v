// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render deferred: deferred shading - a G-buffer pass (albedo+ao,
// normal+metallic, world-pos+roughness) followed by one fullscreen
// Cook-Torrance lighting pass. Shaders generated with
// `v run tools/gen_shader.v` (module prefixes gbuf_/dlight_ so both headers
// fit in V's single C translation unit).
module render

import math
import sokol.gfx
import rasmara.asset
import rasmara.maths
import rasmara.scene

#include "@VMODROOT/shader/glsl/gbuffer.h"
#include "@VMODROOT/shader/glsl/deferred_light.h"
#include "@VMODROOT/render/half.h"

fn C.rasmara_f32_to_f16(f32) u16
fn C.gbuf_gbuffer_shader_desc(gfx.Backend) &gfx.ShaderDesc
fn C.dlight_deferred_light_shader_desc(gfx.Backend) &gfx.ShaderDesc

@[typedef]
pub struct C.gbuf_gvs_params_t {
pub mut:
	mvp   [16]f32
	model [16]f32
}

@[typedef]
pub struct C.gbuf_gfs_params_t {
pub mut:
	base_color [4]f32
	material   [4]f32
}

@[typedef]
pub struct C.dlight_lfs_params_t {
pub mut:
	camera_pos  [3]f32
	_pad_12     [4]u8
	ambient     [3]f32
	num_lights  int
	light_dir   [4][4]f32
	light_color [4][4]f32
}

const deferred_lights_max = 4
const deferred_stride = int(sizeof(f32) * 8)

// DeferredRenderer owns the G-buffer targets, both pipelines and the
// fullscreen lighting pass state. Create with make_deferred/ensure, destroy
// with destroy(). Two passes per frame: render_gbuffer (owns its pass), then
// render_lights inside the caller's swapchain pass.
pub struct DeferredRenderer {
mut:
	gbuf_shader      gfx.Shader
	gbuf_pipeline    gfx.Pipeline
	gbuf_attachments gfx.Attachments
	light_shader     gfx.Shader
	light_pipeline   gfx.Pipeline
	sampler          gfx.Sampler
	albedo_img       gfx.Image
	normal_img       gfx.Image
	world_img        gfx.Image
	depth_img        gfx.Image
	env_img          gfx.Image
	w                int
	h                int
	ready            bool
}

// make_deferred allocates the G-buffer and builds both pipelines.
// Pass 0 x 0 for a not-yet-ready renderer, then call ensure each frame.
pub fn make_deferred(w int, h int) &DeferredRenderer {
	mut d := &DeferredRenderer{}
	d.ensure(w, h)
	return d
}

// ensure (re)creates the render targets when the size changes; call it each
// frame with the current swapchain size - it is a no-op when already valid.
pub fn (mut d DeferredRenderer) ensure(w int, h int) {
	if w <= 0 || h <= 0 {
		return
	}
	if d.ready && d.w == w && d.h == h {
		return
	}
	d.destroy()

	d.albedo_img = make_deferred_target(w, h, .rgba8, c'def-gbuf-albedo')
	d.normal_img = make_deferred_target(w, h, .rgba16f, c'def-gbuf-normal')
	d.world_img = make_deferred_target(w, h, .rgba16f, c'def-gbuf-world')
	d.depth_img = make_deferred_target(w, h, .depth, c'def-gbuf-depth')

	d.gbuf_shader = gfx.make_shader(voidptr(C.gbuf_gbuffer_shader_desc(gfx.query_backend())))
	d.light_shader = gfx.make_shader(voidptr(C.dlight_deferred_light_shader_desc(gfx.query_backend())))

	mut gp := gfx.PipelineDesc{}
	unsafe { vmemset(&gp, 0, int(sizeof(gp))) }
	gp.shader = d.gbuf_shader
	gp.layout.attrs[0].format = .float3
	gp.layout.attrs[1].format = .float3
	gp.layout.attrs[2].format = .float2
	gp.layout.attrs[0].offset = 0
	gp.layout.attrs[1].offset = 12
	gp.layout.attrs[2].offset = 24
	gp.layout.buffers[0].stride = deferred_stride
	// mesh indices are u32 (4 bytes each)
	gp.index_type = .uint32
	// sokol defaults color_count to 1 unless told otherwise
	gp.color_count = 3
	gp.depth.write_enabled = true
	gp.depth.compare = .less_equal
	gp.depth.pixel_format = .depth
	gp.colors[0].pixel_format = .rgba8
	gp.colors[1].pixel_format = .rgba16f
	gp.colors[2].pixel_format = .rgba16f
	gp.label = c'deferred-gbuffer'
	d.gbuf_pipeline = gfx.make_pipeline(&gp)

	mut lp := gfx.PipelineDesc{}
	unsafe { vmemset(&lp, 0, int(sizeof(lp))) }
	lp.shader = d.light_shader
	lp.index_type = .none
	lp.label = c'deferred-light'
	d.light_pipeline = gfx.make_pipeline(&lp)

	mut ad := gfx.AttachmentsDesc{}
	unsafe { vmemset(&ad, 0, int(sizeof(ad))) }
	ad.colors[0].image = d.albedo_img
	ad.colors[1].image = d.normal_img
	ad.colors[2].image = d.world_img
	ad.depth_stencil.image = d.depth_img
	d.gbuf_attachments = gfx.make_attachments(&ad)

	mut smp := gfx.SamplerDesc{}
	unsafe { vmemset(&smp, 0, int(sizeof(smp))) }
	smp.min_filter = .linear
	smp.mag_filter = .linear
	smp.wrap_u = .clamp_to_edge
	smp.wrap_v = .clamp_to_edge
	d.sampler = gfx.make_sampler(&smp)
	d.env_img = make_env_image()

	d.w = w
	d.h = h
	d.ready = true
}

// destroy releases the render targets and pipelines (no-op when not ready).
pub fn (mut d DeferredRenderer) destroy() {
	if !d.ready {
		return
	}
	gfx.destroy_attachments(d.gbuf_attachments)
	gfx.destroy_image(d.albedo_img)
	gfx.destroy_image(d.normal_img)
	gfx.destroy_image(d.world_img)
	gfx.destroy_image(d.depth_img)
	gfx.destroy_image(d.env_img)
	gfx.destroy_sampler(d.sampler)
	gfx.destroy_pipeline(d.gbuf_pipeline)
	gfx.destroy_pipeline(d.light_pipeline)
	gfx.destroy_shader(d.gbuf_shader)
	gfx.destroy_shader(d.light_shader)
	d.ready = false
	d.w = 0
	d.h = 0
}

// set_env_hdr replaces the generated IBL environment with a Radiance .hdr
// equirectangular image. Call between frames (not while a pass is active).
pub fn (mut d DeferredRenderer) set_env_hdr(path string) ! {
	if !d.ready {
		return error('deferred renderer is not ready')
	}
	hdr := asset.load_hdr(path) or { return error('deferred IBL: ${err}') }
	n := hdr.width * hdr.height
	mut data := []u16{len: n * 4}
	for i in 0 .. n {
		data[i * 4] = C.rasmara_f32_to_f16(hdr.pixels[i * 3])
		data[i * 4 + 1] = C.rasmara_f32_to_f16(hdr.pixels[i * 3 + 1])
		data[i * 4 + 2] = C.rasmara_f32_to_f16(hdr.pixels[i * 3 + 2])
		data[i * 4 + 3] = C.rasmara_f32_to_f16(1.0)
	}
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.width = hdr.width
	desc.height = hdr.height
	desc.pixel_format = .rgba16f
	desc.data.subimage[0][0] = gfx.Range{ ptr: data.data, size: uint(data.len * 2) }
	desc.label = c'deferred-env-hdr'
	new_img := gfx.make_image(&desc)
	gfx.destroy_image(d.env_img)
	d.env_img = new_img
}

// render_gbuffer renders scene geometry into the G-buffer; it begins and ends
// its own pass (call before the swapchain pass).
pub fn (mut d DeferredRenderer) render_gbuffer(s &scene.Scene, aspect f32) {
	if !d.ready {
		return
	}
	// clear all three targets: alpha = ao, so background gets ao 0 too
	mut pa := gfx.create_clear_pass_action(0.0, 0.0, 0.0, 0.0)
	pa.colors[1] = pa.colors[0]
	pa.colors[2] = pa.colors[0]
	pa.depth.load_action = .clear
	pa.depth.clear_value = 1.0

	mut pass := gfx.Pass{ action: pa, attachments: d.gbuf_attachments }
	gfx.begin_pass(&pass)
	gfx.apply_pipeline(d.gbuf_pipeline)

	cam := s.camera
	view := cam.view_matrix()
	proj := cam.proj_matrix(aspect)
	mvp_base := proj.mul(view)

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

		mut vs := C.gbuf_gvs_params_t{}
		copy16(mut vs.mvp, mvp)
		copy16(mut vs.model, model_m)
		gfx.apply_uniforms(.vs, 0, gfx.Range{ ptr: &vs, size: uint(sizeof(vs)) })

		mat := m.material
		mut fs := C.gbuf_gfs_params_t{}
		fs.base_color[0] = f32(mat.albedo.r) / 255.0
		fs.base_color[1] = f32(mat.albedo.g) / 255.0
		fs.base_color[2] = f32(mat.albedo.b) / 255.0
		fs.base_color[3] = f32(mat.albedo.a) / 255.0
		fs.material[0] = mat.metallic
		fs.material[1] = mat.roughness
		fs.material[2] = mat.ao
		fs.material[3] = 0.0
		gfx.apply_uniforms(.fs, 0, gfx.Range{ ptr: &fs, size: uint(sizeof(fs)) })

		gfx.apply_bindings(&bind)
		gfx.draw(0, m.mesh.indices.len, 1)

		gfx.destroy_buffer(vbuf)
		gfx.destroy_buffer(ibuf)
	}
	gfx.end_pass()
}

// render_lights runs the fullscreen lighting pass over the G-buffer. Call it
// inside the caller's swapchain pass (after begin_pass).
pub fn (d &DeferredRenderer) render_lights(s &scene.Scene) {
	if !d.ready {
		return
	}
	gfx.apply_pipeline(d.light_pipeline)

	mut bind := gfx.Bindings{}
	unsafe { vmemset(&bind, 0, int(sizeof(bind))) }
	bind.fs.images[0] = d.albedo_img
	bind.fs.images[1] = d.normal_img
	bind.fs.images[2] = d.world_img
	for i in 0 .. 4 {
		bind.fs.samplers[i] = d.sampler
	}
	bind.fs.images[3] = d.env_img

	cam := s.camera
	mut fs := C.dlight_lfs_params_t{}
	fs.camera_pos[0] = cam.position.x
	fs.camera_pos[1] = cam.position.y
	fs.camera_pos[2] = cam.position.z
	fs.ambient[0] = 0.03
	fs.ambient[1] = 0.03
	fs.ambient[2] = 0.03
	num_lights := if s.lights.len < deferred_lights_max {
		s.lights.len
	} else {
		deferred_lights_max
	}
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
	// fullscreen triangle from gl_VertexIndex: no vertex buffer needed
	gfx.draw(0, 3, 1)
}

// make_env_image builds a small equirectangular RGBA16F environment map: a
// sky/ground gradient plus an HDR sun spot. Generated once at startup, so IBL
// needs no external HDR asset; f32 values are converted to half floats.
fn make_env_image() gfx.Image {
	w := 128
	h := 64
	mut data := []u16{len: w * h * 4}
	ground := [f64(0.10), 0.09, 0.08]
	horizon := [f64(0.55), 0.62, 0.72]
	zenith := [f64(0.16), 0.30, 0.56]
	for y in 0 .. h {
		v := f64(y) / f64(h - 1)
		dy := math.cos(v * math.pi)
		t := (dy + 1.0) * 0.5
		for x in 0 .. w {
			u := f64(x) / f64(w - 1)
			phi := (u - 0.5) * 2.0 * math.pi
			r := math.sqrt(1.0 - dy * dy)
			dx := r * math.cos(phi)
			dz := r * math.sin(phi)
			// sun direction (0.4, 0.7, 0.2) normalized
			dot := dx * 0.4588 + dy * 0.8029 + dz * 0.2294
			sun := if dot > 0.0 { math.pow(dot, 64.0) * 6.0 } else { 0.0 }
			base := (y * w + x) * 4
			for c in 0 .. 3 {
				sky := if dy < 0.0 {
					ground[c] + (horizon[c] - ground[c]) * t
				} else {
					horizon[c] + (zenith[c] - horizon[c]) * t
				}
				data[base + c] = C.rasmara_f32_to_f16(f32(sky + sun))
			}
			data[base + 3] = C.rasmara_f32_to_f16(1.0)
		}
	}
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.width = w
	desc.height = h
	desc.pixel_format = .rgba16f
	desc.data.subimage[0][0] = gfx.Range{ ptr: data.data, size: uint(data.len * 2) }
	desc.label = c'deferred-env'
	return gfx.make_image(&desc)
}

fn make_deferred_target(w int, h int, pf gfx.PixelFormat, label &u8) gfx.Image {
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.width = w
	desc.height = h
	desc.render_target = true
	desc.pixel_format = pf
	desc.label = label
	return gfx.make_image(&desc)
}
