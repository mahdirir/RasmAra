// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Native Vulkan device creation via vsl.vulkan + Vulkan SDK.
// Build: v -cflags "-I<VULKAN_SDK>/Include" examples/vulkan_device.v
module main

import vsl.vulkan

fn main() {
	dev := vulkan.new_device() or {
		eprintln('vulkan.new_device failed: ${err}')
		return
	}
	println(dev.str())
	println('gpu: ${dev.gpu_name()} (${dev.device_type()})')
	dev.release() or { eprintln('release failed: ${err}') }
}
