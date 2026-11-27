import rasmara.maths

fn test_transpose() {
	mut m := maths.identity()
	m.m[3] = 5 // m[3] is m[0][3]; transpose moves to m[12]
	t := m.transpose()
	assert t.m[12] == 5
}

fn test_inverse() {
	mut m := maths.identity()
	m.m[3] = 5
	m.m[7] = 2
	m.m[11] = 3
	inv := m.inverse()
	prod := m.mul(inv)
	// product ~ identity
	assert approx(prod.m[0], 1.0)
	assert approx(prod.m[5], 1.0)
	assert approx(prod.m[10], 1.0)
	assert approx(prod.m[15], 1.0)
	assert approx(prod.m[3], 0.0)
}

fn approx(a f32, b f32) bool {
	d := a - b
	return d < 0.0001 && d > -0.0001
}
