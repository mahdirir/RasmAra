// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Language-semantic validation for the Tier-1 RasmShader frontend.
// All checks here are conservative: when a property cannot be proven, the
// construct is rejected rather than lowered with a weakened guarantee.
// See LANGUAGE_SPEC.md and DECISIONS.md for the normative contract.
module shader

fn sem_err(line int, col int, code string, msg string) string {
	return 'rasm: line ${line}, col ${col}: error[${code}]: ${msg}'
}

// intrinsic_caps attaches named capability requirements to a call node at
// parse time, when the AST node is still mutable.
fn intrinsic_caps(name string) []string {
	match name {
		'atomic_compare_exchange' {
			return ['atomic_cas_struct']
		}
		'atomic_fence' {
			return ['atomic_order_strong']
		}
		'texture_store' {
			return ['texture_storage']
		}
		'texture_barrier' {
			return ['texture_barrier']
		}
	}
	if name == 'subgroup_barrier' || name.starts_with('subgroup_') {
		return ['subgroup_scope']
	}
	return []string{}
}

// program_caps collects capability requirements from all parsed call nodes.
pub fn program_caps(prog &RsProgram) []string {
	mut out := []string{}
	for f in prog.fns {
		for c in f.requires {
			if c !in out {
				out << c
			}
		}
		for a in f.param_attrs {
			if a.contains('subgroup_') && 'subgroup_scope' !in out {
				out << 'subgroup_scope'
			}
		}
		for s in f.body {
			stmt_collect_caps(s, mut out)
		}
	}
	for g in prog.globals {
		if g.typ.name == 'array' && g.typ.count < 0 && 'runtime_array' !in out {
			out << 'runtime_array'
		}
		collect_type_caps(g.typ, mut out)
	}
	for f in prog.fns {
		collect_type_caps(f.param_type, mut out)
		collect_type_caps(f.ret_type, mut out)
	}
	for s in prog.structs {
		for f in s.fields {
			collect_type_caps(f.typ, mut out)
		}
	}
	return out
}

fn collect_type_caps(t RsType, mut out []string) {
	if t.name == 'texture_storage_2d' && 'texture_storage' !in out {
		out << 'texture_storage'
	}
	if t.name.starts_with('mat') && t.elem == 'f16' {
		if 'f16_matrix' !in out {
			out << 'f16_matrix'
		}
	}
	if t.name == 'array' {
		collect_type_caps(RsType{ name: t.elem }, mut out)
	}
}

fn stmt_collect_caps(s RsStmt, mut out []string) {
	if !isnil(s.expr) {
		expr_collect_caps(s.expr, mut out)
	}
	if !isnil(s.target_expr) {
		expr_collect_caps(s.target_expr, mut out)
	}
	if !isnil(s.cond) {
		expr_collect_caps(s.cond, mut out)
	}
	for c in s.then_body {
		stmt_collect_caps(c, mut out)
	}
	for c in s.else_body {
		stmt_collect_caps(c, mut out)
	}
	for c in s.body {
		stmt_collect_caps(c, mut out)
	}
	if !isnil(s.match_) {
		if !isnil(s.match_.subject) {
			expr_collect_caps(s.match_.subject, mut out)
		}
		for a in s.match_.arms {
			if !isnil(a.expr) {
				expr_collect_caps(a.expr, mut out)
			}
			for c in a.body {
				stmt_collect_caps(c, mut out)
			}
		}
	}
}

fn expr_collect_caps(e &RsExpr, mut out []string) {
	if e.kind == .call {
		if e.text == 'atomic_fence' && 'atomic_order_strong' !in out {
			out << 'atomic_order_strong'
		}
		want := atomic_op_args(e.text)
		if want >= 0 && e.args.len > want && atomic_order_name(e.args[want]) != 'relaxed'
			&& 'atomic_order_strong' !in out {
			out << 'atomic_order_strong'
		}
	}
	if e.kind == .call && e.text == 'texture_store' && 'texture_storage' !in out {
		out << 'texture_storage'
	}
	for c in e.caps {
		if c !in out {
			out << c
		}
	}
	for a in e.args {
		expr_collect_caps(a, mut out)
	}
	if !isnil(e.left) {
		expr_collect_caps(e.left, mut out)
	}
	if !isnil(e.right) {
		expr_collect_caps(e.right, mut out)
	}
	if !isnil(e.inner) {
		expr_collect_caps(e.inner, mut out)
	}
	if !isnil(e.base) {
		expr_collect_caps(e.base, mut out)
	}
	if !isnil(e.idx) {
		expr_collect_caps(e.idx, mut out)
	}
	if !isnil(e.match_) {
		if !isnil(e.match_.subject) {
			expr_collect_caps(e.match_.subject, mut out)
		}
		for a in e.match_.arms {
			if !isnil(a.expr) {
				expr_collect_caps(a.expr, mut out)
			}
		}
	}
}

