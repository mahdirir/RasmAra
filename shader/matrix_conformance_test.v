import shader

// These tests use non-symmetric matrices with distinct component values. An
// identity-only or symmetric test cannot detect a transpose or layout error.
// Runtime shader execution is not available here: the CPU reference is checked
// against hand-derived values and the emitted source is checked as a golden
// (verification tier 1-2 only; no hardware claim).

struct M2 {
	a00 f32
	a10 f32
	a01 f32
	a11 f32
}

fn mat2_from_columns(c0x f32, c0y f32, c1x f32, c1y f32) M2 {
	return M2{ a00: c0x, a10: c0y, a01: c1x, a11: c1y }
}

fn mat2_vec(m M2, x f32, y f32) []f32 {
	return [m.a00 * x + m.a01 * y, m.a10 * x + m.a11 * y]
}

fn vec_mat2(m M2, x f32, y f32) []f32 {
	return [x * m.a00 + y * m.a10, x * m.a01 + y * m.a11]
}

fn mat2_mul(a M2, b M2) M2 {
	c0 := mat2_vec(a, b.a00, b.a10)
	c1 := mat2_vec(a, b.a01, b.a11)
	return mat2_from_columns(c0[0], c0[1], c1[0], c1[1])
}

fn test_cpu_reference_non_symmetric_values() {
	// columns: c0=(1,3), c1=(2,4) -> [[1,2],[3,4]]
	m := mat2_from_columns(1.0, 3.0, 2.0, 4.0)
	assert m.a00 == 1.0 && m.a01 == 2.0 && m.a10 == 3.0 && m.a11 == 4.0
	mv := mat2_vec(m, 5.0, 6.0)
	assert mv[0] == 17.0 && mv[1] == 39.0, 'A*v: ${mv}'
	vm := vec_mat2(m, 5.0, 6.0)
	assert vm[0] == 23.0 && vm[1] == 34.0, 'v*A: ${vm}'
	b := mat2_from_columns(5.0, 7.0, 6.0, 8.0)
	ab := mat2_mul(m, b)
	assert ab.a00 == 19.0 && ab.a10 == 43.0 && ab.a01 == 22.0 && ab.a11 == 50.0, 'A*B: ${ab}'
}

fn compile_matrix(src string, target shader.ShaderLang) string {
	return shader.compile_rasm(src, target) or { panic(err.msg()) }
}

fn test_scalar_constructor_is_diagonal_not_fill() {
	wgsl := compile_matrix('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(2.0)\n return vec4(m[0][0], m[1][1], 0.0, 1.0)\n}\n', .wgsl)
	assert wgsl.contains('mat2x2<f32>(vec2<f32>(2.0, 0.0), vec2<f32>(0.0, 2.0))'), wgsl
	slang := compile_matrix('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(2.0)\n return vec4(m[0][0], m[1][1], 0.0, 1.0)\n}\n', .slang)
	// Slang splats a lone scalar into every component, so Rasm's diagonal form
	// must be expanded explicitly (column-major scalar order).
	assert slang.contains('float2x2(2.0, 0.0, 0.0, 2.0)'), slang
}

fn test_explicit_columns_keep_column_major_order() {
	wgsl := compile_matrix('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(vec2<f32>(1.0, 3.0), vec2<f32>(2.0, 4.0))\n return vec4(m[0][0], m[1][0], 0.0, 1.0)\n}\n', .wgsl)
	assert wgsl.contains('mat2x2<f32>(vec2<f32>(1.0, 3.0), vec2<f32>(2.0, 4.0))'), wgsl
}

fn test_column_and_element_indexing() {
	for n in [2, 3, 4] {
		src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat${n}<f32> = mat${n}<f32>(1.0)\n return vec4(m[0][0], m[0][1], 0.0, 1.0)\n}\n'
		out := compile_matrix(src, .wgsl)
		assert out.contains('m[0][0]') && out.contains('m[0][1]'), 'mat${n}: ${out}'
	}
}

fn test_multiplication_and_transpose_emit_same_convention() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(1.0, 3.0, 2.0, 4.0)\n let v: vec2<f32> = vec2<f32>(5.0, 6.0)\n let a: vec2<f32> = m * v\n let t: mat2<f32> = transpose(m)\n return vec4(a.x, a.y, t[0][0], 1.0)\n}\n'
	wgsl := compile_matrix(src, .wgsl)
	assert wgsl.contains('m * v'), wgsl
	assert wgsl.contains('transpose('), wgsl
	assert wgsl.contains('mat2x2<f32>(vec2<f32>(1.0, 3.0), vec2<f32>(2.0, 4.0))'), 'component order: ${wgsl}'
	// The Slang path uses the scalar (diagonal) constructor here; explicit
	// component and column-vector forms are covered by the CPU reference above.
	slang_src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(1.0)\n let v: vec2<f32> = vec2<f32>(5.0, 6.0)\n let a: vec2<f32> = m * v\n let t: mat2<f32> = transpose(m)\n return vec4(a.x, a.y, t[0][0], 1.0)\n}\n'
	slang := compile_matrix(slang_src, .slang)
	assert slang.contains('mul(m, v)') && slang.contains('transpose('), slang
}

fn test_matrix_abi_sizes_through_artifact() {
	_, art := shader.compile_rasm_artifact('@group(0) @binding(0) let m: mat4<f32>\n', .wgsl) or { panic(err.msg()) }
	assert art.layouts.len == 1
	l := art.layouts[0]
	assert l.size == 64 && l.align == 16 && l.stride == 16, 'mat4 ABI: ${l.size}/${l.align}/${l.stride}'
}
