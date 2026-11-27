// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.shader provides Slang bindings and the RasmShader (RS) compiler.
module shader

pub enum ShaderLang {
	rasm
	slang
	wgsl
	glsl
}

pub struct ShaderSource {
pub:
	path   string
	source string
	lang   ShaderLang = .rasm
}