// has_explicit_matrix_components detects scalar-component matrix constructors.
// The Slang path does not implement their column-major semantics in tier1 and
// reports a capability error instead of relying on HLSL default conventions.
pub fn has_explicit_matrix_components(prog &RsProgram) bool {
	for f in prog.fns {
		for s in f.body {
			if stmt_has_matrix_components(s) {
				return true
			}
		}
	}
	return false
}

fn stmt_has_matrix_components(s RsStmt) bool {
	if !isnil(s.expr) && expr_has_matrix_components(s.expr) {
		return true
	}
	if !isnil(s.cond) && expr_has_matrix_components(s.cond) {
		return true
	}
	if !isnil(s.target_expr) && expr_has_matrix_components(s.target_expr) {
		return true
	}
	for c in s.then_body {
		if stmt_has_matrix_components(c) {
			return true
		}
	}
	for c in s.else_body {
		if stmt_has_matrix_components(c) {
			return true
		}
	}
	for c in s.body {
		if stmt_has_matrix_components(c) {
			return true
		}
	}
	return false
}

fn expr_has_matrix_components(e &RsExpr) bool {
	if e.kind == .call && e.text.len == 4 && e.text.starts_with('mat') && e.args.len > 1 {
		return true
	}
	for a in e.args {
		if expr_has_matrix_components(a) {
			return true
		}
	}
	if !isnil(e.left) && expr_has_matrix_components(e.left) {
		return true
	}
	if !isnil(e.right) && expr_has_matrix_components(e.right) {
		return true
	}
	if !isnil(e.inner) && expr_has_matrix_components(e.inner) {
		return true
	}
	if !isnil(e.base) && expr_has_matrix_components(e.base) {
		return true
	}
	if !isnil(e.idx) && expr_has_matrix_components(e.idx) {
		return true
	}
	return false
}

// expr_is_pure reports whether duplicating an expression in an emitted guard
// cannot repeat a side effect. Constructors and casts are pure; calls to
// user or unknown functions are not.
fn expr_is_pure(e &RsExpr) bool {
	match e.kind {
		.literal, .path, .variant {
			return true
		}
		.group {
			return expr_is_pure(e.inner)
		}
		.binary {
			return expr_is_pure(e.left) && expr_is_pure(e.right)
		}
		.index {
			return expr_is_pure(e.base) && expr_is_pure(e.idx)
		}
		.call {
			if e.caps.len > 0 {
				return false
			}
			if !is_cast_name(e.text) && !e.text.starts_with('vec') && !e.text.starts_with('mat') {
				return false
			}
			for a in e.args {
				if !expr_is_pure(a) {
					return false
				}
			}
			return true
		}
		else {}
	}
	return false
}

fn index_length(t RsType) int {
	if t.name == 'array' {
		return t.count
	}
	if t.name == 'vec2' || t.name == 'mat2' {
		return 2
	}
	if t.name == 'vec3' || t.name == 'mat3' {
		return 3
	}
	if t.name == 'vec4' || t.name == 'mat4' {
		return 4
	}
	return 0
}

