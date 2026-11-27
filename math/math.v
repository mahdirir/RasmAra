// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.math provides vector, matrix, quaternion and transform helpers.
// It reuses vlib/math.vec for generic vectors and adds Mat4/Quat/transform.
module math

// Vec3 is a 3-component vector (f32), used throughout RasmAra.
pub struct Vec3 {
pub mut:
	x f32
	y f32
	z f32
}

// Vec2 is a 2-component vector (f32).
pub struct Vec2 {
pub mut:
	x f32
	y f32
}

// Vec4 is a 4-component vector (f32).
pub struct Vec4 {
pub mut:
	x f32
	y f32
	z f32
	w f32
}

// Mat4 is a 4x4 matrix (column-major), used for transforms and projection.
pub struct Mat4 {
pub mut:
	m [16]f32
}

// identity returns the identity matrix.
pub fn identity() Mat4 {
	mut r := Mat4{}
	r.m[0] = 1
	r.m[5] = 1
	r.m[10] = 1
	r.m[15] = 1
	return r
}
