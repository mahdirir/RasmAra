// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// RasmShader (RS) Tier 1: a small, statically typed, V-flavoured front-end
// lowering SPEC.md section 4's shader subset to WGSL. Common implicit
// conversions are rejected; no pointers, no control flow yet. Lexer, parser
// and type errors carry line and column; target-selection errors have no
// source position.
module shader

enum RsTokKind {
	eof
	ident
	number
	annotation
	punct
}

struct RsToken {
mut:
	kind RsTokKind
	text string
	line int
	col  int
}

struct RsField {
mut:
	attrs []string
	name  string
	typ   RsType
}

struct RsType {
mut:
	name string
	elem string
}

enum RsExprKind {
	literal
	path
	call
	binary
	group
}

struct RsExpr {
mut:
	kind   RsExprKind
	text   string
	op     string
	is_int bool
	args   []&RsExpr
	left   &RsExpr = unsafe { nil }
	right  &RsExpr = unsafe { nil }
	inner  &RsExpr = unsafe { nil }
}

enum RsStmtKind {
	let_
	var_
	assign
	return_
	if_
}

struct RsStmt {
mut:
	kind      RsStmtKind
	name      string
	typ       RsType
	target    string
	expr      &RsExpr = unsafe { nil }
	cond      &RsExpr = unsafe { nil }
	then_body []RsStmt
	else_body []RsStmt
	line      int
}

struct RsFn {
mut:
	stage      string
	name       string
	param      string
	param_type RsType
	ret_attrs  []string
	ret_type   RsType
	body       []RsStmt
}

struct RsStructDecl {
mut:
	name   string
	fields []RsField
}

struct RsProgram {
mut:
	structs []RsStructDecl
	fns     []RsFn
}

// compile_rasm lowers a Tier-1 RS source string to WGSL or HLSL-like Slang.
// Source errors include a line and column; target selection has no position.
pub fn compile_rasm(src string, target ShaderLang) !string {
	if target != .wgsl && target != .slang {
		return error('rasm: only WGSL and Slang targets are implemented')
	}
	toks := lex_rs(src) or { return error('${err}') }
	mut p := RsParser{ toks: toks }
	prog := p.parse_program() or { return error('${err}') }
	if target == .slang {
		return emit_slang(&prog)
	}
	return emit_wgsl(&prog)
}

fn is_alpha(c u8) bool {
	return (c >= u8(97) && c <= u8(122)) || (c >= u8(65) && c <= u8(90)) || c == u8(95)
}

fn is_digit(c u8) bool {
	return c >= u8(48) && c <= u8(57)
}

fn lex_rs(src string) ![]RsToken {
	mut toks := []RsToken{}
	b := src.bytes()
	mut i := 0
	mut line := 1
	mut col := 1
	for i < b.len {
		c := b[i]
		if c == u8(10) {
			line++
			col = 1
			i++
			continue
		}
		if c == u8(32) || c == u8(9) || c == u8(13) {
			i++
			col++
			continue
		}
		if c == u8(47) && i + 1 < b.len && b[i + 1] == u8(47) {
			for i < b.len && b[i] != u8(10) {
				i++
			}
			continue
		}
		start := i
		start_col := col
		if is_alpha(c) || c == u8(64) {
			if c == u8(64) {
				i++
			}
			for i < b.len && (is_alpha(b[i]) || is_digit(b[i]) || b[i] == u8(95)) {
				i++
			}
			kind := if b[start] == u8(64) { RsTokKind.annotation } else { RsTokKind.ident }
			toks << RsToken{ kind: kind, text: src[start..i], line: line, col: start_col }
			col += i - start
			continue
		}
		if is_digit(c) {
			for i < b.len && (is_digit(b[i]) || b[i] == u8(46)) {
				i++
			}
			toks << RsToken{ kind: .number, text: src[start..i], line: line, col: start_col }
			col += i - start
			continue
		}
		if c == u8(45) && i + 1 < b.len && b[i + 1] == u8(62) {
			toks << RsToken{ kind: .punct, text: '->', line: line, col: start_col }
			i += 2
			col += 2
			continue
		}
		if i + 1 < b.len && (c == u8(60) || c == u8(62) || c == u8(61) || c == u8(33))
			&& b[i + 1] == u8(61) {
			toks << RsToken{ kind: .punct, text: src[start..start + 2], line: line, col: start_col }
			i += 2
			col += 2
			continue
		}
		if c == u8(123) || c == u8(125) || c == u8(40) || c == u8(41) || c == u8(60)
			|| c == u8(62) || c == u8(44) || c == u8(59) || c == u8(58) || c == u8(61)
			|| c == u8(46) || c == u8(43) || c == u8(45) || c == u8(42) || c == u8(47)
			|| c == u8(33) {
			toks << RsToken{ kind: .punct, text: src[start..start + 1], line: line, col: start_col }
			i++
			col++
			continue
		}
		return error('rasm: line ${line}, col ${col}: unexpected character')
	}
	toks << RsToken{ kind: .eof, text: '', line: line, col: col }
	return toks
}

