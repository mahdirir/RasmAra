import rasmara.core
import rasmara.material

fn test_default_material_is_neutral_pbr() {
	m := material.default_material()
	assert m.albedo == core.white
	assert m.emissive == core.black
	assert m.roughness == 0.5
	assert m.metallic == 0.0
	assert m.ao == 1.0
	assert m.albedo_tex == 0 && m.normal_tex == 0 && m.roughness_tex == 0 && m.metallic_tex == 0
}

fn test_material_fields_are_mutable() {
	mut m := material.default_material()
	m.roughness = 0.25
	m.metallic = 1.0
	m.albedo_tex = 42
	assert m.roughness == 0.25 && m.metallic == 1.0 && m.albedo_tex == 42
}
