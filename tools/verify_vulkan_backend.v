// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Builds and runs examples/vulkan_backend_device.v with rasmara.backend's
// VulkanBackend linked against the Vulkan SDK, and asserts a real GPU is
// reported. Skips (exit 0) when no Vulkan SDK is found; set VULKAN_SDK.
//
// Usage: v run tools/verify_vulkan_backend.v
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
	work := os.join_path(os.temp_dir(), 'rasmara_vulkan_backend_verify')
	os.mkdir_all(work) or {}
	exe := os.join_path(work, 'vulkan_backend_device.exe')

	inc := os.join_path(sdk, 'Include')
	cflags := '-I${inc}'
	src := os.join_path(root, 'examples', 'vulkan_backend_device.v')
	mut vargs := ['v', '-d', 'vulkan_native', '-cflags', cflags, src, '-o', exe]
	r := os.exec_opt(vargs) or {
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
	if rr.exit_code != 0 || !rr.output.contains('backend: vulkan') || !rr.output.contains('device: ')
		|| rr.output.contains('not linked') {
		eprintln('FAIL: VulkanBackend did not report a real device (exit ${rr.exit_code})')
		exit(1)
	}
	println('PASS: rasmara.backend VulkanBackend created a native Vulkan device')
}
