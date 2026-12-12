// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// RasmShader (RS) Tier 1: a small, statically typed, V-flavoured front-end
// lowering SPEC.md section 4's shader subset to WGSL or HLSL-like Slang.
// Common implicit conversions are rejected; there are no pointers. Lexer,
// parser and type errors carry line and column; target-selection errors have
// no source position.
//
// Tier-1 grammar (whitespace-insensitive; `//` comments):
//
//   program  := decl*
//   decl     := import | (pub|export)? (struct | enum | fn | global)
//   import   := 'import' ident ('.' ident)*
//   struct   := 'struct' ident '{' field (';' field)* ';'? '}'
//   field    := attr* ident ':' type
//   enum     := 'enum' ident '{' ident (',' ident)* ','? '}'
//   global   := attr* ('let'|'mut') ident ':' type ('=' expr)?
//   fn       := attr* 'fn' ident '(' ident ':' type ')' '->' attr* type block
//   stmt     := let | assign | return | if | for | break | continue | match
//   let      := ('let'|'mut') ident ':' type ('=' expr)?
//   if       := 'if' expr block ('else' block)?
//   for      := 'for' ident 'in' expr '..' expr block   // numeric range
//             | 'for' expr block                       // V-style while loop
//   match    := 'match' expr '{' arm (',' arm)* ','? '}'
//   arm      := ('.'variant | 'else') '=>' (expr | block)
//   type     := 'f32'|'i32'|'u32'|'bool'
//             | vecN<scalar> | matN<scalar> | array<T,N>
//             | texture2d<T> | sampler | struct | enum
//   expr     := literal | path | .variant | call | index | match | binary | group
//   call     := ident '(' expr (',' expr)* ')'
//   index    := expr '[' expr ']'
//   builtins := texture(tex, samp, uv)  // -> textureSample / .Sample
//
// `for cond {}` is the V-idiomatic spelling of `while cond` (V has no
// `while` keyword); `for i in a .. b {}` lowers to a counted WGSL/Slang for.
// Enums lower to integer constants (WGSL `i32`, Slang `int`) and exhaustive
// matches lower to `switch`. `pub`/`export` mark declarations, `import`
// records a module dependency; compile_rasm_modules concatenates named
// sources with minimal `<module>_` mangling of exported declarations.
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
	name    string
	elem    string
	count   int = -1 // array length; -1 means the type has no length parameter
	is_enum bool   // RS enums lower to i32 (WGSL) / int (Slang)
	format  string // storage-texture format qualifier
	access  string // storage-texture access mode (read/write/read_write)
}

enum RsExprKind {
	literal
	path
	call
	binary
	group
	index
	variant
	match_
}

// RsMatchArm is one `pattern => result` arm. Block arms fill `body`;
// expression arms fill `expr`. `value` is the enum variant's integer index
// (or -1 for `else`).
struct RsMatchArm {
mut:
	pattern string
	value   int     = -1
	expr    &RsExpr = unsafe { nil }
	body    []RsStmt
}

// RsMatch is an exhaustive match on an enum-typed subject. `typ` records the
// expected result type when the match is used as an expression.
struct RsMatch {
mut:
	subject &RsExpr = unsafe { nil }
	arms    []RsMatchArm
	typ     RsType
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
	base   &RsExpr = unsafe { nil } // index base
	idx    &RsExpr = unsafe { nil } // index operand
	// elem records the generic element type of a vecN/matN/atomic constructor,
	// e.g. `f16` for `mat2<f16>(...)`. Empty means the default `f32`.
	elem string
	// idx_len is the statically known length used by the emitted bounds guard.
	// 0 means no guard was computed; 2/3/4/... are array/vector/matrix lengths.
	idx_len     int
	idx_runtime bool   // base is a runtime-sized storage array (arrayLength guard)
	base_type   RsType // indexed value type, recorded by the parser
	// caps names optional capabilities required by this intrinsic call.
	caps      []string
	enum_name string // owning enum for a .variant
	// mat_mul marks a `*` whose operands are a matrix and a vector/matrix. WGSL
	// `*` already has linear-algebra meaning; Slang/HLSL must use mul(a, b).
	mat_mul bool
	match_  &RsMatch = unsafe { nil }
}

enum RsStmtKind {
	let_
	var_
	assign
	return_
	if_
	for_range
	for_cond
	break_
	continue_
	match_
	expr_ // a bare call, e.g. workgroup_barrier()
}

struct RsStmt {
mut:
	kind        RsStmtKind
	name        string
	typ         RsType
	target      string
	target_expr &RsExpr = unsafe { nil }
	assign_op   string // '=' (default) or a compound '+=' etc.
	expr        &RsExpr = unsafe { nil }
	cond        &RsExpr = unsafe { nil }
	start       &RsExpr = unsafe { nil }
	end         &RsExpr = unsafe { nil }
	then_body   []RsStmt
	else_body   []RsStmt
	body        []RsStmt
	match_      &RsMatch = unsafe { nil }
	line        int
}

struct RsFn {
mut:
	stage      string
	name       string
	param      string
	param_type RsType
	// param_attrs holds stage-interface attributes such as
	// @builtin(global_invocation_id) on the single Tier-1 parameter.
	param_attrs []string
	// varying_params are parameters bound to invocation-varying builtins.
	varying_params []string
	// requires holds @requires(name) capability declarations.
	requires []string
	// wg_size holds @workgroup_size(x,y,z) for a compute entry point.
	wg_size   []int
	ret_attrs []string
	ret_type  RsType
	body      []RsStmt
	is_pub    bool
}

struct RsStructDecl {
mut:
	name   string
	fields []RsField
	is_pub bool
}

// RsEnumDecl records a Tier-1 enum. Variants lower to consecutive integers
// in declaration order on both targets.
struct RsEnumDecl {
mut:
	name     string
	variants []string
	is_pub   bool
}

// RsGlobal is a module-scope texture/sampler (or other) binding declaration.
struct RsGlobal {
mut:
	attrs []string
	name  string
	typ   RsType
	// space is '' for a legacy let/mut global, or 'workgroup' for a
	// var<workgroup> declaration. Only these two spellings are accepted.
	space  string
	access string // read | read_write for storage; empty for other spaces
	expr   &RsExpr = unsafe { nil }
	is_pub bool
}

struct RsProgram {
mut:
	structs []RsStructDecl
	enums   []RsEnumDecl
	globals []RsGlobal
	fns     []RsFn
	imports []string
}

// RasmModule is a named RS source unit for compile_rasm_modules.
pub struct RasmModule {
pub:
	name string
	src  string
}

// compile_rasm lowers a Tier-1 RS source string to WGSL or HLSL-like Slang.
// Source errors include a line and column; target selection has no position.
pub fn compile_rasm(src string, target ShaderLang) !string {
	prog := parse_rasm(src, target) or { return error('${err}') }
	return emit_program(prog, target)
}

// attr_int reads the integer argument of a parsed @group(N)/@binding(N) or
// @location(N) attribute. Attributes are validated by parse_annotation, so an
// unparsable value cannot reach this helper from the compiler.
fn attr_int(attr string) int {
	open := attr.index('(') or { return -1 }
	close := attr.len - 1
	if close <= open {
		return -1
	}
	return attr[open + 1..close].int()
}

// compile_rasm_artifact lowers one source unit and returns both the generated
// text and a versioned description of its interface. It parses once, uses the
// same AST as compile_rasm, and needs no graphics runtime or external tool.
pub fn compile_rasm_artifact(src string, target ShaderLang) !(string, ShaderArtifact) {
	prog := parse_rasm(src, target) or { return err }
	code := emit_program(prog, target) or { return err }
	mut entries := []EntryPointInfo{}
	for f in prog.fns {
		entries << EntryPointInfo{ name: f.name, stage: stage_from_rs(f.stage) }
	}
	mut resources := []ResourceInfo{}
	mut layouts := []ResourceLayout{}
	for g in prog.globals {
		mut group := -1
		mut binding := -1
		for a in g.attrs {
			if a.starts_with('@group(') {
				group = attr_int(a)
			}
			if a.starts_with('@binding(') {
				binding = attr_int(a)
			}
		}
		resources << ResourceInfo{
			name:      g.name
			kind:      kind_from_rs(g.typ)
			tool_kind: g.typ.name
			group:     group
			binding:   binding
		}
		if g.typ.name == 'texture2d' || g.typ.name == 'texture_storage_2d' || g.typ.name == 'sampler' {
			continue // opaque handles have no host-side byte layout
		}
		space := if g.space == 'workgroup' { AddressSpace.workgroup } else { AddressSpace.storage }
		lay := from_rs(g.typ, space) or { LayoutInfo{} }
		layouts << ResourceLayout{
			name:   g.name
			align:  lay.align
			size:   lay.size
			stride: lay.stride
			space:  g.space
		}
	}
	mut wg := [3]int{}
	mut seen_compute := false
	for f in prog.fns {
		if f.stage == 'compute' && f.wg_size.len == 3 {
			if seen_compute && (wg[0] != f.wg_size[0] || wg[1] != f.wg_size[1] || wg[2] != f.wg_size[2]) {
				return error('rasm: conflicting @workgroup_size across compute entry points')
			}
			wg[0] = f.wg_size[0]
			wg[1] = f.wg_size[1]
			wg[2] = f.wg_size[2]
			seen_compute = true
		}
	}
	return code, ShaderArtifact{
		target:                target.str()
		entry_points:          entries
		resources:             resources
		required_capabilities: program_caps(&prog)
		workgroup_size:        wg
		layouts:               layouts
	}
}

// parse_rasm lexes and parses one RS source unit into an AST. The target is
// carried so target-specific limits (for example WGSL's lack of memory orders)
// are reported with a source position instead of producing invalid output.
fn parse_rasm(src string, target ShaderLang) !RsProgram {
	toks := lex_rs(src) or { return error('${err}') }
	mut p := RsParser{
		toks:   toks
		target: target
	}
	return p.parse_program()
}