// check_index_semantics verifies the length recorded by the parser and
// rejects indices that cannot be range-checked (LANGUAGE_SPEC.md section 3).
fn (p &RsParser) check_index_semantics(e &RsExpr, line int, col int) ! {
	if e.kind != .index {
		return
	}
	n := index_length(e.base_type)
	runtime := e.base_type.name == 'array' && e.base_type.count < 0
	i := unwrap_group(e.idx)
	if i.kind == .literal {
		if !i.is_int {
			return error(sem_err(line, col, 'RS_BND_TYPE', 'index must be an integer'))
		}
		v := i.text.int()
		if v < 0 {
			return error(sem_err(line, col, 'RS_BND_RANGE', 'negative index ${v}'))
		}
		if n > 0 && v >= n {
			return error(sem_err(line, col, 'RS_BND_RANGE', 'index ${v} out of bounds (length ${n})'))
		}
		if n == 0 && !runtime {
			return error(sem_err(line, col, 'RS_BND_UNBOUNDED', 'cannot establish the indexed length'))
		}
		return
	}
	if !expr_is_pure(i) {
		return error(sem_err(line, col, 'RS_BND_COMPLEX', 'bind a dynamic index containing a call to a `let` first'))
	}
	if n == 0 && !runtime {
		return error(sem_err(line, col, 'RS_BND_UNBOUNDED', 'cannot establish a runtime bound for this access'))
	}
	if e.base_type.name == 'array' && e.base_type.elem !in ['f32', 'i32', 'u32', 'bool']
		&& !e.base_type.elem.starts_with('vec') && e.base_type.elem !in p.structs {
		return error(sem_err(line, col, 'RS_BND_UNBOUNDED', 'dynamic indexing needs a scalar or vector element type'))
	}
}

fn atomic_op_args(name string) int {
	match name {
		'atomic_load' {
			return 1
		}
		'atomic_store', 'atomic_exchange', 'atomic_add', 'atomic_sub', 'atomic_min', 'atomic_max',
		'atomic_and', 'atomic_or', 'atomic_xor' {
			return 2
		}
		'atomic_compare_exchange' {
			return 3
		}
		else {}
	}
	return -1
}

// valid_memory_orders are the optional memory orders accepted after the last
// atomic operand. Portable Core is relaxed; the others require the
// atomic_order_strong capability (LANGUAGE_SPEC.md section 4.4).
const valid_memory_orders = ['relaxed', 'acquire', 'release', 'acq_rel', 'seq_cst']!

// atomic_order_name reads an optional trailing memory-order argument. It
// accepts either a bare identifier (acquire, ...) or a string literal.
fn atomic_order_name(e &RsExpr) string {
	if e.kind == .literal {
		mut s := e.text
		if s.len >= 2 && s[0] == u8(34) && s[s.len - 1] == u8(34) {
			s = s[1..s.len - 1]
		}
		return s
	}
	return e.text
}

