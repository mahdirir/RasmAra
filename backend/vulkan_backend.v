// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend.vulkan: native Vulkan backend scaffold (P6).
// Compiles without the Vulkan SDK; GPU ops are not yet implemented.
// Plan: reuse vsl/vulkan device/buffer patterns + extend for swapchain,
// render pass, pipelines, bindless, RT. See SPEC.md section 5.
module backend

pub struct VulkanBackend {
pub:
	name string = 'vulkan'
}

pub fn (v VulkanBackend) name() string {
	return 'vulkan'
}

pub fn (v VulkanBackend) create_device(cfg DeviceConfig) !Device {
	return error('vulkan backend: not implemented (P6); requires Vulkan SDK')
}

pub fn (v VulkanBackend) create_buffer(mut d Device, desc BufferDesc) !Buffer {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_texture(mut d Device, desc TextureDesc) !Texture {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_sampler(mut d Device, desc SamplerDesc) !Sampler {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_shader_module(mut d Device, src ShaderSource) !ShaderModule {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_render_pipeline(mut d Device, desc RenderPipelineDesc) !Pipeline {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_compute_pipeline(mut d Device, desc ComputePipelineDesc) !Pipeline {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_fence(mut d Device) !Fence {
	return error('vulkan backend: not implemented (P6)')
}

pub fn (v VulkanBackend) create_semaphore(mut d Device) !Semaphore {
	return error('vulkan backend: not implemented (P6)')
}

pub fn new_vulkan_backend() VulkanBackend {
	return VulkanBackend{}
}
