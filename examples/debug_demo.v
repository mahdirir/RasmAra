module main

import rasmara.debug
import sokol.gfx
import sokol.sapp

fn main() {
	desc := sapp.create_desc()
	gfx.setup(&desc)
	debug.push_marker('frame')
	debug.pop_marker()
	gfx.shutdown()
	println('ok')
}
