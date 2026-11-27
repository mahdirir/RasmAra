import rasmara.mesh
import rasmara.maths

fn test_gen_mesh_plane() {
	m := mesh.gen_mesh_plane(2.0, 2.0, 1)
	assert m.vertices.len == 4
	assert m.indices.len == 6
}

fn test_gen_mesh_sphere() {
	s := mesh.gen_mesh_sphere(1.0, 6, 12)
	assert s.vertices.len > 0
	assert s.indices.len == s.vertices.len
}

fn test_gen_mesh_cylinder() {
	c := mesh.gen_mesh_cylinder(maths.Vec3{0, 0, 0}, maths.Vec3{0, 1, 0}, 1.0, 8)
	assert c.vertices.len > 0
	assert c.indices.len == c.vertices.len
}
