import math
import rasmara.maths
import rasmara.shadows

// apply transforms a point by a column-major Mat4 and returns clip space.
fn apply(m maths.Mat4, p maths.Vec3) maths.Vec4 {
	return maths.Vec4{
		x: m.m[0] * p.x + m.m[4] * p.y + m.m[8] * p.z + m.m[12]
		y: m.m[1] * p.x + m.m[5] * p.y + m.m[9] * p.z + m.m[13]
		z: m.m[2] * p.x + m.m[6] * p.y + m.m[10] * p.z + m.m[14]
		w: m.m[3] * p.x + m.m[7] * p.y + m.m[11] * p.z + m.m[15]
	}
}

fn approx(a f32, b f32, eps f32) bool {
	return math.abs(a - b) <= eps
}

// finite rejects NaN (x != x) and infinities (x - x is NaN for them).
fn finite(x f32) bool {
	return x == x && x - x == 0.0
}

fn test_light_space_centers_the_scene() {
	center := maths.Vec3{3, -2, 7}
	for dir in [maths.Vec3{0, -1, 0}, maths.Vec3{1, -1, 0.5}, maths.Vec3{-0.3, -0.4, -0.9}] {
		m := shadows.light_space_matrix(dir, center, 10.0)
		for i in 0 .. 16 {
			assert finite(m.m[i]), 'light ${dir}: NaN/Inf at ${i}'
		}
		c := apply(m, center)
		assert approx(c.x, 0.0, 0.001), 'light ${dir}: center x=${c.x}'
		assert approx(c.y, 0.0, 0.001), 'light ${dir}: center y=${c.y}'
		assert approx(c.w, 1.0, 0.0001), 'orthographic w=${c.w}'
	}
}

fn test_light_space_covers_the_scene_radius() {
	center := maths.Vec3{0, 0, 0}
	radius := f32(5.0)
	dir := maths.Vec3{0, -1, 0}
	m := shadows.light_space_matrix(dir, center, radius)
	// Points on the ground plane at the radius stay inside the [-1, 1] box.
	for p in [maths.Vec3{radius, 0, 0}, maths.Vec3{-radius, 0, 0}, maths.Vec3{0, 0, radius},
		maths.Vec3{0, 0, -radius}] {
		c := apply(m, p)
		assert c.x >= -1.001 && c.x <= 1.001, '${p}: x=${c.x}'
		assert c.y >= -1.001 && c.y <= 1.001, '${p}: y=${c.y}'
	}
}

fn test_light_space_depth_is_monotonic() {
	center := maths.Vec3{0, 0, 0}
	dir := maths.Vec3{0, -1, 0}
	m := shadows.light_space_matrix(dir, center, 8.0)
	// Moving toward the light and away from it must change depth in one
	// direction (the sign of the convention is not part of the contract).
	closer := apply(m, maths.Vec3{0, 2, 0}).z
	at := apply(m, center).z
	farther := apply(m, maths.Vec3{0, -2, 0}).z
	d1 := closer - at
	d2 := farther - at
	assert d1 * d2 < 0, 'depth not monotonic: ${closer} ${at} ${farther}'
}
