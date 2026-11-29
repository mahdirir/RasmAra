import shader

fn ok_lang(src string, target shader.ShaderLang) string {
	return shader.compile_rasm(src, target) or { panic(err.msg()) }
}

fn err_lang(src string, target shader.ShaderLang) string {
	out := shader.compile_rasm(src, target) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

const range_src = 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut total: f32 = 0.0\n for i in 0 .. 4 {\n  total = total + f32(i)\n }\n return total\n}\n'

// A: V-style `for i in a .. b` lowers to a counted loop on both targets.
fn test_for_range_wgsl() {
	out := ok_lang(range_src, .wgsl)
	assert out.contains('for (var i: i32 = 0; i < 4; i = i + 1) {'), 'got:\n${out}'
	assert out.contains('total = total + f32(i);'), 'got:\n${out}'
}

fn test_for_range_slang() {
	out := ok_lang(range_src, .slang)
	assert out.contains('for (int i = 0; i < 4; i = i + 1) {'), 'got:\n${out}'
}

// B: `for cond {}` is the V spelling of while; break/continue are statements.
fn test_for_condition_wgsl() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut x: f32 = in.x\n for x > 0.0 {\n  x = x - 0.25\n  if x < 0.1 { break }\n }\n return x\n}\n'
	out := ok_lang(src, .wgsl)
	assert out.contains('while x > 0.0 {'), 'got:\n${out}'
	assert out.contains('break;'), 'got:\n${out}'
}

fn test_for_condition_slang() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut x: f32 = in.x\n for x > 0.0 {\n  x = x - 0.25\n }\n return x\n}\n'
	out := ok_lang(src, .slang)
	assert out.contains('while (x > 0.0) {'), 'got:\n${out}'
}

fn test_non_bool_for_condition_rejected() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n for in.x {\n  break\n }\n return in.x\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('bool'), 'got: ${msg}'
}

fn test_range_bounds_must_be_integers() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n for i in 0.0 .. 4.0 { break }\n return in.x\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('i32'), 'got: ${msg}'
}

// C: enums lower to integer constants; matches lower to switch.
fn test_enum_match_return_wgsl() {
	src := 'enum Color { red, green, blue }\nstruct A { c: Color }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return match in.c {\n  .red => 1.0,\n  .green => 0.5,\n  else => 0.0,\n }\n}\n'
	out := ok_lang(src, .wgsl)
	assert out.contains('const Color_red: i32 = 0;'), 'got:\n${out}'
	assert out.contains('c: i32,'), 'got:\n${out}'
	assert out.contains('switch in.c {'), 'got:\n${out}'
	assert out.contains('case 0: {'), 'got:\n${out}'
	assert out.contains('return 1.0;'), 'got:\n${out}'
	assert out.contains('default: {'), 'got:\n${out}'
}

fn test_enum_match_return_slang() {
	src := 'enum Color { red, green }\nstruct A { c: Color }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return match in.c {\n  .red => 1.0,\n  else => 0.0,\n }\n}\n'
	out := ok_lang(src, .slang)
	assert out.contains('enum Color {'), 'got:\n${out}'
	assert out.contains('switch (in.c) {'), 'got:\n${out}'
	assert out.contains('case 0: {'), 'got:\n${out}'
	assert out.contains('break;'), 'got:\n${out}'
}

fn test_match_initializer_lowering() {
	src := 'enum Mode { off, on }\nstruct A { m: Mode }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n let x: f32 = match in.m {\n  .off => 0.0,\n  else => 1.0,\n }\n return x\n}\n'
	wgsl := ok_lang(src, .wgsl)
	assert wgsl.contains('var x: f32;'), 'WGSL needs a mutable switch slot:\n${wgsl}'
	assert wgsl.contains('x = 0.0;'), 'got:\n${wgsl}'
	slang := ok_lang(src, .slang)
	assert slang.contains('float x;'), 'got:\n${slang}'
	assert slang.contains('x = 1.0;'), 'got:\n${slang}'
}

fn test_match_statement_arm_blocks() {
	src := 'enum E { a, b }\nstruct A { e: E }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n mut y: f32 = 0.0\n match in.e {\n  .a => { y = 1.0 }\n  else => { y = 2.0 }\n }\n return y\n}\n'
	out := ok_lang(src, .wgsl)
	assert out.contains('switch in.e {'), 'got:\n${out}'
	assert out.contains('y = 1.0;'), 'got:\n${out}'
	assert out.contains('y = 2.0;'), 'got:\n${out}'
}

fn test_nonexhaustive_match_rejected() {
	src := 'enum E { a, b }\nstruct A { e: E }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return match in.e {\n  .a => 1.0,\n }\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('non-exhaustive'), 'got: ${msg}'
}

fn test_unknown_match_variant_rejected() {
	src := 'enum E { a, b }\nstruct A { e: E }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return match in.e {\n  .a => 1.0,\n  .c => 0.0,\n  else => 0.0,\n }\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('unknown variant'), 'got: ${msg}'
}

fn test_match_subject_must_be_enum() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return match in.x {\n  .a => 1.0,\n  else => 0.0,\n }\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('enum'), 'got: ${msg}'
}

