// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Tests for the real slangc binding. Every test that needs the external
// compiler returns immediately when slangc is not installed, so the suite
// stays green on machines without the Vulkan SDK.
import os
import shader

const slang_spec_source = '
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

const slang_resource_source = '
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

fn test_slang_target_and_stage_names() {
	assert shader.SlangTarget.spirv.cli_name() == 'spirv'
	assert shader.SlangTarget.wgsl.cli_name() == 'wgsl'
	assert shader.SlangTarget.dxil.cli_name() == 'dxil'
	assert shader.SlangTarget.glsl.cli_name() == 'glsl'
	assert shader.SlangTarget.hlsl.cli_name() == 'hlsl'
	assert shader.SlangStage.vertex.cli_name() == 'vertex'
	assert shader.SlangStage.ray_generation.cli_name() == 'raygeneration'
	assert shader.SlangStage.auto.cli_name() == ''
	assert shader.stage_from_string('pixel') == .fragment
	assert shader.stage_from_string('tesscontrol') == .hull
	assert shader.stage_from_string('unknown') == .auto
}

fn test_slangc_detection_matches_availability() {
	path := shader.find_slangc()
	assert shader.slangc_available() == (path != '')
	if path != '' {
		assert os.exists(path), 'find_slangc returned a missing file: ${path}'
	}
}

fn test_slang_compile_spec_to_two_targets() {
	if !shader.slangc_available() {
		return
	}
	mut c := shader.new_slang_compiler() or { panic(err.msg()) }
	slang := shader.compile_rasm(slang_spec_source, .slang) or { panic(err.msg()) }
	spv := c.compile(slang, .spirv) or { panic(err.msg()) }
	assert spv.len >= 4, 'SPIR-V output is too short: ${spv.len}'
	assert spv[0] == 3 && spv[1] == 2 && spv[2] == 35 && spv[3] == 7, 'missing SPIR-V magic number'
	wgsl := c.compile(slang, .wgsl) or { panic(err.msg()) }
	assert wgsl.len > 0, 'WGSL output is empty'
	assert wgsl[0] != 0, 'WGSL output is not source text'
}

fn test_slang_compile_rasm_to_binary() {
	if !shader.slangc_available() {
		return
	}
	bytes := shader.compile_rasm_to_binary(slang_spec_source, .spirv) or { panic(err.msg()) }
	assert bytes.len >= 4
	assert bytes[0] == 3 && bytes[1] == 2, 'missing SPIR-V magic number'
}

fn test_slang_reflection_populated() {
	if !shader.slangc_available() {
		return
	}
	mut c := shader.new_slang_compiler() or { panic(err.msg()) }
	r := c.reflect(slang_resource_source) or { panic(err.msg()) }
	assert r.version != '', 'reflection version is empty'
	assert r.entry_points.len == 2, 'expected 2 entry points, got ${r.entry_points.len}'
	vs := r.entry_point('vs_main') or { panic('vs_main not reflected') }
	assert vs.stage == 'vertex', 'unexpected vs_main stage: ${vs.stage}'
	fs := r.entry_point('fs_main') or { panic('fs_main not reflected') }
	assert fs.stage == 'fragment', 'unexpected fs_main stage: ${fs.stage}'
	assert r.resources().len >= 3, 'expected at least 3 resource bindings'
	tex := r.resource('albedo') or { panic('albedo not reflected') }
	assert tex.binding.group() == 2, 'albedo group: ${tex.binding.group()}'
	assert tex.binding.binding_index() == 1, 'albedo binding: ${tex.binding.binding_index()}'
	assert tex.binding.is_descriptor(), 'albedo is not a descriptor binding'
	sampler := r.resource('linearSampler') or { panic('linearSampler not reflected') }
	assert sampler.binding.group() == 2
	assert sampler.binding.binding_index() == 2
	summary := r.summary()
	assert summary.contains('vs_main'), 'summary omits an entry point'
	assert summary.contains('group=2'), 'summary omits binding groups'
}

fn test_slang_compile_with_reflection() {
	if !shader.slangc_available() {
		return
	}
	mut c := shader.new_slang_compiler() or { panic(err.msg()) }
	data, r := c.compile_with_reflection(slang_resource_source, .spirv) or { panic(err.msg()) }
	assert data.len >= 4
	assert r.entry_points.len == 2
	assert r.entry_point_names().join(',') == 'vs_main,fs_main'
	assert r.stages().join(',') == 'vertex,fragment'
}

fn test_slang_compile_error_includes_compiler_output() {
	if !shader.slangc_available() {
		return
	}
	mut c := shader.new_slang_compiler() or { panic(err.msg()) }
	_ := c.compile('this is not valid Slang source', .spirv) or {
		msg := err.msg()
		assert msg.contains('slangc'), 'error lacks compiler context: ${msg}'
		return
	}
	assert false, 'invalid Slang source unexpectedly compiled'
}

fn test_slang_compile_rasm_with_reflection() {
	if !shader.slangc_available() {
		return
	}
	data, r := shader.compile_rasm_to_binary_with_reflection(slang_spec_source, .spirv) or {
		panic(err.msg())
	}
	assert data.len >= 4
	assert r.entry_points.len == 2
}
