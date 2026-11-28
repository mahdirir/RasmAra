// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
// Native Vulkan device creation through rasmara.backend.VulkanBackend.
// Build (see tools/verify_vulkan_backend.v):
//   v -d vulkan_native -cflags "-I<VULKAN_SDK>/Include" examples/vulkan_backend_device.v
module main

import rasmara.backend

fn main() {
	b := backend.new_vulkan_backend()
	d := b.create_device(backend.DeviceConfig{ backend: .vulkan }) or {
		eprintln('vulkan device failed: ${err}')
		return
	}
	println('backend: ${b.name()}')
	println('device: ${d.name}')
}
