import rasmara.shader

fn test_transpile_mut_to_var() {
	src := 'mut x: f32 = 1.0;'
	out := shader.transpile(src)
	assert out == 'var x: f32 = 1.0;'
}

fn test_transpile_struct() {
	src := 'struct V { pos: vec3<f32> }'
	out := shader.transpile(src)
	assert out == src
}

fn test_lex() {
	toks := shader.lex('fn main() {}')
	assert toks.len > 0
}