struct RsParser {
mut:
	toks           []RsToken
	pos            int
	structs        map[string][]RsField
	types          map[string]bool
	vars           map[string]RsType
	current_struct string
	locations      []int
	fn_names       map[string]bool
	current_ret    RsType
}

fn (p &RsParser) peek() RsToken {
	return p.toks[p.pos]
}

fn (mut p RsParser) advance() RsToken {
	t := p.toks[p.pos]
	if p.pos + 1 < p.toks.len {
		p.pos++
	}
	return t
}

fn (p &RsParser) fail(msg string) string {
	t := p.peek()
	return 'rasm: line ${t.line}, col ${t.col}: ${msg}'
}

fn (mut p RsParser) expect(text string) !RsToken {
	t := p.peek()
	if t.text != text {
		return error(p.fail('expected `${text}`, found `${t.text}`'))
	}
	return p.advance()
}

fn (mut p RsParser) parse_type() !RsType {
	t := p.peek()
	if t.kind != .ident {
		return error(p.fail('expected a type name'))
	}
	name := p.advance().text
	mut elem := ''
	if p.peek().text == '<' {
		p.advance()
		elem_t := p.peek()
		if elem_t.kind != .ident {
			return error(p.fail('expected an element type'))
		}
		elem = p.advance().text
		p.expect('>') or { return err }
	}
	if !p.types[name] && name !in p.structs {
		return error('rasm: line ${t.line}, col ${t.col}: unknown type `${name}`')
	}
	if elem != '' && !p.types[elem] && elem !in p.structs {
		return error('rasm: line ${t.line}, col ${t.col}: unknown element type `${elem}`')
	}
	return RsType{ name: name, elem: elem }
}

fn (mut p RsParser) parse_program() !RsProgram {
	mut prog := RsProgram{}
	p.fn_names = {}
	p.types = {
		'f32':  true
		'i32':  true
		'u32':  true
		'bool': true
		'vec2': true
		'vec3': true
		'vec4': true
		'mat2': true
		'mat3': true
		'mat4': true
	}
	for p.peek().kind != .eof {
		if p.peek().text == 'struct' {
			mut s := RsStructDecl{}
			p.advance()
			name_t := p.peek()
			if name_t.kind != .ident {
				return error(p.fail('expected a struct name'))
			}
			s.name = p.advance().text
			if p.types[s.name] {
				return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate builtin type `${s.name}`')
			}
			if s.name in p.structs {
				return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate struct `${s.name}`')
			}
			p.structs[s.name] = []RsField{}
			p.current_struct = s.name
			p.locations = []int{}
			p.expect('{') or { return err }
			for p.peek().text != '}' {
				if p.peek().kind == .eof {
					return error(p.fail('unterminated struct'))
				}
				field := p.parse_field() or { return err }
				p.structs[s.name] << field
				s.fields << field
				if p.peek().text == ';' {
					p.advance()
				}
			}
			p.expect('}') or { return err }
			prog.structs << s
		} else if p.peek().kind == .annotation || p.peek().text == 'fn' {
			name_t := p.peek()
			f := p.parse_fn() or { return err }
			if f.name in p.fn_names || f.name in p.structs {
				return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate function `${f.name}`')
			}
			p.fn_names[f.name] = true
			prog.fns << f
		} else {
			return error(p.fail('expected `struct` or `fn`'))
		}
	}
	return prog
}

