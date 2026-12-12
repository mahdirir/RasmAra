import math
import rasmara.maths

// apply_point transforms a point by a column-major Mat4 (w = 1).
fn apply_point(m maths.Mat4, x f32, y f32, z f32) maths.Vec4 {
	return maths.Vec4{
		x: m.m[0] * x + m.m[4] * y + m.m[8] * z + m.m[12]
		y: m.m[1] * x + m.m[5] * y + m.m[9] * z + m.m[13]
		z: m.m[2] * x + m.m[6] * y + m.m[10] * z + m.m[14]
		w: m.m[3] * x + m.m[7] * y + m.m[11] * z + m.m[15]
	}
}

fn test_look_at_is_column_major() {
	// Camera at (0,0,5) looking at the origin. The translation must be in the
	// fourth column (m[12..14]), not the bottom row (m[3]/m[7]/m[11]).
	view := maths.look_at(maths.Vec3{0, 0, 5}, maths.Vec3{0, 0, 0}, maths.Vec3{0, 1, 0})
	origin := apply_point(view, 0, 0, 0)
	assert math.abs(origin.x) < 0.00001 && math.abs(origin.y) < 0.00001, '${origin}'
	assert math.abs(origin.z + 5.0) < 0.00001, 'origin z=${origin.z}'
	assert math.abs(origin.w - 1.0) < 0.00001, 'w=${origin.w}'
	eye := apply_point(view, 0, 0, 5)
	assert math.abs(eye.x) < 0.00001 && math.abs(eye.y) < 0.00001 && math.abs(eye.z) < 0.00001, '${eye}'
}

fn test_perspective_maps_near_and_far() {
	p := maths.perspective(90.0, 1.0, 0.1, 100.0)
	n := apply_point(p, 0, 0, -0.1)
	assert math.abs(n.z / n.w + 1.0) < 0.0001, 'near z=${n.z} w=${n.w}'
	f := apply_point(p, 0, 0, -100.0)
	assert math.abs(f.z / f.w - 1.0) < 0.0001, 'far z=${f.z} w=${f.w}'
}

fn translation(x f32, y f32, z f32) maths.Mat4 {
	mut m := maths.identity()
	m.m[12] = x
	m.m[13] = y
	m.m[14] = z
	return m
}

fn test_mat4_mul_composes_translations() {
	c := translation(1, 2, 3).mul(translation(4, 5, 6))
	assert c.m[12] == 5 && c.m[13] == 7 && c.m[14] == 9, '${c.m}'
}

fn test_mat4_mul_identity() {
	a := translation(1, 2, 3)
	id := maths.identity()
	for m in [a.mul(id), id.mul(a)] {
		assert m.m[12] == 1 && m.m[13] == 2 && m.m[14] == 3
		assert m.m[0] == 1 && m.m[5] == 1 && m.m[10] == 1 && m.m[15] == 1
	}
}

fn test_vec3_ops() {
	a := maths.Vec3{1, 2, 3}
	b := maths.Vec3{4, 5, 6}
	assert (a + b).x == 5 && (a + b).y == 7 && (a + b).z == 9
	assert (a - b).x == -3 && (a - b).y == -3 && (a - b).z == -3
	assert a.dot(b) == 32
	c := a.cross(b)
	assert c.x == -3 && c.y == 6 && c.z == -3
	n := maths.Vec3{3, 0, 4}.normalized()
	assert math.abs(n.x - 0.6) < 0.000001 && math.abs(n.z - 0.8) < 0.000001
	assert maths.Vec3{}.normalized().x == 0
}

fn test_to_slice_matches_storage() {
	m := translation(1, 2, 3)
	s := m.to_slice()
	assert s.len == 16
	for i in 0 .. 16 {
		assert s[i] == m.m[i]
	}
}

fn test_perspective_uses_aspect() {
	// A point on the near plane at x = aspect maps to the right edge (x_ndc 1).
	near := f32(0.1)
	aspect := f32(2.0)
	p := maths.perspective(90.0, aspect, near, 100.0)
	c := apply_point(p, aspect * near, 0, -near)
	assert math.abs(c.x / c.w - 1.0) < 0.0001, 'x=${c.x} w=${c.w}'
}

