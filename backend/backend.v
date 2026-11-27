// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend defines the Backend interface, Device, resources and descs.
module backend

import rasmara.core

// ---- resource handles (SPEC 2.1) ----

pub struct Buffer {
pub:
	id u64
}

pub struct Texture {
pub:
	id u64
}

pub struct Sampler {
pub:
	id u64
}

pub struct ShaderModule {
pub:
	id u64
}

pub struct Pipeline {
pub:
	id u64
}

pub struct RenderPass {
pub:
	id u64
}

pub struct Fence {
pub:
	id u64
}

pub struct Semaphore {
pub:
	id u64
}

pub struct TimelineSemaphore {
pub:
	id u64
}

pub struct Swapchain {
pub:
	id u64
}

pub struct Surface {
pub:
	id u64
}

pub struct CommandBuffer {
pub:
	id u64
}

// ---- enums ----

pub enum BackendKind {
	auto
	sokol
	wgpu
	vulkan
	metal
	dx12
}

pub enum IndexFormat {
	uint16
	uint32
}

pub enum Filter {
	nearest
	linear
}

pub enum LoadOp {
	load
	clear
	dont_care
}

pub enum StoreOp {
	store
	dont_care
}

pub enum BlendMode {
	none_
	alpha
	additive
}

// ---- descs ----

pub struct BufferDesc {
pub:
	size  u64
	usage string = 'storage'
}

pub struct TextureDesc {
pub:
	width  int
	height int
	format string = 'rgba8'
}

pub struct SamplerDesc {
pub:
	min_filter Filter = .linear
	mag_filter Filter = .linear
}

pub struct ShaderSource {
pub:
	path   string
	source string
	lang   int = 0 // 0=rasm,1=slang,2=wgsl,3=glsl
}

pub struct RenderPipelineDesc {
pub:
	vertex_shader   ShaderModule
	fragment_shader ShaderModule
}

pub struct ComputePipelineDesc {
pub:
	compute_shader ShaderModule
}

pub struct DeviceConfig {
pub:
	backend              BackendKind = .auto
	validation           bool        = true
	debug_markers        bool        = true
	max_frames_in_flight int         = 2
}

pub struct SwapchainConfig {
pub:
	width  int
	height int
}

pub struct RenderPassDesc {
pub:
	color_target Texture
	load_op      LoadOp  = .clear
	store_op     StoreOp = .store
}

// ---- Device ----

pub struct Device {
pub mut:
	backend_kind BackendKind
	name         string
	buffers      core.HandleTable[Buffer]
	textures     core.HandleTable[Texture]
	samplers     core.HandleTable[Sampler]
	shaders      core.HandleTable[ShaderModule]
	pipelines    core.HandleTable[Pipeline]
	fences       core.HandleTable[Fence]
	semaphores   core.HandleTable[Semaphore]
}

pub fn new_device(cfg DeviceConfig) !Device {
	// Phase 0: returns a device with empty tables; real backend wiring in P1.
	return Device{
		backend_kind: cfg.backend
		name:         'rasmara-device'
	}
}

// ---- Backend interface ----

pub interface Backend {
	name() string
	create_device(cfg DeviceConfig) !Device
	create_buffer(mut d Device, desc BufferDesc) !Buffer
	create_texture(mut d Device, desc TextureDesc) !Texture
	create_sampler(mut d Device, desc SamplerDesc) !Sampler
	create_shader_module(mut d Device, src ShaderSource) !ShaderModule
	create_render_pipeline(mut d Device, desc RenderPipelineDesc) !Pipeline
	create_compute_pipeline(mut d Device, desc ComputePipelineDesc) !Pipeline
	create_fence(mut d Device) !Fence
	create_semaphore(mut d Device) !Semaphore
}

// ---- SokolBackend (P1 stub) ----

pub struct SokolBackend {
pub:
	kind BackendKind = .sokol
}

pub fn (s SokolBackend) name() string {
	return 'sokol'
}

pub fn (s SokolBackend) create_device(cfg DeviceConfig) !Device {
	mut d := new_device(cfg)!
	d.backend_kind = .sokol
	return d
}

pub fn (s SokolBackend) create_buffer(mut d Device, desc BufferDesc) !Buffer {
	_ = desc
	h := d.buffers.alloc(Buffer{ id: 0 })
	return Buffer{ id: h }
}

pub fn (s SokolBackend) create_texture(mut d Device, desc TextureDesc) !Texture {
	_ = desc
	h := d.textures.alloc(Texture{ id: 0 })
	return Texture{ id: h }
}

pub fn (s SokolBackend) create_sampler(mut d Device, desc SamplerDesc) !Sampler {
	_ = desc
	h := d.samplers.alloc(Sampler{ id: 0 })
	return Sampler{ id: h }
}

pub fn (s SokolBackend) create_shader_module(mut d Device, src ShaderSource) !ShaderModule {
	_ = src
	h := d.shaders.alloc(ShaderModule{ id: 0 })
	return ShaderModule{ id: h }
}

pub fn (s SokolBackend) create_render_pipeline(mut d Device, desc RenderPipelineDesc) !Pipeline {
	_ = desc
	h := d.pipelines.alloc(Pipeline{ id: 0 })
	return Pipeline{ id: h }
}

pub fn (s SokolBackend) create_compute_pipeline(mut d Device, desc ComputePipelineDesc) !Pipeline {
	_ = desc
	h := d.pipelines.alloc(Pipeline{ id: 0 })
	return Pipeline{ id: h }
}

pub fn (s SokolBackend) create_fence(mut d Device) !Fence {
	h := d.fences.alloc(Fence{ id: 0 })
	return Fence{ id: h }
}

pub fn (s SokolBackend) create_semaphore(mut d Device) !Semaphore {
	h := d.semaphores.alloc(Semaphore{ id: 0 })
	return Semaphore{ id: h }
}

pub fn new_sokol_backend() SokolBackend {
	return SokolBackend{}
}