fn all_digits(s string) bool {
	if s.len == 0 {
		return false
	}
	for c in s {
		if c < u8(48) || c > u8(57) {
			return false
		}
	}
	return true
}

// parse_annotation consumes @name or @name(arg), validating the built-in
// attribute spellings instead of copying raw text into invalid WGSL.
fn (mut p RsParser) parse_annotation() !string {
	t := p.advance()
	mut text := t.text
	mut args := []string{}
	if p.peek().text == '(' {
		p.advance()
		for p.peek().text != ')' {
			if p.peek().kind == .eof {
				return error(p.fail('expected `)`'))
			}
			args << p.advance().text
		}
		p.expect(')') or { return err }
		text += '(${args.join(',')})'
	}
	name := text.split('(')[0]
	if !(name in ['@vertex', '@fragment', '@location', '@builtin']) {
		return error('rasm: line ${t.line}, col ${t.col}: unknown attribute `${name}`')
	}
	if name == '@location' && (args.len != 1 || !all_digits(args[0])) {
		return error('rasm: line ${t.line}, col ${t.col}: @location needs one non-negative integer')
	}
	if name == '@builtin' && (args.len != 1 || !(args[0] in [
		'position',
		'vertex_index',
		'instance_index',
		'front_facing',
		'frag_depth',
		'sample_index',
		'sample_mask',
	])) {
		return error('rasm: line ${t.line}, col ${t.col}: unknown @builtin name')
	}
	if (name == '@vertex' || name == '@fragment') && args.len > 0 {
		return error('rasm: line ${t.line}, col ${t.col}: ${name} takes no arguments')
	}
	if name == '@location' && args.len == 1 {
		if args[0].len > 1 && args[0][0] == u8(48) {
			return error('rasm: line ${t.line}, col ${t.col}: malformed @location value')
		}
		if args[0].len > 5 || args[0].int() > 65535 {
			return error('rasm: line ${t.line}, col ${t.col}: @location out of range')
		}
	}
	return text
}

fn (mut p RsParser) parse_field() !RsField {
	mut attrs := []string{}
	for p.peek().kind == .annotation {
		a := p.parse_annotation() or { return err }
		if a.starts_with('@location(') {
			loc := a['@location('.len..a.len - 1].int()
			if loc in p.locations {
				return error('rasm: line ${p.peek().line}, col ${p.peek().col}: duplicate @location(${loc})')
			}
			p.locations << loc
		}
		attrs << a
	}
	for a in attrs {
		n := a.split('(')[0]
		if n == '@vertex' || n == '@fragment' {
			return error('rasm: line ${p.peek().line}, col ${p.peek().col}: ${n} is only valid on functions')
		}
	}
	name_t := p.peek()
	if name_t.kind != .ident {
		return error(p.fail('expected a field name'))
	}
	name := p.advance().text
	for f in p.structs[p.current_struct] {
		if f.name == name {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate field `${name}`')
		}
	}
	p.expect(':') or { return err }
	typ := p.parse_type() or { return err }
	return RsField{ attrs: attrs, name: name, typ: typ }
}

