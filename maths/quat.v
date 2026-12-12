// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.maths quaternion rotations and TRS transforms.
module maths

import math

// Quat is a unit quaternion (x, y, z, w). The zero value is the identity
// rotation because w defaults to 1. Positive angles follow the right-hand rule.
pub struct Quat {
pub mut:
	x f32
	y f32
	z f32
	w f32 = 1.0
}

// quat_from_axis_angle builds a rotation of `angle` radians around `axis`.
pub fn quat_from_axis_angle(axis Vec3, angle f32) Quat {
	a := axis.normalized()
	half := angle * 0.5
	s := math.sinf(half)
	return Quat{
		x: a.x * s
		y: a.y * s
		z: a.z * s
		w: math.cosf(half)
	}
}

// mul returns the Hamilton product a * b: the rotation b followed by a, the
// same composition order as Mat4.mul.
pub fn (a Quat) mul(b Quat) Quat {
	return Quat{
		x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y
		y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x
		z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w
		w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
	}
}

// normalized returns q scaled to unit length; a zero quaternion becomes the
// identity rather than NaN.
pub fn (q Quat) normalized() Quat {
	len := math.sqrtf(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
	if len == 0 {
		return Quat{}
	}
	return Quat{
		x: q.x / len
		y: q.y / len
		z: q.z / len
		w: q.w / len
	}
}

// conjugate returns the inverse rotation of a unit quaternion.
pub fn (q Quat) conjugate() Quat {
	return Quat{
		x: -q.x
		y: -q.y
		z: -q.z
		w: q.w
	}
}

// rotate rotates v by q without building a matrix.
pub fn (q Quat) rotate(v Vec3) Vec3 {
	u := Vec3{q.x, q.y, q.z}
	t := u.cross(v).scale(2.0)
	return v + t.scale(q.w) + u.cross(t)
}

// to_mat4 converts q to a column-major rotation matrix, consistent with
// look_at and the shader convention.
pub fn (q Quat) to_mat4() Mat4 {
	n := q.normalized()
	x := n.x
	y := n.y
	z := n.z
	w := n.w
	mut m := identity()
	m.m[0] = 1.0 - 2.0 * (y * y + z * z)
	m.m[1] = 2.0 * (x * y + w * z)
	m.m[2] = 2.0 * (x * z - w * y)
	m.m[4] = 2.0 * (x * y - w * z)
	m.m[5] = 1.0 - 2.0 * (x * x + z * z)
	m.m[6] = 2.0 * (y * z + w * x)
	m.m[8] = 2.0 * (x * z + w * y)
	m.m[9] = 2.0 * (y * z - w * x)
	m.m[10] = 1.0 - 2.0 * (x * x + y * y)
	return m
}

// slerp interpolates between two rotations by t in [0, 1] along the shortest arc.
pub fn slerp(a Quat, b Quat, t f32) Quat {
	mut cos := a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
	mut bb := b
	if cos < 0 {
		cos = -cos
		bb = Quat{
			x: -b.x
			y: -b.y
			z: -b.z
			w: -b.w
		}
	}
	if cos > 0.9995 {
		return Quat{
			x: a.x + t * (bb.x - a.x)
			y: a.y + t * (bb.y - a.y)
			z: a.z + t * (bb.z - a.z)
			w: a.w + t * (bb.w - a.w)
		}.normalized()
	}
	theta := f32(math.acos(f64(cos)))
	sin_theta := math.sinf(theta)
	wa := math.sinf((1.0 - t) * theta) / sin_theta
	wb := math.sinf(t * theta) / sin_theta
	return Quat{
		x: a.x * wa + bb.x * wb
		y: a.y * wa + bb.y * wb
		z: a.z * wa + bb.z * wb
		w: a.w * wa + bb.w * wb
	}
}

// Transform is translation * rotation * scale.
pub struct Transform {
pub mut:
	translation Vec3
	rotation    Quat
	scale       Vec3 = Vec3{
		x: 1.0
		y: 1.0
		z: 1.0
	}
}

// matrix converts the transform to a column-major Mat4 (T * R * S).
pub fn (t Transform) matrix() Mat4 {
	mut s := identity()
	s.m[0] = t.scale.x
	s.m[5] = t.scale.y
	s.m[10] = t.scale.z
	mut tr := identity()
	tr.m[12] = t.translation.x
	tr.m[13] = t.translation.y
	tr.m[14] = t.translation.z
	return tr.mul(t.rotation.to_mat4()).mul(s)
}

// transform_point applies scale, then rotation, then translation.
pub fn (t Transform) transform_point(p Vec3) Vec3 {
	scaled := Vec3{p.x * t.scale.x, p.y * t.scale.y, p.z * t.scale.z}
	r := t.rotation.rotate(scaled)
	return Vec3{r.x + t.translation.x, r.y + t.translation.y, r.z + t.translation.z}
}
