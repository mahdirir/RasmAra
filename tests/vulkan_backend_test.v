import rasmara.backend

fn test_vulkan_backend_implements_interface() {
	v := backend.Backend(backend.new_vulkan_backend())
	assert v.name() == 'vulkan'
	cfg := backend.DeviceConfig{}
	mut ok := true
	_ := v.create_device(cfg) or {
		ok = false
		backend.Device{}
	}
	assert ok == false
}
