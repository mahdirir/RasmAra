// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend WgpuBackend: real wgpu-native device creation behind the
// `wgpu_native` compile-time flag. Without the flag the same API is available
// but reports that support was not linked in, so default builds stay portable.
//
// Build with wgpu-native (v29.0.1.1) on the include/lib paths:
//   v -d wgpu_native -cflags "-D RASMARA_WGPU_NATIVE -I<dir>/include -L<dir>/lib -lwgpu_native" ...
// The wgpu_native.dll must be on PATH at runtime.
//
// Verify with: v run tools/verify_wgpu_backend.v
module backend

#include "@VMODROOT/backend/wgpu_shim.h"

$if wgpu_native ? {
	fn C.rasmara_wgpu_create(out &char, cap int) int
	fn C.rasmara_wgpu_destroy()
}

pub struct WgpuBackend {
pub:
	name string = 'wgpu'
}

// name returns this backend's name.
pub fn (w WgpuBackend) name() string {
	return w.name
}

// create_device requests a high-performance adapter and a device from
// wgpu-native, then records the adapter name in Device.name.
pub fn (w WgpuBackend) create_device(cfg DeviceConfig) !Device {
	mut d := new_device(cfg)!
	d.backend_kind = .wgpu
	$if wgpu_native ? {
		mut name_buf := []u8{len: 256}
		if C.rasmara_wgpu_create(unsafe { &name_buf[0] }, name_buf.len) == 0 {
			C.rasmara_wgpu_destroy()
			return error('wgpu-native: no adapter/device available')
		}
		d.name = unsafe { cstring_to_vstring(&name_buf[0]) }
	} $else {
		d.name = 'wgpu (not linked: build with -d wgpu_native)'
	}
	return d
}

// create_buffer allocates a buffer handle in the device table.
pub fn (w WgpuBackend) create_buffer(mut d Device, desc BufferDesc) !Buffer {
	_ = desc
	return Buffer{ id: d.buffers.alloc(Buffer{}) }
}

// create_texture allocates a texture handle in the given table/graph.
pub fn (w WgpuBackend) create_texture(mut d Device, desc TextureDesc) !Texture {
	_ = desc
	return Texture{ id: d.textures.alloc(Texture{}) }
}

// create_sampler allocates a sampler handle in the device table.
pub fn (w WgpuBackend) create_sampler(mut d Device, desc SamplerDesc) !Sampler {
	_ = desc
	return Sampler{ id: d.samplers.alloc(Sampler{}) }
}

// create_shader_module allocates a shader module handle in the device table.
pub fn (w WgpuBackend) create_shader_module(mut d Device, src ShaderSource) !ShaderModule {
	_ = src
	return ShaderModule{ id: d.shaders.alloc(ShaderModule{}) }
}

// create_render_pipeline allocates a render pipeline handle in the device table.
pub fn (w WgpuBackend) create_render_pipeline(mut d Device, desc RenderPipelineDesc) !Pipeline {
	_ = desc
	return Pipeline{ id: d.pipelines.alloc(Pipeline{}) }
}

// create_compute_pipeline allocates a compute pipeline handle in the device table.
pub fn (w WgpuBackend) create_compute_pipeline(mut d Device, desc ComputePipelineDesc) !Pipeline {
	_ = desc
	return Pipeline{ id: d.pipelines.alloc(Pipeline{}) }
}

// create_fence allocates a fence handle in the device table.
pub fn (w WgpuBackend) create_fence(mut d Device) !Fence {
	return Fence{ id: d.fences.alloc(Fence{}) }
}

// create_semaphore allocates a semaphore handle in the device table.
pub fn (w WgpuBackend) create_semaphore(mut d Device) !Semaphore {
	return Semaphore{ id: d.semaphores.alloc(Semaphore{}) }
}

// shutdown releases the wgpu instance, adapter and device (no-op otherwise).
pub fn (w WgpuBackend) shutdown() {
	$if wgpu_native ? {
		C.rasmara_wgpu_destroy()
	}
}

// new_wgpu_backend returns the wgpu-native backend implementation.
pub fn new_wgpu_backend() WgpuBackend {
	return WgpuBackend{}
}
