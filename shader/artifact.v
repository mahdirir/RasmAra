// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Versioned, runtime-neutral compiler output contract for RasmShader.
//
// This file deliberately imports nothing: an artifact describes a compiled
// shader and its interface, not a device, window, material or scene. Both
// RasmAra's shader integration and unrelated consumers can read it. External
// toolchains (currently Slang) are adapted into this shape in their own file,
// so tool-specific JSON never becomes part of the public metadata API.
module shader

// artifact_schema_version is bumped when a field is added, removed or
// reinterpreted. Consumers should reject artifacts with another version.
pub const artifact_schema_version = 3

// rasm_language_version names the language tier actually implemented by the
// frontend. Planned features (including a compute profile) are not included.
pub const rasm_language_version = 'tier1'

pub enum DiagnosticSeverity {
	note
	warning
	failure
}

// ShaderDiagnostic keeps a source location when the compiler had one. line and
// col are 1-based; both are 0 for tool or configuration errors without source.
// code is the frontend error code (for example RS_ATOM_ORDER) when the error
// carried one, empty otherwise.
pub struct ShaderDiagnostic {
pub:
	severity DiagnosticSeverity
	message  string
	line     int
	col      int
	code     string
}

pub enum ShaderStage {
	unknown
	vertex
	fragment
	compute
}

pub struct EntryPointInfo {
pub:
	name  string
	stage ShaderStage
}

pub enum ResourceKind {
	unknown
	constant_buffer
	texture
	sampler
	storage_buffer
}

// ResourceInfo describes a declared resource interface. group/binding are -1
// when the source did not specify them. tool_kind preserves the spelling
// reported by the lowering tool; kind is its portable interpretation.
pub struct ResourceInfo {
pub:
	name      string
	kind      ResourceKind = .unknown
	tool_kind string
	group     int = -1
	binding   int = -1
}

// ResourceLayout records the computed host/device ABI for one declared
// resource (LANGUAGE_SPEC.md section 5.3). layout_* are bytes.
pub struct ResourceLayout {
pub:
	name   string
	align  int
	size   int
	stride int
	space  string
}

pub struct ShaderArtifact {
pub:
	schema_version   int    = artifact_schema_version
	language_version string = rasm_language_version
	generator        string = 'rasm-tier1'
	target           string
	entry_points     []EntryPointInfo
	resources        []ResourceInfo
	// required_capabilities names optional language capabilities. A consumer
	// MUST reject an artifact whose capabilities it does not implement.
	required_capabilities []string
	// workgroup_size is [x,y,z] for compute entry points; all zero otherwise.
	workgroup_size [3]int
	layouts        []ResourceLayout
	diagnostics    []ShaderDiagnostic
}

// new_artifact creates an empty artifact for a target spelling (e.g. wgsl).
pub fn new_artifact(target string) ShaderArtifact {
	return ShaderArtifact{ target: target }
}

// supported reports whether this consumer understands the artifact schema.
pub fn (a &ShaderArtifact) supported() bool {
	return a.schema_version == artifact_schema_version && a.target != ''
}

// entry_point returns a reflected entry point by name, if present.
pub fn (a &ShaderArtifact) entry_point(name string) ?EntryPointInfo {
	for e in a.entry_points {
		if e.name == name {
			return e
		}
	}
	return none
}

// resource returns a declared resource by name, if present.
pub fn (a &ShaderArtifact) resource(name string) ?ResourceInfo {
	for r in a.resources {
		if r.name == name {
			return r
		}
	}
	return none
}

// stage_from_rs maps a parsed RS stage attribute to the portable stage enum.
pub fn stage_from_rs(stage string) ShaderStage {
	match stage {
		'vertex' { return .vertex }
		'fragment' { return .fragment }
		'compute' { return .compute }
		else {}
	}
	return .unknown
}

// kind_from_rs maps an RS global type to a portable resource kind. Globals
// without a recognised builtin type stay unknown rather than being guessed.
pub fn kind_from_rs(typ RsType) ResourceKind {
	match typ.name {
		'texture2d' { return .texture }
		'texture_storage_2d' { return .texture }
		'sampler' { return .sampler }
		else {}
	}
	return .unknown
}

// parse_diagnostic converts the frontend's `rasm: line N, col M: [error[CODE]:] ...`
// error into a structured diagnostic. The error code, when present, is moved to
// its own field. It returns none for errors that carry no source position
// (missing external tool, invalid target, and so on).
pub fn parse_diagnostic(msg string) ?ShaderDiagnostic {
	parts := msg.split(': ')
	if parts.len < 3 || parts[0] != 'rasm' {
		return none
	}
	pos := parts[1].split(', ')
	if pos.len != 2 {
		return none
	}
	line_parts := pos[0].split(' ')
	col_parts := pos[1].split(' ')
	if line_parts.len != 2 || col_parts.len != 2 || line_parts[0] != 'line' || col_parts[0] != 'col' {
		return none
	}
	line := line_parts[1].int()
	col := col_parts[1].int()
	if line < 1 || col < 1 {
		return none
	}
	mut message := parts[2..].join(': ')
	mut code := ''
	if message.starts_with('error[') {
		if end := message.index(']: ') {
			code = message['error['.len..end]
			message = message[end + ']: '.len..]
		}
	}
	return ShaderDiagnostic{
		severity: .failure
		message:  message
		line:     line
		col:      col
		code:     code
	}
}
