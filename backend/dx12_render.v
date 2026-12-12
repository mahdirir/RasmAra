// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend Direct3D 12 offscreen render backend. The native D3D12 path
// (device -> command queue -> command list -> descriptor heap -> upload/readback
// buffers -> pixel assert) is exposed through dx12_offscreen_pixel_assert() and
// runs against the real GPU when built with:
//   -d dx12_native -cflags "-ld3d12 -ldxgi -ld3dcompiler"
//
// Verify with: v run tools/verify_dx12_render.v (follow-up)
module backend

const dx12_render_not_linked_msg = 'native Direct3D 12 offscreen renderer not linked: build with -d dx12_native'

$if dx12_native ? {
	#include "@VMODROOT/backend/dx12_shim.h"

	fn C.rasmara_dx12_offscreen(spv_dir &char) int
}

// dx12_offscreen_pixel_assert renders a fullscreen red triangle offscreen with
// native Direct3D 12 and asserts all 4x4 readback pixels are opaque red.
// spv_dir is accepted for API parity; the D3D12 path compiles its own shaders.
pub fn dx12_offscreen_pixel_assert(spv_dir string) !bool {
	$if dx12_native ? {
		return C.rasmara_dx12_offscreen(spv_dir.str) == 0
	} $else {
		return error(dx12_render_not_linked_msg)
	}
}
