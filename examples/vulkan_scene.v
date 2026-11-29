// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Runs RasmAra's native Vulkan scene renderer on two models and asserts that all
// 4x4 readback pixels are opaque red.
// Usage: vulkan_scene [dir-with-scene.vert.spv-and-scene.frag.spv]
// Build: v -d vulkan_native -cflags "-D RASMARA_VK_NATIVE -I<SDK>/Include -L<SDK>/Lib -lvulkan-1" examples/vulkan_scene.v
module main

import os
import rasmara.backend
import rasmara.maths
import rasmara.mesh
import rasmara.scene

fn main() {
	mut scn := scene.new_scene()
	scn.camera = scene.Camera3D{
		position: maths.Vec3{0, 0, 3}
		target:   maths.Vec3{0, 0, 0}
		up:       maths.Vec3{0, 1, 0}
		fovy:     60
		near:     0.1
		far:      1000.0
	}
	// Keep the meshes in this frame: Model.mesh is a borrowed pointer, so a mesh
	// created in a helper that returns the Scene would leave a dangling pointer.
	// Two half-screen quads exercise multiple draws, index offsets and per-model
	// MVPs while still covering every pixel with the fragment shader's red.
	left := mesh.Mesh{
		vertices: [maths.Vec3{-2, -2, 0}, maths.Vec3{0, -2, 0}, maths.Vec3{0, 2, 0},
			maths.Vec3{-2, 2, 0}]
		indices:  [u32(0), 1, 2, 0, 2, 3]
	}
	right := mesh.Mesh{
		vertices: [maths.Vec3{0, -2, 0}, maths.Vec3{2, -2, 0}, maths.Vec3{2, 2, 0},
			maths.Vec3{0, 2, 0}]
		indices:  [u32(0), 1, 2, 0, 2, 3]
	}
	scn.add_model(scene.Model{ mesh: &left, node: scene.new_node('left') })
	scn.add_model(scene.Model{ mesh: &right, node: scene.new_node('right') })
	mut pixels := []u8{}
	if os.args.len > 1 {
		pixels = backend.vulkan_render_scene_with_spv(&scn, 4, 4, os.args[1]) or {
			eprintln('vulkan scene render failed: ${err.msg()}')
			exit(3)
		}
	} else {
		pixels = backend.vulkan_render_scene(&scn, 4, 4) or {
			eprintln('vulkan scene render failed: ${err.msg()}')
			exit(3)
		}
	}
	if pixels.len != 4 * 4 * 4 {
		eprintln('unexpected pixel buffer length ${pixels.len}')
		exit(4)
	}
	for i in 0 .. 16 {
		o := i * 4
		if pixels[o] != 255 || pixels[o + 1] != 0 || pixels[o + 2] != 0 || pixels[o + 3] != 255 {
			eprintln('pixel ${i} = ${pixels[o]},${pixels[o + 1]},${pixels[o + 2]},${pixels[o + 3]}')
			exit(5)
		}
	}
	println('first pixel = ${pixels[0]},${pixels[1]},${pixels[2]},${pixels[3]}')
	println('PASS: RasmAra native Vulkan scene render + readback + pixel assert')
}
