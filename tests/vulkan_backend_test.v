import rasmara.backend

// The VulkanBackend API must work in default builds (reports "not linked")
// and in -d vulkan_native builds (reports the selected GPU).
fn test_vulkan_backend_device() {
	b := backend.new_vulkan_backend()
	assert b.name() == 'vulkan'
	d := b.create_device(backend.DeviceConfig{ backend: .vulkan }) or {
		panic(err.msg())
	}
	assert d.backend_kind == .vulkan
	assert d.name.starts_with('vulkan')
}
