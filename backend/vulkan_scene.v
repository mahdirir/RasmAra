// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend native Vulkan scene renderer. It takes a rasmara.scene.Scene,
// uploads every model's vertices and indices, builds a graphics pipeline with
// a per-model MVP push constant, draws into an offscreen RGBA8 image and copies
// the pixels back to a []u8. Native execution is opt-in with:
//   -d vulkan_native -cflags "-D RASMARA_VK_NATIVE -I<SDK>/Include -L<SDK>/Lib -lvulkan-1"
//
// SPIR-V comes from scene.vert.spv / scene.frag.spv in RASMARA_VK_SPIRV_DIR
// (default: <module>/examples/scene_spirv). Use vulkan_render_scene_with_spv
// to pass the directory explicitly. Verify with: v run tools/verify_vulkan_scene.v
module backend

import math
import os
import rasmara.maths
import rasmara.scene

const vk_scene_not_linked_msg = 'native Vulkan scene renderer not linked: build with -d vulkan_native and -cflags "-D RASMARA_VK_NATIVE -I<SDK>/Include -L<SDK>/Lib -lvulkan-1"'

const vk_scene_vert_name = 'scene.vert.spv'

const vk_scene_frag_name = 'scene.frag.spv'

$if vulkan_native ? {
	#include "@VMODROOT/backend/vulkan_scene_shim.h"

	fn C.rasmara_vk_render_scene(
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
}

// SceneGeometry is the flattened GPU-side form of all visible scene models.
// ranges holds (first_index, index_count) pairs and mvps holds 16 floats each.
struct SceneGeometry {
mut:
	vertices   []f32
	indices    []u32
	mvps       []f32
	ranges     []u32
	draw_count int
}

// vk_scene_status_message turns a shim status code into a short explanation.
fn vk_scene_status_message(status int) string {
	return match status {
		1 { 'invalid arguments or draw ranges' }
		2 { 'a Vulkan call failed' }
		3 { 'no Vulkan device is available' }
		4 { 'no graphics queue is available' }
		5 { 'no compatible Vulkan memory type' }
		6 { 'shader module creation failed' }
		else { 'unknown error ${status}' }
	}
}

// vk_scene_default_spv_dir resolves the SPIR-V directory from the environment,
// falling back to a conventional directory inside the module.
fn vk_scene_default_spv_dir() string {
	dir := os.getenv('RASMARA_VK_SPIRV_DIR')
	if dir != '' {
		return dir
	}
	return os.join_path(@VMODROOT, 'examples', 'scene_spirv')
}

// vk_scene_load_spv reads a SPIR-V file and converts its little-endian word
// stream into u32 words suitable for VkShaderModuleCreateInfo.
fn vk_scene_load_spv(path string) ![]u32 {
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

// vk_scene_look_at builds a column-major view matrix. maths.look_at stores its
// translation in the last element of each column, which is incompatible with
// maths.Mat4.mul's column-major multiplication, so the scene renderer builds
// camera matrices itself instead of reusing that helper.
fn vk_scene_look_at(eye maths.Vec3, center maths.Vec3, up maths.Vec3) maths.Mat4 {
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

// vk_scene_projection builds the column-major projection matrix for a camera.
fn vk_scene_projection(cam &scene.Camera3D, aspect f32) maths.Mat4 {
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

// vk_scene_node_transform builds T * R * S in column-major order from a node's
// Euler degrees and scale, avoiding the same translation-layout mismatch.
fn vk_scene_node_transform(n &scene.Node) maths.Mat4 {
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
	// R = Rz * Ry * Rx, written directly into column-major basis columns.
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

// vk_scene_world_transform accumulates a node's parent chain into one matrix.
fn vk_scene_world_transform(n &scene.Node) maths.Mat4 {
	mut result := vk_scene_node_transform(n)
	mut parent := n.parent
	for !isnil(parent) {
		result = vk_scene_node_transform(parent).mul(result)
		parent = parent.parent
	}
	return result
}

// vk_scene_collect flattens all models into one vertex/index buffer and records
// one per-model MVP (projection * view * world) plus its index range.
fn vk_scene_collect(scn &scene.Scene, aspect f32) SceneGeometry {
	mut g := SceneGeometry{}
	view := vk_scene_look_at(scn.camera.position, scn.camera.target, scn.camera.up)
	proj := vk_scene_projection(&scn.camera, aspect)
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
			mvp = view_proj.mul(vk_scene_world_transform(m.node))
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

// vulkan_render_scene renders scn into a width x height RGBA8 image and returns
// width*height*4 bytes in row-major RGBA order. The SPIR-V directory is read
// from RASMARA_VK_SPIRV_DIR, or defaults to <module>/examples/scene_spirv.
// In default builds it returns a "not linked" error instead of touching the GPU.
pub fn vulkan_render_scene(scn &scene.Scene, width int, height int) ![]u8 {
	return vulkan_render_scene_with_spv(scn, width, height, vk_scene_default_spv_dir())
}

// vulkan_render_scene_with_spv is vulkan_render_scene with an explicit SPIR-V
// directory containing scene.vert.spv and scene.frag.spv. It is the preferred
// entry point for verification tools that compile shaders into a temp folder.
// In default builds it returns a "not linked" error.
pub fn vulkan_render_scene_with_spv(scn &scene.Scene, width int, height int, spv_dir string) ![]u8 {
	$if vulkan_native ? {
		if width <= 0 || height <= 0 {
			return error('vulkan_render_scene: dimensions must be positive (got ${width}x${height})')
		}
		vert := vk_scene_load_spv(os.join_path(spv_dir, vk_scene_vert_name)) or {
			return error('vulkan_render_scene: ${err.msg()}')
		}
		frag := vk_scene_load_spv(os.join_path(spv_dir, vk_scene_frag_name)) or {
			return error('vulkan_render_scene: ${err.msg()}')
		}
		g := vk_scene_collect(scn, f32(width) / f32(height))
		mut pixels := []u8{len: width * height * 4, init: 0}
		status := C.rasmara_vk_render_scene(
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
			return error('vulkan_render_scene: ${vk_scene_status_message(status)} (status ${status})')
		}
		return pixels
	} $else {
		_ = scn
		_ = width
		_ = height
		_ = spv_dir
		return error(vk_scene_not_linked_msg)
	}
}