// D: array<T,N> indexing with constant bounds checks.
const array_src = 'struct A { vals: array<f32, 4> }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.vals[1]\n}\n'

fn test_array_type_and_index_wgsl() {
	out := ok_lang(array_src, .wgsl)
	assert out.contains('vals: array<f32, 4>,'), 'got:\n${out}'
	assert out.contains('return in.vals[1];'), 'got:\n${out}'
}

fn test_array_type_and_index_slang() {
	out := ok_lang(array_src, .slang)
	assert out.contains('float vals[4]'), 'got:\n${out}'
	assert out.contains('return in.vals[1];'), 'got:\n${out}'
}

fn test_array_constant_out_of_bounds_rejected() {
	src := 'struct A { vals: array<f32, 4> }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.vals[9]\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('out of bounds'), 'got: ${msg}'
}

fn test_array_bad_length_rejected() {
	src := 'struct A { vals: array<f32> }\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('length'), 'got: ${msg}'
}

// E: texture/sampler bindings and the texture() sampling builtin.
const texture_src = '@group(0) @binding(1) let tex: texture2d<f32>\n@group(0) @binding(2) let samp: sampler\nstruct A { uv: vec2<f32> }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return texture(tex, samp, in.uv)\n}\n'

fn test_texture_bindings_wgsl() {
	out := ok_lang(texture_src, .wgsl)
	assert out.contains('@group(0) @binding(1) var tex: texture_2d<f32>;'), 'got:\n${out}'
	assert out.contains('@group(0) @binding(2) var samp: sampler;'), 'got:\n${out}'
	assert out.contains('textureSample(tex, samp, in.uv)'), 'got:\n${out}'
}

fn test_texture_bindings_slang() {
	out := ok_lang(texture_src, .slang)
	assert out.contains('Texture2D<float> tex : register(t1, space0);'), 'got:\n${out}'
	assert out.contains('SamplerState samp : register(s2, space0);'), 'got:\n${out}'
	assert out.contains('tex.Sample(samp, in.uv)'), 'got:\n${out}'
}

fn test_texture_missing_binding_rejected() {
	src := 'let tex: texture2d<f32>\nstruct A { uv: vec2<f32> }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return texture(tex, tex, in.uv)\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('@group'), 'got: ${msg}'
}

fn test_texture_call_types_checked() {
	src := '@group(0) @binding(1) let tex: texture2d<f32>\n@group(0) @binding(2) let samp: sampler\nstruct A { uv: vec2<f32> }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return texture(samp, tex, in.uv)\n}\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('texture()'), 'got: ${msg}'
}

fn test_texture_attribute_validation() {
	msg := err_lang('@group(-1) @binding(0) let tex: texture2d<f32>\n', .wgsl)
	assert msg.contains('@group'), 'got: ${msg}'
}

// F: import/pub/export parse and validate; multi-module compilation mangles
// exported names and concatenates sources.
fn test_import_is_validated_and_commented() {
	src := 'import util\nstruct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.x\n}\n'
	out := ok_lang(src, .wgsl)
	assert out.contains('// import util'), 'got:\n${out}'
	assert out.contains('fn f(in: A)'), 'single-file output changed:\n${out}'
}

fn test_duplicate_import_rejected() {
	src := 'import util\nimport util\n'
	msg := err_lang(src, .wgsl)
	assert msg.contains('duplicate import'), 'got: ${msg}'
}

fn test_export_modifier_parsed() {
	src := 'export struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.x\n}\n'
	out := ok_lang(src, .wgsl)
	assert out.contains('struct A {'), 'got:\n${out}'
	assert out.contains('fn f(in: A)'), 'got:\n${out}'
}

fn test_modules_concatenate_with_mangling() {
	mods := [
		shader.RasmModule{
			name: 'util'
			src:  'pub struct Shared { x: f32 }\n'
		},
		shader.RasmModule{
			name: 'main'
			src:  'import util\npub struct Shared { y: f32 }\n@fragment\nfn f(in: Shared) -> @location(0) f32 {\n return in.y\n}\n'
		},
	]
	out := shader.compile_rasm_modules(mods, .wgsl) or { panic(err.msg()) }
	assert out.contains('// module util'), 'got:\n${out}'
	assert out.contains('struct util_Shared {'), 'got:\n${out}'
	assert out.contains('struct main_Shared {'), 'got:\n${out}'
	assert out.contains('fn f(in: main_Shared)'), 'reference was not mangled:\n${out}'
}

fn test_modules_reject_unknown_import() {
	mods := [shader.RasmModule{
		name: 'main'
		src:  'import missing\nstruct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) f32 {\n return in.x\n}\n'
	}]
	msg := shader.compile_rasm_modules(mods, .wgsl) or {
		assert err.msg().contains('unknown import'), 'got: ${err.msg()}'
		return
	}
	panic('unknown import was accepted: ${msg}')
}

fn test_modules_reject_duplicate_names() {
	mods := [
		shader.RasmModule{ name: 'a', src: '' },
		shader.RasmModule{ name: 'a', src: '' },
	]
	msg := shader.compile_rasm_modules(mods, .slang) or {
		assert err.msg().contains('duplicate module'), 'got: ${err.msg()}'
		return
	}
	panic('duplicate module was accepted: ${msg}')
}
