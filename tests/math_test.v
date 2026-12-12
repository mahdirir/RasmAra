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

fn test_vec3_default() {
	v := maths.Vec3{}
	assert v.x == 0 && v.y == 0 && v.z == 0
}

fn test_mat4_identity() {
	m := maths.identity()
	assert m.m[0] == 1 && m.m[5] == 1 && m.m[10] == 1 && m.m[15] == 1
	assert m.m[1] == 0
}