fn (mut p RsParser) parse_fn() !RsFn {
	mut f := RsFn{}
	p.vars = {}
	mut stage := ''
	for p.peek().kind == .annotation {
		a := p.parse_annotation() or { return err }
		if a == '@vertex' || a == '@fragment' {
			stage = a[1..]
		}
	}
	if stage == '' {
		return error(p.fail('a function needs @vertex or @fragment'))
	}
	f.stage = stage
	p.expect('fn') or { return err }
	name_t := p.peek()
	if name_t.kind != .ident {
		return error(p.fail('expected a function name'))
	}
	f.name = p.advance().text
	p.expect('(') or { return err }
	param_t := p.peek()
	if param_t.kind != .ident {
		return error(p.fail('expected a parameter name'))
	}
	f.param = p.advance().text
	p.expect(':') or { return err }
	f.param_type = p.parse_type() or { return err }
	p.vars[f.param] = f.param_type
	p.expect(')') or { return err }
	p.expect('->') or { return err }
	if p.peek().kind == .annotation {
		a := p.parse_annotation() or { return err }
		n := a.split('(')[0]
		if n == '@vertex' || n == '@fragment' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: ${n} cannot decorate a return type')
		}
		f.ret_attrs << a
	}
	f.ret_type = p.parse_type() or { return err }
	p.current_ret = f.ret_type
	p.expect('{') or { return err }
	for p.peek().text != '}' {
		if p.peek().kind == .eof {
			return error(p.fail('unterminated function body'))
		}
		f.body << p.parse_stmt() or { return err }
	}
	p.expect('}') or { return err }
	return f
}

fn (p &RsParser) check_bool_expr(expr &RsExpr, line int, col int) ! {
	e := unwrap_group(expr)
	p.check_expr_paths(e, line, col) or { return err }
	validate_expr(e, line, col) or { return err }
	if e.kind == .binary && e.op in ['>', '<', '>=', '<=', '==', '!='] {
		return
	}
	if e.kind == .call && e.text == 'bool' {
		return
	}
	if e.kind == .path {
		t := resolve_path(p, e.text.split('.'), line, col) or { return err }
		if t.name == 'bool' {
			return
		}
	}
	return error('rasm: line ${line}, col ${col}: condition must be bool')
}

fn (mut p RsParser) parse_block() ![]RsStmt {
	p.expect('{') or { return err }
	mut body := []RsStmt{}
	for p.peek().text != '}' {
		if p.peek().kind == .eof {
			return error(p.fail('unterminated block'))
		}
		body << p.parse_stmt() or { return err }
	}
	p.expect('}') or { return err }
	return body
}

fn (mut p RsParser) parse_stmt() !RsStmt {
	pos_t := p.peek()
	mut s := RsStmt{ line: pos_t.line }
	if p.peek().text == 'if' {
		p.advance()
		cond := p.parse_expr() or { return err }
		p.check_bool_expr(cond, pos_t.line, pos_t.col) or { return err }
		s.kind = .if_
		s.cond = cond
		saved_vars := p.vars.clone()
		s.then_body = p.parse_block() or { return err }
		p.vars = saved_vars.clone()
		if p.peek().text == 'else' {
			p.advance()
			s.else_body = p.parse_block() or { return err }
			p.vars = saved_vars.clone()
		}
		return s
	}
	if p.peek().text == 'return' {
		p.advance()
		s.kind = .return_
		s.expr = p.parse_expr() or { return err }
		check_assignment('return', p.current_ret, s.expr, s.line, pos_t.col) or { return err }
		validate_expr(s.expr, s.line, pos_t.col) or { return err }
		p.check_expr_paths(s.expr, s.line, pos_t.col) or { return err }
		return s
	}
	if p.peek().text == 'let' || p.peek().text == 'mut' {
		is_var := p.advance().text == 'mut'
		s.kind = if is_var { .var_ } else { .let_ }
		name_t := p.peek()
		if name_t.kind != .ident {
			return error(p.fail('expected a variable name'))
		}
		s.name = p.advance().text
		if s.name in p.vars {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate local `${s.name}`')
		}
		p.expect(':') or { return err }
		s.typ = p.parse_type() or { return err }
		if !is_var && p.peek().text != '=' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: let requires an initializer')
		}
		if p.peek().text == '=' {
			p.advance()
			s.expr = p.parse_expr() or { return err }
			check_assignment(s.name, s.typ, s.expr, name_t.line, name_t.col) or { return err }
			validate_expr(s.expr, name_t.line, name_t.col) or { return err }
			p.check_expr_paths(s.expr, name_t.line, name_t.col) or { return err }
		}
		p.vars[s.name] = s.typ
		return s
	}
	// assignment: target = expr
	target_t := p.peek()
	if target_t.kind != .ident {
		return error(p.fail('expected a statement'))
	}
	mut target := p.advance().text
	for p.peek().text == '.' {
		p.advance()
		part := p.peek()
		if part.kind != .ident {
			return error(p.fail('expected a member name'))
		}
		target += '.' + p.advance().text
	}
	p.expect('=') or { return err }
	s.kind = .assign
	s.target = target
	s.expr = p.parse_expr() or { return err }
	parts := target.split('.')
	base := parts[0]
	check_typ := resolve_path(p, parts, target_t.line, target_t.col) or { return err }
	check_assignment(base, check_typ, s.expr, target_t.line, target_t.col) or { return err }
	p.check_expr_paths(s.expr, target_t.line, target_t.col) or { return err }
	validate_expr(s.expr, target_t.line, target_t.col) or { return err }
	return s
}

