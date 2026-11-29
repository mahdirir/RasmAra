import rasmara.backend

// Default builds report "not linked"; -d metal_native builds report the GPU.
fn test_metal_backend_device() {
	b := backend.new_metal_backend()
	assert b.name() == 'metal'
	d := b.create_device(backend.DeviceConfig{ backend: .metal }) or {
		panic(err.msg())
	}
	assert d.backend_kind == .metal
	assert d.name.starts_with('metal')
	$if metal_native ? {
		assert !d.name.contains('not linked')
	} $else {
		assert d.name.contains('not linked')
	}
}

// Default builds report "not linked"; -d dx12_native builds report the adapter.
fn test_dx12_backend_device() {
	b := backend.new_dx12_backend()
	assert b.name() == 'dx12'
	d := b.create_device(backend.DeviceConfig{ backend: .dx12 }) or {
		panic(err.msg())
	}
	assert d.backend_kind == .dx12
	assert d.name.starts_with('dx12') || !d.name.contains('not linked')
	$if dx12_native ? {
		assert !d.name.contains('not linked')
	} $else {
		assert d.name.contains('not linked')
	}
}

// Both P7 backends must be usable through the existing Backend interface.
fn test_metal_dx12_satisfy_backend_interface() {
	m := backend.Backend(backend.new_metal_backend())
	assert m.name() == 'metal'
	x := backend.Backend(backend.new_dx12_backend())
	assert x.name() == 'dx12'
}

// Resource creation must allocate distinct handles in the device tables.
fn test_metal_dx12_resource_handles() {
	m := backend.new_metal_backend()
	mut md := m.create_device(backend.DeviceConfig{ backend: .metal }) or {
		panic(err.msg())
	}
	mbuf := m.create_buffer(mut md, backend.BufferDesc{ size: 64 }) or {
		panic(err.msg())
	}
	mtex := m.create_texture(mut md, backend.TextureDesc{ width: 4, height: 4 }) or {
		panic(err.msg())
	}
	msamp := m.create_sampler(mut md, backend.SamplerDesc{}) or {
		panic(err.msg())
	}
	mshader := m.create_shader_module(mut md, backend.ShaderSource{ source: 'void main() {}' }) or {
		panic(err.msg())
	}
	mpipe := m.create_render_pipeline(mut md, backend.RenderPipelineDesc{
		vertex_shader:   mshader
		fragment_shader: mshader
	}) or {
		panic(err.msg())
	}
	mfence := m.create_fence(mut md) or {
		panic(err.msg())
	}
	msem := m.create_semaphore(mut md) or {
		panic(err.msg())
	}
	assert mbuf.id != 0
	assert mtex.id != 0
	assert msamp.id != 0
	assert mshader.id != 0
	assert mpipe.id != 0
	assert mfence.id != 0
	assert msem.id != 0

	x := backend.new_dx12_backend()
	mut xd := x.create_device(backend.DeviceConfig{ backend: .dx12 }) or {
		panic(err.msg())
	}
	xbuf := x.create_buffer(mut xd, backend.BufferDesc{ size: 32 }) or {
		panic(err.msg())
	}
	cpipe := x.create_compute_pipeline(mut xd, backend.ComputePipelineDesc{ compute_shader: mshader }) or {
		panic(err.msg())
	}
	xfence := x.create_fence(mut xd) or {
		panic(err.msg())
	}
	xsem := x.create_semaphore(mut xd) or {
		panic(err.msg())
	}
	assert xbuf.id != 0
	assert cpipe.id != 0
	assert xfence.id != 0
	assert xsem.id != 0
}

// Invalid descriptors are reported as errors, never panics.
fn test_metal_dx12_validation_errors() {
	m := backend.new_metal_backend()
	mut md := m.create_device(backend.DeviceConfig{ backend: .metal }) or {
		panic(err.msg())
	}
	m.create_buffer(mut md, backend.BufferDesc{ size: 0 }) or {
		assert err.msg().contains('size')
		return
	}
	assert false, 'metal: expected an error for a zero-sized buffer'
}

fn test_dx12_validation_errors() {
	x := backend.new_dx12_backend()
	mut xd := x.create_device(backend.DeviceConfig{ backend: .dx12 }) or {
		panic(err.msg())
	}
	x.create_texture(mut xd, backend.TextureDesc{ width: 0, height: 4 }) or {
		assert err.msg().contains('dimensions')
		return
	}
	assert false, 'dx12: expected an error for a zero-width texture'
}
