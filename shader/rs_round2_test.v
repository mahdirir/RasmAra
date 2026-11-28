import shader

fn must_fail(src string) string {
	out := shader.compile_rasm(src, .wgsl) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

// 1: a parenthesised literal must not bypass the conversion check.
fn test_grouped_literal_conversion_rejected() {
	for lit in ['(1)', '((1))'] {
		msg := must_fail('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: f32 = ${lit}\n return in.x\n}\n')
		assert msg.contains('implicit conversion'), 'accepted ${lit}: ${msg}'
	}
}

// 2: two fields with the same explicit location are invalid WGSL.
fn test_duplicate_explicit_location_rejected() {
	msg := must_fail('struct A { @location(0) x: f32; @location(0) y: f32 }\n')
	assert msg.contains('location'), 'got: ${msg}'
}

// 3: a typed function parameter's field is a known f32, not inference.
fn test_parameter_field_assignment_checked() {
	msg := must_fail('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n in.x = 1\n return in.x\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// 4: attribute names must match exactly; builtin names must be known.
fn test_misspelled_attribute_rejected() {
	for attr in ['@locationx(0)', '@builtinX(position)', '@builtin(foo)'] {
		msg := must_fail('struct A { ${attr} p: f32 }\n')
		assert msg.contains('line'), 'accepted ${attr}: ${msg}'
	}
}

// 5: the vec-constructor diagnostic must carry a column.
fn test_vec_error_has_column() {
	msg := must_fail('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return vec4(1, 1, 1, 1)\n}\n')
	assert msg.contains('line 4, col'), 'missing column: ${msg}'
}

// 6: nested group/binary int literals inside vecN must be rejected.
fn test_nested_vec_arg_rejected() {
	for arg in ['(1)', '1 + 0'] {
		msg := must_fail('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return vec4(${arg}, 1.0, 1.0, 1.0)\n}\n')
		assert msg.contains('implicit conversion'), 'accepted ${arg}: ${msg}'
	}
}

// 7: the old location-argument test must reject, not match echoed output.
fn test_bad_location_arguments_actually_error() {
	for arg in ['', 'abc', '0,1', '-1'] {
		out := shader.compile_rasm('struct A { @location(${arg}) p: f32 }\n', .wgsl) or { continue }
		panic('@location(${arg}) was accepted: ${out}')
	}
}

// 9: duplicate function names are invalid WGSL.
fn test_duplicate_function_rejected() {
	msg := must_fail('struct A { x: f32 }\n@vertex\nfn f(in: A) -> @builtin(position) vec4<f32> {\n return vec4(0.0, 0.0, 0.0, 1.0)\n}\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return vec4(0.0, 0.0, 0.0, 1.0)\n}\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}