// resolve_path checks a dotted name against the declared variables, structs
// and vector components. It is the single decision point for both assignment
// targets and paths used inside expressions.
fn resolve_path(p &RsParser, parts []string, line int, col int) !RsType {
	base := parts[0]
	mut typ := p.vars[base] or {
		return error('rasm: line ${line}, col ${col}: undeclared `${base}`')
	}
	for i in 1 .. parts.len {
		segment := parts[i]
		if typ.name in p.structs {
			mut found := false
			for f in p.structs[typ.name] {
				if f.name == segment {
					typ = f.typ
					found = true
				}
			}
			if !found {
				return error('rasm: line ${line}, col ${col}: unknown field `${segment}`')
			}
		} else if typ.name.starts_with('vec') && segment in [
			'x',
			'y',
			'z',
			'w',
			'r',
			'g',
			'b',
			'a',
		] {
			typ = RsType{ name: 'f32' }
		} else {
			return error('rasm: line ${line}, col ${col}: unknown field `${segment}`')
		}
	}
	return typ
}

fn (p &RsParser) check_expr_paths(expr &RsExpr, line int, col int) ! {
	if expr.kind == .path {
		resolve_path(p, expr.text.split('.'), line, col) or { return err }
	}
	if expr.kind == .binary {
		p.check_expr_paths(expr.left, line, col) or { return err }
		p.check_expr_paths(expr.right, line, col) or { return err }
	}
	if expr.kind == .group {
		p.check_expr_paths(expr.inner, line, col) or { return err }
	}
	if expr.kind == .call {
		for a in expr.args {
			p.check_expr_paths(a, line, col) or { return err }
		}
	}
}

fn unwrap_group(expr &RsExpr) &RsExpr {
	if expr.kind == .group {
		return unwrap_group(expr.inner)
	}
	return expr
}

fn check_assignment(name string, typ RsType, expr &RsExpr, line int, col int) ! {
	e := unwrap_group(expr)
	if e.kind == .call && is_cast_name(e.text) {
		if e.text != typ.name {
			return error('rasm: line ${line}, col ${col}: implicit conversion of ${e.text} to ${typ.name} for `${name}`')
		}
		return // an explicit cast to the declared type is always allowed
	}
	composite := typ.name.starts_with('vec') || typ.name.starts_with('mat')
	if composite && (e.kind == .literal || e.kind == .binary
		|| (e.kind == .call && !e.text.starts_with('vec') && !e.text.starts_with('mat'))) {
		return error('rasm: line ${line}, col ${col}: implicit conversion of scalar to ${typ.name} for `${name}`')
	}
	if typ.name == 'bool' && (e.kind == .literal || (e.kind == .binary && !is_comparison(e))) {
		return error('rasm: line ${line}, col ${col}: implicit conversion of scalar to bool for `${name}`')
	}
	if typ.name == 'f32' && has_int_literal(expr) {
		return error('rasm: line ${line}, col ${col}: implicit conversion of integer literal to f32 for `${name}`')
	}
	if (typ.name == 'i32' || typ.name == 'u32') && has_float_literal(expr) {
		return error('rasm: line ${line}, col ${col}: implicit conversion of float literal to ${typ.name} for `${name}`')
	}
}

