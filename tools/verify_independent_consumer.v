// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// External-style consumer check: copy ONLY the reusable shader sources into a
// private project, add an unchanged independent consumer, and run it there.
// If the compiler reached into rasmara's root module, backend, window, scene,
// material or renderer, this build would fail because none of those files are
// copied. The copied sources are also scanned for `import rasmara.` explicitly.
//
// Usage: v run tools/verify_independent_consumer.v
module main

import os
import time

const mod_file = "Module {\n\tname: 'rasmara'\n\tdescription: 'independent consumer probe'\n\tversion: '0.0.1'\n\tlicense: 'MIT'\n\tdependencies: []\n}\n"

@[noreturn]
fn fail(msg string) {
	eprintln('FAIL: ${msg}')
	exit(1)
}

fn main() {
	mut root := os.dir(os.dir(@FILE))
	if !os.is_abs_path(root) {
		root = os.join_path(os.getwd(), root)
	}
	base := os.join_path(os.temp_dir(), 'rasmara_consumer_${os.getpid()}_${time.now().unix_nano()}')
	work := os.join_path(base, 'rasmara')
	os.mkdir_all(os.join_path(work, 'shader')) or { fail('cannot create work dir: ${err}') }
	os.mkdir_all(os.join_path(work, 'testdata')) or { fail('cannot create testdata dir: ${err}') }
	os.write_file(os.join_path(work, 'v.mod'), mod_file) or { fail('cannot write v.mod: ${err}') }

	files := os.ls(os.join_path(root, 'shader')) or { fail('cannot list shader sources: ${err}') }
	mut copied := 0
	for f in files {
		if !f.ends_with('.v') || f.ends_with('_test.v') {
			continue
		}
		src := os.read_file(os.join_path(root, 'shader', f)) or { fail('cannot read ${f}: ${err}') }
		if src.contains('import rasmara.') {
			fail('${f} depends on a RasmAra graphics module')
		}
		os.write_file(os.join_path(work, 'shader', f), src) or { fail('cannot copy ${f}: ${err}') }
		copied++
	}
	if copied == 0 {
		fail('no shader sources were copied')
	}

	consumer := os.read_file(os.join_path(root, 'examples', 'independent_shader_consumer.v')) or {
		fail('cannot read consumer example: ${err}')
	}
	os.write_file(os.join_path(work, 'main.v'), consumer) or { fail('cannot write main.v: ${err}') }
	fixture := os.read_file(os.join_path(root, 'testdata', 'simple.rasm')) or {
		fail('cannot read .rasm fixture: ${err}')
	}
	os.write_file(os.join_path(work, 'testdata', 'simple.rasm'), fixture) or {
		fail('cannot copy .rasm fixture: ${err}')
	}

	cwd := os.getwd()
	os.chdir(work) or { fail('cannot enter work dir: ${err}') }
	r := os.exec_opt(['v', 'run', 'main.v', 'testdata/simple.rasm']) or {
		os.chdir(cwd) or {}
		fail('cannot run independent consumer: ${err}')
	}
	os.chdir(cwd) or {}
	if r.exit_code != 0 {
		eprintln(r.output)
		fail('independent consumer exited with ${r.exit_code}')
	}
	if !r.output.contains('PASS:') {
		eprintln(r.output)
		fail('independent consumer did not report success')
	}
	println('PASS: ${copied} shader sources compiled from an isolated project (no RasmAra runtime)')
}
