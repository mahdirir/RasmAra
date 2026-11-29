import os
import rasmara.backend
import rasmara.scene

fn vk_scene_read_src(rel string) string {
	return os.read_file(os.join_path(os.dir(@FILE), '..', rel)) or { panic(err.msg()) }
}

// Default (non-vulkan_native) builds must expose a clean "not linked" error
// instead of requiring an SDK or a GPU.
fn test_vulkan_scene_not_linked_error_path() {
	$if !vulkan_native ? {
		scn := scene.Scene{}
		pixels := backend.vulkan_render_scene(&scn, 4, 4) or {
			assert err.msg().contains('not linked'), err.msg()
			return
		}
		_ = pixels
		assert false, 'vulkan_render_scene must fail when native Vulkan is not linked'
	} $else {
		assert true
	}
}

// The public API must exist in both builds so callers can compile against it.
fn test_vulkan_scene_api_surface() {
	scn := scene.Scene{}
	_ = backend.vulkan_render_scene_with_spv(&scn, 4, 4, '') or { return }
}

// Source-level wiring: compile-time gate, C shim call, and a shader/pipeline
// path that actually draws indexed meshes and copies pixels back to the host.
fn test_vulkan_scene_source_wiring() {
	src := vk_scene_read_src('backend/vulkan_scene.v')
	assert src.contains('$if vulkan_native ?'), 'scene API must be compile-time gated'
	assert src.contains('pub fn vulkan_render_scene'), 'missing public scene render API'
	assert src.contains('pub fn vulkan_render_scene_with_spv'), 'missing explicit SPIR-V API'
	assert src.contains('C.rasmara_vk_render_scene'), 'missing C shim call'
	assert src.contains('error(vk_scene_not_linked_msg)'), 'missing not-linked error path'
	assert src.contains('scene.vert.spv') && src.contains('scene.frag.spv'), 'missing SPIR-V names'

	shim := vk_scene_read_src('backend/vulkan_scene_shim.h')
	assert shim.contains('#ifdef RASMARA_VK_NATIVE'), 'shim must be guarded by RASMARA_VK_NATIVE'
	assert shim.contains('static int rasmara_vk_render_scene('), 'shim must expose a status-returning function'
	assert !shim.contains('int main('), 'shim must not define main()'
	assert !shim.contains('exit(1)'), 'shim must not terminate the process'
	assert shim.contains('vkCmdDrawIndexed'), 'shim must draw indexed meshes'
	assert shim.contains('vkCmdPushConstants'), 'shim must upload per-model MVPs'
	assert shim.contains('vkCmdCopyImageToBuffer'), 'shim must copy pixels to the host buffer'
}

// The verification tool must compile GLSL to SPIR-V and validate the returned
// pixels through the public API, while skipping cleanly without an SDK.
fn test_vulkan_scene_verify_tool_wiring() {
	tool := vk_scene_read_src('tools/verify_vulkan_scene.v')
	assert tool.contains('glslangValidator'), 'tool must compile SPIR-V with glslangValidator'
	assert tool.contains('vulkan_render_scene'), 'tool must exercise the public scene API'
	assert tool.contains('SKIP: no Vulkan SDK'), 'tool must skip cleanly without an SDK'
	assert tool.contains('255,0,0,255'), 'tool must assert pixels returned by the API'
}