// check_intrinsic_semantics validates atomics, barriers and transpose. It is
// called once per call node; children have already been visited by the caller.
fn (p &RsParser) check_intrinsic_semantics(e &RsExpr, line int, col int) ! {
	if e.kind != .call {
		return
	}
	name := e.text
	want := atomic_op_args(name)
	if want >= 0 {
		mut has_order := false
		if e.args.len == want || e.args.len == want + 1 {
			has_order = e.args.len == want + 1
		} else {
			return error(sem_err(line, col, 'RS_ATOM_ARGS', '${name} expects ${want} or ${want + 1} argument(s)'))
		}
		pt := p.expr_type(e.args[0], line, col) or { RsType{} }
		if pt.name != 'atomic' || pt.elem !in ['i32', 'u32'] {
			return error(sem_err(line, col, 'RS_ATOM_TYPE', '${name} needs an atomic<i32> or atomic<u32> location'))
		}
		if p.current_stage != 'compute' {
			return error(sem_err(line, col, 'RS_ATOM_STAGE', 'atomic operations are compute-only in tier1'))
		}
		if has_order {
			order := atomic_order_name(e.args[want])
			if order !in valid_memory_orders {
				return error(sem_err(line, col, 'RS_ATOM_ORDER', '${name} has unknown memory order `${order}`'))
			}
			// Match C-style ordering rules so no target receives an order it
			// cannot honour: a load cannot release, a store cannot acquire.
			if name == 'atomic_load' && (order == 'release' || order == 'acq_rel') {
				return error(sem_err(line, col, 'RS_ATOM_ORDER', 'atomic_load cannot use `${order}` order'))
			}
			if name == 'atomic_store' && (order == 'acquire' || order == 'acq_rel') {
				return error(sem_err(line, col, 'RS_ATOM_ORDER', 'atomic_store cannot use `${order}` order'))
			}
			if p.target == .wgsl && order != 'relaxed' {
				return error(sem_err(line, col, 'RS_ATOM_ORDER', 'WGSL cannot express `${order}` order; use the slang target'))
			}
		}
		if name == 'atomic_compare_exchange' {
			cmp_t := p.expr_type(e.args[1], line, col) or { RsType{} }
			val_t := p.expr_type(e.args[2], line, col) or { RsType{} }
			if cmp_t.name != pt.elem || val_t.name != pt.elem {
				return error(sem_err(line, col, 'RS_ATOM_ARGS', '${name} arguments must have type ${pt.elem}'))
			}
		}
		return
	}
	if name == 'atomic_fence' {
		if e.args.len > 1 {
			return error(sem_err(line, col, 'RS_ATOM_ARGS', 'atomic_fence takes zero or one memory order'))
		}
		if p.current_stage != 'compute' {
			return error(sem_err(line, col, 'RS_ATOM_STAGE', 'atomic_fence is compute-only in tier1'))
		}
		if p.target == .wgsl {
			return error(sem_err(line, col, 'RS_ATOM_ORDER', 'atomic_fence has no WGSL lowering; use the slang target'))
		}
		if e.args.len == 1 {
			order := atomic_order_name(e.args[0])
			if order !in valid_memory_orders {
				return error(sem_err(line, col, 'RS_ATOM_ORDER', 'atomic_fence has unknown memory order `${order}`'))
			}
		}
		return
	}
	if name == 'workgroup_barrier' || name == 'storage_barrier' || name == 'texture_barrier' {
		if e.args.len != 0 {
			return error(sem_err(line, col, 'RS_SYNC_ARGS', '${name} takes no arguments'))
		}
		if p.current_stage != 'compute' {
			return error(sem_err(line, col, 'RS_SYNC_STAGE', '${name} is valid only in compute shaders'))
		}
		return
	}
	if name == 'subgroup_barrier' {
		if e.args.len != 0 {
			return error(sem_err(line, col, 'RS_SUBGROUP_ARGS', '${name} takes no arguments'))
		}
		if p.current_stage != 'compute' {
			return error(sem_err(line, col, 'RS_SUBGROUP_STAGE', '${name} is valid only in compute shaders'))
		}
		if p.target == .slang {
			return error(sem_err(line, col, 'RS_SUBGROUP_TARGET', 'subgroup_barrier has no Slang lowering; use the WGSL target'))
		}
		return
	}
	if name.starts_with('subgroup_') {
		nargs := if name == 'subgroup_invocation_id' || name == 'subgroup_size' { 0 } else { 1 }
		if e.args.len != nargs {
			return error(sem_err(line, col, 'RS_SUBGROUP_ARGS', '${name} expects ${nargs} argument(s)'))
		}
		if p.current_stage != 'compute' {
			return error(sem_err(line, col, 'RS_SUBGROUP_STAGE', '${name} is valid only in compute shaders'))
		}
		return
	}
	if name.len == 4 && name.starts_with('mat') {
		d := name[3..4].int()
		if d < 2 || d > 4 {
			return error(sem_err(line, col, 'RS_MAT_TYPE', 'unknown matrix type ${name}'))
		}
		if e.args.len != 1 && e.args.len != d && e.args.len != d * d {
			return error(sem_err(line, col, 'RS_MAT_ARGS', '${name} needs 1, ${d} columns or ${d * d} components'))
		}
		mut vector_form := false
		for a in e.args {
			at := p.expr_type(a, line, col) or { RsType{} }
			if at.name.len == 4 && at.name.starts_with('vec') {
				vector_form = true
			} else if vector_form {
				return error(sem_err(line, col, 'RS_MAT_ARGS', 'cannot mix scalar and column arguments'))
			}
		}
		if vector_form && e.args.len != d {
			return error(sem_err(line, col, 'RS_MAT_ARGS', '${name} needs ${d} column vectors'))
		}
	}
	if name == 'texture_store' {
		if e.args.len != 3 {
			return error(sem_err(line, col, 'RS_TEXTURE_ARGS', 'texture_store needs (storage texture, coords, value)'))
		}
		t0 := p.expr_type(e.args[0], line, col) or { RsType{} }
		if t0.name != 'texture_storage_2d' {
			return error(sem_err(line, col, 'RS_TEXTURE_TYPE', 'texture_store needs a texture_storage_2d'))
		}
		t1 := p.expr_type(e.args[1], line, col) or { RsType{} }
		if t1.name != 'vec2' || (t1.elem != 'i32' && t1.elem != 'u32') {
			return error(sem_err(line, col, 'RS_TEXTURE_TYPE', 'texture_store coords must be vec2<i32> or vec2<u32>'))
		}
		t2 := p.expr_type(e.args[2], line, col) or { RsType{} }
		if t2.name != 'vec4' {
			return error(sem_err(line, col, 'RS_TEXTURE_TYPE', 'texture_store value must be a vec4'))
		}
		return
	}
	if name == 'transpose' {
		if e.args.len != 1 {
			return error(sem_err(line, col, 'RS_MAT_ARGS', 'transpose expects one matrix'))
		}
		t := p.expr_type(e.args[0], line, col) or { RsType{} }
		if index_length(t) < 2 || !t.name.starts_with('mat') {
			return error(sem_err(line, col, 'RS_MAT_TYPE', 'transpose expects a mat2/mat3/mat4'))
		}
	}
}