fn test_quat_identity_is_zero_value() {
	q := maths.Quat{}
	assert q.w == 1.0
	m := q.to_mat4()
	want := [f32(1), 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
	for i in 0 .. 16 {
		assert math.abs(m.m[i] - want[i]) < 0.00001, 'identity quat m[${i}]=${m.m[i]}'
	}
}

fn test_quat_rotation_matches_matrix() {
	// 90 degrees about +Z sends +X to +Y (right-hand rule).
	q := maths.quat_from_axis_angle(maths.Vec3{0, 0, 1}, f32(math.pi) / 2.0)
	v := q.rotate(maths.Vec3{1, 0, 0})
	assert math.abs(v.x) < 0.00001 && math.abs(v.y - 1.0) < 0.00001 && math.abs(v.z) < 0.00001, '${v}'
	mv := apply_point(q.to_mat4(), 1, 0, 0)
	assert math.abs(mv.y - 1.0) < 0.00001, '${mv}'
}

fn test_quat_composition_matches_matrix_mul() {
	qz := maths.quat_from_axis_angle(maths.Vec3{0, 0, 1}, f32(math.pi) / 2.0)
	qx := maths.quat_from_axis_angle(maths.Vec3{1, 0, 0}, f32(math.pi) / 2.0)
	q := qz.mul(qx)
	mm := qz.to_mat4().mul(qx.to_mat4())
	v := q.rotate(maths.Vec3{0, 1, 0})
	rv := apply_point(mm, 0, 1, 0)
	assert math.abs(v.x - rv.x) < 0.00001 && math.abs(v.y - rv.y) < 0.00001 && math.abs(v.z - rv.z) < 0.00001, '${v} vs ${rv}'
}

fn test_quat_conjugate_is_inverse() {
	q := maths.quat_from_axis_angle(maths.Vec3{1, 2, 3}, 0.7)
	id := q.mul(q.conjugate())
	assert math.abs(id.x) < 0.00001 && math.abs(id.y) < 0.00001 && math.abs(id.z) < 0.00001
	assert math.abs(id.w - 1.0) < 0.00001, '${id}'
}

fn test_slerp_interpolates_half_angle() {
	a := maths.Quat{}
	b := maths.quat_from_axis_angle(maths.Vec3{0, 0, 1}, f32(math.pi) / 2.0)
	m := maths.slerp(a, b, 0.5)
	v := m.rotate(maths.Vec3{1, 0, 0})
	// Halfway between 0 and 90 degrees is 45 degrees: (cos45, sin45, 0).
	assert math.abs(v.x - 0.70710677) < 0.0001 && math.abs(v.y - 0.70710677) < 0.0001, '${v}'
}

fn test_transform_applies_scale_rotation_translation() {
	t := maths.Transform{
		translation: maths.Vec3{1, 2, 3}
		rotation:    maths.quat_from_axis_angle(maths.Vec3{0, 0, 1}, f32(math.pi) / 2.0)
		scale:       maths.Vec3{2, 2, 2}
	}
	// (1,0,0) -> scale (2,0,0) -> rotate 90deg about z (0,2,0) -> translate (1,4,3)
	p := t.transform_point(maths.Vec3{1, 0, 0})
	assert math.abs(p.x - 1.0) < 0.0001 && math.abs(p.y - 4.0) < 0.0001 && math.abs(p.z - 3.0) < 0.0001, '${p}'
	mp := apply_point(t.matrix(), 1, 0, 0)
	assert math.abs(mp.x - p.x) < 0.0001 && math.abs(mp.y - p.y) < 0.0001 && math.abs(mp.z - p.z) < 0.0001, '${mp}'
}

fn test_vec3_default() {
	v := maths.Vec3{}
	assert v.x == 0 && v.y == 0 && v.z == 0
}

fn test_mat4_identity() {
	m := maths.identity()
	assert m.m[0] == 1 && m.m[5] == 1 && m.m[10] == 1 && m.m[15] == 1
	assert m.m[1] == 0
}
