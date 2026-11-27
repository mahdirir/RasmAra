import rasmara.render_graph

fn test_compute_order_writer_before_reader() {
	mut g := render_graph.new_render_graph()
	h := render_graph.ResourceHandle(1)
	g.add_pass('A_write', fn [h] (mut pb render_graph.PassBuilder) {
		pb.write(h)
	}, fn (ctx render_graph.PassContext) {})
	g.add_pass('B_read', fn [h] (mut pb render_graph.PassBuilder) {
		pb.read(h)
	}, fn (ctx render_graph.PassContext) {})
	order := g.compute_order()
	assert order.len == 2
	// pass 0 (writer) must come before pass 1 (reader)
	mut a_pos := -1
	mut b_pos := -1
	for idx, val in order {
		if val == 0 { a_pos = idx }
		if val == 1 { b_pos = idx }
	}
	assert a_pos < b_pos
}
