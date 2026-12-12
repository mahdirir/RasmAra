// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Validate emitted WGSL with naga (WGSL validator). Skips with exit 0 when naga
// is not installed. This is a source-validation tier only: it does not execute
// a shader on a device.
//
// Usage: v run tools/verify_wgsl.v
module main

import os
import rasmara.shader

const simple_src = '
struct A { x: f32 }
@group(0) @binding(0) var<uniform> weights: array<vec4, 4>
@group(0) @binding(1) let tex: texture2d<f32>
@group(0) @binding(2) let samp: sampler
@fragment
fn fs_main(in: A) -> @location(0) vec4<f32> {
  return texture(tex, samp, vec2<f32>(in.x, 0.5)) * weights[0]
}
'

const compute_src = '
var<workgroup> tile: array<f32, 16>
var<workgroup> counter: atomic<u32>
@group(0) @binding(0) let out_tex: texture_storage_2d<rgba8unorm, write>
@compute
@workgroup_size(16, 1, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {
  let i: f32 = tile[gid.x]
  tile[gid.x] = i + 1.0
  atomic_add(counter, 1, relaxed)
  let r = atomic_compare_exchange(counter, u32(0), u32(1))
  let old: u32 = r.old_value
  if r.exchanged {
    atomic_add(counter, old)
  }
  texture_store(out_tex, vec2<i32>(0, 0), vec4<f32>(1.0, 0.0, 0.0, 1.0))
  texture_barrier()
  workgroup_barrier()
}
'

const f16_src = '
struct A { x: f32 }
@fragment
fn fs_half(in: A) -> @location(0) vec4<f32> {
  let h: vec2<f16> = vec2<f16>(0.5, 0.25)
  return vec4<f32>(f32(h.x), f32(h.y), 0.0, 1.0)
}
'

fn find_naga() string {
	mut candidates := []string{}
	cargo := os.getenv('CARGO_HOME')
	if cargo != '' {
		candidates << os.join_path(cargo, 'bin', 'naga.exe')
	}
	home := os.home_dir()
	candidates << os.join_path(home, '.cargo', 'bin', 'naga.exe')
	candidates << os.join_path(home, 'scoop', 'persist', 'rustup-gnu', '.cargo', 'bin', 'naga.exe')
	for c in candidates {
		if os.exists(c) {
			return c
		}
	}
	return ''
}

fn validate(naga string, work string, name string, src string) ! {
	wgsl := shader.compile_rasm(src, .wgsl) or { return error('${err}') }
	path := os.join_path(work, '${name}.wgsl')
	os.write_file(path, wgsl) or { return error('${err}') }
	r := os.exec_opt([naga, path]) or { return error('${err}') }
	if r.exit_code != 0 {
		return error('naga ${name}: ${r.output}')
	}
}

fn main() {
	naga := find_naga()
	if naga == '' {
		println('SKIP: naga not found (cargo install naga-cli)')
		return
	}
	work := os.join_path(os.temp_dir(), 'rasmara_wgsl_verify')
	os.mkdir_all(work) or {}
	validate(naga, work, 'simple', simple_src) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	validate(naga, work, 'compute', compute_src) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	validate(naga, work, 'f16', f16_src) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	println('PASS: emitted WGSL validated by naga (graphics + compute)')
}
