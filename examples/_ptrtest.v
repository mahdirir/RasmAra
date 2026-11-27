module main

fn set_val(p &bool) {
	unsafe { *p = true }
}

fn main() {
	mut b := false
	set_val(&b)
	println(b)
}
