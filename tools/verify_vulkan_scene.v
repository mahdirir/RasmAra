// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Compiles scene.{vert,frag} to SPIR-V with the Vulkan SDK, then runs
// examples/vulkan_scene.v: RasmAra's own native Vulkan scene renderer uploads
// meshes, draws them into an RGBA8 target and returns pixels through the
// public backend.vulkan_render_scene_with_spv() API for a pixel assert.
//
// Usage: v run tools/verify_vulkan_scene.v
// Skips (exit 0) when no Vulkan SDK is found; set VULKAN_SDK to override.
module main

import os

const vk_scene_vert_glsl = '#version 450\nlayout(location = 0) in vec3 inPos;\nlayout(push_constant) uniform MvpBlock {\n    mat4 mvp;\n} u;\nvoid main() {\n    gl_Position = u.mvp * vec4(inPos, 1.0);\n}\n'

const vk_scene_frag_glsl = '#version 450\nlayout(location = 0) out vec4 outColor;\nvoid main() {\n    outColor = vec4(1.0, 0.0, 0.0, 1.0);\n}\n'

@[noreturn]
fn vk_scene_fail(what string, err_msg string) {
	eprintln('FAIL ${what}: ${err_msg}')
	exit(1)
}

fn main() {
	mut sdk := os.getenv('VULKAN_SDK')
	if sdk == '' {
		probe := os.join_path(os.home_dir(), 'scoop', 'apps', 'vulkan', 'current')
		if os.exists(os.join_path(probe, 'Include', 'vulkan', 'vulkan.h')) {
			sdk = probe
		}
	}
	if sdk == '' || !os.exists(os.join_path(sdk, 'Include', 'vulkan', 'vulkan.h')) {
		println('SKIP: no Vulkan SDK (set VULKAN_SDK)')
		return
	}
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	work := os.join_path(os.temp_dir(), 'rasmara_vk_scene_verify')
	os.mkdir_all(work) or { vk_scene_fail('mkdir', err.msg()) }
	glslang := os.join_path(sdk, 'Bin', 'glslangValidator.exe')

	shaders := {
		'scene.vert': vk_scene_vert_glsl
		'scene.frag': vk_scene_frag_glsl
	}
	for name, source in shaders {
		src_path := os.join_path(work, name)
		os.write_file(src_path, source) or { vk_scene_fail('write ${name}', err.msg()) }
		out_path := os.join_path(work, '${name}.spv')
		r := os.exec_opt([glslang, '-V', src_path, '-o', out_path]) or {
			vk_scene_fail('glslang ${name}', err.msg())
		}
		if r.exit_code != 0 {
			vk_scene_fail('glslang ${name}', r.output)
		}
	}

	exe := os.join_path(work, 'vulkan_scene.exe')
	inc := os.join_path(sdk, 'Include')
	lib := os.join_path(sdk, 'Lib')
	cflags := '-D RASMARA_VK_NATIVE -I${inc} -L${lib} -lvulkan-1'
	src := os.join_path(root, 'examples', 'vulkan_scene.v')
	vargs := ['v', '-d', 'vulkan_native', '-cflags', cflags, src, '-o', exe]
	b := os.exec_opt(vargs) or { vk_scene_fail('build', err.msg()) }
	if b.exit_code != 0 {
		vk_scene_fail('build', b.output)
	}

	r := os.exec_opt([exe, work]) or { vk_scene_fail('run', err.msg()) }
	print(r.output)
	if r.exit_code != 0 || !r.output.contains('PASS:') {
		vk_scene_fail('scene pixel assert', 'exit ${r.exit_code}')
	}
	if !r.output.contains('first pixel = 255,0,0,255') {
		vk_scene_fail('scene pixel assert', 'pixels did not come back opaque red through the API')
	}
	println('PASS: RasmAra backend native Vulkan scene render + readback + pixel assert')
}
