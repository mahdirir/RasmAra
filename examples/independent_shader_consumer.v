// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Independent RasmShader consumer: compiles a .rasm file to WGSL and Slang
// using only the reusable compiler interface. It imports no RasmAra graphics
// runtime (no device, window, scene, material or renderer) and needs no GPU.
//
// Usage:
//   v run examples/independent_shader_consumer.v [path/to/shader.rasm]
module main

import os
import rasmara.shader

const sample_rasm = 'struct V { p: vec3<f32> }\n@vertex\nfn vs_main(in: V) -> @builtin(position) vec4<f32> {\n return vec4(in.p, 1.0)\n}\n'

@[noreturn]
fn fail(msg string) {
	eprintln('FAIL: ${msg}')
	exit(1)
}

fn main() {
	mut src := sample_rasm
	if os.args.len > 1 {
		src = os.read_file(os.args[1]) or { fail('cannot read ${os.args[1]}: ${err}') }
	}
	wgsl, wgsl_artifact := shader.compile_rasm_artifact(src, .wgsl) or {
		fail('WGSL lowering: ${err.msg()}')
	}
	slang, slang_artifact := shader.compile_rasm_artifact(src, .slang) or {
		fail('Slang lowering: ${err.msg()}')
	}
	if !wgsl_artifact.supported() || !slang_artifact.supported() {
		fail('unsupported artifact schema')
	}
	if wgsl_artifact.entry_points.len == 0 || wgsl_artifact.entry_points.len != slang_artifact.entry_points.len {
		fail('entry-point metadata differs between targets')
	}
	ep := wgsl_artifact.entry_point('vs_main') or { fail('vs_main missing from metadata') }
	if ep.stage != .vertex {
		fail('vs_main has stage ${ep.stage}, expected vertex')
	}
	if !wgsl.contains('fn vs_main') || !slang.contains('[shader("vertex")]') {
		fail('unexpected emitter output')
	}
	println('PASS: independent consumer compiled .rasm to WGSL and Slang without a graphics runtime')
}
