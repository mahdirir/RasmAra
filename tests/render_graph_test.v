import rasmara.render_graph

fn test_render_graph_basic() {
	mut g := render_graph.new_render_graph()
	h := g.create_texture('color', render_graph.TextureDesc{})
	assert h != 0
	g.add_pass('clear', fn (mut pb render_graph.PassBuilder) {}, fn (ctx render_graph.PassContext) {})
	g.execute()
	g.reset()
	assert g.passes.len == 0
}
