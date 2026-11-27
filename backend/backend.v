// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend defines the Backend interface and shared types.
// Concrete backends live in rasmara.backend.sokol / .wgpu / .vulkan / ...
module backend

// BackendKind selects a backend at runtime.
pub enum BackendKind {
	auto
	sokol
	wgpu
	vulkan
	metal
	dx12
}

// Backend is the contract every backend implements.
pub interface Backend {
	name() string
}
