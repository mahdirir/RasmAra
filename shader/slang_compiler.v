// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Real Slang compiler bindings for SPEC.md section 4 steps 3-4. slangc is
// invoked with os.exec_opt's argument-array form; emitted bytes are read back
// from a private temp directory (on Windows, capturing binary output through
// a pipe would mangle it). Reflection JSON is decoded into typed V structs so
// that CPU-side code can query entry points and resource bindings.
module shader

import json2
import os
import time

pub enum SlangTarget {
	wgsl
	spirv
	dxil
	glsl
	hlsl
}

// cli_name returns the spelling accepted by slangc -target.
pub fn (t SlangTarget) cli_name() string {
	match t {
		.wgsl { return 'wgsl' }
		.spirv { return 'spirv' }
		.dxil { return 'dxil' }
		.glsl { return 'glsl' }
		.hlsl { return 'hlsl' }
		else {}
	}
	return 'spirv'
}

pub enum SlangStage {
	auto
	vertex
	fragment
	compute
	geometry
	hull
	domain
	ray_generation
	intersection
	any_hit
	closest_hit
	miss
	callable
	mesh
	amplification
}

// cli_name returns the spelling accepted by slangc -stage; auto means the
// [shader(...)] attributes in the source decide the stage.
pub fn (s SlangStage) cli_name() string {
	match s {
		.auto { return '' }
		.vertex { return 'vertex' }
		.fragment { return 'fragment' }
		.compute { return 'compute' }
		.geometry { return 'geometry' }
		.hull { return 'hull' }
		.domain { return 'domain' }
		.ray_generation { return 'raygeneration' }
		.intersection { return 'intersection' }
		.any_hit { return 'anyhit' }
		.closest_hit { return 'closesthit' }
		.miss { return 'miss' }
		.callable { return 'callable' }
		.mesh { return 'mesh' }
		.amplification { return 'amplification' }
		else {}
	}
	return ''
}

// stage_from_string converts a reflection stage string into a SlangStage.
pub fn stage_from_string(s string) SlangStage {
	match s {
		'vertex' { return .vertex }
		'fragment', 'pixel' { return .fragment }
		'compute' { return .compute }
		'geometry' { return .geometry }
		'hull', 'tesscontrol' { return .hull }
		'domain', 'tesseval' { return .domain }
		'raygeneration' { return .ray_generation }
		'intersection' { return .intersection }
		'anyhit' { return .any_hit }
		'closesthit' { return .closest_hit }
		'miss' { return .miss }
		'callable' { return .callable }
		'mesh' { return .mesh }
		'amplification', 'task' { return .amplification }
		else {}
	}
	return .auto
}

// SlangCompiler owns one private scratch directory and the slangc executable
// used for all compiles and reflections created through it.
pub struct SlangCompiler {
pub mut:
	slangc_path string
	target      SlangTarget = .spirv
	entry_point string
	stage       SlangStage = .auto
	extra_args  []string
mut:
	work_dir string
}

// find_slangc locates slangc.exe via VULKAN_SDK, with a scoop-Vulkan fallback.
// It returns an empty string when no compiler is installed.
pub fn find_slangc() string {
	mut candidates := []string{}
	sdk := os.getenv('VULKAN_SDK')
	if sdk != '' {
		candidates << os.join_path(sdk, 'Bin', 'slangc.exe')
		candidates << os.join_path(sdk, 'bin', 'slangc')
	}
	home := os.home_dir()
	scoop_sdk := os.join_path(home, 'scoop', 'apps', 'vulkan', 'current')
	candidates << os.join_path(scoop_sdk, 'Bin', 'slangc.exe')
	candidates << os.join_path(scoop_sdk, 'bin', 'slangc')
	for path in candidates {
		if os.exists(path) {
			return path
		}
	}
	return ''
}

// slangc_available reports whether find_slangc found a usable compiler.
pub fn slangc_available() bool {
	return find_slangc() != ''
}

// new_slang_compiler resolves slangc and creates the private scratch directory
// used for temporary source, binary and reflection files.
pub fn new_slang_compiler() !SlangCompiler {
	exe := find_slangc()
	if exe == '' {
		return error('slang: slangc not found; set VULKAN_SDK or install the Vulkan SDK')
	}
	work := os.join_path(os.temp_dir(), 'rasmara_slang_${os.getpid()}_${time.now().unix_nano()}')
	os.mkdir_all(work) or { return error('slang: cannot create work dir `${work}`: ${err}') }
	return SlangCompiler{ slangc_path: exe, work_dir: work }
}

// SlangReflectionBinding is the decoded form of a slangc -reflection-json
// binding object. Descriptor bindings use space/index; uniform bindings use
// offset/size/alignment.
pub struct SlangReflectionBinding {
pub mut:
	kind           string
	space          int
	index          int
	count          int
	offset         int
	size           int
	element_stride int @[json: 'elementStride']
	value          int
	alignment      int
}