fn builtin_allowed(stage string, name string) bool {
	if name == 'global_invocation_id' || name == 'local_invocation_id' || name == 'workgroup_id' || name == 'num_workgroups' || name == 'local_invocation_index' {
		return stage == 'compute'
	}
	if name == 'subgroup_invocation_id' || name == 'subgroup_size' {
		return stage == 'compute'
	}
	if name == 'vertex_index' || name == 'instance_index' {
		return stage == 'vertex'
	}
	if name == 'position' || name == 'front_facing' || name == 'frag_coord' {
		return stage == 'fragment'
	}
	return false
}

fn builtin_varying(name string) bool {
	return name == 'local_invocation_id' || name == 'global_invocation_id' || name == 'local_invocation_index' || name == 'subgroup_invocation_id'
}

// param_varying_names validates stage builtins and returns the invocations
// whose values are invocation-varying.
fn param_varying_names(f &RsFn, stage string) ![]string {
	mut out := []string{}
	for a in f.param_attrs {
		if !a.starts_with('@builtin(') {
			return error(sem_err(0, 0, 'RS_STAGE_ATTR', 'only @builtin is accepted on a tier1 parameter'))
		}
		name := a['@builtin('.len..a.len - 1]
		if !builtin_allowed(stage, name) {
			return error(sem_err(0, 0, 'RS_STAGE_BUILTIN', '@builtin(${name}) is not available in the ${stage} stage'))
		}
		if builtin_varying(name) {
			out << f.param
		}
	}
	return out
}

// expr_uniform implements the conservative propagation rules in
// LANGUAGE_SPEC.md section 6.3. Unknown constructs are varying. `bindings`
// carries the uniformity class of locally assigned values; an untracked path
// is treated as workgroup-uniform (constants and declared resources).
fn expr_uniform(e &RsExpr, varying []string, bindings map[string]bool) bool {
	match e.kind {
		.literal, .variant {
			return true
		}
		.path {
			root := e.text.split('.')[0]
			if root in varying {
				return false
			}
			return bindings[root] or { true }
		}
		.group {
			return expr_uniform(e.inner, varying, bindings)
		}
		.binary {
			return expr_uniform(e.left, varying, bindings) && expr_uniform(e.right, varying, bindings)
		}
		.index {
			return expr_uniform(e.base, varying, bindings) && expr_uniform(e.idx, varying, bindings)
		}
		.call {
			if !expr_is_pure(e) {
				return false
			}
			for a in e.args {
				if !expr_uniform(a, varying, bindings) {
					return false
				}
			}
			return true
		}
		else {}
	}
	return false
}

