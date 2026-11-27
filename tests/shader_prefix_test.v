import os

// shadow_depth.h must carry the `-m shadow` symbol prefix: plain `v shader`
// regenerates every header in shader/glsl/ without --module, and an
// unprefixed header collides with pbr.h (vs_source_glsl430 / vs_params_t)
// because V compiles the program into a single C translation unit.
// Regenerate with: v run tools/shadow_shader.v
fn test_shadow_depth_header_is_prefixed() {
	path := os.join_path(os.dir(@FILE), '..', 'shader', 'glsl', 'shadow_depth.h')
	content := os.read_file(path) or { panic(err.msg()) }
	assert content.contains('shadow_vs_source_glsl430'), 'shadow_depth.h lost its module prefix; run `v run tools/shadow_shader.v`'
	assert !content.contains('uint8_t vs_source_glsl430['), 'unprefixed vs_source_glsl430 collides with pbr.h'
}
