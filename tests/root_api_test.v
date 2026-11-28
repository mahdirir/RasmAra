import rasmara

fn test_root_backend_constructors() {
	assert rasmara.new_sokol_backend().name() == 'sokol'
	assert rasmara.new_wgpu_backend().name() == 'wgpu'
	assert rasmara.new_vulkan_backend().name() == 'vulkan'
}
