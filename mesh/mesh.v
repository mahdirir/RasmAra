// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.mesh provides Mesh types and generators (ported from gg-3d).
module mesh

import rasmara.maths

// Vec3 alias for ergonomics.
pub type Vec3 = maths.Vec3

pub struct Mesh {
pub mut:
	vertices []maths.Vec3
	normals  []maths.Vec3
	uvs      []f32
	indices  []u32
}

// gen_mesh_cube creates an indexed cube with per-face normals and UVs.
pub fn gen_mesh_cube(size maths.Vec3) Mesh {
	hx := size.x / 2.0
	hy := size.y / 2.0
	hz := size.z / 2.0
	corners := [
		maths.Vec3{-hx, -hy, hz},
		maths.Vec3{hx, -hy, hz},
		maths.Vec3{hx, hy, hz},
		maths.Vec3{-hx, hy, hz},
		maths.Vec3{-hx, -hy, -hz},
		maths.Vec3{hx, -hy, -hz},
		maths.Vec3{hx, hy, -hz},
		maths.Vec3{-hx, hy, -hz},
	]
	face_indices := [
		[0, 1, 2, 3],
		[5, 4, 7, 6],
		[3, 2, 6, 7],
		[4, 5, 1, 0],
		[1, 5, 6, 2],
		[4, 0, 3, 7],
	]
	face_normals := [
		maths.Vec3{0, 0, 1},
		maths.Vec3{0, 0, -1},
		maths.Vec3{0, 1, 0},
		maths.Vec3{0, -1, 0},
		maths.Vec3{1, 0, 0},
		maths.Vec3{-1, 0, 0},
	]
	face_uvs := [f32(0), 0, 1, 0, 1, 1, 0, 1]
	mut vertices := []maths.Vec3{}
	mut normals := []maths.Vec3{}
	mut uvs := []f32{}
	mut indices := []u32{}
	for f in 0 .. 6 {
		base := u32(f * 4)
		n := face_normals[f]
		for k in 0 .. 4 {
			ci := face_indices[f][k]
			vertices << corners[ci]
			normals << n
			uvs << face_uvs[k * 2]
			uvs << face_uvs[k * 2 + 1]
		}
		indices << base
		indices << base + 1
		indices << base + 2
		indices << base
		indices << base + 2
		indices << base + 3
	}
	return Mesh{ vertices: vertices, normals: normals, uvs: uvs, indices: indices }
}