// emit_program lowers a parsed program to the selected target.
fn emit_program(prog RsProgram, target ShaderLang) !string {
	if target != .wgsl && target != .slang {
		return error('rasm: only WGSL and Slang targets are implemented')
	}
	if target == .slang {
		// Explicit matrix components remain capability-gated until their
		// layout is validated against reflected target layouts. Subgroup
		// operations lower to wave intrinsics; subgroup_barrier is rejected
		// by the frontend because Slang has no portable subgroup barrier.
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
			// A single dot belongs to a float literal; `..` starts a range.
			for i < b.len && (is_digit(b[i]) || (b[i] == u8(46) && !(i + 1 < b.len && b[i + 1] == u8(46)))) {
				i++
			}
			toks << RsToken{ kind: .number, text: src[start..i], line: line, col: start_col }
			col += i - start
			continue
		}
		if c == u8(46) && i + 1 < b.len && b[i + 1] == u8(46) {
			toks << RsToken{ kind: .punct, text: '..', line: line, col: start_col }
			i += 2
			col += 2
			continue
		}
		if c == u8(45) && i + 1 < b.len && b[i + 1] == u8(62) {
			toks << RsToken{ kind: .punct, text: '->', line: line, col: start_col }
			i += 2
			col += 2
			continue
		}
		if c == u8(61) && i + 1 < b.len && b[i + 1] == u8(62) {
			toks << RsToken{ kind: .punct, text: '=>', line: line, col: start_col }
			i += 2
			col += 2
			continue
		}
		if i + 1 < b.len && (c == u8(60) || c == u8(62) || c == u8(61) || c == u8(33)
			|| c == u8(43) || c == u8(45) || c == u8(42) || c == u8(47) || c == u8(37))
			&& b[i + 1] == u8(61) {
			toks << RsToken{ kind: .punct, text: src[start..start + 2], line: line, col: start_col }
			i += 2
			col += 2
			continue
		}
		if c == u8(123) || c == u8(125) || c == u8(40) || c == u8(41) || c == u8(60)
			|| c == u8(62) || c == u8(44) || c == u8(59) || c == u8(58) || c == u8(61)
			|| c == u8(46) || c == u8(43) || c == u8(45) || c == u8(42) || c == u8(47)
			|| c == u8(37) || c == u8(33) || c == u8(91) || c == u8(93) {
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
	toks                []RsToken
	pos                 int
	target              ShaderLang
	structs             map[string][]RsField
	types               map[string]bool
	vars                map[string]RsType
	current_struct      string
	locations           []int
	fn_names            map[string]bool
	current_ret         RsType
	enums               map[string][]string
	enum_index          map[string]map[string]int
	imports             []string
	bindings            []string
	globals             map[string]RsType
	current_enum        string
	current_stage       string
	allow_runtime_array bool
}

fn (p &RsParser) peek() RsToken {
	return p.toks[p.pos]
}

// peek_at returns a lookahead token, saturating at EOF.
fn (p &RsParser) peek_at(n int) RsToken {
	mut i := p.pos + n
	if i < 0 {
		i = 0
	}
	if i >= p.toks.len {
		return p.toks[p.toks.len - 1]
	}
	return p.toks[i]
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

// parse_type reads a named type with an optional <element[, count]> clause.
// array<T,N> requires a positive integer N; other generic types reject it.
fn (mut p RsParser) parse_type() !RsType {
	t := p.peek()
	if t.kind != .ident {
		return error(p.fail('expected a type name'))
	}
	mut name := p.advance().text
	// Accept a few spellings for storage textures and normalise them to the
	// canonical RS type name.
	if name in ['storage_texture2d', 'storage_texture_2d', 'texture_storage2d'] {
		name = 'texture_storage_2d'
	}
	mut elem := ''
	mut count := -1
	mut format := ''
	mut access := ''
	if p.peek().text == '<' {
		p.advance()
		elem_t := p.peek()
		if elem_t.kind != .ident {
			return error(p.fail('expected an element type'))
		}
		elem = p.advance().text
		if name == 'texture_storage_2d' {
			format = elem
		}
		if p.peek().text == ',' {
			p.advance()
			if name == 'texture_storage_2d' {
				a_t := p.peek()
				if a_t.kind != .ident {
					return error('rasm: line ${a_t.line}, col ${a_t.col}: storage texture needs an access mode')
				}
				access = p.advance().text
				if access !in ['read', 'write', 'read_write'] {
					return error('rasm: line ${a_t.line}, col ${a_t.col}: storage texture access must be read, write or read_write')
				}
			} else {
				n_t := p.peek()
				if n_t.kind != .number || !all_digits(n_t.text) {
					return error('rasm: line ${n_t.line}, col ${n_t.col}: array length must be a positive integer')
				}
				count = n_t.text.int()
				if count < 1 {
					return error('rasm: line ${n_t.line}, col ${n_t.col}: array length must be a positive integer')
				}
				p.advance()
			}
		}
		p.expect('>') or { return err }
	}
	if !p.types[name] && name !in p.structs && name !in p.enums && !is_cas_result_type(name) {
		return error('rasm: line ${t.line}, col ${t.col}: unknown type `${name}`')
	}
	if name != 'texture_storage_2d' && elem != '' && !p.types[elem] && elem !in p.structs && elem !in p.enums && !is_cas_result_type(elem) {
		return error('rasm: line ${t.line}, col ${t.col}: unknown element type `${elem}`')
	}
	if is_cas_result_type(name) {
		if elem == '' {
			return error('rasm: line ${t.line}, col ${t.col}: ${name} needs an element type')
		}
		if elem !in ['i32', 'u32'] {
			return error('rasm: line ${t.line}, col ${t.col}: ${name} needs i32 or u32 element type')
		}
		return error('rasm: line ${t.line}, col ${t.col}: ${name} cannot be named; infer it with `let r = atomic_compare_exchange(...)` (RS_CAS_RESULT)')
	}
	if count >= 0 && name != 'array' {
		return error('rasm: line ${t.line}, col ${t.col}: ${name} does not take a length')
	}
	if name == 'array' && (elem == '' || (count < 0 && !p.allow_runtime_array)) {
		return error('rasm: line ${t.line}, col ${t.col}: array needs an element type and a length')
	}
	if name == 'texture2d' && elem == '' {
		return error('rasm: line ${t.line}, col ${t.col}: texture2d needs a channel type')
	}
	if name == 'texture_storage_2d' {
		if format == '' {
			return error('rasm: line ${t.line}, col ${t.col}: texture_storage_2d needs a format')
		}
		if access == '' {
			return error('rasm: line ${t.line}, col ${t.col}: texture_storage_2d needs an access mode')
		}
	}
	if name == 'atomic' && elem !in ['i32', 'u32'] {
		return error('rasm: line ${t.line}, col ${t.col}: atomic needs i32 or u32 element type')
	}
	if name == 'texture_storage_2d' {
		return RsType{ name: name, elem: format, count: count, is_enum: false, format: format, access: access }
	}
	return RsType{ name: name, elem: elem, count: count, is_enum: name in p.enums }
}

fn (mut p RsParser) parse_program() !RsProgram {
	mut prog := RsProgram{}
	p.fn_names = {}
	p.enums = {}
	p.enum_index = {}
	p.imports = []
	p.bindings = []
	p.globals = {}
	p.current_stage = ''
	p.types = {
		'f32':                true
		'f16':                true
		'i32':                true
		'u32':                true
		'bool':               true
		'vec2':               true
		'vec3':               true
		'vec4':               true
		'mat2':               true
		'mat3':               true
		'mat4':               true
		'array':              true
		'texture2d':          true
		'texture_storage_2d': true
		'sampler':            true
		'void':               true
		'atomic':             true
	}
	for p.peek().kind != .eof {
		if p.peek().text == 'import' {
			name := p.parse_import() or { return err }
			prog.imports << name
			continue
		}
		mut is_pub := false
		if p.peek().text == 'pub' || p.peek().text == 'export' {
			is_pub = true
			p.advance()
		}
		if p.peek().text == 'struct' {
			mut s := RsStructDecl{ is_pub: is_pub }
			p.advance()
			name_t := p.peek()
			if name_t.kind != .ident {
				return error(p.fail('expected a struct name'))
			}
			s.name = p.advance().text
			if p.types[s.name] || s.name in p.enums {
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
		} else if p.peek().text == 'enum' {
			e := p.parse_enum(is_pub) or { return err }
			prog.enums << e
		} else if p.starts_global() {
			g := p.parse_global(is_pub) or { return err }
			if g.name in p.fn_names || g.name in p.structs || g.name in p.enums || g.name in p.globals {
				return error('rasm: line ${p.peek().line}, col ${p.peek().col}: duplicate declaration `${g.name}`')
			}
			p.globals[g.name] = g.typ
			prog.globals << g
		} else if p.peek().kind == .annotation || p.peek().text == 'fn' {
			name_t := p.peek()
			mut f := p.parse_fn() or { return err }
			if f.name in p.fn_names || f.name in p.structs || f.name in p.enums || f.name in p.globals {
				return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate function `${f.name}`')
			}
			f.is_pub = is_pub
			p.fn_names[f.name] = true
			prog.fns << f
		} else {
			return error(p.fail('expected `struct`, `enum`, `fn`, `import` or a global declaration'))
		}
	}
	return prog
}

// parse_import records `import name` (dotted names allowed) and rejects
// duplicates. Imports are validated but emitted only as source comments.
fn (mut p RsParser) parse_import() !string {
	p.advance()
	first := p.peek()
	if first.kind != .ident {
		return error(p.fail('expected a module name after `import`'))
	}
	mut name := p.advance().text
	for p.peek().text == '.' {
		p.advance()
		part := p.peek()
		if part.kind != .ident {
			return error(p.fail('expected a module name after `.`'))
		}
		name += '.' + p.advance().text
	}
	if name in p.imports {
		return error('rasm: line ${first.line}, col ${first.col}: duplicate import `${name}`')
	}
	p.imports << name
	return name
}

// starts_global looks past leading attributes to tell a module-scope
// declaration apart from an annotated function.
fn (p &RsParser) starts_global() bool {
	mut i := p.pos
	for i < p.toks.len && p.toks[i].kind == .annotation {
		i++
		if i < p.toks.len && p.toks[i].text == '(' {
			mut depth := 0
			for i < p.toks.len {
				if p.toks[i].text == '(' {
					depth++
				}
				if p.toks[i].text == ')' {
					depth--
				}
				i++
				if depth == 0 {
					break
				}
			}
		}
	}
	return i < p.toks.len && (p.toks[i].text == 'let' || p.toks[i].text == 'mut' || p.toks[i].text == 'var')
}

// parse_enum reads an enum declaration. Variants map to consecutive integers
// in declaration order, which is how both emitters lower enum values.
fn (mut p RsParser) parse_enum(is_pub bool) !RsEnumDecl {
	p.expect('enum') or { return err }
	name_t := p.peek()
	if name_t.kind != .ident {
		return error(p.fail('expected an enum name'))
	}
	name := p.advance().text
	if p.types[name] || name in p.structs {
		return error('rasm: line ${name_t.line}, col ${name_t.col}: duplicate type `${name}`')
	}
	p.expect('{') or { return err }
	mut variants := []string{}
	mut index := map[string]int{}
	for p.peek().text != '}' {
		if p.peek().kind == .eof {
			return error(p.fail('unterminated enum'))
		}
		v := p.peek()
		if v.kind != .ident {
			return error(p.fail('expected an enum variant'))
		}
		vname := p.advance().text
		if vname in index {
			return error('rasm: line ${v.line}, col ${v.col}: duplicate variant `${vname}`')
		}
		if variants.len >= 256 {
			return error('rasm: line ${v.line}, col ${v.col}: enum has too many variants')
		}
		index[vname] = variants.len
		variants << vname
		if p.peek().text == ',' {
			p.advance()
		}
	}
	p.expect('}') or { return err }
	p.types[name] = true
	p.enums[name] = variants
	p.enum_index[name] = index
	return RsEnumDecl{ name: name, variants: variants, is_pub: is_pub }
}

// layout_type_of converts an RS type to the language-level layout description,
// expanding struct fields from the parser's declaration table.
fn (p &RsParser) layout_type_of(t RsType) LayoutType {
	if t.name in p.structs {
		mut fields := []LayoutField{}
		for f in p.structs[t.name] {
			fields << LayoutField{
				name: f.name
				typ:  p.layout_type_of(f.typ)
			}
		}
		return LayoutType{ name: 'struct', fields: fields }
	}
	count := if t.name == 'array' && t.count > 0 { t.count } else { 0 }
	return LayoutType{ name: t.name, elem: t.elem, count: count }
}

// uniform_type_ok enforces the WGSL uniform-space rule that every array element
// stride is a multiple of 16. layout() in storage space gives the natural
// element stride; the uniform layout model pads the array alignment, but the
// WGSL validator rejects the unpadded element stride (measured with naga).
fn (p &RsParser) uniform_type_ok(t RsType) bool {
	if t.name == 'array' && t.elem != '' {
		el_t := RsType{ name: t.elem }
		el := layout(p.layout_type_of(el_t), .storage) or { return true }
		if round_up(el.size, el.align) % 16 != 0 {
			return false
		}
		return p.uniform_type_ok(el_t)
	}
	if t.name in p.structs {
		for f in p.structs[t.name] {
			if !p.uniform_type_ok(f.typ) {
				return false
			}
		}
	}
	return true
}

// parse_global reads a module-scope binding declaration. Textures and
// samplers require @group and @binding so both targets can emit valid
// resource bindings.
fn (mut p RsParser) parse_global(is_pub bool) !RsGlobal {
	mut g := RsGlobal{ is_pub: is_pub }
	for p.peek().kind == .annotation {
		a := p.parse_annotation() or { return err }
		n := a.split('(')[0]
		if n == '@vertex' || n == '@fragment' || n == '@compute' || n == '@workgroup_size' {
			return error('rasm: line ${p.peek().line}, col ${p.peek().col}: ${n} is only valid on functions')
		}
		if n == '@builtin' || n == '@location' || n in ['@fast_math', '@requires', '@align', '@size'] {
			return error('rasm: line ${p.peek().line}, col ${p.peek().col}: ${n} is not valid on globals')
		}
		g.attrs << a
	}
	// Bindings are unique per (group, binding) pair, not per binding number:
	// group 0 binding 0 and group 1 binding 0 are different resources.
	mut group_attr := ''
	mut binding_attr := ''
	for a in g.attrs {
		if a.starts_with('@group(') {
			group_attr = a
		} else if a.starts_with('@binding(') {
			binding_attr = a
		}
	}
	if binding_attr != '' {
		pair := '${group_attr}/${binding_attr}'
		if pair in p.bindings {
			return error('rasm: line ${p.peek().line}, col ${p.peek().col}: duplicate resource binding')
		}
		p.bindings << pair
	}
	if p.peek().text == 'var' {
		p.advance()
		p.expect('<') or { return err }
		sp := p.advance()
		if sp.text !in ['workgroup', 'storage', 'uniform'] {
			return error('rasm: line ${sp.line}, col ${sp.col}: unknown resource space `${sp.text}`')
		}
		g.space = sp.text
		if p.peek().text == ',' {
			p.advance()
			acc := p.advance()
			if g.space != 'storage' || acc.text !in ['read', 'read_write'] {
				return error('rasm: line ${acc.line}, col ${acc.col}: access mode is only valid on var<storage>')
			}
			g.access = acc.text
		}
		p.expect('>') or { return err }
		if g.space == 'storage' {
			if g.access == '' {
				return error('rasm: line ${sp.line}, col ${sp.col}: storage needs an explicit read or read_write access mode')
			}
			p.allow_runtime_array = true
		}
	} else if p.peek().text == 'let' || p.peek().text == 'mut' {
		p.advance()
	} else {
		return error(p.fail('expected a global declaration'))
	}
	name_t := p.peek()
	if name_t.kind != .ident {
		return error(p.fail('expected a global name'))
	}
	g.name = p.advance().text
	p.expect(':') or { return err }
	g.typ = p.parse_type() or { return err }
	p.allow_runtime_array = false
	if g.space == 'storage' || g.space == 'uniform' {
		if g.typ.name == 'bool' || (g.typ.name == 'array' && g.typ.elem == 'bool') {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: bool is not host-shareable')
		}
		if g.space == 'uniform' && g.typ.name == 'array' && g.typ.count < 0 {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: runtime arrays are disallowed in uniform space')
		}
		if g.space == 'uniform' && !p.uniform_type_ok(g.typ) {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: error[RS_ABI_UNIFORM]: uniform array elements need a 16-byte stride (e.g. vec4<f32> or mat4<f32>)')
		}
		mut group := false
		mut binding := false
		for a in g.attrs {
			if a.starts_with('@group(') {
				group = true
			}
			if a.starts_with('@binding(') {
				binding = true
			}
		}
		if !group || !binding {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: ${g.space} resources need @group and @binding')
		}
		if p.peek().text == '=' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: resources have no initializer')
		}
	}
	if g.space == 'workgroup' {
		if g.typ.name == 'bool' || (g.typ.name == 'array' && g.typ.count < 1) {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: workgroup storage needs a fixed-size, host-shareable type')
		}
		for a in g.attrs {
			if a.starts_with('@group(') || a.starts_with('@binding(') {
				return error('rasm: line ${name_t.line}, col ${name_t.col}: workgroup storage has no group/binding')
			}
		}
		// Workgroup memory is not zero-initialized; an initializer would hide
		// that contract, so the frontend rejects it.
		if p.peek().text == '=' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: workgroup memory has no initializer')
		}
	}
	if p.peek().text == '=' {
		p.advance()
		g.expr = p.parse_expr() or { return err }
	}
	if g.typ.name == 'texture2d' || g.typ.name == 'texture_storage_2d' || g.typ.name == 'sampler' {
		mut group := false
		mut binding := false
		for a in g.attrs {
			if a.starts_with('@group(') {
				group = true
			}
			if a.starts_with('@binding(') {
				binding = true
			}
		}
		if !group || !binding {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: ${g.typ.name} needs @group and @binding')
		}
	}
	return g
}

fn all_digits(s string) bool {
	if s == '' {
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
			if p.peek().text == ',' {
				p.advance()
				continue
			}
			args << p.advance().text
		}
		p.expect(')') or { return err }
		text += '(${args.join(',')})'
	}
	name := text.split('(')[0]
	if !(name in [
		'@vertex',
		'@fragment',
		'@compute',
		'@location',
		'@builtin',
		'@group',
		'@binding',
		'@workgroup_size',
		'@requires',
		'@align',
		'@size',
		'@fast_math',
	]) {
		return error('rasm: line ${t.line}, col ${t.col}: unknown attribute `${name}`')
	}
	if name == '@workgroup_size' && (args.len != 3 || !all_digits(args[0]) || !all_digits(args[1]) || !all_digits(args[2])) {
		return error('rasm: line ${t.line}, col ${t.col}: @workgroup_size needs three positive integers')
	}
	if name == '@workgroup_size' && (args[0].int() < 1 || args[1].int() < 1 || args[2].int() < 1) {
		return error('rasm: line ${t.line}, col ${t.col}: @workgroup_size dimensions must be positive')
	}
	if name in ['@group', '@binding', '@location', '@align', '@size'] && (args.len != 1 || !all_digits(args[0])) {
		return error('rasm: line ${t.line}, col ${t.col}: ${name} needs one integer argument')
	}
	if name in ['@location', '@group', '@binding'] && (args.len != 1 || !all_digits(args[0])) {
		return error('rasm: line ${t.line}, col ${t.col}: ${name} needs one non-negative integer')
	}
	if name == '@builtin' && (args.len != 1 || !(args[0] in [
		'position',
		'vertex_index',
		'instance_index',
		'front_facing',
		'frag_depth',
		'sample_index',
		'sample_mask',
		'frag_coord',
		'global_invocation_id',
		'local_invocation_id',
		'workgroup_id',
		'num_workgroups',
		'local_invocation_index',
		'subgroup_invocation_id',
		'subgroup_size',
	])) {
		return error('rasm: line ${t.line}, col ${t.col}: unknown @builtin name')
	}
	if name in ['@vertex', '@fragment', '@compute'] && args.len > 0 {
		return error('rasm: line ${t.line}, col ${t.col}: ${name} takes no arguments')
	}
	if name in ['@location', '@group', '@binding'] && args.len == 1 {
		if args[0].len > 1 && args[0][0] == u8(48) {
			return error('rasm: line ${t.line}, col ${t.col}: malformed ${name} value')
		}
		if args[0].len > 5 || args[0].int() > 65535 {
			return error('rasm: line ${t.line}, col ${t.col}: ${name} out of range')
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
		if n in ['@vertex', '@fragment', '@compute'] {
			return error('rasm: line ${p.peek().line}, col ${p.peek().col}: ${n} is only valid on functions')
		}
		if n in ['@fast_math', '@requires', '@align', '@size'] {
			return error('rasm: line ${p.peek().line}, col ${p.peek().col}: ${n} is not implemented in tier1')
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
	if typ.name == 'texture2d' || typ.name == 'sampler' {
		return error('rasm: line ${name_t.line}, col ${name_t.col}: ${typ.name} must be a module-scope binding')
	}
	// bool has no portable host-shareable representation; structs are used as
	// stage interfaces and resource layouts, so reject bool fields there.
	if typ.name == 'bool' {
		return error('rasm: line ${name_t.line}, col ${name_t.col}: error[RS_ABI_BOOL]: bool is not host-shareable')
	}
	return RsField{ attrs: attrs, name: name, typ: typ }
}

fn (mut p RsParser) parse_fn() !RsFn {
	mut f := RsFn{}
	p.vars = p.globals.clone()
	p.current_enum = ''
	mut stage := ''
	for p.peek().kind == .annotation {
		a := p.parse_annotation() or { return err }
		n := a.split('(')[0]
		if n in ['@vertex', '@fragment', '@compute'] {
			if stage != '' {
				return error(p.fail('a function needs exactly one stage attribute'))
			}
			stage = a[1..]
		} else if n == '@workgroup_size' {
			inner := a['@workgroup_size('.len..a.len - 1]
			for dim in inner.split(',') {
				f.wg_size << dim.int()
			}
		} else if n == '@requires' {
			f.requires << a['@requires('.len..a.len - 1]
		} else {
			return error(p.fail('${n} is not valid on a function declaration'))
		}
	}
	if stage == '' {
		return error(p.fail('a function needs @vertex, @fragment or @compute'))
	}
	if stage == 'compute' && f.wg_size.len != 3 {
		return error(p.fail('@compute needs @workgroup_size(x,y,z)'))
	}
	if stage != 'compute' && f.wg_size.len > 0 {
		return error(p.fail('@workgroup_size is only valid on @compute'))
	}
	if stage == 'compute' {
		total := f.wg_size[0] * f.wg_size[1] * f.wg_size[2]
		if total > 256 {
			return error(p.fail('@workgroup_size product ${total} exceeds the portable limit 256'))
		}
	}
	f.stage = stage
	p.current_stage = stage
	p.expect('fn') or { return err }
	name_t := p.peek()
	if name_t.kind != .ident {
		return error(p.fail('expected a function name'))
	}
	f.name = p.advance().text
	p.expect('(') or { return err }
	for p.peek().kind == .annotation {
		f.param_attrs << p.parse_annotation() or { return err }
	}
	param_t := p.peek()
	if param_t.kind != .ident {
		return error(p.fail('expected a parameter name'))
	}
	f.param = p.advance().text
	p.expect(':') or { return err }
	f.param_type = p.parse_type() or { return err }
	f.varying_params = param_varying_names(&f, stage) or { return err }
	p.vars[f.param] = f.param_type
	p.expect(')') or { return err }
	p.expect('->') or { return err }
	if p.peek().kind == .annotation {
		a := p.parse_annotation() or { return err }
		n := a.split('(')[0]
		if n in ['@vertex', '@fragment', '@compute'] {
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
	check_fn_semantics(&f) or { return err }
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
	if p.peek().text == 'for' {
		p.advance()
		if p.peek().kind == .ident && p.peek_at(1).text == 'in' {
			vt := p.peek()
			name := p.advance().text
			p.advance() // `in`
			if name in p.vars {
				return error('rasm: line ${vt.line}, col ${vt.col}: duplicate local `${name}`')
			}
			start := p.parse_expr() or { return err }
			p.expect('..') or { return err }
			end := p.parse_expr() or { return err }
			p.check_expr_paths(start, vt.line, vt.col) or { return err }
			p.check_expr_paths(end, vt.line, vt.col) or { return err }
			st := p.expr_type(start, vt.line, vt.col) or { return err }
			et := p.expr_type(end, vt.line, vt.col) or { return err }
			if st.name !in ['i32', 'u32'] || et.name !in ['i32', 'u32'] {
				return error('rasm: line ${vt.line}, col ${vt.col}: range bounds must be i32 or u32')
			}
			s.kind = .for_range
			s.name = name
			s.typ = st
			s.start = start
			s.end = end
			saved_vars := p.vars.clone()
			p.vars[name] = st
			s.body = p.parse_block() or { return err }
			p.vars = saved_vars
			return s
		}
		cond := p.parse_expr() or { return err }
		p.check_bool_expr(cond, pos_t.line, pos_t.col) or { return err }
		s.kind = .for_cond
		s.cond = cond
		saved_vars := p.vars.clone()
		s.body = p.parse_block() or { return err }
		p.vars = saved_vars
		return s
	}
	if p.peek().text == 'break' || p.peek().text == 'continue' {
		s.kind = if p.advance().text == 'break' { .break_ } else { .continue_ }
		return s
	}
	if p.peek().text == 'match' {
		p.advance()
		m := p.parse_match(RsType{}) or { return err }
		s.kind = .match_
		s.match_ = m
		return s
	}
	if p.peek().text == 'return' {
		p.advance()
		s.kind = .return_
		if p.peek().text != '}' && p.peek().text != ';' {
			s.expr = p.parse_expr() or { return err }
			if s.expr.kind == .match_ && !isnil(s.expr.match_) {
				s.expr.match_.typ = p.current_ret
			}
			check_assignment('return', p.current_ret, s.expr, s.line, pos_t.col) or { return err }
			validate_expr(s.expr, s.line, pos_t.col) or { return err }
			p.check_expr_paths(s.expr, s.line, pos_t.col) or { return err }
		} else if p.current_ret.name != 'void' {
			return error('rasm: line ${s.line}, col ${pos_t.col}: function with a result needs a value')
		}
		if p.peek().text == ';' {
			p.advance()
		}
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
		if p.peek().text == ':' {
			p.advance()
			s.typ = p.parse_type() or { return err }
		} else if p.peek().text != '=' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: expected `:` or `=`')
		}
		if !is_var && s.typ.name == '' && p.peek().text != '=' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: let requires an initializer')
		}
		if !is_var && s.typ.name != '' && p.peek().text != '=' {
			return error('rasm: line ${name_t.line}, col ${name_t.col}: let requires an initializer')
		}
		if p.peek().text == '=' {
			p.advance()
			s.expr = p.parse_expr() or { return err }
			if s.typ.name == '' {
				s.typ = p.expr_type(s.expr, name_t.line, name_t.col) or { RsType{} }
			}
			if s.expr.kind == .match_ && !isnil(s.expr.match_) {
				s.expr.match_.typ = s.typ
			}
			if s.typ.name != '' {
				check_assignment(s.name, s.typ, s.expr, name_t.line, name_t.col) or { return err }
			}
			validate_expr(s.expr, name_t.line, name_t.col) or { return err }
			p.check_expr_paths(s.expr, name_t.line, name_t.col) or { return err }
		}
		p.vars[s.name] = s.typ
		return s
	}
	// expression statement: a bare call such as workgroup_barrier()
	if p.peek().kind == .ident && p.peek_at(1).text == '(' {
		s.kind = .expr_
		s.expr = p.parse_expr() or { return err }
		validate_expr(s.expr, s.line, pos_t.col) or { return err }
		p.check_expr_paths(s.expr, s.line, pos_t.col) or { return err }
		return s
	}
	// assignment: target = expr, where target may contain member and index suffixes
	target_t := p.peek()
	if target_t.kind != .ident {
		return error(p.fail('expected a statement'))
	}
	mut te := &RsExpr{ kind: .path, text: p.advance().text }
	for p.peek().text == '.' {
		p.advance()
		part := p.peek()
		if part.kind != .ident {
			return error(p.fail('expected a member name'))
		}
		te = &RsExpr{ kind: .path, text: '${te.text}.${p.advance().text}' }
	}
	if p.peek().text == '[' {
		te = p.parse_index_suffix(mut te) or { return err }
	}
	mut assign_op := '='
	if p.peek().text in ['+=', '-=', '*=', '/=', '%='] {
		assign_op = p.advance().text
	} else {
		p.expect('=') or { return err }
	}
	s.kind = .assign
	s.assign_op = assign_op
	s.target_expr = te
	s.target = emit_expr_lang(te, false)
	s.expr = p.parse_expr() or { return err }
	if s.expr.kind == .match_ && !isnil(s.expr.match_) {
		s.expr.match_.typ = p.expr_type(te, target_t.line, target_t.col) or { return err }
	}
	p.check_expr_paths(te, target_t.line, target_t.col) or { return err }
	check_typ := p.expr_type(te, target_t.line, target_t.col) or { return err }
	check_assignment(s.target, check_typ, s.expr, target_t.line, target_t.col) or { return err }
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
		} else if is_cas_result_type(typ.name) {
			if p.target == .slang {
				return error('rasm: line ${line}, col ${col}: Slang exposes only the compare-exchange old value; use u32/i32 or the WGSL target (RS_CAS_RESULT)')
			}
			if segment == 'old_value' {
				typ = RsType{ name: typ.elem }
			} else if segment == 'exchanged' {
				typ = RsType{ name: 'bool' }
			} else {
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
			typ = if typ.elem in ['f32', 'i32', 'u32'] {
				RsType{ name: typ.elem }
			} else {
				RsType{ name: 'f32' }
			}
		} else {
			return error('rasm: line ${line}, col ${col}: unknown field `${segment}`')
		}
	}
	return typ
}

fn (p &RsParser) check_expr_paths(expr &RsExpr, line int, col int) ! {
	match expr.kind {
		.path {
			resolve_path(p, expr.text.split('.'), line, col) or { return err }
		}
		.binary {
			p.check_expr_paths(expr.left, line, col) or { return err }
			p.check_expr_paths(expr.right, line, col) or { return err }
		}
		.group {
			p.check_expr_paths(expr.inner, line, col) or { return err }
		}
		.call {
			mut is_atomic := expr.text.starts_with('atomic_')
			for i, a in expr.args {
				// An optional trailing memory-order argument is an identifier
				// or string literal, not a shader path; do not resolve it.
				if is_atomic && i == expr.args.len - 1 && expr.args.len > atomic_op_args(expr.text) {
					continue
				}
				p.check_expr_paths(a, line, col) or { return err }
			}
			p.check_texture_call(expr, line, col) or { return err }
			p.check_intrinsic_semantics(expr, line, col) or { return err }
		}
		.index {
			p.check_expr_paths(expr.base, line, col) or { return err }
			p.check_expr_paths(expr.idx, line, col) or { return err }
			p.check_index_bounds(expr, line, col) or { return err }
			p.check_index_semantics(expr, line, col) or { return err }
		}
		.variant {
			if p.current_enum == '' {
				return error('rasm: line ${line}, col ${col}: enum variant used outside a match')
			}
			if expr.text !in p.enums[p.current_enum] {
				return error('rasm: line ${line}, col ${col}: unknown variant `${expr.text}` of `${p.current_enum}`')
			}
		}
		.match_ {
			if isnil(expr.match_) {
				return error('rasm: line ${line}, col ${col}: malformed match expression')
			}
			p.check_match_arms(expr.match_, line, col) or { return err }
		}
		else {}
	}
}

// check_texture_call validates `texture(tex, samp, uv)` arguments.
fn (p &RsParser) check_texture_call(e &RsExpr, line int, col int) ! {
	if e.text != 'texture' {
		return
	}
	// texture() maps to textureSample/.Sample, which use implicit derivatives
	// and are only valid in fragment shaders (measured: naga rejects vertex).
	if p.current_stage != 'fragment' {
		return error('rasm: line ${line}, col ${col}: texture() is fragment-only (implicit derivatives)')
	}
	if e.args.len < 3 || e.args.len > 4 {
		return error('rasm: line ${line}, col ${col}: texture() needs (texture2d, sampler, uv)')
	}
	t0 := p.expr_type(e.args[0], line, col) or { return err }
	t1 := p.expr_type(e.args[1], line, col) or { return err }
	t2 := p.expr_type(e.args[2], line, col) or { return err }
	if t0.name != 'texture2d' || t1.name != 'sampler' || !t2.name.starts_with('vec2') {
		return error('rasm: line ${line}, col ${col}: texture() needs (texture2d, sampler, vec2<f32>)')
	}
}

// check_index_bounds rejects constant array indices outside 0..N-1. Dynamic
// indices are left to the target's runtime bounds behaviour.
fn (p &RsParser) check_index_bounds(e &RsExpr, line int, col int) ! {
	bt := p.expr_type(e.base, line, col) or { return }
	if bt.name != 'array' || bt.count < 1 {
		return
	}
	i := unwrap_group(e.idx)
	if i.kind != .literal || !i.is_int {
		return
	}
	n := i.text.int()
	if n < 0 || n >= bt.count {
		return error('rasm: line ${line}, col ${col}: array index ${n} out of bounds (length ${bt.count})')
	}
}

// expr_type computes the static type of an expression where Tier 1 can know
// it. Unknown calls return an empty type instead of rejecting valid builtins.
fn (p &RsParser) expr_type(e &RsExpr, line int, col int) !RsType {
	x := unwrap_group(e)
	match x.kind {
		.literal {
			return RsType{ name: if x.is_int { 'i32' } else { 'f32' } }
		}
		.path {
			return resolve_path(p, x.text.split('.'), line, col)
		}
		.variant {
			return RsType{ name: x.enum_name }
		}
		.call {
			if is_cast_name(x.text) {
				return RsType{ name: x.text }
			}
			if x.text.starts_with('vec') || x.text.starts_with('mat') {
				mut elem := 'f32'
				if x.elem != '' {
					elem = x.elem
				}
				return RsType{ name: x.text, elem: elem }
			}
			if x.text == 'texture' {
				return RsType{ name: 'vec4', elem: 'f32' }
			}
			if x.text == 'atomic_compare_exchange' && x.args.len > 0 {
				at := p.expr_type(x.args[0], line, col) or { return RsType{} }
				return RsType{ name: 'atomic_cas_result', elem: at.elem }
			}
			if x.text.starts_with('atomic_') && x.text != 'atomic_store' && x.args.len > 0 {
				at := p.expr_type(x.args[0], line, col) or { return RsType{} }
				return RsType{ name: at.elem }
			}
			if x.text == 'transpose' && x.args.len > 0 {
				return p.expr_type(x.args[0], line, col)
			}
			return RsType{}
		}
		.binary {
			if is_comparison(x) {
				return RsType{ name: 'bool' }
			}
			return p.expr_type(x.left, line, col)
		}
		.index {
			bt := p.expr_type(x.base, line, col) or { return RsType{} }
			if bt.name == 'array' && bt.elem != '' {
				return RsType{ name: bt.elem }
			}
			if bt.name.len == 4 && bt.name.starts_with('mat') {
				d := bt.name[3..4]
				mut elem := 'f32'
				if bt.elem != '' {
					elem = bt.elem
				}
				return RsType{ name: 'vec${d}', elem: elem }
			}
			if bt.name.len == 4 && bt.name.starts_with('vec') {
				return RsType{ name: bt.elem }
			}
			return RsType{}
		}
		.match_ {
			if isnil(x.match_) {
				return RsType{}
			}
			return x.match_.typ
		}
		else {}
	}
	return RsType{}
}

// check_match_arms validates paths, literal conversions and exhaustiveness
// metadata recorded by parse_match.
fn (p &RsParser) check_match_arms(m &RsMatch, line int, col int) ! {
	p.check_expr_paths(m.subject, line, col) or { return err }
	for a in m.arms {
		if isnil(a.expr) {
			continue
		}
		p.check_expr_paths(a.expr, line, col) or { return err }
		validate_expr(a.expr, line, col) or { return err }
		if m.typ.name != '' {
			check_assignment('match arm', m.typ, a.expr, line, col) or { return err }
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
	if composite && (e.kind == .literal || (e.kind == .binary && has_int_literal(e))
		|| (e.kind == .call && !e.text.starts_with('vec') && !e.text.starts_with('mat') && e.text != 'texture' && e.text != 'transpose')) {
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
// A match may only be the whole initializer/assignment/return expression;
// check_match_arms validates its arms separately.
fn validate_expr(expr &RsExpr, line int, col int) ! {
	if expr.kind == .match_ {
		return
	}
	if expr.kind == .call {
		for a in expr.args {
			if a.kind == .match_ {
				return error('rasm: line ${line}, col ${col}: match must be the whole expression')
			}
			if expr.text.starts_with('vec') && (expr.elem == '' || expr.elem == 'f32') && has_int_literal(a) {
				return error('rasm: line ${line}, col ${col}: implicit conversion of integer literal to f32 in `${expr.text}`')
			}
			validate_expr(a, line, col) or { return err }
		}
	}
	if expr.kind == .binary {
		if expr.left.kind == .match_ || expr.right.kind == .match_ {
			return error('rasm: line ${line}, col ${col}: match must be the whole expression')
		}
		validate_expr(expr.left, line, col) or { return err }
		validate_expr(expr.right, line, col) or { return err }
	}
	if expr.kind == .group {
		validate_expr(expr.inner, line, col) or { return err }
	}
	if expr.kind == .index {
		validate_expr(expr.base, line, col) or { return err }
		validate_expr(expr.idx, line, col) or { return err }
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
		if op == '*' {
			// HLSL `*` on matrices is componentwise; Rasm (like WGSL) means
			// linear algebra. Mark mat*vec, vec*mat and mat*mat for mul().
			lt := p.expr_type(left, 0, 0) or { RsType{} }
			rt := p.expr_type(right, 0, 0) or { RsType{} }
			l_mat := lt.name.starts_with('mat')
			r_mat := rt.name.starts_with('mat')
			node.mat_mul = (l_mat && (r_mat || rt.name.starts_with('vec')))
				|| (r_mat && lt.name.starts_with('vec'))
		}
		left = node
	}
	return left
}

// parse_index_suffix attaches any number of `[expr]` index operations to a
// primary expression. Constant bounds are checked later by check_expr_paths.
fn (mut p RsParser) parse_index_suffix(mut base &RsExpr) !&RsExpr {
	mut e := base
	for p.peek().text == '[' {
		p.advance()
		idx := p.parse_expr() or { return err }
		p.expect(']') or { return err }
		mut node := &RsExpr{ kind: .index, base: e, idx: idx }
		// Record the statically known length once, while the node is mutable.
		// Semantic validation re-checks it; the emitter uses it for guards.
		bt := p.expr_type(e, 0, 0) or { RsType{} }
		node.base_type = bt
		node.idx_len = index_length(bt)
		node.idx_runtime = bt.name == 'array' && bt.count < 0
		e = node
	}
	return e
}

fn (mut p RsParser) parse_primary() !&RsExpr {
	t := p.peek()
	if t.kind == .number {
		p.advance()
		mut lit := &RsExpr{ kind: .literal, text: t.text, is_int: !t.text.contains('.') }
		return p.parse_index_suffix(mut lit)
	}
	if t.text == '.' && p.peek_at(1).kind == .ident {
		p.advance()
		v := p.advance()
		mut idx := 0
		if p.current_enum != '' {
			idx = p.enum_index[p.current_enum][v.text] or { 0 }
		}
		mut variant := &RsExpr{ kind: .variant, text: v.text, enum_name: p.current_enum, op: idx.str() }
		return p.parse_index_suffix(mut variant)
	}
	if t.kind == .ident {
		if t.text == 'match' {
			p.advance()
			m := p.parse_match(RsType{}) or { return err }
			return &RsExpr{ kind: .match_, match_: m }
		}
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
		// Accept the documented generic constructor spelling, e.g.
		// `mat4<f32>(1.0)`. The element type is validated by parse_type for
		// declarations; here it is consumed and the base name drives lowering.
		mut elem := ''
		if p.peek().text == '<' && path in [
			'vec2',
			'vec3',
			'vec4',
			'mat2',
			'mat3',
			'mat4',
			'atomic',
		] {
			p.advance()
			if p.peek().kind == .ident {
				elem = p.peek().text
			}
			for p.peek().text != '>' && p.peek().kind != .eof {
				p.advance()
			}
			if p.peek().text == '>' {
				p.advance()
			}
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
			mut call := &RsExpr{ kind: .call, text: path, args: args, caps: intrinsic_caps(path), elem: elem }
			return p.parse_index_suffix(mut call)
		}
		mut node := &RsExpr{ kind: .path, text: path }
		return p.parse_index_suffix(mut node)
	}
	if t.text == '(' {
		p.advance()
		e := p.parse_expr() or { return err }
		p.expect(')') or { return err }
		mut node := &RsExpr{ kind: .group, inner: e }
		return p.parse_index_suffix(mut node)
	}
	return error(p.fail('expected an expression'))
}

// parse_match reads `match subject { pattern => arm, ... }`. The subject must
// have a known enum type; arms are exhaustive when every variant is present
// or an `else` arm exists. `.variant` arms are resolved against the subject's
// enum while they are parsed.
fn (mut p RsParser) parse_match(expected RsType) !&RsMatch {
	mut m := &RsMatch{ typ: expected }
	at := p.peek()
	subject := p.parse_expr() or { return err }
	m.subject = subject
	st := p.expr_type(subject, at.line, at.col) or { return err }
	if !(st.name in p.enums) {
		return error('rasm: line ${at.line}, col ${at.col}: match subject must be an enum')
	}
	variants := p.enums[st.name]
	index := p.enum_index[st.name]
	mut seen := map[string]bool{}
	mut has_else := false
	saved_enum := p.current_enum
	p.current_enum = st.name
	p.expect('{') or { return err }
	for p.peek().text != '}' {
		if p.peek().kind == .eof {
			return error(p.fail('unterminated match'))
		}
		t := p.peek()
		mut arm := RsMatchArm{}
		if t.text == 'else' {
			p.advance()
			arm.pattern = 'else'
			if has_else {
				return error('rasm: line ${t.line}, col ${t.col}: duplicate `else` arm')
			}
			has_else = true
		} else if t.text == '.' && p.peek_at(1).kind == .ident {
			p.advance()
			v := p.advance()
			arm.pattern = v.text
			if !(v.text in index) {
				return error('rasm: line ${v.line}, col ${v.col}: unknown variant `${v.text}` of `${st.name}`')
			}
			if seen[v.text] {
				return error('rasm: line ${v.line}, col ${v.col}: duplicate match arm `${v.text}`')
			}
			seen[v.text] = true
			arm.value = index[v.text]
		} else {
			return error(p.fail('expected a variant or `else` in match'))
		}
		p.expect('=>') or { return err }
		if p.peek().text == '{' {
			arm.body = p.parse_block() or { return err }
		} else {
			arm.expr = p.parse_expr() or { return err }
			if expected.name != '' {
				check_assignment('match arm', expected, arm.expr, t.line, t.col) or { return err }
			}
			validate_expr(arm.expr, t.line, t.col) or { return err }
			p.check_expr_paths(arm.expr, t.line, t.col) or { return err }
		}
		m.arms << arm
		if p.peek().text == ',' {
			p.advance()
		}
	}
	p.expect('}') or { return err }
	p.current_enum = saved_enum
	if !has_else && seen.len != variants.len {
		return error('rasm: line ${at.line}, col ${at.col}: non-exhaustive match on `${st.name}`')
	}
	return m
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

// slang_memory_order maps a Rasm memory-order name to Slang's MemoryOrder
// enum spelling. The frontend has already rejected unknown names.
fn slang_memory_order(order string) string {
	return match order {
		'acquire' { 'Acquire' }
		'release' { 'Release' }
		'acq_rel' { 'AcquireRelease' }
		'seq_cst' { 'SeqCst' }
		else { 'Relaxed' }
	}
}

// wgsl_intrinsic_name maps Rasm intrinsic spellings to their normative WGSL
// counterparts. Slang paths are rejected earlier when the capability is absent.
fn wgsl_intrinsic_name(name string) string {
	match name {
		'atomic_load' { return 'atomicLoad' }
		'atomic_store' { return 'atomicStore' }
		'atomic_exchange' { return 'atomicExchange' }
		'atomic_compare_exchange' { return 'atomicCompareExchangeWeak' }
		'atomic_add' { return 'atomicAdd' }
		'atomic_sub' { return 'atomicSub' }
		'atomic_min' { return 'atomicMin' }
		'atomic_max' { return 'atomicMax' }
		'atomic_and' { return 'atomicAnd' }
		'atomic_or' { return 'atomicOr' }
		'atomic_xor' { return 'atomicXor' }
		'texture_store' { return 'textureStore' }
		'workgroup_barrier' { return 'workgroupBarrier' }
		'storage_barrier' { return 'storageBarrier' }
		'texture_barrier' { return 'textureBarrier' }
		'subgroup_barrier' { return 'subgroupBarrier' }
		'subgroup_add' { return 'subgroupAdd' }
		'subgroup_mul' { return 'subgroupMul' }
		'subgroup_min' { return 'subgroupMin' }
		'subgroup_max' { return 'subgroupMax' }
		'subgroup_and' { return 'subgroupAnd' }
		'subgroup_or' { return 'subgroupOr' }
		'subgroup_xor' { return 'subgroupXor' }
		'subgroup_all' { return 'subgroupAll' }
		'subgroup_any' { return 'subgroupAny' }
		'transpose' { return 'transpose' }
		else {}
	}
	return name
}

// wgsl_matrix_scalar_ctor expands `matN(s)` to N explicit column vectors.
// WGSL has no scalar matrix constructor; Rasm defines it as a diagonal matrix.
fn wgsl_matrix_ctor(name string, elem string, args []string) string {
	if name.len != 4 {
		return ''
	}
	n := name[3..4].int()
	if n < 2 || n > 4 {
		return ''
	}
	mut e := 'f32'
	if elem != '' {
		e = elem
	}
	mut zero := '0.0'
	if e == 'f16' {
		zero = '0.0h'
	}
	mut cols := []string{}
	if args.len == 1 {
		// diagonal (scaled identity)
		for c in 0 .. n {
			mut comps := []string{}
			for r in 0 .. n {
				comps << if c == r { args[0] } else { zero }
			}
			cols << 'vec${n}<${e}>(${comps.join(', ')})'
		}
	} else if args.len == n * n {
		// explicit scalars in column-major order
		for c in 0 .. n {
			mut comps := []string{}
			for r in 0 .. n {
				comps << args[c * n + r]
			}
			cols << 'vec${n}<${e}>(${comps.join(', ')})'
		}
	} else {
		return ''
	}
	return 'mat${n}x${n}<${e}>(${cols.join(', ')})'
}

// zero_rs_type is the Rasm zero value used by an out-of-range guarded read.
fn zero_rs_type(t RsType, slang bool) string {
	if t.is_enum {
		return '0'
	}
	match t.name {
		'i32', 'u32' {
			return '0'
		}
		'f32' {
			return '0.0'
		}
		'bool' {
			return 'false'
		}
		'vec2', 'vec3', 'vec4' {
			n := t.name[3..4].int()
			mut zero := '0.0'
			if t.elem == 'u32' {
				zero = if slang { '0' } else { '0u' }
			} else if t.elem == 'i32' {
				zero = '0'
			} else if t.elem == 'bool' {
				zero = 'false'
			}
			mut comps := []string{}
			for _ in 0 .. n {
				comps << zero
			}
			mut nm := ''
			if t.elem == 'u32' {
				nm = if slang { 'uint${n}' } else { 'vec${n}<u32>' }
			} else if t.elem == 'i32' {
				nm = if slang { 'int${n}' } else { 'vec${n}<i32>' }
			} else if t.elem == 'bool' {
				nm = if slang { 'bool${n}' } else { 'vec${n}<bool>' }
			} else {
				nm = if slang { 'float${n}' } else { 'vec${n}<f32>' }
			}
			return '${nm}(${comps.join(', ')})'
		}
		'mat2', 'mat3', 'mat4' {
			n := t.name[3..4].int()
			mut e := 'f32'
			if t.elem != '' {
				e = t.elem
			}
			mut zero := '0.0'
			if e == 'f16' {
				zero = if slang { 'half(0.0)' } else { '0.0h' }
			}
			mut cols := []string{}
			mut inner := []string{}
			for _ in 0 .. n {
				inner << zero
			}
			mut col := ''
			if slang {
				col = if e == 'f16' { 'half${n}' } else { 'float${n}' }
			} else {
				col = 'vec${n}<${e}>'
			}
			for _ in 0 .. n {
				cols << '${col}(${inner.join(', ')})'
			}
			if slang {
				mut matname := 'float${n}x${n}'
				if e == 'f16' {
					matname = 'half${n}x${n}'
				}
				return '${matname}(${cols.join(', ')})'
			}
			return 'mat${n}x${n}<${e}>(${cols.join(', ')})'
		}
		'array' {
			if t.elem != '' {
				return zero_rs_type(RsType{ name: t.elem }, slang)
			}
		}
		else {}
	}
	if t.name != '' {
		// A user struct's zero value is its no-argument constructor, accepted
		// by both WGSL and Slang.
		return '${t.name}()'
	}
	return '0'
}

fn guard_cond(idx string, length int, slang bool) string {
	// A single u32 conversion rejects negative signed indices (they wrap to a
	// huge unsigned value) and accepts u32 indices unchanged. It evaluates idx
	// once in the condition; idx expressions are restricted to pure forms.
	c := if slang { 'uint' } else { 'u32' }
	return '${c}(${idx}) < ${length}'
}

// index_guard_cond selects a static length or the reflected runtime length of
// a storage array. The runtime bound comes from arrayLength, never an assumed
// constant (LANGUAGE_SPEC.md section 3.1).
fn index_guard_cond(e &RsExpr, idx string, slang bool) string {
	if e.idx_runtime {
		c := if slang { 'uint' } else { 'u32' }
		base := emit_expr_lang(e.base, slang)
		if slang {
			return '${c}(${idx}) < _rasm_len(${base})'
		}
		return '${c}(${idx}) < arrayLength(&${base})'
	}
	return guard_cond(idx, e.idx_len, slang)
}

fn needs_guard(e &RsExpr) bool {
	return (e.idx_len > 0 || e.idx_runtime) && unwrap_group(e.idx).kind != .literal
}

// Slang/HLSL splats a single scalar into every matrix component, while Rasm
// defines matN(s) as a diagonal matrix. Expand it explicitly in column-major
// scalar order; the verified Slang lowering maps that order to columns.
fn slang_diagonal_matrix(name string, arg string) string {
	if !name.starts_with('float') || name.len != 8 || name[6..7] != 'x' {
		return ''
	}
	d := name[5..6].int()
	if d < 2 || d > 4 || name[7..8] != name[5..6] {
		return ''
	}
	mut comps := []string{}
	for c in 0 .. d {
		for r in 0 .. d {
			comps << if c == r { arg } else { '0.0' }
		}
	}
	return '${name}(${comps.join(', ')})'
}

// slang_matrix_ctor expands an explicit scalar matrix constructor into the
// column-major floatNxN(floatN(...), ...) form Slang expects, matching the
// WGSL lowering so both targets share one convention.
fn slang_matrix_ctor(name string, args []string) string {
	if !name.starts_with('float') || !name.contains('x') {
		return ''
	}
	mut n := 0
	for i in 5 .. name.len {
		if name[i] == u8(120) { // 'x'
			n = name[5..i].int()
			break
		}
	}
	if n < 2 || n > 4 {
		return ''
	}
	if name != 'float${n}x${n}' {
		return ''
	}
	if args.len != n * n {
		return ''
	}
	mut cols := []string{}
	for c in 0 .. n {
		mut comps := []string{}
		for r in 0 .. n {
			comps << args[c * n + r]
		}
		cols << 'float${n}(${comps.join(', ')})'
	}
	return 'float${n}x${n}(${cols.join(', ')})'
}

fn emit_expr_lang(e &RsExpr, slang bool) string {
	match e.kind {
		.literal, .path {
			return e.text
		}
		.variant {
			return e.op // enum variants lower to their integer index
		}
		.call {
			mut args := []string{}
			for a in e.args {
				args << emit_expr_lang(a, slang)
			}
			// Slang's typed Atomic<T> API is the portable atomic path: it lowers
			// to real atomic builtins on both WGSL and SPIR-V targets.
			if slang && args.len > 0 && e.text.starts_with('atomic_') {
				mut method := ''
				match e.text {
					'atomic_load' { method = 'load' }
					'atomic_store' { method = 'store' }
					'atomic_exchange' { method = 'exchange' }
					'atomic_compare_exchange' { method = 'compareExchange' }
					'atomic_add' { method = 'add' }
					'atomic_sub' { method = 'sub' }
					'atomic_min' { method = 'min' }
					'atomic_max' { method = 'max' }
					'atomic_and' { method = 'and' }
					'atomic_or' { method = 'or' }
					'atomic_xor' { method = 'xor' }
					else {}
				}
				if method != '' {
					mut op_args := args[1..].clone()
					want := atomic_op_args(e.text)
					if want >= 0 && e.args.len > want {
						op_args[op_args.len - 1] = 'MemoryOrder::${slang_memory_order(atomic_order_name(e.args[want]))}'
					}
					return '${args[0]}.${method}(${op_args.join(', ')})'
				}
			}
			if slang && e.text == 'atomic_fence' {
				// Slang has no order-specific fence; the all-memory barrier is
				// the strongest portable fence and never weaker than the order.
				return 'AllMemoryBarrier()'
			}
			if slang && e.text.starts_with('subgroup_') {
				wave := match e.text {
					'subgroup_add' { 'WaveActiveSum' }
					'subgroup_mul' { 'WaveActiveProduct' }
					'subgroup_min' { 'WaveActiveMin' }
					'subgroup_max' { 'WaveActiveMax' }
					'subgroup_and' { 'WaveActiveBitAnd' }
					'subgroup_or' { 'WaveActiveBitOr' }
					'subgroup_xor' { 'WaveActiveBitXor' }
					'subgroup_all' { 'WaveActiveAllTrue' }
					'subgroup_any' { 'WaveActiveAnyTrue' }
					else { '' }
				}
				if wave != '' {
					return '${wave}(${args.join(', ')})'
				}
				if e.text == 'subgroup_invocation_id' {
					return 'WaveGetLaneIndex()'
				}
				if e.text == 'subgroup_size' {
					return 'WaveGetLaneCount()'
				}
			}
			if slang && e.text == 'workgroup_barrier' {
				return 'GroupMemoryBarrierWithGroupSync()'
			}
			if slang && e.text == 'storage_barrier' {
				return 'DeviceMemoryBarrierWithGroupSync()'
			}
			if slang && e.text == 'texture_barrier' {
				// No texture-specific barrier exists in Slang/HLSL; a device
				// memory fence orders UAV writes and reads conservatively.
				return 'DeviceMemoryBarrier()'
			}
			// WGSL atomic builtins take a pointer to the atomic location and
			// have no memory-order parameter. The frontend only lets explicit
			// `relaxed` (the WGSL default) through, so the argument is dropped.
			if !slang && args.len > 0 && e.text.starts_with('atomic_') {
				want := atomic_op_args(e.text)
				if want >= 0 && e.args.len > want {
					args = args[..want]
				}
				args[0] = '&${args[0]}'
			}
			if e.text == 'texture' && args.len >= 3 {
				if slang {
					return '${args[0]}.Sample(${args[1]}, ${args[2]})'
				}
				return 'textureSample(${args[0]}, ${args[1]}, ${args[2]})'
			}
			if slang && e.text == 'texture_store' && args.len == 3 {
				return '${args[0]}.Store(${args[1]}, ${args[2]})'
			}
			mut name := e.text
			if slang {
				if e.elem == 'f16' && (name == 'mat2' || name == 'mat3' || name == 'mat4') {
					d := name[3..4]
					name = 'half' + d + 'x' + d
				} else if e.elem != '' && name.starts_with('vec') && name.len == 4 {
					d := name[3..4]
					name = match e.elem {
						'i32' { 'int' + d }
						'u32' { 'uint' + d }
						'f16' { 'half' + d }
						else { 'float' + d }
					}
				} else {
					name = slang_call_name(name)
				}
				if name.starts_with('float') && args.len == 1 {
					expanded := slang_diagonal_matrix(name, args[0])
					if expanded != '' {
						return expanded
					}
				}
				if name.starts_with('float') && name.contains('x') {
					expanded := slang_matrix_ctor(name, args)
					if expanded != '' {
						return expanded
					}
				}
			} else {
				name = wgsl_intrinsic_name(name)
				// Subgroup lane id and size are WGSL builtin values, not calls.
				if name == 'subgroup_invocation_id' {
					return 'subgroupInvocationId'
				}
				if name == 'subgroup_size' {
					return 'subgroupSize'
				}
				if name.starts_with('vec') && !name.contains('<') {
					name += if e.elem != '' { '<${e.elem}>' } else { '<f32>' }
				}
				if name.starts_with('mat') && name.len == 4 {
					expanded := wgsl_matrix_ctor(name, e.elem, args)
					if expanded != '' {
						return expanded
					}
				}
				if name.starts_with('mat') && name.len == 4 {
					d := name[3..4]
					name = 'mat${d}x${d}<f32>'
				}
			}
			return '${name}(${args.join(', ')})'
		}
		.binary {
			left := emit_expr_lang(e.left, slang)
			right := emit_expr_lang(e.right, slang)
			if slang && e.mat_mul {
				// HLSL/Slang `*` is componentwise for matrices; mul() keeps
				// Rasm's column-vector linear algebra in the same operand order.
				return 'mul(${left}, ${right})'
			}
			return '${left} ${e.op} ${right}'
		}
		.group {
			return '(${emit_expr_lang(e.inner, slang)})'
		}
		.index {
			base := emit_expr_lang(e.base, slang)
			idx := emit_expr_lang(e.idx, slang)
			if needs_guard(e) {
				cond := index_guard_cond(e, idx, slang)
				zero := zero_rs_type(e.base_type, slang)
				if slang {
					return '(${cond} ? ${base}[${idx}] : ${zero})'
				}
				return 'select(${zero}, ${base}[${idx}], ${cond})'
			}
			return '${base}[${idx}]'
		}
		.match_ {
			return '' // lowered by emit_stmts as a switch
		}
	}
	return ''
}

// type_str returns the WGSL spelling of an RS type. Enums have no WGSL
// spelling and lower to i32; texture2d needs the texture_2d spelling.
fn type_str(t RsType) string {
	if is_cas_result_type(t.name) {
		return '__atomic_compare_exchange_result<${t.elem}>'
	}
	if t.is_enum {
		return 'i32'
	}
	if t.name == 'array' && t.elem != '' {
		et := RsType{
			name: t.elem
			elem: if t.elem.starts_with('vec') { 'f32' } else { '' }
		}
		es := type_str(et)
		if t.count < 0 {
			return 'array<${es}>'
		}
		return 'array<${es}, ${t.count}>'
	}
	if t.name == 'texture2d' {
		return 'texture_2d<${t.elem}>'
	}
	if t.name == 'texture_storage_2d' {
		return 'texture_storage_2d<${t.format}, ${t.access}>'
	}
	if t.name.len == 4 && t.name.starts_with('mat') {
		d := t.name[3..4]
		mut e := 'f32'
		if t.elem != '' {
			e = t.elem
		}
		return 'mat${d}x${d}<${e}>'
	}
	if t.elem != '' {
		return '${t.name}<${t.elem}>'
	}
	return t.name
}

// slang_decl emits `T name[N]` for arrays (HLSL spellings put the name before
// the extent) and `T name` for every other type.
// storage_buffer_type names the Slang resource type for a storage array.
// Read-only buffers stay SRVs; writes and atomics need a UAV.
fn storage_buffer_type(g RsGlobal) string {
	if g.typ.elem == 'atomic' {
		return 'RWStructuredBuffer<Atomic<uint>>'
	}
	elem := slang_type(RsType{ name: g.typ.elem })
	if g.access == 'read_write' {
		return 'RWStructuredBuffer<${elem}>'
	}
	return 'StructuredBuffer<${elem}>'
}

fn slang_decl(t RsType, name string) string {
	if t.name == 'array' && t.elem != '' {
		elem := RsType{ name: t.elem }
		if t.elem == 'atomic' {
			// Slang's typed atomic API requires Atomic<T> containers; a plain
			// scalar buffer cannot be updated atomically.
			return 'RWStructuredBuffer<Atomic<uint>> ${name}'
		}
		if t.count > 0 {
			return '${slang_type(elem)} ${name}[${t.count}]'
		}
		return 'RWStructuredBuffer<${slang_type(elem)}> ${name}'
	}
	return '${slang_type(t)} ${name}'
}

fn slang_type(t RsType) string {
	if t.is_enum {
		return 'int'
	}
	if t.name == 'atomic' {
		return if t.elem == 'u32' { 'Atomic<uint>' } else { 'Atomic<int>' }
	}
	if is_cas_result_type(t.name) {
		// Slang's compareExchange returns the old value only; fields are
		// rejected in resolve_path, so expose the element type directly.
		return slang_type(RsType{ name: t.elem })
	}
	if t.name == 'array' && t.elem != '' && t.count > 0 {
		elem_t := RsType{ name: t.elem }
		return '${slang_type(elem_t)}[${t.count}]'
	}
	if t.name == 'texture2d' {
		return 'Texture2D<float>'
	}
	if t.name == 'texture_storage_2d' {
		return 'RWTexture2D<float4>'
	}
	if t.name == 'sampler' {
		return 'SamplerState'
	}
	if t.name.starts_with('vec') && t.name.len == 4 {
		d := t.name[3..4]
		if t.elem == 'f16' {
			return 'half${d}'
		}
		return if t.elem == 'u32' {
			'uint${d}'
		} else if t.elem == 'i32' {
			'int${d}'
		} else {
			'float${d}'
		}
	}
	if t.name.starts_with('mat') && t.name.len == 4 {
		d := t.name[3..4]
		if t.elem == 'f16' {
			return 'half${d}x${d}'
		}
		return 'float${d}x${d}'
	}
	if t.name == 'f16' {
		return 'half'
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

// emit_match_arm lowers one case body. mode 0 emits a bare expression, 1
// assigns it to `target`, and 2 returns it.
fn emit_match_arm(mode int, a RsMatchArm, slang bool, indent string, target string) string {
	mut out := ''
	if a.body.len > 0 {
		out += emit_stmts(a.body, slang, indent)
	} else if !isnil(a.expr) {
		v := emit_expr_lang(a.expr, slang)
		if mode == 2 {
			out += '${indent}return ${v};\n'
		} else if mode == 1 {
			out += '${indent}${target} = ${v};\n'
		} else {
			out += '${indent}${v};\n'
		}
	}
	return out
}

// emit_match_switch lowers an exhaustive match to WGSL/Slang switch. In Slang
// each case gets an explicit break because HLSL switch cases fall through.
fn emit_match_switch(m &RsMatch, slang bool, indent string, mode int, target string) string {
	mut out := ''
	sel := emit_expr_lang(m.subject, slang)
	if slang {
		out += '${indent}switch (${sel}) {\n'
	} else {
		out += '${indent}switch ${sel} {\n'
	}
	for a in m.arms {
		if a.pattern == 'else' {
			out += '${indent}  default: {\n'
		} else {
			out += '${indent}  case ${a.value}: {\n'
		}
		out += emit_match_arm(mode, a, slang, indent + '    ', target)
		if slang {
			out += '${indent}    break;\n'
		}
		out += '${indent}  }\n'
	}
	out += '${indent}}\n'
	return out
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
			.for_range {
				typ := if slang { slang_type(s.typ) } else { type_str(s.typ) }
				start := emit_expr_lang(s.start, slang)
				end := emit_expr_lang(s.end, slang)
				if slang {
					out += '${indent}for (${typ} ${s.name} = ${start}; ${s.name} < ${end}; ${s.name} = ${s.name} + 1) {\n'
				} else {
					out += '${indent}for (var ${s.name}: ${typ} = ${start}; ${s.name} < ${end}; ${s.name} = ${s.name} + 1) {\n'
				}
				out += emit_stmts(s.body, slang, indent + '  ')
				out += '${indent}}\n'
			}
			.for_cond {
				cond := emit_expr_lang(s.cond, slang)
				if slang {
					out += '${indent}while (${cond}) {\n'
				} else {
					out += '${indent}while ${cond} {\n'
				}
				out += emit_stmts(s.body, slang, indent + '  ')
				out += '${indent}}\n'
			}
			.break_ {
				out += '${indent}break;\n'
			}
			.continue_ {
				out += '${indent}continue;\n'
			}
			.match_ {
				if !isnil(s.match_) {
					out += emit_match_switch(s.match_, slang, indent, 0, '')
				}
			}
			.let_, .var_ {
				typ := if slang { slang_type(s.typ) } else { type_str(s.typ) }
				is_match := !isnil(s.expr) && s.expr.kind == .match_ && !isnil(s.expr.match_)
				// A simple indexed initializer is hoisted into an if so the
				// out-of-bounds load is not executed at all. `select` would
				// evaluate both arms and only discard the result afterwards.
				if !isnil(s.expr) && s.expr.kind == .index && needs_guard(s.expr) {
					base := emit_expr_lang(s.expr.base, slang)
					idx := emit_expr_lang(s.expr.idx, slang)
					cond := index_guard_cond(s.expr, idx, slang)
					zero := zero_rs_type(s.expr.base_type, slang)
					if slang {
						out += '${indent}${typ} ${s.name} = ${zero};\n'
						out += '${indent}if (${cond}) { ${s.name} = ${base}[${idx}]; }\n'
					} else {
						out += '${indent}var ${s.name}: ${typ} = ${zero};\n'
						out += '${indent}if ${cond} { ${s.name} = ${base}[${idx}]; }\n'
					}
					continue
				}
				if slang {
					out += '${indent}${slang_decl(s.typ, s.name)}'
				} else {
					// WGSL `let` is immutable; a switch needs a mutable slot.
					kw := if s.kind == .var_ || is_match { 'var' } else { 'let' }
					// The CAS result type has a reserved name and cannot be
					// written; WGSL infers it from atomicCompareExchangeWeak.
					if is_cas_result_type(s.typ.name) {
						out += '${indent}${kw} ${s.name}'
					} else {
						out += '${indent}${kw} ${s.name}: ${typ}'
					}
				}
				if !isnil(s.expr) {
					if is_match {
						out += ';\n'
						out += emit_match_switch(s.expr.match_, slang, indent, 1, s.name)
						continue
					}
					out += ' = ${emit_expr_lang(s.expr, slang)}'
				}
				out += ';\n'
			}
			.assign {
				if !isnil(s.expr) && s.expr.kind == .match_ && !isnil(s.expr.match_) {
					out += emit_match_switch(s.expr.match_, slang, indent, 1, s.target)
				} else {
					op := if s.assign_op == '' { '=' } else { s.assign_op }
					rhs := emit_expr_lang(s.expr, slang)
					if !isnil(s.target_expr) && s.target_expr.kind == .index && needs_guard(s.target_expr) {
						// The guard wraps only the memory operation, never an
						// early return, so barrier participation is preserved.
						base := emit_expr_lang(s.target_expr.base, slang)
						idx := emit_expr_lang(s.target_expr.idx, slang)
						cond := index_guard_cond(s.target_expr, idx, slang)
						open := if slang { 'if (${cond}) {' } else { 'if ${cond} {' }
						out += '${indent}${open}\n'
						out += '${indent}  ${base}[${idx}] ${op} ${rhs};\n'
						out += '${indent}}\n'
					} else {
						out += '${indent}${s.target} ${op} ${rhs};\n'
					}
				}
			}
			.return_ {
				if isnil(s.expr) {
					out += '${indent}return;\n'
				} else if s.expr.kind == .match_ && !isnil(s.expr.match_) {
					out += emit_match_switch(s.expr.match_, slang, indent, 2, '')
				} else {
					out += '${indent}return ${emit_expr_lang(s.expr, slang)};\n'
				}
			}
			.expr_ {
				out += '${indent}${emit_expr_lang(s.expr, slang)};\n'
			}
		}
	}
	return out
}

fn emit_wgsl(prog &RsProgram) !string {
	mut out := ''
	// Subgroup builtins are a WGSL extension and need the enable directive.
	if 'subgroup_scope' in program_caps(prog) {
		out += 'enable subgroups;\n'
	}
	for imp in prog.imports {
		out += '// import ${imp}\n'
	}
	for e in prog.enums {
		for i, v in e.variants {
			out += 'const ${e.name}_${v}: i32 = ${i};\n'
		}
		out += '\n'
	}
	for g in prog.globals {
		for a in g.attrs {
			out += '${a} '
		}
		mut space := ''
		match g.space {
			'workgroup' { space = '<workgroup>' }
			'storage' { space = '<storage, ${g.access}>' }
			'uniform' { space = '<uniform>' }
			else {}
		}
		out += 'var${space} ${g.name}: ${type_str(g.typ)};\n'
	}
	if prog.globals.len > 0 {
		out += '\n'
	}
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
		if f.wg_size.len == 3 {
			out += '@workgroup_size(${f.wg_size[0]}, ${f.wg_size[1]}, ${f.wg_size[2]})\n'
		}
		mut params := ''
		for a in f.param_attrs {
			params += '${a} '
		}
		params += '${f.param}: ${type_str(f.param_type)}'
		out += 'fn ${f.name}(${params})'
		if f.ret_type.name != 'void' {
			out += ' -> '
			for a in f.ret_attrs {
				out += '${a} '
			}
			out += type_str(f.ret_type)
		}
		out += ' {\n'
		out += emit_stmts(f.body, false, '  ')
		out += '}\n\n'
	}
	// WGSL requires an explicit enable directive for the f16 extension.
	if out.contains('f16') && !out.starts_with('enable f16;') {
		out = 'enable f16;\n\n' + out
	}
	// blocks end with a blank line; the final one is a single newline
	if out != '' && out[out.len - 1] == u8(10) {
		return out[0..out.len - 1]
	}
	return out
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
	for imp in prog.imports {
		out += '// import ${imp}\n'
	}
	for e in prog.enums {
		out += 'enum ${e.name} {\n'
		for i, v in e.variants {
			out += '  ${v} = ${i},\n'
		}
		out += '};\n\n'
	}
	for g in prog.globals {
		mut reg := ''
		mut space_out := ''
		for a in g.attrs {
			if a.starts_with('@binding(') {
				reg = a['@binding('.len..a.len - 1]
			}
			if a.starts_with('@group(') {
				space_out = a['@group('.len..a.len - 1]
			}
		}
		if g.space == 'workgroup' {
			out += 'groupshared '
		}
		if g.space == 'storage' && g.typ.name == 'array' && g.typ.elem != '' {
			out += '${storage_buffer_type(g)} ${g.name}'
		} else {
			out += slang_decl(g.typ, g.name)
		}
		if reg != '' && g.space != 'workgroup' {
			mut kind := 't'
			if g.typ.name == 'sampler' {
				kind = 's'
			} else if g.typ.name == 'texture_storage_2d' {
				kind = 'u' // storage textures are UAVs, not SRVs
			} else if g.space == 'storage' && g.typ.name == 'array' && g.typ.elem != '' {
				kind = if g.typ.elem == 'atomic' || g.access == 'read_write' { 'u' } else { 't' }
			}
			out += ' : register(${kind}${reg}'
			if space_out != '' {
				out += ', space${space_out}'
			}
			out += ')'
		}
		out += ';\n'
	}
	if prog.globals.len > 0 {
		out += '\n'
	}
	// Runtime-sized storage arrays lower to structured buffers; their
	// element count is only available through GetDimensions, so emit one
	// overloaded helper per distinct buffer type for use in bounds guards.
	mut seen_buf_types := []string{}
	for g in prog.globals {
		if g.space == 'storage' && g.typ.name == 'array' && g.typ.count < 0 {
			buf_type := storage_buffer_type(g)
			if buf_type !in seen_buf_types {
				seen_buf_types << buf_type
				out += 'uint _rasm_len(${buf_type} b) { uint _n, _s; b.GetDimensions(_n, _s); return _n; }\n'
			}
		}
	}
	if seen_buf_types.len > 0 {
		out += '\n'
	}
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
			out += '  ${slang_decl(f.typ, f.name)} : ${semantic};\n'
		}
		out += '};\n\n'
	}
	for f in prog.fns {
		out += '[shader("${f.stage}")]\n'
		if f.wg_size.len == 3 {
			out += '[numthreads(${f.wg_size[0]}, ${f.wg_size[1]}, ${f.wg_size[2]})]\n'
		}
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
		mut param_semantic := ''
		for a in f.param_attrs {
			if a.starts_with('@builtin(') {
				n := a['@builtin('.len..a.len - 1]
				match n {
					'global_invocation_id' { param_semantic = ' : SV_DispatchThreadID' }
					'local_invocation_id' { param_semantic = ' : SV_GroupThreadID' }
					'workgroup_id' { param_semantic = ' : SV_GroupID' }
					'local_invocation_index' { param_semantic = ' : SV_GroupIndex' }
					else {}
				}
			}
		}
		out += '${slang_type(f.ret_type)} ${f.name}(${slang_decl(f.param_type, f.param)}${param_semantic})${ret_semantic} {\n'
		out += emit_stmts(f.body, true, '  ')
		out += '}\n\n'
	}
	if out != '' && out[out.len - 1] == u8(10) {
		return out[0..out.len - 1]
	}
	return out
}

// exported_map collects the old -> `<module>_<name>` renames for one module's
// exported declarations. Only declarations written with `pub`/`export` are
// mangled; private names stay local to their source.
fn exported_map(prog RsProgram, prefix string) map[string]string {
	mut m := map[string]string{}
	for s in prog.structs {
		if s.is_pub {
			m[s.name] = '${prefix}_${s.name}'
		}
	}
	for e in prog.enums {
		if e.is_pub {
			m[e.name] = '${prefix}_${e.name}'
		}
	}
	for g in prog.globals {
		if g.is_pub {
			m[g.name] = '${prefix}_${g.name}'
		}
	}
	for f in prog.fns {
		if f.is_pub {
			m[f.name] = '${prefix}_${f.name}'
		}
	}
	return m
}

// replace_ident swaps whole identifier tokens, so a short name never mangles
// a prefix of a longer name or a substring inside a comment/string.
fn replace_ident(src string, old string, new string) string {
	if old == '' || old == new {
		return src
	}
	b := src.bytes()
	mut out := ''
	mut i := 0
	for i < b.len {
		if is_alpha(b[i]) || is_digit(b[i]) || b[i] == u8(95) {
			start := i
			for i < b.len && (is_alpha(b[i]) || is_digit(b[i]) || b[i] == u8(95)) {
				i++
			}
			word := src[start..i]
			if word == old {
				out += new
			} else {
				out += word
			}
			continue
		}
		out += b[i].ascii_str()
		i++
	}
	return out
}

// mangle_output applies a module's exported-name renames to its emitted
// source. Only whole identifiers inside that module are touched.
fn mangle_output(src string, m map[string]string) string {
	mut out := src
	for old, new in m {
		out = replace_ident(out, old, new)
	}
	return out
}

// compile_rasm_modules compiles named RS sources into one concatenated unit.
// Imports must refer to another module in `mods`; exported declarations are
// prefixed with `<module>_` so concatenated names cannot collide. Single-file
// programs should use compile_rasm instead.
pub fn compile_rasm_modules(mods []RasmModule, target ShaderLang) !string {
	if target != .wgsl && target != .slang {
		return error('rasm: only WGSL and Slang targets are implemented')
	}
	mut programs := []RsProgram{}
	mut names := map[string]bool{}
	for m in mods {
		if m.name == '' {
			return error('rasm: a module needs a name')
		}
		if names[m.name] {
			return error('rasm: duplicate module `${m.name}`')
		}
		names[m.name] = true
		prog := parse_rasm(m.src, target) or { return error('rasm module ${m.name}: ${err}') }
		programs << prog
	}
	mut maps := []map[string]string{}
	for i, prog in programs {
		for imp in prog.imports {
			if imp == mods[i].name {
				return error('rasm module ${mods[i].name}: cannot import itself')
			}
			if !names[imp] {
				return error('rasm module ${mods[i].name}: unknown import `${imp}`')
			}
		}
		maps << exported_map(programs[i], mods[i].name)
	}
	mut out := ''
	for i in 0 .. programs.len {
		out += '// module ${mods[i].name}\n'
		emitted := emit_program(programs[i], target) or { return err }
		out += mangle_output(emitted, maps[i])
		out += '\n\n'
	}
	for out != '' && out[out.len - 1] == u8(10) {
		out = out[0..out.len - 1]
	}
	return out
}

fn is_cas_result_type(name string) bool {
	return name in ['atomic_cas_result', 'atomic_compare_exchange_result',
		'__atomic_compare_exchange_result']
}
