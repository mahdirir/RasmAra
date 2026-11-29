// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license that can be found in the LICENSE file.

// RasmAra is a modern, modular graphics and game library for V.
//
//   * B level: a mid-level, cross-platform graphics abstraction (Device, Queue,
//     CommandBuffer, resources, pipelines, shaders, sync, render graph, bindless,
//     memory) that hides Vulkan/Metal/DX12/sokol/wgpu behind one API.
//   * C level: a high-level game framework (window, input, 2D/3D draw, scene
//     graph, camera, mesh, material, light, assets, text, audio, UI).
//
// It is designed to replace sokol/gg/sdl/glfw ergonomically and to rival
// bgfx, Diligent, bevy, skia and raylib, while staying small, fast to compile
// and V-idiomatic.

module rasmara

import rasmara.backend

// version is the library version string (keep in sync with CHANGELOG.md).
pub const version = '0.0.35'

// backend_name returns the backend selected by the active build flags.
pub fn backend_name() string {
	$if wgpu_native ? {
		return 'wgpu'
	}
	$if vulkan_native ? {
		return 'vulkan'
	}
	return 'sokol'
}

// new_sokol_backend / new_wgpu_backend / new_vulkan_backend are convenience
// constructors for the shipped Backend implementations.
pub fn new_sokol_backend() backend.SokolBackend {
	return backend.new_sokol_backend()
}

// new_wgpu_backend returns the wgpu-native backend implementation.
pub fn new_wgpu_backend() backend.WgpuBackend {
	return backend.new_wgpu_backend()
}

// new_vulkan_backend returns the native Vulkan backend implementation.
pub fn new_vulkan_backend() backend.VulkanBackend {
	return backend.new_vulkan_backend()
}

// new_metal_backend returns the compile-time-gated Metal device backend.
pub fn new_metal_backend() backend.MetalBackend {
	return backend.new_metal_backend()
}

// new_dx12_backend returns the compile-time-gated DX12 device backend.
pub fn new_dx12_backend() backend.Dx12Backend {
	return backend.new_dx12_backend()
}
