// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.draw2d provides an immediate-mode 2D drawing API on top of sokol's
// simple graphics layer (sgl). Call setup() once after gfx.setup().
module draw2d

import sokol.gfx
import sokol.sapp
import sokol.sgl
import rasmara.core

pub struct Draw2D {
pub mut:
	width       int        = 640
	height      int        = 480
	clear_color core.Color = core.Color{26, 26, 26, 255}
	pass_action gfx.PassAction
	in_frame    bool
}

// setup initializes sgl. Call after gfx.setup().
pub fn (mut d Draw2D) setup() {
	sgl_desc := sgl.Desc{}
	sgl.setup(&sgl_desc)
	d.pass_action = gfx.create_clear_pass_action(
		f32(d.clear_color.r) / 255.0,
		f32(d.clear_color.g) / 255.0,
		f32(d.clear_color.b) / 255.0,
		f32(d.clear_color.a) / 255.0,
	)
}

// begin starts a frame: reset sgl state and set an ortho projection.
pub fn (mut d Draw2D) begin() {
	sgl.defaults()
	sgl.matrix_mode_projection()
	sgl.ortho(0.0, f32(d.width), f32(d.height), 0.0, -1.0, 1.0)
	sgl.matrix_mode_modelview()
	d.in_frame = true
}

// clear sets the clear color for this frame.
pub fn (mut d Draw2D) clear(color core.Color) {
	d.clear_color = color
	d.pass_action = gfx.create_clear_pass_action(
		f32(color.r) / 255.0,
		f32(color.g) / 255.0,
		f32(color.b) / 255.0,
		f32(color.a) / 255.0,
	)
}

// rect draws a filled rectangle.
pub fn (d &Draw2D) rect(x f32, y f32, w f32, h f32, color core.Color) {
	sgl.c4b(color.r, color.g, color.b, color.a)
	sgl.begin_quads()
	sgl.v2f(x, y)
	sgl.v2f(x + w, y)
	sgl.v2f(x + w, y + h)
	sgl.v2f(x, y + h)
	sgl.end()
}

// rect_lines draws a hollow rectangle.
pub fn (d &Draw2D) rect_lines(x f32, y f32, w f32, h f32, thickness f32, color core.Color) {
	_ = thickness
	sgl.c4b(color.r, color.g, color.b, color.a)
	sgl.begin_line_strip()
	sgl.v2f(x, y)
	sgl.v2f(x + w, y)
	sgl.v2f(x + w, y + h)
	sgl.v2f(x, y + h)
	sgl.v2f(x, y)
	sgl.end()
}

// triangle draws a filled triangle.
pub fn (d &Draw2D) triangle(x1 f32, y1 f32, x2 f32, y2 f32, x3 f32, y3 f32, color core.Color) {
	sgl.c4b(color.r, color.g, color.b, color.a)
	sgl.begin_triangles()
	sgl.v2f(x1, y1)
	sgl.v2f(x2, y2)
	sgl.v2f(x3, y3)
	sgl.end()
}

// line draws a line segment.
pub fn (d &Draw2D) line(x1 f32, y1 f32, x2 f32, y2 f32, thickness f32, color core.Color) {
	_ = thickness
	sgl.c4b(color.r, color.g, color.b, color.a)
	sgl.begin_lines()
	sgl.v2f(x1, y1)
	sgl.v2f(x2, y2)
	sgl.end()
}

// circle draws a filled circle (approximated with triangles).
pub fn (d &Draw2D) circle(cx f32, cy f32, r f32, color core.Color) {
	sgl.c4b(color.r, color.g, color.b, color.a)
	segments := 32
	sgl.begin_triangles()
	for i in 0 .. segments {
		a0 := f32(i) * (2.0 * 3.14159265 / f32(segments))
		a1 := f32(i + 1) * (2.0 * 3.14159265 / f32(segments))
		sgl.v2f(cx, cy)
		sgl.v2f(cx + r * cosf(a0), cy + r * sinf(a0))
		sgl.v2f(cx + r * cosf(a1), cy + r * sinf(a1))
	}
	sgl.end()
}

// push_transform pushes a transform matrix (placeholder; sgl uses its own matrix stack).
pub fn (d &Draw2D) push_transform() {
	sgl.push_matrix()
}

// pop_transform pops the transform matrix.
pub fn (d &Draw2D) pop_transform() {
	sgl.pop_matrix()
}

// end submits the frame.
pub fn (mut d Draw2D) end() {
	if !d.in_frame {
		return
	}
	pass := sapp.create_default_pass(d.pass_action)
	gfx.begin_pass(&pass)
	sgl.draw()
	gfx.end_pass()
	gfx.commit()
	d.in_frame = false
}

// cosf/sinf: Taylor-series approximations (range-reduced) so draw2d does not
// depend on stdlib math (which is shadowed by rasmara.maths within this module).
fn cosf(x f32) f32 {
	mut a := x
	for a > 3.14159265 {
		a -= 6.2831853
	}
	for a < -3.14159265 {
		a += 6.2831853
	}
	aa := a * a
	return 1.0 - aa / 2.0 + aa * aa / 24.0 - aa * aa * aa / 720.0
}

fn sinf(x f32) f32 {
	mut a := x
	for a > 3.14159265 {
		a -= 6.2831853
	}
	for a < -3.14159265 {
		a += 6.2831853
	}
	aa := a * a
	return a - a * aa / 6.0 + a * aa * aa / 120.0 - a * aa * aa * aa / 5040.0
}

// texture draws a textured quad. img + smp are sokol gfx image/sampler.
pub fn (d &Draw2D) texture(img gfx.Image, smp gfx.Sampler, x f32, y f32, w f32, h f32, tint core.Color) {
	sgl.enable_texture()
	sgl.texture(img, smp)
	sgl.c4b(tint.r, tint.g, tint.b, tint.a)
	sgl.begin_quads()
	sgl.v2f_t2f(x, y, 0, 0)
	sgl.v2f_t2f(x + w, y, 1, 0)
	sgl.v2f_t2f(x + w, y + h, 1, 1)
	sgl.v2f_t2f(x, y + h, 0, 1)
	sgl.end()
	sgl.disable_texture()
}
