// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Generates the sokol-shdc headers whose symbols must carry a module prefix.
// Plain `v shader` cannot pass `--module` and it regenerates EVERY .glsl in
// shader/glsl/ - an unprefixed header collides with pbr.h (vs_params_t,
// vs_source_glsl430) because V emits one C translation unit per program.
//
// Usage: v run tools/gen_shader.v
module main

import os

const prefixed = {
	'shadow_depth.glsl':   'shadow'
	'gbuffer.glsl':        'gbuf'
	'deferred_light.glsl': 'dlight'
}

// pbr.h is the only unprefixed header; it must be regenerated as well when
// the shared shader annotations change.
const unprefixed = ['pbr.glsl']!

fn main() {
	mut shdc := ''
	for c in [
		os.join_path(os.home_dir(), '.cache', 'v', 'vshader.exe', 'sokol-shdc.exe'),
		os.join_path(os.temp_dir(), 'vshader.exe', 'sokol-shdc.exe'),
	] {
		if os.exists(c) {
			shdc = c
			break
		}
	}
	if shdc == '' {
		eprintln('sokol-shdc not found; run `v shader shader/glsl/pbr.glsl -l glsl430` once')
		exit(1)
	}
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	indir := os.join_path(root, 'shader', 'glsl')
	for name, module_name in prefixed {
		inp := os.join_path(indir, name)
		out := os.join_path(indir, name.replace('.glsl', '.h'))
		args := [shdc, '-i', inp, '-o', out, '-l', 'glsl430', '-m', module_name]
		r := os.exec_opt(args) or {
			eprintln('FAIL ${name}: ${err.msg()}')
			exit(1)
		}
		if r.exit_code != 0 {
			eprintln('FAIL ${name}: ${r.output}')
			exit(1)
		}
		println('generated ${name} -> module prefix "${module_name}"')
	}
	for name in unprefixed {
		inp := os.join_path(indir, name)
		out := os.join_path(indir, name.replace('.glsl', '.h'))
		args := [shdc, '-i', inp, '-o', out, '-l', 'glsl430']
		r := os.exec_opt(args) or {
			eprintln('FAIL ${name}: ${err.msg()}')
			exit(1)
		}
		if r.exit_code != 0 {
			eprintln('FAIL ${name}: ${r.output}')
			exit(1)
		}
		println('generated ${name} -> no module prefix')
	}
}
