// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Structured, runtime-neutral diagnostics for RasmShader sources.
//
// diagnose_rasm is a thin adapter over the existing compiler entry point: it
// invokes compile_rasm once and converts a failure into a ShaderDiagnostic so
// callers do not have to string-parse errors themselves. It does not change
// how compilation works. The frontend currently fails fast, so at most one
// error is reported and its source position is recovered from the error string
// via parse_diagnostic. A native multi-error collection is not yet available;
// callers must not assume this returns more than one element.
module shader

// diagnose_rasm compiles src to target and returns structured diagnostics.
// An empty slice means success. A one-element slice describes the first (and,
// for now, only) error; errors without a source position use line=0, col=0.
// The error code, when the frontend reported one, is in ShaderDiagnostic.code.
pub fn diagnose_rasm(src string, target ShaderLang) []ShaderDiagnostic {
	_ = compile_rasm(src, target) or {
		return [diagnostic_from_error(err.msg())]
	}
	return []
}

// diagnostic_from_error adapts a compiler error string to ShaderDiagnostic.
fn diagnostic_from_error(msg string) ShaderDiagnostic {
	d := parse_diagnostic(msg) or {
		return ShaderDiagnostic{
			severity: .failure
			message:  msg
			line:     0
			col:      0
		}
	}
	return d
}

// has_errors reports whether any diagnostic has failure severity.
pub fn has_errors(diags []ShaderDiagnostic) bool {
	for d in diags {
		if d.severity == .failure {
			return true
		}
	}
	return false
}