fn expr_is_barrier(e &RsExpr) bool {
	if e.kind == .call && (e.text == 'workgroup_barrier' || e.text == 'storage_barrier') {
		return true
	}
	for a in e.args {
		if expr_is_barrier(a) {
			return true
		}
	}
	if !isnil(e.left) && expr_is_barrier(e.left) {
		return true
	}
	if !isnil(e.right) && expr_is_barrier(e.right) {
		return true
	}
	if !isnil(e.inner) && expr_is_barrier(e.inner) {
		return true
	}
	return false
}

fn stmt_has_barrier(s RsStmt) bool {
	if !isnil(s.expr) && expr_is_barrier(s.expr) {
		return true
	}
	for c in s.then_body {
		if stmt_has_barrier(c) {
			return true
		}
	}
	for c in s.else_body {
		if stmt_has_barrier(c) {
			return true
		}
	}
	for c in s.body {
		if stmt_has_barrier(c) {
			return true
		}
	}
	return false
}

fn stmt_direct_barrier(s RsStmt) bool {
	return s.kind == .expr_ && !isnil(s.expr) && expr_is_barrier(s.expr)
}

// stmt_barrier_in_value_position returns the line of a barrier used as a value
// (not a standalone statement), or 0.
fn stmt_barrier_in_value_position(stmts []RsStmt) int {
	for s in stmts {
		if s.kind in [.return_, .let_, .var_, .assign] && !isnil(s.expr) && expr_is_barrier(s.expr) {
			return s.line
		}
		mut ln := stmt_barrier_in_value_position(s.then_body)
		if ln == 0 {
			ln = stmt_barrier_in_value_position(s.else_body)
		}
		if ln == 0 {
			ln = stmt_barrier_in_value_position(s.body)
		}
		if ln != 0 {
			return ln
		}
	}
	return 0
}

// first_barrier_line returns the line of the first direct barrier, or 0.
fn first_barrier_line(stmts []RsStmt) int {
	for s in stmts {
		if stmt_direct_barrier(s) {
			return s.line
		}
		mut ln := first_barrier_line(s.then_body)
		if ln == 0 {
			ln = first_barrier_line(s.else_body)
		}
		if ln == 0 {
			ln = first_barrier_line(s.body)
		}
		if ln != 0 {
			return ln
		}
	}
	return 0
}

fn merge_uniform(mut bindings map[string]bool, other map[string]bool) {
	for k in other.keys() {
		bindings[k] = other[k] && (bindings[k] or { true })
	}
}

// stmt_uniformity propagates uniformity through local bindings and rejects a
// barrier in control flow whose condition cannot be proven workgroup-uniform.
// Loop conditions are checked as well as if conditions (LANGUAGE_SPEC §6.3).
// It returns the line of the first violation, or 0.
fn stmt_uniformity(stmts []RsStmt, varying []string, mut bindings map[string]bool) int {
	for s in stmts {
		match s.kind {
			.let_, .var_ {
				if !isnil(s.expr) {
					bindings[s.name] = expr_uniform(s.expr, varying, bindings)
				}
			}
			.assign {
				if !isnil(s.target_expr) && s.target_expr.kind == .path && !isnil(s.expr) {
					bindings[s.target_expr.text] = expr_uniform(s.expr, varying, bindings)
				}
			}
			.if_ {
				cond_uniform := isnil(s.cond) || expr_uniform(s.cond, varying, bindings)
				if !cond_uniform && (stmt_has_barrier_list(s.then_body) || stmt_has_barrier_list(s.else_body)) {
					return s.line
				}
				mut then_b := bindings.clone()
				mut else_b := bindings.clone()
				ln := stmt_uniformity(s.then_body, varying, mut then_b)
				if ln != 0 {
					return ln
				}
				ln2 := stmt_uniformity(s.else_body, varying, mut else_b)
				if ln2 != 0 {
					return ln2
				}
				merge_uniform(mut bindings, then_b)
				merge_uniform(mut bindings, else_b)
			}
			.for_range, .for_cond {
				mut cond_uniform := true
				if !isnil(s.cond) {
					cond_uniform = expr_uniform(s.cond, varying, bindings)
				}
				if !isnil(s.start) {
					cond_uniform = cond_uniform && expr_uniform(s.start, varying, bindings)
				}
				if !isnil(s.end) {
					cond_uniform = cond_uniform && expr_uniform(s.end, varying, bindings)
				}
				if !cond_uniform && stmt_has_barrier_list(s.body) {
					return s.line
				}
				mut body_b := bindings.clone()
				ln := stmt_uniformity(s.body, varying, mut body_b)
				if ln != 0 {
					return ln
				}
				// The loop-carried induction variable may differ per invocation.
				body_b[s.name] = false
				merge_uniform(mut bindings, body_b)
			}
			else {}
		}
		if !isnil(s.match_) {
			for a in s.match_.arms {
				for c in a.body {
					ln := stmt_uniformity([c], varying, mut bindings)
					if ln != 0 {
						return ln
					}
				}
			}
		}
		if s.kind != .if_ && s.kind != .for_range && s.kind != .for_cond {
			mut ln := stmt_uniformity(s.then_body, varying, mut bindings)
			if ln == 0 {
				ln = stmt_uniformity(s.else_body, varying, mut bindings)
			}
			if ln == 0 {
				ln = stmt_uniformity(s.body, varying, mut bindings)
			}
			if ln != 0 {
				return ln
			}
		}
	}
	return 0
}

