// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend Vulkan offscreen render backend. The full native Vulkan
// path (render pass + graphics pipeline + draw + image->buffer readback +
// pixel assert) is exposed through vulkan_offscreen_pixel_assert() and runs
// against the real GPU when built with:
//   -d vulkan_native -cflags "-D RASMARA_VK_NATIVE -I<SDK>/Include -L<SDK>/Lib -lvulkan-1"
//
// Verify with: v run tools/verify_vulkan_render.v
module backend

$if vulkan_native ? {
	#include "@VMODROOT/backend/vulkan_shim.h"

	fn C.rasmara_vk_offscreen(spv_dir &char) int
}

// vulkan_offscreen_pixel_assert renders a fullscreen red triangle offscreen
// with native Vulkan and asserts all 4x4 readback pixels are opaque red.
// spv_dir must contain tri.vert.spv and tri.frag.spv.
pub fn vulkan_offscreen_pixel_assert(spv_dir string) !bool {
	$if vulkan_native ? {
		return C.rasmara_vk_offscreen(spv_dir.str) == 0
	} $else {
		return error('native Vulkan offscreen renderer not linked: build with -d vulkan_native')
	}
}
