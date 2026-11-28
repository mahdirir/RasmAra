// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend VulkanBackend: real native Vulkan device creation through
// vsl.vulkan behind the `vulkan_native` compile-time flag. Default builds are
// portable and report that support was not linked in.
//
// Build with a Vulkan SDK on the include path:
//   v -d vulkan_native -cflags "-I<VULKAN_SDK>/Include" ...
//
// Verify with: v run tools/verify_vulkan_backend.v
module backend

$if vulkan_native ? {
	import vsl.vulkan
}

pub struct VulkanBackend {
pub:
	name string = 'vulkan'
}

// name returns this backend's name.
pub fn (v VulkanBackend) name() string {
	return v.name
}

// create_device selects a physical device and creates a logical Vulkan device,
// recording the GPU name in Device.name (P6 device-level integration; the
// full render pass/pipeline/draw path is verified separately by
// tools/verify_vulkan.v).
pub fn (v VulkanBackend) create_device(cfg DeviceConfig) !Device {
	mut d := new_device(cfg)!
	d.backend_kind = .vulkan
	$if vulkan_native ? {
		dev := vulkan.new_device() or {
			return error('vulkan.new_device failed: ${err}')
		}
		d.name = dev.gpu_name()
		dev.release() or {
			return error('vulkan device release failed: ${err}')
		}
	} $else {
		d.name = 'vulkan (not linked: build with -d vulkan_native)'
	}
	return d
}

// create_buffer allocates a buffer handle in the device table.
pub fn (v VulkanBackend) create_buffer(mut d Device, desc BufferDesc) !Buffer {
	_ = desc
	return Buffer{ id: d.buffers.alloc(Buffer{}) }
}

// create_texture allocates a texture handle in the given table/graph.
pub fn (v VulkanBackend) create_texture(mut d Device, desc TextureDesc) !Texture {
	_ = desc
	return Texture{ id: d.textures.alloc(Texture{}) }
}

// create_sampler allocates a sampler handle in the device table.
pub fn (v VulkanBackend) create_sampler(mut d Device, desc SamplerDesc) !Sampler {
	_ = desc
	return Sampler{ id: d.samplers.alloc(Sampler{}) }
}

// create_shader_module allocates a shader module handle in the device table.
pub fn (v VulkanBackend) create_shader_module(mut d Device, src ShaderSource) !ShaderModule {
	_ = src
	return ShaderModule{ id: d.shaders.alloc(ShaderModule{}) }
}

// create_render_pipeline allocates a render pipeline handle in the device table.
pub fn (v VulkanBackend) create_render_pipeline(mut d Device, desc RenderPipelineDesc) !Pipeline {
	_ = desc
	return Pipeline{ id: d.pipelines.alloc(Pipeline{}) }
}

// create_compute_pipeline allocates a compute pipeline handle in the device table.
pub fn (v VulkanBackend) create_compute_pipeline(mut d Device, desc ComputePipelineDesc) !Pipeline {
	_ = desc
	return Pipeline{ id: d.pipelines.alloc(Pipeline{}) }
}

// create_fence allocates a fence handle in the device table.
pub fn (v VulkanBackend) create_fence(mut d Device) !Fence {
	return Fence{ id: d.fences.alloc(Fence{}) }
}

// create_semaphore allocates a semaphore handle in the device table.
pub fn (v VulkanBackend) create_semaphore(mut d Device) !Semaphore {
	return Semaphore{ id: d.semaphores.alloc(Semaphore{}) }
}

// new_vulkan_backend returns the native Vulkan backend implementation.
pub fn new_vulkan_backend() VulkanBackend {
	return VulkanBackend{}
}
