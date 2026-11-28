import shader

fn compile_ok(src string) string {
	return shader.compile_rasm(src, .wgsl) or { panic(err.msg()) }
}

fn compile_err(src string) string {
	return shader.compile_rasm(src, .wgsl) or { return err.msg() }
}

// A: explicit parentheses must survive lowering (precedence changes otherwise).
fn test_parentheses_preserved() {
	out := compile_ok('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = (in.x + 0.5) * 2.0\n return y\n}\n')
	assert out.contains('let y: f32 = (in.x + 0.5) * 2.0;'), 'lost grouping:\n${out}'
}

// B: auto locations must not collide with explicit ones.
fn test_auto_location_skips_explicit() {
	out := compile_ok('struct A { @location(1) x: f32; y: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.x\n}\n')
	assert !out.contains('@location(1) y'), 'duplicate location:\n${out}'
	assert out.contains('@location(0) y'), 'expected a free location for y:\n${out}'
}

// C: WGSL `let` needs an initializer; RS `let` without one is a parse error.
fn test_let_without_initializer_rejected() {
	msg := compile_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32\n return in.x\n}\n')
	assert msg.contains('line 4, col'), 'expected a positioned error, got: ${msg}'
	assert msg.contains('initializer'), 'expected an initializer error, got: ${msg}'
}

// D: the documented "no implicit conversions" must cover assignments,
// scalar literals of the wrong base type and vector constructor arguments.
fn test_float_literal_to_i32_rejected() {
	msg := compile_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: i32 = 1.5\n return in.x\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

fn test_assignment_type_checked() {
	msg := compile_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut y: f32 = 1.0\n y = 1\n return y\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

fn test_vec_constructor_int_literal_rejected() {
	msg := compile_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return vec4(1, 1, 1, 1)\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// E: the implicit-conversion diagnostic must include a column.
fn test_conversion_error_has_column() {
	msg := compile_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = 1\n return y\n}\n')
	assert msg.contains('line 4, col'), 'missing column: ${msg}'
}

// G: generic element types must be checked, not emitted verbatim.
fn test_generic_element_type_checked() {
	msg := compile_err('struct A { p: vec3<vec9> }\n')
	assert msg.contains('vec9'), 'got: ${msg}'
	assert msg.contains('col'), 'got: ${msg}'
}

// H: annotations must be well formed instead of copied verbatim.
fn test_bad_location_argument_rejected() {
	for arg in ['', 'abc', '0,1', '-1'] {
		msg := compile_err('struct A { @location(${arg}) p: f32 }\n')
		assert msg.contains('@location'), 'arg `${arg}` was accepted: ${msg}'
	}
}

fn test_unclosed_annotation_reports_paren() {
	msg := compile_err('struct A { @location(0 p: f32 }\n')
	assert msg.contains(')'), 'expected a missing-paren error, got: ${msg}'
}

// I: duplicate declarations must be rejected.
fn test_duplicate_struct_rejected() {
	msg := compile_err('struct A { p: f32 }\nstruct A { q: f32 }\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}

fn test_duplicate_field_rejected() {
	msg := compile_err('struct A { p: f32; p: f32 }\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}

// J: emitter branches the original golden missed (non-vec call, -, /, parens).
fn test_other_expression_branches() {
	out := compile_ok('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = normalize(in.x - 0.5 / 2.0)\n return y\n}\n')
	assert out.contains('normalize(in.x - 0.5 / 2.0)'), 'got:\n${out}'
}
