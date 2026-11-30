// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Emits the SPEC §4 example (plus if/else and casts) to HLSL-like Slang via
// shader.compile_rasm and compiles both entry points with slangc from the
// Vulkan SDK. Skips (exit 0) when slangc is not installed.
//
// Usage: v run tools/verify_slang.v
module main

import os
import rasmara.shader

const spec = '
struct VertexIn { position: vec3<f32>; normal: vec3<f32>; uv: vec2<f32> }
struct VertexOut { @builtin(position) pos: vec4<f32>; @location(0) n: vec3<f32>; @location(1) uv: vec2<f32> }

@vertex
fn vs_main(in: VertexIn) -> VertexOut {
 mut out: VertexOut
 out.pos = vec4(in.position, 1.0)
 out.n = in.normal
 out.uv = in.uv
 return out
}

@fragment
fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
 return vec4(in.n * 0.5 + 0.5, 1.0)
}
'

const branching = '
// bool is not host-shareable in the Rasm ABI; use an integer stage flag.
struct A { x: f32; flag: i32 }
@fragment
fn fs_main(in: A) -> @location(0) vec4<f32> {
 if in.flag > 0 {
  let b: i32 = i32(1.5)
  return vec4(f32(b), 0.0, 0.0, 1.0)
 } else {
  return vec4(0.0, 0.0, 1.0, 1.0)
 }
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

fn compile_one(slangc string, work string, name string, src string, entries [][]string) ! {
	slang := shader.compile_rasm(src, .slang) or { return error('${err}') }
	path := os.join_path(work, '${name}.slang')
	os.write_file(path, slang) or { return error('${err}') }
	for pair in entries {
		out := os.join_path(work, '${name}_${pair[0]}.spv')
		r := os.exec_opt([slangc, path, '-target', 'spirv', '-entry', pair[0], '-stage', pair[1],
			'-o', out]) or {
			return error('${err}')
		}
		if r.exit_code != 0 {
			return error('slangc ${name}/${pair[0]}: ${r.output}')
		}
	}
}

fn main() {
	slangc := find_slangc()
	if slangc == '' {
		println('SKIP: slangc not found (set VULKAN_SDK)')
		return
	}
	work := os.join_path(os.temp_dir(), 'rasmara_slang_verify')
	os.mkdir_all(work) or {}
	compile_one(slangc, work, 'spec', spec, [
		['vs_main', 'vertex']
		['fs_main', 'fragment'],
	]) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	compile_one(slangc, work, 'branching', branching, [['fs_main', 'fragment']]) or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	println('PASS: emitted Slang compiles with slangc (vertex + fragment + if/else + casts)')
}
