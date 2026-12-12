// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Compiles every shader/glsl/*.glsl to every shipping dialect, including the
// web targets (wgsl, glsl300es), into a temp dir - it never overwrites the
// checked-in headers (plain `v shader` regenerates ALL headers in shader/glsl,
// and shadow_depth.glsl needs its `-m shadow` prefix).
//
// Usage: v run tools/verify_shader_targets.v
module main

import os

const dialects = ['glsl430', 'glsl410', 'glsl300es', 'wgsl', 'hlsl5', 'metal_macos']!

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
		println('SKIP: sokol-shdc not found (run `v shader shader/glsl/pbr.glsl -l glsl430` once)')
		return
	}
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	indir := os.join_path(root, 'shader', 'glsl')
	work := os.join_path(os.temp_dir(), 'rasmara_shader_targets')
	os.mkdir_all(work) or {}

	files := os.ls(indir) or { []string{} }
	shaders := files.filter(it.ends_with('.glsl'))
	if shaders.len == 0 {
		println('SKIP: no .glsl inputs')
		return
	}
	mut fails := 0
	mut total := 0
	for sh in shaders {
		mut base := [shdc, '-i', os.join_path(indir, sh)]
		// keep the module prefix that makes shadow_depth.h coexist with pbr.h
		if sh.starts_with('shadow_') {
			base << '-m'
			base << 'shadow'
		}
		for d in dialects {
			total++
			out := os.join_path(work, '${sh}.${d}.h')
			mut args := base.clone()
			args << ['-l', d, '-o', out]
			r := os.exec_opt(args) or {
				eprintln('FAIL ${sh} [${d}]: ${err.msg()}')
				fails++
				continue
			}
			if r.exit_code != 0 || !os.exists(out) {
				eprintln('FAIL ${sh} [${d}]: ${r.output.trim_string_right('\n')}')
				fails++
			}
		}
	}
	if fails > 0 {
		eprintln('FAIL: ${fails}/${total} shader targets failed')
		exit(1)
	}
	println('PASS: ${total} shader compilations (${shaders.len} shaders x ${dialects.len} dialects, incl. wgsl + glsl300es)')
}
