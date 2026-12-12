// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.maths provides vector, matrix and transform helpers.
// Named 'maths' (not 'math') to avoid shadowing V's stdlib math module,
// which this module reuses.
module maths

import math

// Vec2 is a 2-component vector (f32).
pub struct Vec2 {
pub mut:
	x f32
	y f32
}

// Vec3 is a 3-component vector (f32).
pub struct Vec3 {
pub mut:
	x f32
	y f32
	z f32
}

// Vec4 is a 4-component vector (f32).
pub struct Vec4 {
pub mut:
	x f32
	y f32
	z f32
	w f32
}

// --- Vec3 helpers ---

// + adds two vectors componentwise.
pub fn (a Vec3) + (b Vec3) Vec3 {
	return Vec3{a.x + b.x, a.y + b.y, a.z + b.z}
}

// - subtracts b from a.
pub fn (a Vec3) - (b Vec3) Vec3 {
	return Vec3{a.x - b.x, a.y - b.y, a.z - b.z}
}

// scale scales the vector by a scalar.
pub fn (a Vec3) scale(s f32) Vec3 {
	return Vec3{a.x * s, a.y * s, a.z * s}
}

// dot returns the dot product with b.
pub fn (a Vec3) dot(b Vec3) f32 {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

// cross returns the cross product with b.
pub fn (a Vec3) cross(b Vec3) Vec3 {
	return Vec3{
		x: a.y * b.z - a.z * b.y
		y: a.z * b.x - a.x * b.z
		z: a.x * b.y - a.y * b.x
	}
}

// normalized returns a unit-length copy of the vector.
pub fn (a Vec3) normalized() Vec3 {
	len := math.sqrtf(a.x * a.x + a.y * a.y + a.z * a.z)
	if len == 0 {
		return Vec3{}
	}
	return a.scale(1.0 / len)
}

// Mat4 is a 4x4 matrix (column-major) stored as a flat array.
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

// perspective builds a perspective projection matrix.
pub fn perspective(fov f32, aspect f32, near f32, far f32) Mat4 {
	ctan := 1.0 / f32(math.tan(f64(fov * (math.pi / 360.0))))
	mut r := Mat4{}
	r.m[0] = ctan / aspect
	r.m[5] = ctan
	r.m[10] = (near + far) / (near - far)
	r.m[11] = -1.0
	r.m[14] = (2.0 * near * far) / (near - far)
	return r
}

// ortho builds an orthographic projection matrix (OpenGL clip space, matching
// perspective). Column-major: translation lives in the fourth column.
pub fn ortho(left f32, right f32, bottom f32, top f32, near f32, far f32) Mat4 {
	rml := right - left
	tmb := top - bottom
	fmn := far - near
	mut r := Mat4{}
	if rml != 0 {
		r.m[0] = 2.0 / rml
		r.m[12] = -(right + left) / rml
	}
	if tmb != 0 {
		r.m[5] = 2.0 / tmb
		r.m[13] = -(top + bottom) / tmb
	}
	if fmn != 0 {
		r.m[10] = -2.0 / fmn
		r.m[14] = -(far + near) / fmn
	}
	r.m[15] = 1.0
	return r
}

// look_at builds a view matrix.
pub fn look_at(eye Vec3, center Vec3, up Vec3) Mat4 {
	f := (center - eye).normalized()
	mut s := f.cross(up)
	slen := math.sqrtf(s.x * s.x + s.y * s.y + s.z * s.z)
	if slen == 0 {
		s = Vec3{1, 0, 0}
	} else {
		s = s.scale(1.0 / slen)
	}
	u := s.cross(f)
	mut r := identity()
	r.m[0] = s.x
	r.m[1] = u.x
	r.m[2] = -f.x
	r.m[4] = s.y
	r.m[5] = u.y
	r.m[6] = -f.y
	r.m[8] = s.z
	r.m[9] = u.z
	r.m[10] = -f.z
	// Translation belongs to the fourth column of a column-major view matrix;
	// m[3]/m[7]/m[11] would be the bottom row.
	r.m[12] = -s.dot(eye)
	r.m[13] = -u.dot(eye)
	r.m[14] = f.dot(eye)
	return r
}

// mul multiplies two matrices (a * b).
pub fn (a Mat4) mul(b Mat4) Mat4 {
	mut r := Mat4{}
	for col in 0 .. 4 {
		for row in 0 .. 4 {
			mut sum := f32(0)
			for k in 0 .. 4 {
				sum += a.m[k * 4 + row] * b.m[col * 4 + k]
			}
			r.m[col * 4 + row] = sum
		}
	}
	return r
}

// to_slice returns the matrix as a 16-element slice.
pub fn (m Mat4) to_slice() []f32 {
	mut s := []f32{len: 16}
	for i in 0 .. 16 {
		s[i] = m.m[i]
	}
	return s
}
