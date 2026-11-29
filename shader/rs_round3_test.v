import shader

fn fail_msg(src string) string {
	out := shader.compile_rasm(src, .wgsl) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

fn ok_wgsl(src string) string {
	return shader.compile_rasm(src, .wgsl) or { panic(err.msg()) }
}

// 1: valid WGSL builtins beyond the SPEC example must still compile.
fn test_more_builtins_accepted() {
	out := ok_wgsl('struct A { @builtin(sample_index) sid: u32 }\n@fragment\nfn f(in: A) -> @location(0) u32 {\n return in.sid\n}\n')
	assert out.contains('@builtin(sample_index)'), 'got:\n${out}'
}

// 2: locals must not leak into a later function.
fn test_vars_reset_per_function() {
	msg := fail_msg('struct A { x: f32 }\n@vertex\nfn v(in: A) -> @builtin(position) vec4<f32> {\n let ghost: f32 = 1.0\n return vec4(0.0, 0.0, 0.0, 1.0)\n}\n@fragment\nfn f(in: A) -> @location(0) f32 {\n ghost = 1.0\n return in.x\n}\n')
	assert msg.contains('undeclared'), 'got: ${msg}'
}

// 3: unknown fields and scalar-to-vector assignments are rejected.
fn test_unknown_field_rejected() {
	msg := fail_msg('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n in.typo = 1\n return in.x\n}\n')
	assert msg.contains('field'), 'got: ${msg}'
}

fn test_scalar_to_vector_assignment_rejected() {
	msg := fail_msg('struct A { p: vec4<f32> }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut out: A\n out.p = 1\n return in.p.x\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// 4: integer literals inside binary expressions must not bypass the check.
fn test_binary_int_literal_conversion_rejected() {
	msg := fail_msg('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = 1 + 0\n return y\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// 5: stage attributes take no arguments, and locations are decimal ints in range.
fn test_stage_attribute_arity_rejected() {
	msg := fail_msg('struct A { @vertex(0) p: f32 }\n')
	assert msg.contains('line'), 'got: ${msg}'
}

fn test_location_format_rejected() {
	for loc in ['00', '99999999999999999999'] {
		msg := fail_msg('struct A { @location(${loc}) p: f32 }\n')
		assert msg.contains('@location'), 'accepted ${loc}: ${msg}'
	}
}

// 6: a returned literal must be checked against the declared return type.
fn test_return_literal_conversion_rejected() {
	msg := fail_msg('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return 1\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// 9: local names are declared before use and not duplicated/shadowed.
fn test_undeclared_assignment_rejected() {
	msg := fail_msg('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n ghost = 1.0\n return in.x\n}\n')
	assert msg.contains('undeclared'), 'got: ${msg}'
}

fn test_duplicate_local_rejected() {
	msg := fail_msg('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = 1.0\n let y: f32 = 2.0\n return y\n}\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}

fn test_param_shadow_rejected() {
	msg := fail_msg('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let in: f32 = 1.0\n return in\n}\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}

// 10: a struct cannot shadow a builtin type name.
fn test_builtin_type_shadow_rejected() {
	msg := fail_msg('struct f32 { x: f32 }\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}
