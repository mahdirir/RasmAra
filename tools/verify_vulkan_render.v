// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Compiles examples/tri.{vert,frag} to SPIR-V with the Vulkan SDK, then runs
// examples/vulkan_render_backend.v: RasmAra's own native Vulkan offscreen
// render pass + pipeline + draw + readback + pixel assert.
//
// Usage: v run tools/verify_vulkan_render.v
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
	work := os.join_path(os.temp_dir(), 'rasmara_vk_render_verify')
	os.mkdir_all(work) or {}
	glslang := os.join_path(sdk, 'Bin', 'glslangValidator.exe')

	for sh in ['tri.vert', 'tri.frag'] {
		inp := os.join_path(root, 'examples', sh)
		out := os.join_path(work, '${sh}.spv')
		r := os.exec_opt([glslang, '-V', inp, '-o', out]) or {
			eprintln('FAIL glslang ${sh}: ${err.msg()}')
			exit(1)
		}
		if r.exit_code != 0 {
			eprintln('FAIL glslang ${sh}: ${r.output}')
			exit(1)
		}
	}

	exe := os.join_path(work, 'vulkan_render_backend.exe')
	inc := os.join_path(sdk, 'Include')
	lib := os.join_path(sdk, 'Lib')
	cflags := '-D RASMARA_VK_NATIVE -I${inc} -L${lib} -lvulkan-1'
	src := os.join_path(root, 'examples', 'vulkan_render_backend.v')
	mut vargs := ['v', '-d', 'vulkan_native', '-cflags', cflags, src, '-o', exe]
	b := os.exec_opt(vargs) or {
		eprintln('FAIL build: ${err.msg()}')
		exit(1)
	}
	if b.exit_code != 0 {
		eprintln('FAIL build: ${b.output}')
		exit(1)
	}

	r := os.exec_opt([exe, work]) or {
		eprintln('FAIL run: ${err.msg()}')
		exit(1)
	}
	print(r.output)
	if r.exit_code != 0 || !r.output.contains('PIXEL ASSERT OK') || !r.output.contains('PASS: RasmAra') {
		eprintln('FAIL: native Vulkan pixel assert did not pass (exit ${r.exit_code})')
		exit(1)
	}
	println('PASS: RasmAra backend native Vulkan offscreen pipeline + readback + pixel assert')
}
