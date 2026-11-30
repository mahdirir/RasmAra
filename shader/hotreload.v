// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.shader hot-reload: re-transpile a shader file when it changes on disk.
// This is RasmAra-side integration (file watching and caching), not part of the
// reusable compiler. Use `compile` when validated target code is wanted.
module shader

import os

pub struct ShaderCache {
pub mut:
	path     string
	last_mod i64
	source   string
	// wgsl holds the legacy textual normalisation of source. It is not
	// validated; `compile` uses the authoritative frontend instead.
	wgsl string
}

// new_shader_cache loads + transpiles a shader file.
pub fn new_shader_cache(path string) !ShaderCache {
	source := os.read_file(path) or { return error('shader cache: cannot read: ${err}') }
	mod := os.file_last_mod_unix(path)
	return ShaderCache{
		path:     path
		last_mod: mod
		source:   source
		wgsl:     transpile(source)
	}
}

// check reloads if the file changed. Returns true if reloaded.
pub fn (mut sc ShaderCache) check() bool {
	mod := os.file_last_mod_unix(sc.path)
	if mod > sc.last_mod {
		sc.last_mod = mod
		sc.source = os.read_file(sc.path) or { return false }
		sc.wgsl = transpile(sc.source)
		return true
	}
	return false
}

// wgsl_source returns the current (legacy, unvalidated) transpiled WGSL.
pub fn (sc &ShaderCache) wgsl_source() string {
	return sc.wgsl
}

// compile lowers the cached source through the authoritative RasmShader
// frontend. Unlike wgsl_source it type-checks the source and reports errors
// with line and column, and it never needs a graphics device.
pub fn (sc &ShaderCache) compile(target ShaderLang) !string {
	return compile_rasm(sc.source, target)
}
