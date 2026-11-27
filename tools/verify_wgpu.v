// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Builds and runs examples/wgpu_native_probe.c: wgpu-native instance ->
// adapter -> device creation, printing the adapter the machine selected.
//
// Usage: v run tools/verify_wgpu.v
// Needs a wgpu-native release dir (include/, lib/) on disk: set WGPU_NATIVE_DIR,
// or download https://github.com/gfx-rs/wgpu-native/releases (v29.0.1.1).
// Skips (exit 0) when not found.
module main

import os

fn main() {
	mut dir := os.getenv('WGPU_NATIVE_DIR')
	if dir == '' {
		fallback := os.join_path(os.temp_dir(), 'opencode', 'wgpu')
		if os.exists(os.join_path(fallback, 'include', 'webgpu', 'webgpu.h')) {
			dir = fallback
		}
	}
	if dir == '' || !os.exists(os.join_path(dir, 'include', 'webgpu', 'webgpu.h')) {
		println('SKIP: wgpu-native not found (set WGPU_NATIVE_DIR)')
		return
	}
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	work := os.join_path(os.temp_dir(), 'rasmara_wgpu_verify')
	os.mkdir_all(work) or {}

	src := os.join_path(root, 'examples', 'wgpu_native_probe.c')
	bin := os.join_path(work, 'wgpu_probe.exe')
	implib := os.join_path(dir, 'lib', 'wgpu_native.dll.lib')
	cc := os.find_abs_path_of_executable('gcc') or { 'gcc' }
	cargs := [cc, '-I' + os.join_path(dir, 'include'), src, '-o', bin, implib]
	cr := os.exec_opt(cargs) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	if cr.exit_code != 0 {
		eprintln('FAIL compile: ${cr.output}')
		exit(1)
	}

	// the import lib links against wgpu_native.dll
	old_path := os.getenv('PATH')
	os.setenv('PATH', os.join_path(dir, 'lib') + ';' + old_path, true)
	rr := os.exec_opt([bin]) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	print(rr.output)
	if rr.exit_code != 0 || !rr.output.contains('device: ok') {
		eprintln('FAIL: wgpu adapter/device probe (exit ${rr.exit_code})')
		exit(1)
	}
	println('PASS: wgpu-native instance + adapter + device')
}