fn has_float_literal(expr &RsExpr) bool {
	e := unwrap_group(expr)
	if e.kind == .call && is_cast_name(e.text) {
		return false // an explicit cast is not an implicit conversion
	}
	if e.kind == .literal && !e.is_int {
		return true
	}
	if e.kind == .binary {
		return has_float_literal(e.left) || has_float_literal(e.right)
	}
	if e.kind == .call {
		for a in e.args {
			if has_float_literal(a) {
				return true
			}
		}
	}
	return false
}

fn is_cast_name(name string) bool {
	return name in ['f32', 'i32', 'u32', 'bool']
}

fn has_int_literal(expr &RsExpr) bool {
	e := unwrap_group(expr)
	if e.kind == .call && is_cast_name(e.text) {
		return false // an explicit cast is not an implicit conversion
	}
	if e.kind == .literal && e.is_int {
		return true
	}
	if e.kind == .binary {
		return has_int_literal(e.left) || has_int_literal(e.right)
	}
	if e.kind == .call {
		for a in e.args {
			if has_int_literal(a) {
				return true
			}
		}
	}
	return false
}

// validate_expr rejects integer literals passed to vecN<f32> constructors,
// including literals nested in parentheses, binary expressions or sub-calls.
fn validate_expr(expr &RsExpr, line int, col int) ! {
	if expr.kind == .call {
		for a in expr.args {
			if expr.text.starts_with('vec') && has_int_literal(a) {
				return error('rasm: line ${line}, col ${col}: implicit conversion of integer literal to f32 in `${expr.text}`')
			}
			validate_expr(a, line, col) or { return err }
		}
	}
	if expr.kind == .binary {
		validate_expr(expr.left, line, col) or { return err }
		validate_expr(expr.right, line, col) or { return err }
	}
	if expr.kind == .group {
		validate_expr(expr.inner, line, col) or { return err }
	}
}

fn (mut p RsParser) parse_expr() !&RsExpr {
	return p.parse_comparison() or { return err }
}

fn is_comparison(e &RsExpr) bool {
	return e.kind == .binary && e.op in ['>', '<', '>=', '<=', '==', '!=']
}

fn (mut p RsParser) parse_comparison() !&RsExpr {
	t := p.peek()
	mut left := p.parse_additive() or { return err }
	for p.peek().text in ['>', '<', '>=', '<=', '==', '!='] {
		op := p.advance().text
		right := p.parse_additive() or { return err }
		if is_comparison(left) || is_comparison(right) {
			return error('rasm: line ${t.line}, col ${t.col}: chained comparisons are not supported')
		}
		mut node := &RsExpr{ kind: .binary, op: op }
		node.left = left
		node.right = right
		left = node
	}
	return left
}

fn (mut p RsParser) parse_additive() !&RsExpr {
	mut left := p.parse_multiplicative() or { return err }
	for p.peek().text == '+' || p.peek().text == '-' {
		op := p.advance().text
		right := p.parse_multiplicative() or { return err }
		mut node := &RsExpr{ kind: .binary, op: op }
		node.left = left
		node.right = right
		left = node
	}
	return left
}

fn (mut p RsParser) parse_multiplicative() !&RsExpr {
	mut left := p.parse_primary() or { return err }
	for p.peek().text == '*' || p.peek().text == '/' {
		op := p.advance().text
		right := p.parse_primary() or { return err }
		mut node := &RsExpr{ kind: .binary, op: op }
		node.left = left
		node.right = right
		left = node
	}
	return left
}

