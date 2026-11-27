import rasmara.backend
import rasmara.core

fn test_backend_name() {
	b := backend.new_sokol_backend()
	assert b.name() == 'sokol'
}

fn test_new_device() {
	cfg := backend.DeviceConfig{}
	d := backend.new_device(cfg) or { panic(err) }
	assert d.name == 'rasmara-device'
}

fn test_create_buffer() {
	cfg := backend.DeviceConfig{}
	mut d := backend.new_device(cfg) or { panic(err) }
	b := backend.SokolBackend{}
	buf := b.create_buffer(mut d, backend.BufferDesc{ size: 16 }) or { panic(err) }
	assert core.is_valid_handle(buf.id) == true
}

fn test_backend_interface() {
	b := backend.Backend(backend.new_sokol_backend())
	assert b.name() == 'sokol'
	cfg := backend.DeviceConfig{}
	d := b.create_device(cfg) or { panic(err) }
	assert d.name == 'rasmara-device'
}
