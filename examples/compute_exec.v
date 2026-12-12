// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Executes a Rasm compute shader for real: Rasm -> Slang -> SPIR-V (slangc) ->
// Vulkan compute pipeline (vsl.vulkan) -> dispatch -> readback, then asserts
// the numerical result.
//
// Needs the Vulkan SDK headers and a GPU:
//   v -cflags "-I<VULKAN_SDK>/Include" examples/compute_exec.v
// Run it through tools/verify_compute_exec.v to have the SDK located for you.
//
// The workgroup size is 256 so the dispatch matches vsl.vulkan's
// workgroup_size_x; dispatch_sync takes total invocations, not workgroups.
module main

import encoding.binary
import math
import rasmara.shader
import vsl.vulkan

const compute_src = '
@group(0) @binding(0) var<storage, read_write> data: array<f32>

var<workgroup> tile: array<f32, 256>
var<workgroup> local_count: atomic<u32>

@compute
@workgroup_size(256, 1, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {
	if gid.x == 0 {
		atomic_store(local_count, 0)
	}
	workgroup_barrier()
	tile[gid.x] = data[gid.x] * 2.0
	atomic_add(local_count, 1)
	workgroup_barrier()
	let n: u32 = atomic_load(local_count)
	data[gid.x] = tile[gid.x] + f32(n)
}
'

const elements = 256

// spv_words repacks SPIR-V bytes into the u32 words Vulkan expects.
fn spv_words(bytes []u8) []u32 {
	mut words := []u32{cap: bytes.len / 4}
	mut i := 0
	for i + 3 < bytes.len {
		words << u32(bytes[i]) | (u32(bytes[i + 1]) << 8) | (u32(bytes[i + 2]) << 16) | (u32(bytes[i + 3]) << 24)
		i += 4
	}
	return words
}

@[noreturn]
fn fail(msg string) {
	eprintln('FAIL: ${msg}')
	exit(1)
}

fn main() {
	if !shader.slangc_available() {
		println('SKIP: slangc not found (set VULKAN_SDK)')
		return
	}
	slang := shader.compile_rasm(compute_src, .slang) or { fail('rasm lowering: ${err.msg()}') }
	compiler := shader.new_slang_compiler() or { fail(err.msg()) }
	spv_bytes := compiler.compile(slang, .spirv) or { fail('slangc: ${err.msg()}') }
	spv := spv_words(spv_bytes)
	if spv.len < 5 || spv[0] != 0x07230203 {
		fail('slangc did not produce SPIR-V')
	}
	mut dev := vulkan.new_device() or { fail('no Vulkan compute device: ${err.msg()}') }
	defer {
		dev.release() or {}
	}
	mut buf := dev.buffer(u64(elements * 4)) or { fail('buffer: ${err.msg()}') }
	defer {
		buf.release()
	}
	mut pl := dev.create_pipeline(spv, 'main') or { fail('pipeline: ${err.msg()}') }
	defer {
		pl.release()
	}
	mut input := []f32{cap: elements}
	for i in 0 .. elements {
		input << f32(i) * 0.5
	}
	mut bytes := []u8{len: elements * 4}
	for i, v in input {
		binary.little_endian_put_f32_at(mut bytes, v, i * 4)
	}
	buf.load(bytes) or { fail('upload: ${err.msg()}') }
	pl.update_buffer(0, buf) or { fail('descriptor update: ${err.msg()}') }
	vulkan.dispatch_sync(dev, pl, u32(elements), 1, 1) or { fail('dispatch: ${err.msg()}') }
	mut out := []u8{}
	out = buf.store(mut out) or { fail('readback: ${err.msg()}') }
	for i in 0 .. elements {
		got := binary.little_endian_f32_at(out, i * 4)
		// tile[i] = input[i] * 2, then every invocation adds one to the
		// workgroup counter (256 invocations), read back after a barrier.
		want := input[i] * 2.0 + f32(elements)
		if math.abs(got - want) > 0.0001 {
			fail('element ${i}: got ${got}, want ${want}')
		}
	}
	println('PASS: Rasm compute shader executed on the GPU (${elements} elements, workgroup memory + barriers + atomics, Rasm -> Slang -> SPIR-V -> Vulkan)')
}
