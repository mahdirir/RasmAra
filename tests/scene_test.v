import rasmara.scene

fn test_new_node() {
	n := scene.new_node('root')
	assert n.name == 'root'
	assert n.visible == true
}

fn test_new_scene() {
	s := scene.new_scene()
	assert !isnil(s.root)
	assert s.root.name == 'root'
}

fn test_default_camera() {
	c := scene.default_camera3d()
	assert c.fovy == 60
}
