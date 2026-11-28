// Wraps the proven native Vulkan offscreen repro as a library call.
// The repro already performs: instance -> physical device -> logical device ->
// render pass -> graphics pipeline -> draw -> image->buffer copy -> readback ->
// pixel assert (4x4 all red). It reads tri.vert.spv / tri.frag.spv from a dir.
#ifndef RASMARA_VK_SHIM_H
#define RASMARA_VK_SHIM_H

#ifdef RASMARA_VK_NATIVE
#define main rasmara_vk_offscreen_impl
#include "../examples/vulkan_offscreen.c"
#undef main

static inline int rasmara_vk_offscreen(const char *spv_dir) {
	char *argv[2] = { (char *)"rasmara_vk", (char *)spv_dir };
	return rasmara_vk_offscreen_impl(2, argv);
}
#endif // RASMARA_VK_NATIVE
#endif // RASMARA_VK_SHIM_H
