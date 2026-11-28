// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
// Runs RasmAra's native Vulkan offscreen render + readback + pixel assert.
// Usage: vulkan_render_backend <dir-with-tri.vert.spv-and-tri.frag.spv>
module main

import os
import rasmara.backend

fn main() {
	if os.args.len < 2 {
		eprintln('usage: vulkan_render_backend <spirv-dir>')
		exit(2)
	}
	ok := backend.vulkan_offscreen_pixel_assert(os.args[1]) or {
		eprintln('vulkan offscreen failed: ${err.msg()}')
		exit(3)
	}
	if !ok {
		exit(4)
	}
	println('PASS: RasmAra native Vulkan offscreen pixel assert')
}
