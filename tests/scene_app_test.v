import rasmara.scene

fn test_app_systems() {
	mut app := scene.new_app()
	app.add(scene.System{ name: 's' })
	app.start()
	assert app.running == true
	app.update(0.016)
	app.stop()
	assert app.running == false
}
