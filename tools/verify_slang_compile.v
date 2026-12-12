// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// End-to-end check of SPEC.md section 4 steps 3-4: the SPEC RasmShader example
// is lowered to Slang, compiled by the real slangc to multiple targets, and
// reflected into typed binding metadata. Skips with exit 0 without slangc.
//
// Usage: v run tools/verify_slang_compile.v
module main

import shader

const spec = '
struct VertexIn { position: vec3<f32>; normal: vec3<f32>; uv: vec2<f32> }
struct VertexOut { @builtin(position) pos: vec4<f32>; @location(0) n: vec3<f32>; @location(1) uv: vec2<f32> }

@group(0) @binding(0) let tex: texture2d<f32>
@group(0) @binding(1) let samp: sampler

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
    return texture(tex, samp, in.uv) * vec4(in.n * 0.5 + 0.5, 1.0)
}
'

const resource_source = '
[[vk::binding(0, 0)]] cbuffer Params { float4x4 mvp; float3 tint; };
[[vk::binding(1, 2)]] Texture2D<float4> albedo;
[[vk::binding(2, 2)]] SamplerState linearSampler;

[shader("vertex")]
float4 vs_main(float3 position : POSITION) : SV_POSITION {
    return mul(mvp, float4(position, 1.0));
}

[shader("fragment")]
float4 fs_main(float2 uv : TEXCOORD0) : SV_Target {
    return albedo.Sample(linearSampler, uv) * float4(tint, 1.0);
}
'

const matrix_src = '
struct Transform { mvp: mat4<f32> }
@group(0) @binding(0) var<uniform> xf: Transform
@vertex
fn vs_matrix(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {
	return xf.mvp * vec4<f32>(f32(i), 0.0, 0.0, 1.0)
}
'

fn compile_target(c shader.SlangCompiler, slang string, target shader.SlangTarget) ! {
	bytes := c.compile(slang, target) or { return err }
	println('PASS target=${target.cli_name()} bytes=${bytes.len}')
}

fn main() {
	if !shader.slangc_available() {
		println('SKIP: slangc not found (set VULKAN_SDK)')
		return
	}
	c := shader.new_slang_compiler() or {
		eprintln('FAIL: ${err.msg()}')
		exit(1)
	}
	slang := shader.compile_rasm(spec, .slang) or {
		eprintln('FAIL: rasm lowering: ${err.msg()}')
		exit(1)
	}
	targets := [shader.SlangTarget.spirv, shader.SlangTarget.wgsl]
	for target in targets {
		compile_target(c, slang, target) or {
			eprintln('FAIL: ${err.msg()}')
			exit(1)
		}
	}
	binary, linked := c.compile_with_reflection(slang, .spirv) or {
		eprintln('FAIL: compile_with_reflection: ${err.msg()}')
		exit(1)
	}
	if binary.len < 4 || linked.entry_points.len != 2 {
		eprintln('FAIL: linked compile produced ${binary.len} bytes and ${linked.entry_points.len} entry points')
		exit(1)
	}
	println('PASS linked compile+reflection bytes=${binary.len} entries=${linked.entry_points.len}')
	dxil := c.compile(slang, .dxil) or {
		println('SKIP target=dxil (optional downstream compiler unavailable)')
		[]u8{}
	}
	if dxil.len > 0 {
		println('PASS target=dxil bytes=${dxil.len}')
	}
	r := c.reflect(resource_source) or {
		eprintln('FAIL: reflection: ${err.msg()}')
		exit(1)
	}
	println(r.summary())
	albedo := r.resource('albedo') or {
		eprintln('FAIL: albedo binding missing')
		exit(1)
	}
	if albedo.binding.group() != 2 || albedo.binding.binding_index() != 1 {
		eprintln('FAIL: albedo binding was group=${albedo.binding.group()} binding=${albedo.binding.binding_index()}')
		exit(1)
	}
	adapter := shader.compile_rasm_to_binary(spec, .spirv) or {
		eprintln('FAIL: compile_rasm_to_binary: ${err.msg()}')
		exit(1)
	}
	println('PASS adapter bytes=${adapter.len}')
	matrix := shader.compile_rasm(matrix_src, .slang) or {
		eprintln('FAIL: matrix lowering: ${err.msg()}')
		exit(1)
	}
	if !matrix.contains('mul(') {
		eprintln('FAIL: matrix product was not lowered to mul(): ${matrix}')
		exit(1)
	}
	_ = c.compile(matrix, .spirv) or {
		eprintln('FAIL: matrix slangc: ${err.msg()}')
		exit(1)
	}
	println('PASS matrix product (mul) compiled by slangc')
	println('PASS: Slang compiler, reflection and RasmShader adapter verified')
}
