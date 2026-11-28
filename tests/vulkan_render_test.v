import os

fn read_file(rel string) string {
	return os.read_file(os.join_path(os.dir(@FILE), '..', rel)) or { panic(err.msg()) }
}

fn test_vulkan_render_backend_is_flag_guarded() {
	src := read_file('backend/vulkan_render.v')
	assert src.contains('$if vulkan_native ?'), 'native Vulkan offscreen API must be compile-time gated'
	assert src.contains('vulkan_offscreen_pixel_assert'), 'missing public offscreen pixel assert'
	assert src.contains('C.rasmara_vk_offscreen'), 'missing C shim call'
	shim := read_file('backend/vulkan_shim.h')
	assert shim.contains('#include "../examples/vulkan_offscreen.c"'), 'shim must reuse the proven repro'
}
