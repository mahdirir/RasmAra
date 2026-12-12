// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Compile the portable compute subset (workgroup atomics, barriers, guards)
// through the canonical Slang path and validate the emitted source with slangc
// for WGSL and SPIR-V targets. Runtime execution is NOT claimed.
// Skips with exit 0 when slangc is not installed.
//
// Usage: v run tools/verify_slang_compute.v
module main

import os
import rasmara.shader

const compute_src = '
var<workgroup> tile: array<f32, 16>
var<workgroup> counter: atomic<u32>
@group(0) @binding(0) let out_tex: texture_storage_2d<rgba8unorm, write>
@group(1) @binding(0) var<storage, read_write> fixed: array<f32, 4>
@group(1) @binding(1) var<storage, read> src: array<f32, 4>
@group(1) @binding(2) var<uniform> scale: f32
@compute
@workgroup_size(16, 1, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {
  let i: f32 = tile[gid.x]
  tile[gid.x] = i + 1.0
  let w: f32 = subgroup_add(i)
  mut total: f32 = 0.0
  for k in 0 .. 4 {
    total = total + tile[k]
  }
  for total > 100.0 {
    total = total - 1.0
  }
  atomic_add(counter, 1, acq_rel)
  atomic_store(counter, gid.x, release)
  atomic_fence(seq_cst)
  texture_store(out_tex, vec2<i32>(0, 0), vec4<f32>(1.0, 0.0, 0.0, 1.0))
  fixed[gid.x] = src[gid.x] * scale
  texture_barrier()
  workgroup_barrier()
}
'

fn find_slangc() string {
	mut sdk := os.getenv('VULKAN_SDK')
	if sdk == '' {
		probe := os.join_path(os.home_dir(), 'scoop', 'apps', 'vulkan', 'current')
		if os.exists(os.join_path(probe, 'Include', 'vulkan', 'vulkan.h')) {
			sdk = probe
		}
	}
	if sdk == '' {
		return ''
	}
	exe := os.join_path(sdk, 'Bin', 'slangc.exe')
	if os.exists(exe) {
		return exe
	}
	return ''
}

fn main() {
	slangc := find_slangc()
	if slangc == '' {
		println('SKIP: slangc not found (set VULKAN_SDK)')
		return
	}
	slang := shader.compile_rasm(compute_src, .slang) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	if !slang.contains('counter.add(1, MemoryOrder::AcquireRelease)')
		|| !slang.contains('counter.store(gid.x, MemoryOrder::Release)')
		|| !slang.contains('WaveActiveSum(i)')
		|| !slang.contains('for (int k = 0; k < 4; k = k + 1)')
		|| !slang.contains('AllMemoryBarrier()')
		|| !slang.contains('DeviceMemoryBarrier()')
		|| !slang.contains('out_tex.Store(int2(0, 0), float4(1.0, 0.0, 0.0, 1.0))')
		|| !slang.contains('RWStructuredBuffer<float> fixed : register(u0, space1)')
		|| !slang.contains('StructuredBuffer<float> src : register(t1, space1)')
		|| !slang.contains('GroupMemoryBarrierWithGroupSync()') {
		eprintln('FAIL: portable atomics/orders/barriers were not lowered through the Slang typed API')
		exit(1)
	}
	work := os.join_path(os.temp_dir(), 'rasmara_slang_compute_verify')
	os.mkdir_all(work) or {}
	path := os.join_path(work, 'compute.slang')
	os.write_file(path, slang) or { panic(err) }
	for target in ['wgsl', 'spirv'] {
		out := os.join_path(work, 'compute.${target}')
		r := os.exec_opt([slangc, path, '-target', target, '-entry', 'main', '-stage', 'compute',
			'-matrix-layout-column-major', '-o', out]) or {
			eprintln('FAIL: ${err}')
			exit(1)
		}
		if r.exit_code != 0 {
			eprintln('FAIL: slangc ${target}: ${r.output}')
			exit(1)
		}
		if os.file_size(out) == 0 {
			eprintln('FAIL: slangc ${target} produced no output')
			exit(1)
		}
	}
	println('PASS: Slang compute lowering compiles for wgsl and spirv (typed atomics + barriers)')
}
