// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render_graph auto-barrier: compute resource transitions between passes.
module render_graph

pub enum ResourceState {
	uninitialized
	written
	read
	presented
}

pub struct Barrier {
pub:
	resource   ResourceHandle
	from_state ResourceState
	to_state   ResourceState
	pass_index int
}

// compute_barriers returns resource transitions in execution order.
pub fn (g &RenderGraph) compute_barriers() []Barrier {
	order := g.compute_order()
	mut state := map[ResourceHandle]ResourceState{}
	mut barriers := []Barrier{}
	for pi in order {
		p := g.passes[pi]
		// reads: resource must be in written before read
		for r in p.reads {
			prev := state[r] or { ResourceState.uninitialized }
			if prev != .written && prev != .read {
				barriers << Barrier{
					resource:   r
					from_state: prev
					to_state:   .read
					pass_index: pi
				}
			}
			state[r] = .read
		}
		// writes
		for r in p.writes {
			prev := state[r] or { ResourceState.uninitialized }
			barriers << Barrier{
				resource:   r
				from_state: prev
				to_state:   .written
				pass_index: pi
			}
			state[r] = .written
		}
	}
	return barriers
}
