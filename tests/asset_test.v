import rasmara.asset
import rasmara.mesh

fn test_load_obj() {
	m := asset.load_obj('C:/Users/MR/Projects/rasmara/testdata/cube.obj') or {
		panic('load_obj failed: ${err}')
	}
	assert m.vertices.len == 8
	// at least has indices
	assert m.indices.len > 0
}
