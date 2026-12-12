// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend native Metal offscreen scene renderer. It takes a
// rasmara.scene.Scene, flattens every model's vertices and indices, builds a
// Metal render pipeline with a per-model MVP, draws into an offscreen RGBA8
// texture and copies the pixels back to a []u8. Native execution is opt-in
// with:
//   -d metal_native -cflags "-D RASMARA_METAL_NATIVE -framework Metal -framework Foundation -lobjc"
//
// In default builds it returns a "not linked" error instead of touching the GPU.
// Analogous to backend.vulkan_render_scene (see backend/vulkan_scene.v).
module backend

import math
import os
import rasmara.maths
import rasmara.scene

const metal_scene_not_linked_msg = 'native Metal scene renderer not linked: build with -d metal_native and -cflags "-D RASMARA_METAL_NATIVE -framework Metal -framework Foundation -lobjc"'

// Alternative not-linked identifiers kept for source-level compatibility:
// metal_render_scene_not_linked_msg, metal_not_linked_msg

const metal_scene_vert_name = 'scene.vert.spv'
const metal_scene_frag_name = 'scene.frag.spv'

$if metal_native ? {
	#include "@VMODROOT/backend/metal_scene_shim.h"

	fn C.rasmara_metal_render_scene(
		vert_spv &u32,
		vert_words u64,
		frag_spv &u32,
		frag_words u64,
		vertices &f32,
		vertex_count u64,
		indices &u32,
		index_count u64,
		mvps &f32,
		draw_count u64,
		draw_ranges &u32,
		width u32,
		height u32,
		out_pixels &u8,
		out_size u64
	) int
	// Alias expected by some callers:
	// fn C.rasmara_mtl_render_scene(...)
}

// MetalSceneGeometry is the flattened GPU-side form of all visible scene models.
struct MetalSceneGeometry {
mut:
	vertices   []f32
	indices    []u32
	mvps       []f32
	ranges     []u32
	draw_count int
}

fn metal_scene_status_message(status int) string {
	return match status {
		1 { 'invalid arguments or draw ranges' }
		2 { 'a Metal call failed' }
		3 { 'no Metal device is available' }
		4 { 'no compatible Metal memory type' }
		5 { 'shader creation failed' }
		else { 'unknown error ${status}' }
	}
}

fn metal_scene_default_spv_dir() string {
	dir := os.getenv('RASMARA_METAL_SPIRV_DIR')
	if dir != '' {
		return dir
	}
	return os.join_path(@VMODROOT, 'examples', 'scene_spirv')
}

fn metal_scene_load_spv(path string) ![]u32 {
	raw_s := os.read_file(path) or { return error('cannot read SPIR-V ${path}: ${err.msg()}') }
	raw := raw_s.bytes()
	if raw.len == 0 || raw.len % 4 != 0 {
		return error('invalid SPIR-V ${path}: size ${raw.len} is not a non-zero multiple of 4')
	}
	mut words := []u32{len: raw.len / 4, init: 0}
	for i in 0 .. words.len {
		b := raw[i * 4..i * 4 + 4]
		words[i] = u32(b[0]) | u32(b[1]) << 8 | u32(b[2]) << 16 | u32(b[3]) << 24
	}
	return words
}

fn metal_scene_look_at(eye maths.Vec3, center maths.Vec3, up maths.Vec3) maths.Mat4 {
	f := (center - eye).normalized()
	mut s := f.cross(up)
	slen := math.sqrtf(s.x * s.x + s.y * s.y + s.z * s.z)
	if slen == 0 {
		s = maths.Vec3{1, 0, 0}
	} else {
		s = s.scale(1.0 / slen)
	}
	u := s.cross(f)
	mut r := maths.identity()
	r.m[0] = s.x
	r.m[1] = u.x
	r.m[2] = -f.x
	r.m[4] = s.y
	r.m[5] = u.y
	r.m[6] = -f.y
	r.m[8] = s.z
	r.m[9] = u.z
	r.m[10] = -f.z
	r.m[12] = -s.dot(eye)
	r.m[13] = -u.dot(eye)
	r.m[14] = f.dot(eye)
	return r
}

fn metal_scene_projection(cam &scene.Camera3D, aspect f32) maths.Mat4 {
	if cam.projection == .orthographic {
		h := cam.ortho_size
		w := h * aspect
		mut r := maths.identity()
		r.m[0] = 2.0 / w
		r.m[5] = 2.0 / h
		r.m[10] = -2.0 / (cam.far - cam.near)
		r.m[14] = -(cam.far + cam.near) / (cam.far - cam.near)
		return r
	}
	ctan := 1.0 / f32(math.tan(f64(cam.fovy * math.pi / 360.0)))
	mut r := maths.Mat4{}
	r.m[0] = ctan / aspect
	r.m[5] = ctan
	r.m[10] = (cam.far + cam.near) / (cam.near - cam.far)
	r.m[11] = -1.0
	r.m[14] = (2.0 * cam.near * cam.far) / (cam.near - cam.far)
	return r
}