fn (mut p RsParser) parse_primary() !&RsExpr {
	t := p.peek()
	if t.kind == .number {
		p.advance()
		return &RsExpr{ kind: .literal, text: t.text, is_int: !t.text.contains('.') }
	}
	if t.kind == .ident {
		p.advance()
		mut path := t.text
		for p.peek().text == '.' {
			p.advance()
			part := p.peek()
			if part.kind != .ident {
				return error(p.fail('expected a member name'))
			}
			path += '.' + p.advance().text
		}
		if p.peek().text == '(' {
			p.advance()
			mut args := []&RsExpr{}
			for p.peek().text != ')' {
				args << p.parse_expr() or { return err }
				if p.peek().text == ',' {
					p.advance()
				} else {
					break
				}
			}
			p.expect(')') or { return err }
			return &RsExpr{ kind: .call, text: path, args: args }
		}
		return &RsExpr{ kind: .path, text: path }
	}
	if t.text == '(' {
		p.advance()
		e := p.parse_expr() or { return err }
		p.expect(')') or { return err }
		return &RsExpr{ kind: .group, inner: e }
	}
	return error(p.fail('expected an expression'))
}

fn slang_call_name(name string) string {
	match name {
		'f32' {
			return 'float'
		}
		'i32' {
			return 'int'
		}
		'u32' {
			return 'uint'
		}
		'vec2' {
			return 'float2'
		}
		'vec3' {
			return 'float3'
		}
		'vec4' {
			return 'float4'
		}
		'mat2' {
			return 'float2x2'
		}
		'mat3' {
			return 'float3x3'
		}
		'mat4' {
			return 'float4x4'
		}
		else {}
	}
	return name
}

fn emit_expr_lang(e &RsExpr, slang bool) string {
	match e.kind {
		.literal, .path {
			return e.text
		}
		.call {
			mut name := e.text
			if slang {
				name = slang_call_name(name)
			} else if name.starts_with('vec') && !name.contains('<') {
				name += '<f32>'
			}
			mut args := []string{}
			for a in e.args {
				args << emit_expr_lang(a, slang)
			}
			return '${name}(${args.join(', ')})'
		}
		.binary {
			return '${emit_expr_lang(e.left, slang)} ${e.op} ${emit_expr_lang(e.right, slang)}'
		}
		.group {
			return '(${emit_expr_lang(e.inner, slang)})'
		}
	}
	return ''
}

fn slang_type(t RsType) string {
	if t.name.starts_with('vec') && t.name.len == 4 {
		return 'float${t.name[3..4]}'
	}
	if t.name.starts_with('mat') && t.name.len == 4 {
		d := t.name[3..4]
		return 'float${d}x${d}'
	}
	match t.name {
		'f32' {
			return 'float'
		}
		'i32' {
			return 'int'
		}
		'u32' {
			return 'uint'
		}
		else {}
	}
	return t.name
}

fn emit_stmts(stmts []RsStmt, slang bool, indent string) string {
	mut out := ''
	for s in stmts {
		match s.kind {
			.if_ {
				cond := emit_expr_lang(s.cond, slang)
				if slang {
					out += '${indent}if (${cond}) {\n'
				} else {
					out += '${indent}if ${cond} {\n'
				}
				out += emit_stmts(s.then_body, slang, indent + '  ')
				if s.else_body.len > 0 {
					out += '${indent}} else {\n'
					out += emit_stmts(s.else_body, slang, indent + '  ')
				}
				out += '${indent}}\n'
			}
			.let_, .var_ {
				typ := if slang { slang_type(s.typ) } else { type_str(s.typ) }
				if slang {
					out += '${indent}${typ} ${s.name}'
				} else {
					kw := if s.kind == .var_ { 'var' } else { 'let' }
					out += '${indent}${kw} ${s.name}: ${typ}'
				}
				if !isnil(s.expr) {
					out += ' = ${emit_expr_lang(s.expr, slang)}'
				}
				out += ';\n'
			}
			.assign {
				out += '${indent}${s.target} = ${emit_expr_lang(s.expr, slang)};\n'
			}
			.return_ {
				out += '${indent}return ${emit_expr_lang(s.expr, slang)};\n'
			}
		}
	}
	return out
}

