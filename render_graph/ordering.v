// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render_graph ordering: topological sort so writers run before readers.
module render_graph

// compute_order returns pass indices in execution order (writers before readers).
// Cycles fall back to insertion order for remaining passes.
pub fn (g &RenderGraph) compute_order() []int {
	n := g.passes.len
	mut order := []int{}
	mut visited := []bool{len: n}
	mut in_stack := []bool{len: n}
	for i in 0 .. n {
		visit(g, i, mut visited, mut in_stack, mut order)
	}
	return order
}

fn visit(g &RenderGraph, i int, mut visited []bool, mut in_stack []bool, mut order []int) {
	if visited[i] || in_stack[i] {
		return
	}
	in_stack[i] = true
	// dependencies: passes that write a resource this pass reads
	for dep in g.dependencies(i) {
		if dep != i {
			visit(g, dep, mut visited, mut in_stack, mut order)
		}
	}
	in_stack[i] = false
	visited[i] = true
	order << i
}

// dependencies returns indices of passes whose writes this pass reads.
pub fn (g &RenderGraph) dependencies(i int) []int {
	p := g.passes[i]
	mut deps := []int{}
	for j in 0 .. g.passes.len {
		if j == i {
			continue
		}
		other := g.passes[j]
		for r in p.reads {
			if other.writes.contains(r) {
				if !deps.contains(j) {
					deps << j
				}
			}
		}
	}
	return deps
}

// execute_ordered runs passes in topologically-sorted order.
pub fn (g &RenderGraph) execute_ordered() {
	for idx in g.compute_order() {
		ctx := PassContext{ graph: g }
		g.passes[idx].execute(ctx)
	}
}