fn stmt_has_barrier_list(stmts []RsStmt) bool {
	for s in stmts {
		if stmt_has_barrier(s) {
			return true
		}
	}
	return false
}

fn count_barriers(stmts []RsStmt) int {
	mut n := 0
	for s in stmts {
		if stmt_direct_barrier(s) {
			n++
		}
		n += count_barriers(s.then_body)
		n += count_barriers(s.else_body)
		n += count_barriers(s.body)
	}
	return n
}

// exits_before_barriers rejects an exit that can skip any barrier which is
// still outstanding in the function, while allowing exits after all barriers.
// It returns the line of the first offending exit, or 0.
fn exits_before_barriers(stmts []RsStmt, mut remaining []int) int {
	for s in stmts {
		if stmt_direct_barrier(s) {
			if remaining[0] > 0 {
				remaining[0]--
			}
			continue
		}
		if s.kind == .return_ || s.kind == .break_ || s.kind == .continue_ {
			if remaining[0] > 0 {
				return s.line
			}
			continue
		}
		mut ln := exits_before_barriers(s.then_body, mut remaining)
		if ln == 0 {
			ln = exits_before_barriers(s.else_body, mut remaining)
		}
		if ln == 0 {
			ln = exits_before_barriers(s.body, mut remaining)
		}
		if ln != 0 {
			return ln
		}
	}
	return 0
}

// check_fn_semantics enforces barrier placement and conservative uniformity.
// Tier-1 permits barriers only in compute entry points; helper functions that
// contain barriers are rejected because interprocedural analysis is out of
// scope for the initial implementation (LANGUAGE_SPEC.md section 6.3).
fn check_fn_semantics(f &RsFn) ! {
	mut has_barrier := false
	for s in f.body {
		if stmt_has_barrier(s) {
			has_barrier = true
			break
		}
	}
	if !has_barrier {
		return
	}
	if f.stage != 'compute' {
		return error(sem_err(first_barrier_line(f.body), 1, 'RS_SYNC_STAGE', 'barriers are valid only in compute entry points'))
	}
	value_line := stmt_barrier_in_value_position(f.body)
	if value_line != 0 {
		return error(sem_err(value_line, 1, 'RS_SYNC_STMT', 'a barrier must be a standalone statement, not a value'))
	}
	mut bindings := map[string]bool{}
	uniform_line := stmt_uniformity(f.body, f.varying_params, mut bindings)
	if uniform_line != 0 {
		return error(sem_err(uniform_line, 1, 'RS_UNIF_DIVERGENT', 'barrier in divergent control flow'))
	}
	mut remaining := [count_barriers(f.body)]
	exit_line := exits_before_barriers(f.body, mut remaining)
	if exit_line != 0 {
		return error(sem_err(exit_line, 1, 'RS_UNIF_EARLY_EXIT', 'exit before a required barrier'))
	}
}
