// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend Dx12Backend: real Direct3D 12 device creation through a
// minimal D3D12/DXGI COM shim behind the `dx12_native` compile-time flag. The
// `fn C.*` declarations and COM vtable layouts in the gated block are the shim:
// V creates a DXGI factory, enumerates adapter 0 for its description, creates
// an ID3D12Device and releases each COM object. Without the flag the same API
// compiles everywhere and reports that support was not linked in, so default
// builds stay portable on non-Windows hosts.
//
// Build on Windows with the D3D12 and DXGI import libraries (MinGW/GCC
// toolchain shown):
//   v -d dx12_native -cflags "-ld3d12 -ldxgi" ...
// With MSVC pass the equivalent library names through your linker flags;
// -check needs no libraries because it does not link.
//
// Type-check the gated branch without linking:
//   v -check -d dx12_native .
// Running the gated path requires a Windows host with a D3D12-capable adapter;
// this host can only compile the default branch and type-check the gated one.
module backend

$if dx12_native ? {
	// GUID mirroring the Windows GUID ABI; passed by reference to the C entry
	// points as REFIID.
	struct C.GUID {
		data1 u32
		data2 u16
		data3 u16
		data4 [8]u8
	}

	// DXGI_ADAPTER_DESC1 layout (WCHAR[128], UINTs, SIZE_Ts, LUID, UINT).
	struct C.DXGI_ADAPTER_DESC1 {
		description      [128]u16
		vendor_id        u32
		device_id        u32
		sub_sys_id       u32
		revision         u32
		dedicated_video  uint
		dedicated_system uint
		shared_system    uint
		adapter_luid     u64
		flags            u32
	}

	// COM vtable prefixes. Only the slots actually called are named; their
	// order matches the IDL declaration order after the three IUnknown methods.
	struct C.IUnknownVtbl {
		query_interface voidptr
		add_ref         voidptr
		release         voidptr
	}
	struct C.IDXGIFactory1Vtbl {
		query_interface voidptr
		add_ref         voidptr
		release         voidptr
		enum_adapters   voidptr
		enum_adapters1  voidptr
	}
	struct C.IDXGIAdapter1Vtbl {
		query_interface voidptr
		add_ref         voidptr
		release         voidptr
		enum_outputs    voidptr
		get_desc        voidptr
		get_desc1       voidptr
	}

	type EnumAdapters1Fn = fn (voidptr, u32, &&voidptr) int
	type GetDesc1Fn = fn (voidptr, &C.DXGI_ADAPTER_DESC1) int
	type ReleaseFn = fn (voidptr) u32

	fn C.CreateDXGIFactory1(riid &C.GUID, factory &&voidptr) int
	fn C.D3D12CreateDevice(adapter voidptr, feature_level u32, riid &C.GUID, device &&voidptr) int

	// com_vtable reads the vtable pointer stored at the start of a COM object.
	fn com_vtable(obj voidptr) voidptr {
		return unsafe { *(&voidptr(obj)) }
	}

	// com_release calls IUnknown::Release on a live COM object.
	fn com_release(obj voidptr) {
		if obj == unsafe { nil } {
			return
		}
		vtbl := &C.IUnknownVtbl(com_vtable(obj))
		release := ReleaseFn(vtbl.release)
		release(obj)
	}

	// dx12_adapter_name enumerates the first DXGI adapter and reads its UTF-16
	// description, releasing the adapter before returning.
	fn dx12_adapter_name(factory voidptr) string {
		vtbl := &C.IDXGIFactory1Vtbl(com_vtable(factory))
		enum_adapters := EnumAdapters1Fn(vtbl.enum_adapters1)
		mut adapter := voidptr(0)
		if enum_adapters(factory, 0, &adapter) < 0 || adapter == unsafe { nil } {
			return ''
		}
		avtbl := &C.IDXGIAdapter1Vtbl(com_vtable(adapter))
		get_desc := GetDesc1Fn(avtbl.get_desc1)
		mut desc := C.DXGI_ADAPTER_DESC1{}
		if get_desc(adapter, &desc) < 0 {
			com_release(adapter)
			return ''
		}
		name := unsafe { string_from_wide(&u16(&desc.description[0])) }
		com_release(adapter)
		return name
	}

	// dx12_native_device creates a D3D12 device and returns the adapter name.
	// COM objects are released after use; like the other native backends,
	// create_device only keeps the description in Device.name.
	fn dx12_native_device() !string {
		factory_iid := C.GUID{
			data1: 0x770aae78
			data2: 0xf26f
			data3: 0x4dba
			data4: [u8(0xa8), 0x29, 0x25, 0x3c, 0xb8, 0x3d, 0xb1, 0x87]
		}
		mut factory := voidptr(0)
		if C.CreateDXGIFactory1(&factory_iid, &factory) < 0 || factory == unsafe { nil } {
			return error('dx12: CreateDXGIFactory1 failed')
		}
		name := dx12_adapter_name(factory)
		com_release(factory)

		device_iid := C.GUID{
			data1: 0x654777ff
			data2: 0x1726
			data3: 0x4f44
			data4: [u8(0xb2), 0x2c, 0xe0, 0x7e, 0x8c, 0x28, 0xde, 0x44]
		}
		mut device := voidptr(0)
		// D3D_FEATURE_LEVEL_11_0 is the baseline every D3D12 adapter supports.
		hr := C.D3D12CreateDevice(unsafe { nil }, 0xb00, &device_iid, &device)
		if hr < 0 || device == unsafe { nil } {
			return error('dx12: D3D12CreateDevice failed with HRESULT ${hr}')
		}
		com_release(device)
		if name.len == 0 {
			return 'dx12'
		}
		return name
	}
}

