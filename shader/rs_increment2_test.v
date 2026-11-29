import shader

fn src_if() string {
	return 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n if in.x > 0.5 {\n  return vec4(1.0, 0.0, 0.0, 1.0)\n } else {\n  return vec4(0.0, 0.0, 1.0, 1.0)\n }\n}\n'
}

fn must_fail2(src string, target shader.ShaderLang) string {
	out := shader.compile_rasm(src, target) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

fn test_if_else_wgsl() {
	out := shader.compile_rasm(src_if(), .wgsl) or { panic(err.msg()) }
	assert out.contains('if in.x > 0.5 {'), 'got:\n${out}'
	assert out.contains('} else {'), 'got:\n${out}'
}

fn test_non_bool_condition_rejected() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n if in.x {\n  return vec4(1.0, 0.0, 0.0, 1.0)\n }\n return vec4(0.0, 0.0, 0.0, 1.0)\n}\n'
	msg := must_fail2(src, .wgsl)
	assert msg.contains('bool'), 'got: ${msg}'
}

fn test_explicit_casts_wgsl() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: i32 = i32(1.5)\n let z: f32 = f32(y)\n return z\n}\n'
	out := shader.compile_rasm(src, .wgsl) or { panic(err.msg()) }
	assert out.contains('let y: i32 = i32(1.5);'), 'got:\n${out}'
	assert out.contains('let z: f32 = f32(y);'), 'got:\n${out}'
}

fn test_slang_spec_example() {
	spec := 'struct VertexIn { position: vec3<f32>; normal: vec3<f32>; uv: vec2<f32> }\nstruct VertexOut { @builtin(position) pos: vec4<f32>; @location(0) n: vec3<f32>; @location(1) uv: vec2<f32> }\n\n@vertex\nfn vs_main(in: VertexIn) -> VertexOut {\n mut out: VertexOut\n out.pos = vec4(in.position, 1.0)\n out.n = in.normal\n out.uv = in.uv\n return out\n}\n\n@fragment\nfn fs_main(in: VertexOut) -> @location(0) vec4<f32> {\n return vec4(in.n * 0.5 + 0.5, 1.0)\n}\n'
	out := shader.compile_rasm(spec, .slang) or { panic(err.msg()) }
	assert out.contains('float3 position : POSITION'), 'got:\n${out}'
	assert out.contains('float4 pos : SV_POSITION'), 'got:\n${out}'
	assert out.contains('[shader("vertex")]'), 'got:\n${out}'
	assert out.contains('[shader("fragment")]'), 'got:\n${out}'
	assert out.contains('float4 fs_main(VertexOut in) : SV_Target'), 'got:\n${out}'
	assert out.contains('float4(in.position, 1.0)'), 'got:\n${out}'
}

fn test_slang_if_and_casts() {
	out := shader.compile_rasm(src_if(), .slang) or { panic(err.msg()) }
	assert out.contains('if (in.x > 0.5) {'), 'got:\n${out}'
	assert out.contains('float4(1.0, 0.0, 0.0, 1.0)'), 'got:\n${out}'
	casts := shader.compile_rasm('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: i32 = i32(1.5)\n return f32(y)\n}\n', .slang) or { panic(err.msg()) }
	assert casts.contains('int(1.5)'), 'got:\n${casts}'
	assert casts.contains('return float(y);'), 'got:\n${casts}'
}
