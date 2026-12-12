// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Runs examples/compute_exec.v against the Vulkan SDK: a Rasm compute shader
// is compiled to Slang and SPIR-V, dispatched on the GPU and its numerical
// result is asserted. Skips (exit 0) when no Vulkan SDK is found; set
// VULKAN_SDK to override.
//
// Usage: v run tools/verify_compute_exec.v
module main

import os

fn main() {
	mut sdk := os.getenv('VULKAN_SDK')
	if sdk == '' {
		probe := os.join_path(os.home_dir(), 'scoop', 'apps', 'vulkan', 'current')
		if os.exists(os.join_path(probe, 'Include', 'vulkan', 'vulkan.h')) {
			sdk = probe
		}
	}
	if sdk == '' || !os.exists(os.join_path(sdk, 'Include', 'vulkan', 'vulkan.h')) {
		println('SKIP: no Vulkan SDK (set VULKAN_SDK)')
		return
	}
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	work := os.join_path(os.temp_dir(), 'rasmara_compute_exec_verify')
	os.mkdir_all(work) or {}
	exe := os.join_path(work, 'compute_exec.exe')
	src := os.join_path(root, 'examples', 'compute_exec.v')
	inc := os.join_path(sdk, 'Include')
	r := os.exec_opt(['v', '-cflags', '-I${inc}', src, '-o', exe]) or {
		eprintln('FAIL build: ${err.msg()}')
		exit(1)
	}
	if r.exit_code != 0 {
		eprintln('FAIL build: ${r.output}')
		exit(1)
	}
	rr := os.exec_opt([exe]) or {
		eprintln('FAIL run: ${err.msg()}')
		exit(1)
	}
	print(rr.output)
	if rr.exit_code != 0 || !rr.output.contains('PASS: Rasm compute shader executed on the GPU') {
		eprintln('FAIL: compute execution did not pass (exit ${rr.exit_code})')
		exit(1)
	}
}
