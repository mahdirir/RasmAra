import os
import rasmara.backend

// The same WgpuBackend API must work in default builds (reports "not linked")
// and in -d wgpu_native builds (reports the real adapter name).
fn test_wgpu_backend_device() {
	b := backend.new_wgpu_backend()
	assert b.name() == 'wgpu'
	d := b.create_device(backend.DeviceConfig{ backend: .wgpu }) or {
		panic(err.msg())
	}
	assert d.backend_kind == .wgpu
	assert d.name.starts_with('wgpu')
}

fn test_wgpu_shim_is_flag_guarded() {
	path := os.join_path(os.dir(@FILE), '..', 'backend', 'wgpu_shim.h')
	src := os.read_file(path) or { panic(err.msg()) }
	assert src.contains('#ifdef RASMARA_WGPU_NATIVE'), 'wgpu shim must be compile-time gated'
	assert src.contains('wgpuAdapterRequestDevice'), 'wgpu shim must request a device'
}
