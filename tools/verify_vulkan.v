// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Builds and runs examples/vulkan_offscreen.c: native Vulkan
// render-pass + graphics pipeline + draw + image->buffer readback +
// pixel assert (4x4 all red) against the installed Vulkan SDK and GPU.
//
// Usage: v run tools/verify_vulkan.v
// Skips (exit 0) when no Vulkan SDK is found; set VULKAN_SDK to override.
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
	work := os.join_path(os.temp_dir(), 'rasmara_vulkan_verify')
	os.mkdir_all(work) or {}

	glslang := os.join_path(sdk, 'Bin', 'glslangValidator.exe')
	src := os.join_path(root, 'examples', 'vulkan_offscreen.c')
	bin := os.join_path(work, 'vk_offscreen.exe')

	for sh in ['tri.vert', 'tri.frag'] {
		inp := os.join_path(root, 'examples', sh)
		out := os.join_path(work, '${sh}.spv')
		r := os.exec_opt([glslang, '-V', inp, '-o', out]) or {
			eprintln('FAIL: ${err.msg()}')
			exit(1)
		}
		if r.exit_code != 0 {
			eprintln('FAIL glslang ${sh}: ${r.output}')
			exit(1)
		}
	}

	cc := os.find_abs_path_of_executable('gcc') or { 'gcc' }
	cargs := [cc, '-I' + os.join_path(sdk, 'Include'), '-L' + os.join_path(sdk, 'Lib'), src, '-o',
		bin, '-lvulkan-1']
	cr := os.exec_opt(cargs) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	if cr.exit_code != 0 {
		eprintln('FAIL compile: ${cr.output}')
		exit(1)
	}

	rr := os.exec_opt([bin, work]) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	print(rr.output)
	if rr.exit_code != 0 || !rr.output.contains('PIXEL ASSERT OK') {
		eprintln('FAIL: pixel assert did not pass (exit ${rr.exit_code})')
		exit(1)
	}
	println('PASS: native Vulkan render + readback + pixel assert')
}
