// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.shader hot-reload: re-transpile a shader file when it changes on disk.
module shader

import os

pub struct ShaderCache {
pub mut:
	path     string
	last_mod i64
	source   string
	wgsl     string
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

// wgsl_source returns the current transpiled WGSL.
pub fn (sc &ShaderCache) wgsl_source() string {
	return sc.wgsl
}
