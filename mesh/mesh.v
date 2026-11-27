// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.mesh provides Mesh types and generators (ported from gg-3d).
module mesh

import rasmara.math
import rasmara.core

// Vec3 alias for ergonomics (reuses math.vec in full impl).
pub type Vec3 = math.Vec3

pub struct Mesh {
pub mut:
	vertices []math.Vec3
	normals  []math.Vec3
	uvs      []f32
	indices  []u32
}

// gen_mesh_cube creates an indexed cube. (ported from gg-3d; full impl in P3)
pub fn gen_mesh_cube(size math.Vec3) Mesh {
	return Mesh{}
}
