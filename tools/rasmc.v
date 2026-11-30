// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmc is a standalone RasmShader command interface. It lowers .rasm files to
// WGSL or Slang text without creating a device, window or renderer, and prints
// a versioned artifact summary so callers can inspect the compiled interface.
//
// Usage:
//   v run tools/rasmc.v --input shader.rasm [--target wgsl|slang] [--output out.txt]
module main

import os
import rasmara.shader

const usage = 'usage: rasmc --input <file.rasm> [--target wgsl|slang] [--output <file>]\n       rasmc --version | --help'

@[noreturn]
fn fail(msg string) {
	eprintln('FAIL: ${msg}')
	exit(1)
}

fn main() {
	mut target := 'wgsl'
	mut in_path := ''
	mut out_path := ''
	mut i := 1
	for i < os.args.len {
		arg := os.args[i]
		match arg {
			'-h', '--help' {
				println(usage)
				return
			}
			'--version' {
				println('rasmc: rasm-language=${shader.rasm_language_version} artifact-schema=${shader.artifact_schema_version}')
				return
			}
			'--target', '--input', '--output' {
				i++
				if i >= os.args.len {
					fail('${arg} needs a value')
				}
				value := os.args[i]
				match arg {
					'--target' { target = value }
					'--input' { in_path = value }
					else { out_path = value }
				}
			}
			else {
				if arg.starts_with('-') {
					fail('unknown option `${arg}`')
				}
				if in_path != '' {
					fail('only one input file is supported')
				}
				in_path = arg
			}
		}
		i++
	}
	if in_path == '' {
		fail(usage)
	}
	if target != 'wgsl' && target != 'slang' {
		fail('unknown target `${target}` (expected wgsl or slang)')
	}
	src := os.read_file(in_path) or { fail('cannot read ${in_path}: ${err}') }
	lang := if target == 'wgsl' { shader.ShaderLang.wgsl } else { shader.ShaderLang.slang }
	code, artifact := shader.compile_rasm_artifact(src, lang) or {
		fail('${err.msg()}')
	}
	if out_path == '' {
		print(code)
	} else {
		os.write_file(out_path, code) or { fail('cannot write ${out_path}: ${err}') }
	}
	for e in artifact.entry_points {
		eprintln('entry: ${e.name} stage=${e.stage}')
	}
	for r in artifact.resources {
		eprintln('resource: ${r.name} kind=${r.kind} group=${r.group} binding=${r.binding}')
	}
}
