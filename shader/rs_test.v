import shader

const spec_example = '
struct VertexIn { position: vec3<f32>; normal: vec3<f32>; uv: vec2<f32> }
struct VertexOut { @builtin(position) pos: vec4<f32>; @location(0) n: vec3<f32>; @location(1) uv: vec2<f32> }

@vertex
fn vs_main(in: VertexIn) -> VertexOut {
    mut out: VertexOut
    out.pos = vec4(in.position, 1.0)
    out.n = in.normal
    out.uv = in.uv
    return out
}

@fragment
fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
    return vec4(in.n * 0.5 + 0.5, 1.0)
}
'

const expected_wgsl = 'struct VertexIn {
  @location(0) position: vec3<f32>,
  @location(1) normal: vec3<f32>,
  @location(2) uv: vec2<f32>,
}

struct VertexOut {
  @builtin(position) pos: vec4<f32>,
  @location(0) n: vec3<f32>,
  @location(1) uv: vec2<f32>,
}

@vertex
fn vs_main(in: VertexIn) -> VertexOut {
  var out: VertexOut;
  out.pos = vec4<f32>(in.position, 1.0);
  out.n = in.normal;
  out.uv = in.uv;
  return out;
}

@fragment
fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
  return vec4<f32>(in.n * 0.5 + 0.5, 1.0);
}
'

fn test_compile_spec_example_to_wgsl() {
	out := shader.compile_rasm(spec_example, .wgsl) or { panic(err.msg()) }
	assert out == expected_wgsl, 'unexpected WGSL output:\n${out}'
}

fn test_bad_type_reports_line() {
	src := 'struct A { p: f32 }\nstruct B { q: vec9<f32> }\n'
	err_msg := shader.compile_rasm(src, .wgsl) or {
		assert err.msg().contains('line 2, col'), 'expected a line and column, got: ${err.msg()}'
		assert err.msg().contains('vec9'), 'expected the bad type name, got: ${err.msg()}'
		return
	}
	panic('expected a type error, got: ${err_msg}')
}

fn test_implicit_conversion_rejected() {
	src := 'struct A { p: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let x: f32 = 1\n return vec4(x, x, x, 1.0)\n}\n'
	_ = shader.compile_rasm(src, .wgsl) or {
		assert err.msg().contains('f32'), 'expected a type mismatch mentioning f32: ${err.msg()}'
		return
	}
	panic('expected an implicit-conversion error')
}

fn test_unsupported_target_rejected() {
	msg := shader.compile_rasm(spec_example, .glsl) or {
		assert err.msg().contains('WGSL') && err.msg().contains('Slang'), 'unexpected error: ${err.msg()}'
		return
	}
	panic('unsupported target was accepted: ${msg}')
}

fn test_lex_error_reports_position() {
	_ = shader.compile_rasm('struct A { p: f32 } $', .wgsl) or {
		assert err.msg().contains('line 1'), 'expected a position in: ${err.msg()}'
		return
	}
	panic('expected a lex error')
}
