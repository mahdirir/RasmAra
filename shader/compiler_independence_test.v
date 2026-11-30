import os
import shader

const small_shader = 'struct V { p: vec3<f32> }\n@vertex\nfn vs_main(in: V) -> @builtin(position) vec4<f32> {\n return vec4(in.p, 1.0)\n}\n'

const shared_subset = '
struct A { uv: vec2<f32> }
@fragment
fn fs_main(in: A) -> @location(0) vec4<f32> {
 if in.uv.x > 0.5 {
  let n: i32 = i32(1.5)
  return vec4(f32(n), in.uv.y, 0.0, 1.0)
 }
 return vec4(0.0, 0.0, 1.0, 1.0)
}
'

fn test_wgsl_lowering_needs_no_runtime() {
	out := shader.compile_rasm(small_shader, .wgsl) or { panic(err.msg()) }
	assert out.contains('struct V')
	assert out.contains('@vertex')
	assert out.contains('fn vs_main')
	assert out.contains('vec4<f32>(in.p, 1.0)')
}

fn test_slang_lowering_needs_no_runtime() {
	out := shader.compile_rasm(small_shader, .slang) or { panic(err.msg()) }
	assert out.contains('[shader("vertex")]')
	assert out.contains('float4(in.p, 1.0)')
}

fn test_one_parse_yields_code_and_artifact() {
	code, artifact := shader.compile_rasm_artifact(small_shader, .wgsl) or { panic(err.msg()) }
	assert code.contains('fn vs_main')
	assert artifact.supported()
	assert artifact.target == 'wgsl'
	assert artifact.entry_points.len == 1
	ep := artifact.entry_point('vs_main') or { panic('missing entry point') }
	assert ep.stage == .vertex
}

fn test_frontend_metadata_from_resource_attributes() {
	src := '@group(1) @binding(2) let tex: texture2d<f32>\n' + small_shader
	_, artifact := shader.compile_rasm_artifact(src, .wgsl) or { panic(err.msg()) }
	r := artifact.resource('tex') or { panic('missing resource') }
	assert r.kind == .texture
	assert r.group == 1 && r.binding == 2
}

fn test_wgsl_and_slang_agree_on_shared_subset() {
	wgsl := shader.compile_rasm(shared_subset, .wgsl) or { panic(err.msg()) }
	slang := shader.compile_rasm(shared_subset, .slang) or { panic(err.msg()) }
	// Both lowerings come from the same AST: the branch, the explicit casts and
	// the entry point must survive in both text targets with each target's own
	// scalar spelling.
	for text in [wgsl, slang] {
		assert text.contains('fs_main')
		assert text.contains('in.uv.x > 0.5')
		assert text.contains('return')
	}
	assert wgsl.contains('@fragment') && slang.contains('[shader("fragment")]')
	assert wgsl.contains('f32(n)') && wgsl.contains('i32(1.5)')
	assert slang.contains('float(n)') && slang.contains('int(1.5)')
	assert wgsl.contains('vec4<f32>') && slang.contains('float4')
}

fn test_shader_cache_compile_uses_authoritative_frontend() {
	path := os.join_path(os.temp_dir(), 'rasm_cache_compile_test.rasm')
	os.write_file(path, small_shader) or { panic(err) }
	mut cache := shader.new_shader_cache(path) or { panic(err) }
	out := cache.compile(.wgsl) or { panic(err.msg()) }
	assert out.contains('fn vs_main')
	assert cache.wgsl_source() == shader.transpile(small_shader) // legacy path kept intact
}

fn test_source_errors_keep_line_and_column() {
	src := 'struct A { p: f32 }\nfn no_stage(in: A) -> f32 {\n return 1.0\n}\n'
	_ = shader.compile_rasm(src, .wgsl) or {
		d := shader.parse_diagnostic(err.msg()) or { panic('no source location: ${err.msg()}') }
		assert d.line == 2 && d.col == 1
		assert d.severity == .failure
		return
	}
	panic('expected a stage validation error')
}
