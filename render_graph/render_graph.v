// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render_graph provides a frame-graph API. Passes declare resource
// reads/writes; the graph orders them and (eventually) inserts barriers.
module render_graph

import rasmara.backend

pub type ResourceHandle = u64

pub type TextureDesc = backend.TextureDesc
pub type BufferDesc = backend.BufferDesc

pub struct RenderGraph {
pub mut:
	textures map[string]backend.Texture
	buffers  map[string]backend.Buffer
	passes   []Pass
}

pub struct Pass {
pub:
	name    string
	execute fn (ctx PassContext) = unsafe { nil }
	reads   []ResourceHandle
	writes  []ResourceHandle
}

pub struct PassBuilder {
pub mut:
	graph  &RenderGraph
	reads  []ResourceHandle
	writes []ResourceHandle
}

pub struct PassContext {
pub:
	graph &RenderGraph
}

pub fn new_render_graph() RenderGraph {
	return RenderGraph{}
}

pub fn (mut g RenderGraph) create_texture(name string, desc backend.TextureDesc) ResourceHandle {
	// placeholder: real impl creates a texture via device; here we just record the name
	g.textures[name] = backend.Texture{}
	return u64(g.textures.len)
}

pub fn (mut g RenderGraph) create_buffer(name string, desc backend.BufferDesc) ResourceHandle {
	g.buffers[name] = backend.Buffer{}
	return u64(g.buffers.len)
}

pub fn (mut g RenderGraph) add_pass(name string, setup fn (mut PassBuilder), execute fn (ctx PassContext)) {
	mut pb := PassBuilder{ graph: &g }
	setup(mut pb)
	g.passes << Pass{
		name:    name
		execute: execute
		reads:   pb.reads
		writes:  pb.writes
	}
}

pub fn (mut pb PassBuilder) read(r ResourceHandle) {
	pb.reads << r
}

pub fn (mut pb PassBuilder) write(r ResourceHandle) {
	pb.writes << r
}

pub fn (g &RenderGraph) execute() {
	for p in g.passes {
		ctx := PassContext{ graph: g }
		p.execute(ctx)
	}
}

pub fn (mut g RenderGraph) reset() {
	g.passes = []
}
