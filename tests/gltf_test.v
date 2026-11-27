import rasmara.asset

fn test_load_glb_triangle() {
	m := asset.load_gltf('C:/Users/MR/Projects/rasmara/testdata/triangle.glb') or {
		panic('load_gltf failed: ${err}')
	}
	assert m.vertices.len == 3
	assert m.indices.len == 3
}
