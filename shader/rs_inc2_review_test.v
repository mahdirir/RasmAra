import shader

fn fail5(src string, target shader.ShaderLang) string {
	out := shader.compile_rasm(src, target) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

fn ok5(src string, target shader.ShaderLang) string {
	return shader.compile_rasm(src, target) or { panic(err.msg()) }
}

// 1: conditions must validate paths and expression operands like other statements.
fn test_condition_paths_checked() {
	for cond in ['nope.x > 0.5', 'in.nope > 0.5'] {
		src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n if ${cond} {\n  return in.x\n }\n return in.x\n}\n'
		msg := fail5(src, .wgsl)
		assert msg.contains('undeclared') || msg.contains('field'), 'accepted ${cond}: ${msg}'
	}
}

// 2: bool targets accept casts and comparison results.
fn test_bool_cast_and_comparison_accepted() {
	for expr in ['bool(1)', 'in.x > 0.5'] {
		src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let b: bool = ${expr}\n if b {\n  return in.x\n }\n return in.x\n}\n'
		out := ok5(src, .wgsl)
		assert out.contains('let b: bool = ${expr};'), 'got:\n${out}'
	}
}

// 3: chained comparisons are not defined in Tier 1.
fn test_chained_comparison_rejected() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n if 0.0 < in.x < 2.0 {\n  return in.x\n }\n return in.x\n}\n'
	msg := fail5(src, .wgsl)
	assert msg.contains('chained'), 'got: ${msg}'
}

// 4: SV_POSITION is an output semantic; vertex inputs use POSITION.
fn test_vertex_input_position_semantic() {
	src := 'struct In { @builtin(position) p: vec4<f32> }\n@vertex\nfn v(in: In) -> @builtin(position) vec4<f32> {\n return in.p\n}\n'
	out := ok5(src, .slang)
	assert !out.contains('p : SV_POSITION;'), 'vertex input used an output semantic:\n${out}'
	assert out.contains('p : POSITION;'), 'got:\n${out}'
}

// 5: parenthesized conditions are valid.
fn test_parenthesized_condition() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n if (in.x > 0.5) {\n  return in.x\n }\n return in.x\n}\n'
	out := ok5(src, .wgsl)
	assert out.contains('if (in.x > 0.5) {'), 'got:\n${out}'
}

// 6: locals declared in an if-block do not escape it.
fn test_block_scope_restored() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n if in.x > 0.5 {\n  let leaked: f32 = 1.0\n }\n return leaked\n}\n'
	msg := fail5(src, .wgsl)
	assert msg.contains('undeclared'), 'got: ${msg}'
}

// 7: a cast must produce the declared target type.
fn test_cast_result_type_checked() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = i32(1)\n return y\n}\n'
	msg := fail5(src, .wgsl)
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// 12: Slang auto-locations must not collide with explicit ones.
fn test_slang_locations_unique() {
	src := 'struct A { a: f32; @location(2) b: f32; c: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.a\n}\n'
	out := ok5(src, .slang)
	assert !out.contains('c : TEXCOORD2;'), 'location collision:\n${out}'
	assert out.contains('c : TEXCOORD1;'), 'expected smallest free location:\n${out}'
}
