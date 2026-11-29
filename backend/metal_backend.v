// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend MetalBackend: real Metal device creation through the
// Objective-C runtime behind the `metal_native` compile-time flag. The `fn C.*`
// declarations in the gated block are a thin C shim over libobjc and the Metal
// framework: V speaks directly to the runtime instead of pulling in an extra
// header/object file, so the shim lives with the backend that uses it. Without
// the flag the exact same API compiles everywhere and reports that support was
// not linked in, keeping default builds portable on non-macOS hosts.
//
// Build on macOS with the Metal and Foundation frameworks and the Objective-C
// runtime (libobjc ships with libSystem; listed here for clarity):
//   v -d metal_native -cflags "-framework Metal -framework Foundation -lobjc" ...
//
// Type-check the gated branch without linking:
//   v -check -d metal_native .
// Runtime verification requires an actual macOS host with a Metal device; this
// Windows host can only compile the default branch and type-check the gated one.
module backend

$if metal_native ? {
	// Objective-C runtime entry points. Declared only under the flag so default
	// builds carry no Objective-C or Metal link dependency.
	fn C.sel_registerName(name &char) voidptr
	fn C.objc_msgSend(receiver voidptr, op voidptr, ...) voidptr
	fn C.MTLCreateSystemDefaultDevice() voidptr

	// metal_obj sends a zero-argument Objective-C message and returns the
	// object pointer it yields; every Metal property read below is such a call.
	fn metal_obj(receiver voidptr, selector string) voidptr {
		op := C.sel_registerName(selector.str)
		return C.objc_msgSend(receiver, op)
	}

	// metal_device_name copies the UTF-8 bytes behind [device name] into a V
	// string before the autoreleased NSString is collected.
	fn metal_device_name(dev voidptr) string {
		name_obj := metal_obj(dev, 'name')
		if name_obj == unsafe { nil } {
			return ''
		}
		cstr := metal_obj(name_obj, 'UTF8String')
		if cstr == unsafe { nil } {
			return ''
		}
		return unsafe { cstring_to_vstring(&char(cstr)) }
	}

	// metal_native_device creates the system-default MTLDevice and reads its
	// name. The framework owns the returned object; like the other native
	// backends, create_device only keeps the description in Device.name.
	fn metal_native_device() !string {
		dev := C.MTLCreateSystemDefaultDevice()
		if dev == unsafe { nil } {
			return error('metal: MTLCreateSystemDefaultDevice returned nil')
		}
		name := metal_device_name(dev)
		if name.len == 0 {
			return 'metal'
		}
		return name
	}
}

pub struct MetalBackend {
pub:
	name string = 'metal'
}

// name returns this backend's name.
pub fn (m MetalBackend) name() string {
	return m.name
}

// create_device creates a Metal device and records the GPU name in Device.name.
// On builds without `metal_native` it returns a device labelled "not linked"
// instead of panicking.
pub fn (m MetalBackend) create_device(cfg DeviceConfig) !Device {
	mut d := new_device(cfg) or {
		return error('metal: base device creation failed: ${err}')
	}
	d.backend_kind = .metal
	$if metal_native ? {
		d.name = metal_native_device() or {
			return error('metal: native device creation failed: ${err}')
		}
	} $else {
		d.name = 'metal (not linked: build with -d metal_native)'
	}
	return d
}

// create_buffer allocates a buffer handle in the device table.
pub fn (m MetalBackend) create_buffer(mut d Device, desc BufferDesc) !Buffer {
	if desc.size == 0 {
		return error('metal: buffer size must be greater than zero')
	}
	return Buffer{ id: d.buffers.alloc(Buffer{}) }
}

// create_texture allocates a texture handle in the device table.
pub fn (m MetalBackend) create_texture(mut d Device, desc TextureDesc) !Texture {
	if desc.width <= 0 || desc.height <= 0 {
		return error('metal: texture dimensions must be positive')
	}
	return Texture{ id: d.textures.alloc(Texture{}) }
}

// create_sampler allocates a sampler handle in the device table.
pub fn (m MetalBackend) create_sampler(mut d Device, desc SamplerDesc) !Sampler {
	_ = desc
	return Sampler{ id: d.samplers.alloc(Sampler{}) }
}

// create_shader_module allocates a shader module handle in the device table.
pub fn (m MetalBackend) create_shader_module(mut d Device, src ShaderSource) !ShaderModule {
	if src.source.len == 0 && src.path.len == 0 {
		return error('metal: shader source needs a path or inline source')
	}
	return ShaderModule{ id: d.shaders.alloc(ShaderModule{}) }
}

// create_render_pipeline allocates a render pipeline handle in the device table.
pub fn (m MetalBackend) create_render_pipeline(mut d Device, desc RenderPipelineDesc) !Pipeline {
	if desc.vertex_shader.id == 0 || desc.fragment_shader.id == 0 {
		return error('metal: render pipeline needs vertex and fragment shaders')
	}
	return Pipeline{ id: d.pipelines.alloc(Pipeline{}) }
}

// create_compute_pipeline allocates a compute pipeline handle in the device table.
pub fn (m MetalBackend) create_compute_pipeline(mut d Device, desc ComputePipelineDesc) !Pipeline {
	if desc.compute_shader.id == 0 {
		return error('metal: compute pipeline needs a compute shader')
	}
	return Pipeline{ id: d.pipelines.alloc(Pipeline{}) }
}

// create_fence allocates a fence handle in the device table.
pub fn (m MetalBackend) create_fence(mut d Device) !Fence {
	return Fence{ id: d.fences.alloc(Fence{}) }
}

// create_semaphore allocates a semaphore handle in the device table.
pub fn (m MetalBackend) create_semaphore(mut d Device) !Semaphore {
	return Semaphore{ id: d.semaphores.alloc(Semaphore{}) }
}

// new_metal_backend returns the Metal backend implementation.
pub fn new_metal_backend() MetalBackend {
	return MetalBackend{}
}
