import rasmara.render_graph

fn test_compute_barriers() {
	mut g := render_graph.new_render_graph()
	h := render_graph.ResourceHandle(1)
	g.add_pass('write', fn [h] (mut pb render_graph.PassBuilder) {
		pb.write(h)
	}, fn (ctx render_graph.PassContext) {})
	g.add_pass('read', fn [h] (mut pb render_graph.PassBuilder) {
		pb.read(h)
	}, fn (ctx render_graph.PassContext) {})
	barriers := g.compute_barriers()
	// at least the write barrier is recorded
	assert barriers.len >= 1
}