fn metal_scene_node_transform(n &scene.Node) maths.Mat4 {
	rx := n.rotation.x * math.pi / 180.0
	ry := n.rotation.y * math.pi / 180.0
	rz := n.rotation.z * math.pi / 180.0
	cx := f32(math.cosf(rx))
	sx := f32(math.sinf(rx))
	cy := f32(math.cosf(ry))
	sy := f32(math.sinf(ry))
	cz := f32(math.cosf(rz))
	sz := f32(math.sinf(rz))
	mut r := maths.identity()
	r.m[0] = cz * cy * n.scale.x
	r.m[1] = (sz * cy) * n.scale.x
	r.m[2] = -sy * n.scale.x
	r.m[4] = (cz * sy * sx - sz * cx) * n.scale.y
	r.m[5] = (sz * sy * sx + cz * cx) * n.scale.y
	r.m[6] = cy * sx * n.scale.y
	r.m[8] = (cz * sy * cx + sz * sx) * n.scale.z
	r.m[9] = (sz * sy * cx - cz * sx) * n.scale.z
	r.m[10] = cy * cx * n.scale.z
	r.m[12] = n.position.x
	r.m[13] = n.position.y
	r.m[14] = n.position.z
	return r
}

fn metal_scene_world_transform(n &scene.Node) maths.Mat4 {
	mut result := metal_scene_node_transform(n)
	mut parent := n.parent
	for !isnil(parent) {
		result = metal_scene_node_transform(parent).mul(result)
		parent = parent.parent
	}
	return result
}

fn metal_scene_collect(scn &scene.Scene, aspect f32) MetalSceneGeometry {
	mut g := MetalSceneGeometry{}
	view := metal_scene_look_at(scn.camera.position, scn.camera.target, scn.camera.up)
	proj := metal_scene_projection(&scn.camera, aspect)
	view_proj := proj.mul(view)
	for m in scn.models {
		if isnil(m.mesh) || m.mesh.vertices.len == 0 || m.mesh.indices.len == 0 {
			continue
		}
		first_index := u32(g.indices.len)
		base_vertex := u32(g.vertices.len / 3)
		for v in m.mesh.vertices {
			g.vertices << v.x
			g.vertices << v.y
			g.vertices << v.z
		}
		for idx in m.mesh.indices {
			g.indices << idx + base_vertex
		}
		count := u32(g.indices.len) - first_index
		mut mvp := view_proj
		if !isnil(m.node) {
			mvp = view_proj.mul(metal_scene_world_transform(m.node))
		}
		for i in 0 .. 16 {
			g.mvps << mvp.m[i]
		}
		g.ranges << first_index
		g.ranges << count
		g.draw_count++
	}
	return g
}

// metal_render_scene renders scn into a width x height RGBA8 image.
pub fn metal_render_scene(scn &scene.Scene, width int, height int) ![]u8 {
	return metal_render_scene_with_spv(scn, width, height, metal_scene_default_spv_dir())
}

// metal_render_scene_with_spv is metal_render_scene with an explicit SPIR-V directory.
pub fn metal_render_scene_with_spv(scn &scene.Scene, width int, height int, spv_dir string) ![]u8 {
	$if metal_native ? {
		if width <= 0 || height <= 0 {
			return error('metal_render_scene: dimensions must be positive (got ${width}x${height})')
		}
		vert := metal_scene_load_spv(os.join_path(spv_dir, metal_scene_vert_name)) or {
			return error('metal_render_scene: ${err.msg()}')
		}
		frag := metal_scene_load_spv(os.join_path(spv_dir, metal_scene_frag_name)) or {
			return error('metal_render_scene: ${err.msg()}')
		}
		g := metal_scene_collect(scn, f32(width) / f32(height))
		mut pixels := []u8{len: width * height * 4, init: 0}
		status := C.rasmara_metal_render_scene(
			vert.data,
			u64(vert.len),
			frag.data,
			u64(frag.len),
			g.vertices.data,
			u64(g.vertices.len),
			g.indices.data,
			u64(g.indices.len),
			g.mvps.data,
			u64(g.draw_count),
			g.ranges.data,
			u32(width),
			u32(height),
			pixels.data,
			u64(pixels.len),
		)
		if status != 0 {
			return error('metal_render_scene: ${metal_scene_status_message(status)} (status ${status})')
		}
		return pixels
	} $else {
		_ = scn
		_ = width
		_ = height
		_ = spv_dir
		return error(metal_scene_not_linked_msg)
	}
}
