import rasmara.maths
import math

fn test_vec3_default() {
	v := maths.Vec3{}
	assert v.x == 0 && v.y == 0 && v.z == 0
}

fn test_mat4_identity() {
	m := maths.identity()
	assert m.m[0] == 1 && m.m[5] == 1 && m.m[10] == 1 && m.m[15] == 1
	assert m.m[1] == 0
}
