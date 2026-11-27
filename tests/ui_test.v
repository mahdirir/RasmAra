import rasmara.ui

fn test_ui_create() {
	mut u := ui.Ui{}
	u.begin(0, 0)
	u.set_input(10, 10, false)
	u.end()
	assert u.mouse_x == 10
}
