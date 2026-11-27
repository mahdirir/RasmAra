// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Generates shader/glsl/shadow_depth.h with symbol prefixing (`-m shadow`).
// Plain `v shader` cannot pass `--module`, and an unprefixed header would
// collide with pbr.h (vs_params_t / vs_source_glsl430) if both are ever
// included in one C translation unit (combined shadowed-PBR).
// Usage: v run tools/shadow_shader.v
module main

import os

fn main() {
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	candidates := [
		os.join_path(os.home_dir(), '.cache', 'v', 'vshader.exe', 'sokol-shdc.exe'),
		os.join_path(os.temp_dir(), 'vshader.exe', 'sokol-shdc.exe'),
	]
	mut shdc := ''
	for c in candidates {
		if os.exists(c) {
			shdc = c
			break
		}
	}
	if shdc == '' {
		eprintln('sokol-shdc not found (tried: ${candidates}); run `v shader shader/glsl/pbr.glsl -l glsl430` first')
		exit(1)
	}
	input := os.join_path(root, 'shader', 'glsl', 'shadow_depth.glsl')
	output := os.join_path(root, 'shader', 'glsl', 'shadow_depth.h')
	args := [shdc, '-i', input, '-o', output, '-l', 'glsl430', '-m', 'shadow']
	res := os.exec_opt(args) or {
		eprintln(err.msg())
		exit(1)
	}
	if res.exit_code != 0 {
		eprintln(res.output)
		exit(res.exit_code)
	}
	println('generated ${output} (module prefix: shadow)')
}
