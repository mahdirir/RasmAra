import shader

fn err4(src string) string {
	out := shader.compile_rasm(src, .wgsl) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

fn ok4(src string) string {
	return shader.compile_rasm(src, .wgsl) or { panic(err.msg()) }
}

// 1: only real WGSL builtin names may be emitted.
fn test_invalid_builtins_rejected() {
	// frag_coord is a valid fragment builtin; use genuinely unknown names here.
	for name in ['sample_position', 'not_a_builtin'] {
		msg := err4('struct A { @builtin(${name}) p: f32 }\n')
		assert msg.contains('@builtin'), 'accepted ${name}: ${msg}'
	}
}

fn test_valid_builtins_accepted() {
	for name in ['sample_index', 'sample_mask'] {
		out := ok4('struct A { @builtin(${name}) p: u32 }\n@fragment\nfn f(in: A) -> @location(0) u32 {\n return in.p\n}\n')
		assert out.contains('@builtin(${name})'), 'rejected ${name}'
	}
}

// 2: a vector component assignment is a scalar write, not scalar->vector.
fn test_vector_component_assignment_accepted() {
	out := ok4('struct A { p: vec4<f32> }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut out: A\n out.p.x = 1.0\n return in.p.x\n}\n')
	assert out.contains('out.p.x = 1.0;'), 'got:\n${out}'
}

// 3: stage attributes cannot decorate a return type.
fn test_stage_attribute_on_return_rejected() {
	msg := err4('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @vertex f32 {\n return in.x\n}\n')
	assert msg.contains('@vertex'), 'got: ${msg}'
}

// 4: mat/bool literal conversions are declared-type checks, not inference.
fn test_mat_bool_literal_conversions_rejected() {
	for decl in ['mat2<f32>', 'bool'] {
		msg := err4('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: ${decl} = 1\n return in.x\n}\n')
		assert msg.contains('implicit conversion'), 'accepted ${decl}: ${msg}'
	}
}

// 6: identifiers used in expressions must be declared.
fn test_undeclared_expression_rejected() {
	for expr in ['ghost', 'in.nope'] {
		msg := err4('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return ${expr}\n}\n')
		assert msg.contains('undeclared') || msg.contains('field'), 'accepted ${expr}: ${msg}'
	}
}

// 7: scalar->vector check must see binary/call expressions.
fn test_vec_binary_conversion_rejected() {
	msg := err4('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let y: vec4<f32> = 1 + 0\n return in.x\n}\n')
	assert msg.contains('implicit conversion'), 'got: ${msg}'
}

// 8: each stage-attribute check must be pinned on its own.
fn test_bare_stage_attribute_on_field_rejected() {
	msg := err4('struct A { @vertex p: f32 }\n')
	assert msg.contains('functions'), 'got: ${msg}'
}

fn test_stage_arity_error_mentions_arguments() {
	msg := err4('struct A { @fragment(0) p: f32 }\n')
	assert msg.contains('no arguments'), 'got: ${msg}'
}

// 9: a function may not share a name with a struct.
fn test_function_struct_name_collision_rejected() {
	msg := err4('struct A { x: f32 }\n@fragment\nfn A(in: A) -> @location(0) f32 {\n return in.x\n}\n')
	assert msg.contains('duplicate'), 'got: ${msg}'
}
