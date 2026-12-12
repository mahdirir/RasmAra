// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Legacy RasmShader token API, kept for source compatibility with consumers
// that used `shader.lex` / `shader.transpile` before the full frontend existed.
//
// There is exactly one authoritative tokenizer and compiler: lex_rs / parse_rasm
// in rs.v. `lex` below is only a typed view over that tokenizer. `transpile` is
// a textual keyword normaliser, not a compiler: it performs no validation and
// must not be used to produce shader code. Use compile_rasm or
// compile_rasm_artifact for real lowering.
module shader

// TokenKind classifies a legacy token.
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
	'break', 'continue']!

// transpile normalises the `mut` keyword to WGSL's `var` in plain text. It is
// retained for API compatibility only; it does not parse or validate RS and
// must not be used as a compilation path.
pub fn transpile(src string) string {
	mut out := ''
	mut i := 0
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
	return (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c >= 48 && c <= 57 || c == 95
}

// lex returns a legacy token view of src. It delegates to the authoritative
// lexer so that tokenisation has a single implementation; source errors cannot
// be reported through this API, so invalid input yields just an EOF token.
pub fn lex(src string) []Token {
	auth := lex_rs(src) or { return [Token{ kind: .eof, text: '', line: 1 }] }
	mut toks := []Token{cap: auth.len}
	for t in auth {
		kind := match t.kind {
			.eof { TokenKind.eof }
			.ident {
				if keywords.contains(t.text) { TokenKind.keyword } else { TokenKind.ident }
			}
			.number { TokenKind.number }
			.annotation { TokenKind.attrib }
			.punct { TokenKind.punct }
		}
		toks << Token{ kind: kind, text: t.text, line: t.line }
	}
	return toks
}
