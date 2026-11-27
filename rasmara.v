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

// version is the library version string.
pub const version = '0.0.11'

// backend_name returns the name of the backend compiled in by default.
pub fn backend_name() string {
	return 'sokol'
}
