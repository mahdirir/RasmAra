// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.shader.rasmshader is the RasmShader (RS) front-end.
// RS is a V-flavored shading language that lowers to WGSL (and, via Slang, to
// SPIR-V/DXIL/MSL). This module provides a lexer and a minimal transpiler.
module shader

// TokenKind classifies a lexed token.
pub enum TokenKind {
	eof
	ident
	number
	string_lit
	op
	punct
	keyword
	attrib
}

pub struct Token {
pub:
	kind TokenKind
	text string
	line int
}

// keywords recognized by RS.
pub const keywords = ['fn', 'struct', 'let', 'mut', 'return', 'if', 'else', 'for', 'while', 'match',
	'break', 'continue']

// transpile converts RS source to WGSL by normalizing a small set of keywords.
// RS is intentionally close to WGSL; this is a syntactic normalization pass.
pub fn transpile(src string) string {
	mut out := ''
	mut i := 0
	// We process word-by-word.
	mut buf := ''
	for i < src.len {
		c := src[i]
		if is_ident_char(c) {
			buf += c.ascii_str()
			i++
		} else {
			if buf != '' {
				out += normalize_word(buf)
				buf = ''
			}
			out += c.ascii_str()
			i++
		}
	}
	if buf != '' {
		out += normalize_word(buf)
	}
	return out
}

fn normalize_word(w string) string {
	if w == 'mut' {
		return 'var'
	}
	return w
}

fn is_ident_char(c u8) bool {
	return (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || (c >= 48 && c <= 57) || c == 95
}

// lex produces a token stream (best-effort, for tooling/validation).
pub fn lex(src string) []Token {
	mut toks := []Token{}
	mut i := 0
	mut line := 1
	for i < src.len {
		c := src[i]
		if c == 10 {
			line++
			i++
			continue
		}
		if c == 32 || c == 9 || c == 13 {
			i++
			continue
		}
		if is_ident_char(c) && !(c >= 48 && c <= 57) {
			mut buf := ''
			start := i
			for i < src.len && is_ident_char(src[i]) {
				buf += src[i].ascii_str()
				i++
			}
			kind := if keywords.contains(buf) { TokenKind.keyword } else { TokenKind.ident }
			toks << Token{ kind: kind, text: buf, line: line }
			continue
		}
		if c >= 48 && c <= 57 {
			mut buf := ''
			for i < src.len && (is_ident_char(src[i])) {
				buf += src[i].ascii_str()
				i++
			}
			toks << Token{ kind: .number, text: buf, line: line }
			continue
		}
		if c == 64 { // @
			toks << Token{ kind: .attrib, text: '@', line: line }
			i++
			continue
		}
		toks << Token{ kind: .punct, text: c.ascii_str(), line: line }
		i++
	}
	toks << Token{ kind: .eof, text: '', line: line }
	return toks
}
