import shader

const valid_source = 'struct V { p: vec3<f32> }\n@vertex\nfn vs_main(in: V) -> @builtin(position) vec4<f32> {\n return vec4(in.p, 1.0)\n}\n'

const positioned_error_source = 'struct A { p: f32 }\nfn no_stage(in: A) -> f32 {\n return 1.0\n}\n'

fn test_diagnose_rasm_valid_source_has_no_diagnostics() {
	diags := shader.diagnose_rasm(valid_source, .wgsl)
	assert diags.len == 0
	assert !shader.has_errors(diags)
}

fn test_diagnose_rasm_source_error_keeps_position() {
	diags := shader.diagnose_rasm(positioned_error_source, .wgsl)
	assert diags.len == 1
	d := diags[0]
	assert d.severity == .failure
	assert d.line == 2 && d.col == 1
	assert d.message.contains('a function needs @vertex, @fragment or @compute')
	assert shader.has_errors(diags)
}

fn test_diagnose_rasm_moves_error_code_out_of_message() {
	src := '@compute\n@workgroup_size(1, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n atomic_fence()\n}\n'
	diags := shader.diagnose_rasm(src, .wgsl)
	assert diags.len == 1
	d := diags[0]
	assert d.code == 'RS_ATOM_ORDER', d.code
	assert !d.message.contains('error['), d.message
	assert d.message.contains('atomic_fence'), d.message
}

fn test_diagnose_rasm_target_error_has_no_position() {
	diags := shader.diagnose_rasm(valid_source, .glsl)
	assert diags.len == 1
	d := diags[0]
	assert d.severity == .failure
	assert d.line == 0 && d.col == 0
	assert d.message.contains('only WGSL and Slang targets')
}

fn test_has_errors_only_counts_failures() {
	assert !shader.has_errors([])
	assert !shader.has_errors([shader.ShaderDiagnostic{ severity: .note, message: 'note' }])
	assert !shader.has_errors([shader.ShaderDiagnostic{ severity: .warning, message: 'warn' }])
	assert shader.has_errors([shader.ShaderDiagnostic{ severity: .failure, message: 'bad' }])
	assert shader.has_errors([
		shader.ShaderDiagnostic{ severity: .note, message: 'note' }
		shader.ShaderDiagnostic{ severity: .failure, message: 'bad' }
	])
}