fn emit_wgsl(prog &RsProgram) !string {
	mut out := ''
	for s in prog.structs {
		out += 'struct ${s.name} {\n'
		// reserve explicit locations first, then hand out the smallest free one
		mut used := []int{}
		for f in s.fields {
			for a in f.attrs {
				if a.starts_with('@location(') {
					inner := a['@location('.len..a.len - 1]
					used << inner.int()
				}
			}
		}
		for f in s.fields {
			mut attrs := f.attrs.clone()
			if attrs.len == 0 {
				mut loc := 0
				for loc < 64 && loc in used {
					loc++
				}
				attrs << '@location(${loc})'
				used << loc
			}
			for a in attrs {
				out += '  ${a} '
			}
			out += '${f.name}: ${type_str(f.typ)},\n'
		}
		out += '}\n\n'
	}
	for f in prog.fns {
		out += '@${f.stage}\n'
		out += 'fn ${f.name}(${f.param}: ${type_str(f.param_type)}) -> '
		for a in f.ret_attrs {
			out += '${a} '
		}
		out += '${type_str(f.ret_type)} {\n'
		out += emit_stmts(f.body, false, '  ')
		out += '}\n\n'
	}
	// blocks end with a blank line; the final one is a single newline
	if out.len > 0 && out[out.len - 1] == u8(10) {
		return out[0..out.len - 1]
	}
	return out
}

fn type_str(t RsType) string {
	if t.elem != '' {
		return '${t.name}<${t.elem}>'
	}
	return t.name
}

fn slang_semantic(attr string, index int, role string) string {
	if attr == '@builtin(position)' {
		// SV_POSITION is an output semantic; vertex inputs use POSITION
		return if role == 'input' { 'POSITION' } else { 'SV_POSITION' }
	}
	if attr.starts_with('@location(') {
		return 'TEXCOORD${attr['@location('.len..attr.len - 1]}'
	}
	return 'TEXCOORD${index}'
}

// emit_slang lowers the same AST to HLSL-like Slang source (the spelling used
// by the Slang compiler), with semantics and entry-point attributes.
fn emit_slang(prog &RsProgram) !string {
	mut out := ''
	// Slang/HLSL semantics must distinguish vertex inputs from outputs
	mut roles := map[string]string{}
	for f in prog.fns {
		if f.stage == 'vertex' {
			if f.param_type.name != '' {
				roles[f.param_type.name] = 'input'
			}
			if f.ret_type.name != '' {
				roles[f.ret_type.name] = 'output'
			}
		}
	}
	for s in prog.structs {
		out += 'struct ${s.name} {\n'
		mut used := []int{}
		for f in s.fields {
			for a in f.attrs {
				if a.starts_with('@location(') {
					used << a['@location('.len..a.len - 1].int()
				}
			}
		}
		for i, f in s.fields {
			mut semantic := ''
			if f.attrs.len > 0 {
				semantic = slang_semantic(f.attrs[0], i, roles[s.name])
			} else if f.name == 'position' {
				semantic = 'POSITION'
			} else {
				mut loc := 0
				for loc < 64 && loc in used {
					loc++
				}
				semantic = 'TEXCOORD${loc}'
				used << loc
			}
			out += '  ${slang_type(f.typ)} ${f.name} : ${semantic};\n'
		}
		out += '};\n\n'
	}
	for f in prog.fns {
		out += '[shader("${f.stage}")]\n'
		mut ret_semantic := ''
		for a in f.ret_attrs {
			if a == '@builtin(position)' {
				ret_semantic = ' : SV_POSITION'
			} else if a.starts_with('@location(') {
				semantic_value := a['@location('.len..a.len - 1]
				ret_semantic = if semantic_value == '0' {
					' : SV_Target'
				} else {
					' : SV_Target${semantic_value}'
				}
			}
		}
		out += '${slang_type(f.ret_type)} ${f.name}(${slang_type(f.param_type)} ${f.param})${ret_semantic} {\n'
		out += emit_stmts(f.body, true, '  ')
		out += '}\n\n'
	}
	if out.len > 0 && out[out.len - 1] == u8(10) {
		return out[0..out.len - 1]
	}
	return out
}
