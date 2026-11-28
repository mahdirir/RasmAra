// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
// wgpu-native device creation through the rasmara.backend WgpuBackend.
// Build (see tools/verify_wgpu_backend.v):
//   v -d wgpu_native -cflags "-D RASMARA_WGPU_NATIVE -I<dir>/include -L<dir>/lib -lwgpu_native" examples/wgpu_device.v
module main

import rasmara.backend

fn main() {
	b := backend.new_wgpu_backend()
	d := b.create_device(backend.DeviceConfig{ backend: .wgpu }) or {
		eprintln('wgpu device failed: ${err}')
		return
	}
	println('backend: ${b.name()}')
	println('device: ${d.name}')
	b.shutdown()
}
