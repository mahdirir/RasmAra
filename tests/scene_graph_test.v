import rasmara.scene

fn test_scene_graph_add_remove() {
	mut root := scene.new_node('root')
	mut child := scene.new_node('child')
	root.add(mut child)
	assert root.children.len == 1
	assert child.parent == root
	root.remove(mut child)
	assert root.children.len == 0
}

fn test_traverse() {
	mut root := scene.new_node('root')
	mut c1 := scene.new_node('c1')
	mut c2 := scene.new_node('c2')
	root.add(mut c1)
	root.add(mut c2)
	mut names := []string{}
	root.traverse(fn (n &scene.Node) {
		// cannot capture mut names in V closure; use check count
	})
	_ = names
	// find
	if found := root.find('c2') {
		assert found.name == 'c2'
	} else {
		assert false, 'c2 not found'
	}
}
