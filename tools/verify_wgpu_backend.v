// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Builds and runs examples/wgpu_device.v with rasmara.backend.WgpuBackend
// linked against wgpu-native, and asserts a real adapter/device is reported.
//
// Usage: v run tools/verify_wgpu_backend.v
// Needs WGPU_NATIVE_DIR (or a wgpu-native release in the temp fallback dir);
// skips with exit 0 when wgpu-native is not installed.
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
	work := os.join_path(os.temp_dir(), 'rasmara_wgpu_backend_verify')
	os.mkdir_all(work) or {}
	exe := os.join_path(work, 'wgpu_device.exe')

	inc := os.join_path(dir, 'include')
	lib := os.join_path(dir, 'lib')
	cflags := '-D RASMARA_WGPU_NATIVE -I${inc} -L${lib} -lwgpu_native'
	src := os.join_path(root, 'examples', 'wgpu_device.v')
	mut vargs := ['v', '-d', 'wgpu_native', '-cflags', cflags, src, '-o', exe]
	r := os.exec_opt(vargs) or {
		eprintln('FAIL build: ${err.msg()}')
		exit(1)
	}
	if r.exit_code != 0 {
		eprintln('FAIL build: ${r.output}')
		exit(1)
	}

	os.setenv('PATH', lib + ';' + os.getenv('PATH'), true)
	rr := os.exec_opt([exe]) or {
		eprintln('FAIL run: ${err.msg()}')
		exit(1)
	}
	print(rr.output)
	if rr.exit_code != 0 || !rr.output.contains('backend: wgpu') || !rr.output.contains('device: ') {
		eprintln('FAIL: WgpuBackend did not report a real device (exit ${rr.exit_code})')
		exit(1)
	}
	println('PASS: rasmara.backend WgpuBackend created a native wgpu device')
}