// SlangReflectionParameter is a named binding: the "name"/"binding" pair used
// by both globalScope.parameters and entry-point bindings. Its type subtree is
// deliberately not decoded; bindings are what the CPU side needs.
pub struct SlangReflectionParameter {
pub mut:
	name    string
	binding SlangReflectionBinding
}

// SlangReflectionScope is the "scope" object of the reflection JSON.
pub struct SlangReflectionScope {
pub mut:
	kind       string
	parameters []SlangReflectionParameter
}

// SlangReflectionEntryPoint is one entry point plus its stages and bindings.
pub struct SlangReflectionEntryPoint {
pub mut:
	name       string
	stage      string
	parameters []SlangReflectionParameter
	bindings   []SlangReflectionParameter
}

// SlangReflection is the typed root of slangc -reflection-json output.
pub struct SlangReflection {
pub mut:
	version              string
	parameters           []SlangReflectionParameter
	global_scope         SlangReflectionScope        @[json: 'globalScope']
	entry_points         []SlangReflectionEntryPoint @[json: 'entryPoints']
	bindless_space_index int                         @[json: 'bindlessSpaceIndex']
}

// group returns the Vulkan descriptor set / register space of a binding.
pub fn (b &SlangReflectionBinding) group() int {
	return b.space
}

// binding_index returns the binding index inside the group.
pub fn (b &SlangReflectionBinding) binding_index() int {
	return b.index
}

// is_descriptor reports whether this binding is a descriptor-table slot.
pub fn (b &SlangReflectionBinding) is_descriptor() bool {
	return b.kind == 'descriptorTableSlot'
}

// entry_point finds a reflected entry point by name.
pub fn (r &SlangReflection) entry_point(name string) ?SlangReflectionEntryPoint {
	for e in r.entry_points {
		if e.name == name {
			return e
		}
	}
	return none
}

// entry_point_names returns all reflected entry-point names in source order.
pub fn (r &SlangReflection) entry_point_names() []string {
	mut names := []string{}
	for e in r.entry_points {
		names << e.name
	}
	return names
}

// stages returns the stage string of every reflected entry point.
pub fn (r &SlangReflection) stages() []string {
	mut stages := []string{}
	for e in r.entry_points {
		stages << e.stage
	}
	return stages
}

// add_resource appends a binding once, keeping the first spelling of its name.
fn add_resource(mut out []SlangReflectionParameter, mut seen map[string]bool, p SlangReflectionParameter) {
	if p.name != '' && !seen[p.name] {
		seen[p.name] = true
		out << p
	}
}

// resources returns the distinct named bindings across global scope and all
// entry points, so callers do not need to know where slangc recorded them.
pub fn (r &SlangReflection) resources() []SlangReflectionParameter {
	mut out := []SlangReflectionParameter{}
	mut seen := map[string]bool{}
	for p in r.parameters {
		add_resource(mut out, mut seen, p)
	}
	for p in r.global_scope.parameters {
		add_resource(mut out, mut seen, p)
	}
	for e in r.entry_points {
		for b in e.bindings {
			add_resource(mut out, mut seen, b)
		}
	}
	return out
}

// resource finds a distinct named resource binding by name.
pub fn (r &SlangReflection) resource(name string) ?SlangReflectionParameter {
	for p in r.resources() {
		if p.name == name {
			return p
		}
	}
	return none
}

// summary renders a short human-readable reflection report for tooling.
pub fn (r &SlangReflection) summary() string {
	resources := r.resources()
	mut out := 'slang reflection v${r.version}: ${r.entry_points.len} entry points, ${resources.len} resources'
	for e in r.entry_points {
		out += '\n  ${e.name}: ${e.stage}'
		for b in e.bindings {
			group := b.binding.group()
			index := b.binding.binding_index()
			out += '\n    ${b.name}: group=${group} binding=${index} kind=${b.binding.kind}'
		}
	}
	return out
}

fn (c &SlangCompiler) prepare_source(slang_source string) !string {
	if c.work_dir == '' {
		return error('slang: compiler was not initialised; use new_slang_compiler()')
	}
	os.mkdir_all(c.work_dir) or { return error('slang: cannot create work dir: ${err}') }
	path := os.join_path(c.work_dir, 'input.slang')
	os.write_file(path, slang_source) or { return error('slang: cannot write source `${path}`: ${err}') }
	return path
}

fn (c &SlangCompiler) base_args(src string, target SlangTarget, out string) []string {
	// Rasm's normative matrix layout is column-major. slangc's CLI default is
	// a legacy column-major setting that may change, and the Slang API default
	// is row-major, so the profile must be requested explicitly (SPEC §4,
	// LANGUAGE_SPEC.md §5.3). A caller-supplied layout flag wins.
	mut args := [c.slangc_path, src, '-target', target.cli_name()]
	mut has_layout := false
	for extra in c.extra_args {
		if extra == '-matrix-layout-column-major' || extra == '-matrix-layout-row-major' {
			has_layout = true
		}
	}
	if !has_layout {
		args << '-matrix-layout-column-major'
	}
	if c.entry_point != '' {
		args << '-entry'
		args << c.entry_point
		if c.stage != .auto {
			args << '-stage'
			args << c.stage.cli_name()
		}
	}
	args << '-o'
	args << out
	for extra in c.extra_args {
		args << extra
	}
	return args
}

