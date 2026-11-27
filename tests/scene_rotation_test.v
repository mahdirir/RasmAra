import rasmara.scene
import rasmara.maths

fn test_rotation_z_90_basis() {
	mut n := scene.new_node('n')
	n.rotation = maths.Vec3{0, 0, 90}
	t := n.local_transform()
	// Rz(90): +X maps to +Y, +Y maps to -X (column-major)
	assert approx(t.m[0], 0.0)
	assert approx(t.m[1], 1.0)
	assert approx(t.m[4], -1.0)
	assert approx(t.m[5], 0.0)
}

fn test_translation_and_scale() {
	mut n := scene.new_node('n')
	n.position = maths.Vec3{1, 2, 3}
	n.scale = maths.Vec3{2, 2, 2}
	t := n.local_transform()
	assert approx(t.m[3], 1.0)
	assert approx(t.m[7], 2.0)
	assert approx(t.m[11], 3.0)
	assert approx(t.m[0], 2.0)
	assert approx(t.m[5], 2.0)
	assert approx(t.m[10], 2.0)
}

fn approx(a f32, b f32) bool {
	d := a - b
	return d < 0.0001 && d > -0.0001
}