pub struct Dx12Backend {
pub:
	name string = 'dx12'
}

// name returns this backend's name.
pub fn (d Dx12Backend) name() string {
	return d.name
}

// create_device creates a Direct3D 12 device and records the adapter name in
// Device.name. On builds without `dx12_native` it returns a device labelled
// "not linked" instead of panicking.
pub fn (d Dx12Backend) create_device(cfg DeviceConfig) !Device {
	mut dev := new_device(cfg) or {
		return error('dx12: base device creation failed: ${err}')
	}
	dev.backend_kind = .dx12
	$if dx12_native ? {
		dev.name = dx12_native_device() or {
			return error('dx12: native device creation failed: ${err}')
		}
	} $else {
		dev.name = 'dx12 (not linked: build with -d dx12_native)'
	}
	return dev
}

// create_buffer allocates a buffer handle in the device table.
pub fn (d Dx12Backend) create_buffer(mut dev Device, desc BufferDesc) !Buffer {
	if desc.size == 0 {
		return error('dx12: buffer size must be greater than zero')
	}
	return Buffer{ id: dev.buffers.alloc(Buffer{}) }
}

// create_texture allocates a texture handle in the device table.
pub fn (d Dx12Backend) create_texture(mut dev Device, desc TextureDesc) !Texture {
	if desc.width <= 0 || desc.height <= 0 {
		return error('dx12: texture dimensions must be positive')
	}
	return Texture{ id: dev.textures.alloc(Texture{}) }
}

// create_sampler allocates a sampler handle in the device table.
pub fn (d Dx12Backend) create_sampler(mut dev Device, desc SamplerDesc) !Sampler {
	_ = desc
	return Sampler{ id: dev.samplers.alloc(Sampler{}) }
}

// create_shader_module allocates a shader module handle in the device table.
pub fn (d Dx12Backend) create_shader_module(mut dev Device, src ShaderSource) !ShaderModule {
	if src.source.len == 0 && src.path.len == 0 {
		return error('dx12: shader source needs a path or inline source')
	}
	return ShaderModule{ id: dev.shaders.alloc(ShaderModule{}) }
}

// create_render_pipeline allocates a render pipeline handle in the device table.
pub fn (d Dx12Backend) create_render_pipeline(mut dev Device, desc RenderPipelineDesc) !Pipeline {
	if desc.vertex_shader.id == 0 || desc.fragment_shader.id == 0 {
		return error('dx12: render pipeline needs vertex and fragment shaders')
	}
	return Pipeline{ id: dev.pipelines.alloc(Pipeline{}) }
}

// create_compute_pipeline allocates a compute pipeline handle in the device table.
pub fn (d Dx12Backend) create_compute_pipeline(mut dev Device, desc ComputePipelineDesc) !Pipeline {
	if desc.compute_shader.id == 0 {
		return error('dx12: compute pipeline needs a compute shader')
	}
	return Pipeline{ id: dev.pipelines.alloc(Pipeline{}) }
}

// create_fence allocates a fence handle in the device table.
pub fn (d Dx12Backend) create_fence(mut dev Device) !Fence {
	return Fence{ id: dev.fences.alloc(Fence{}) }
}

// create_semaphore allocates a semaphore handle in the device table.
pub fn (d Dx12Backend) create_semaphore(mut dev Device) !Semaphore {
	return Semaphore{ id: dev.semaphores.alloc(Semaphore{}) }
}

// new_dx12_backend returns the Direct3D 12 backend implementation.
pub fn new_dx12_backend() Dx12Backend {
	return Dx12Backend{}
}