fn (c &SlangCompiler) run(args []string) ! {
	os.exec_opt(args) or { return error('slangc failed (${args.join(' ')}): ${err}') }
}

// compile emits machine code or source text for one Slang target and returns
// the exact bytes written by slangc. Errors include slangc's combined output.
pub fn (c &SlangCompiler) compile(slang_source string, target SlangTarget) ![]u8 {
	src := c.prepare_source(slang_source) or { return err }
	out := os.join_path(c.work_dir, 'out.${target.cli_name()}')
	c.run(c.base_args(src, target, out)) or { return err }
	data := os.read_file(out) or { return error('slang: cannot read output `${out}`: ${err}') }
	if data.len == 0 {
		return error('slangc produced no output for target ${target.cli_name()}')
	}
	return data.bytes()
}

// reflect runs slangc with -reflection-json and decodes its report. SPIR-V is
// used for the reflection pass because it is always bundled and, unlike the
// text targets, accepts multiple entry points in a single invocation.
pub fn (c &SlangCompiler) reflect(slang_source string) !SlangReflection {
	src := c.prepare_source(slang_source) or { return err }
	out := os.join_path(c.work_dir, 'reflect_out.spv')
	json_path := os.join_path(c.work_dir, 'reflection.json')
	mut args := c.base_args(src, .spirv, out)
	args << '-reflection-json'
	args << json_path
	c.run(args) or { return err }
	raw := os.read_file(json_path) or { return error('slang: cannot read reflection JSON: ${err}') }
	r := json2.decode[SlangReflection](raw) or { return error('slang: invalid reflection JSON: ${err}') }
	return r
}

// compile_with_reflection emits bytes and reflection data in one slangc
// invocation, keeping the compiled artifact and -reflection-json in sync.
pub fn (c &SlangCompiler) compile_with_reflection(slang_source string, target SlangTarget) !([]u8, SlangReflection) {
	src := c.prepare_source(slang_source) or { return err }
	out := os.join_path(c.work_dir, 'out.${target.cli_name()}')
	json_path := os.join_path(c.work_dir, 'reflection.json')
	mut args := c.base_args(src, target, out)
	args << '-reflection-json'
	args << json_path
	c.run(args) or { return err }
	data := os.read_file(out) or { return error('slang: cannot read output `${out}`: ${err}') }
	raw := os.read_file(json_path) or { return error('slang: cannot read reflection JSON: ${err}') }
	r := json2.decode[SlangReflection](raw) or { return error('slang: invalid reflection JSON: ${err}') }
	return data.bytes(), r
}

fn portable_stage(s SlangStage) ShaderStage {
	match s {
		.vertex { return .vertex }
		.fragment { return .fragment }
		.compute { return .compute }
		else {}
	}
	return .unknown
}

fn portable_kind(kind string) ResourceKind {
	match kind {
		'constantBuffer' { return .constant_buffer }
		'texture', 'texture2D' { return .texture }
		'sampler', 'samplerState' { return .sampler }
		'storageBuffer' { return .storage_buffer }
		else {}
	}
	return .unknown
}

// to_artifact adapts tool-specific Slang reflection to the runtime-neutral
// artifact contract. This is the only place Slang reflection spells leak into
// the generic metadata API; `kind` stays unknown when slangc reports only a
// generic descriptorTableSlot instead of a concrete resource type.
pub fn (r &SlangReflection) to_artifact(target SlangTarget) ShaderArtifact {
	mut entries := []EntryPointInfo{}
	for e in r.entry_points {
		entries << EntryPointInfo{
			name:  e.name
			stage: portable_stage(stage_from_string(e.stage))
		}
	}
	mut resources := []ResourceInfo{}
	for p in r.resources() {
		resources << ResourceInfo{
			name:      p.name
			kind:      portable_kind(p.binding.kind)
			tool_kind: p.binding.kind
			group:     p.binding.group()
			binding:   p.binding.binding_index()
		}
	}
	return ShaderArtifact{
		generator:    'slangc'
		target:       target.cli_name()
		entry_points: entries
		resources:    resources
	}
}

// compile_rasm_to_binary lowers Tier-1 RasmShader to Slang and compiles it to
// the requested target with a fresh compiler.
pub fn compile_rasm_to_binary(rs_source string, target SlangTarget) ![]u8 {
	slang := compile_rasm(rs_source, .slang) or { return error('rasm: ${err}') }
	mut c := new_slang_compiler() or { return err }
	return c.compile(slang, target)
}

// compile_rasm_to_binary_with_reflection lowers RasmShader to Slang and returns
// both the compiled bytes and the matching reflection report.
pub fn compile_rasm_to_binary_with_reflection(rs_source string, target SlangTarget) !([]u8, SlangReflection) {
	slang := compile_rasm(rs_source, .slang) or { return error('rasm: ${err}') }
	mut c := new_slang_compiler() or { return err }
	return c.compile_with_reflection(slang, target)
}
