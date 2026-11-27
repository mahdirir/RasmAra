import rasmara.core

fn test_pack_unpack_handle() {
	h := core.pack_handle(7, 3)
	assert core.handle_index(h) == 7
	assert core.handle_gen(h) == 3
	assert core.is_valid_handle(h) == true
	assert core.is_valid_handle(core.invalid_handle) == false
}

fn test_handle_table_alloc_get() {
	mut t := core.new_handle_table[int]()
	h := t.alloc(42)
	assert core.is_valid_handle(h)
	v := t.get(h) or { panic('expected value') }
	assert v == 42
	assert t.len() == 1
}

fn test_handle_table_free_reuse() {
	mut t := core.new_handle_table[int]()
	h1 := t.alloc(1)
	assert t.free_handle(h1) == true
	assert t.get(h1) == none
	assert t.is_alive(h1) == false
	// stale handle must not resolve after reuse
	h2 := t.alloc(2)
	assert h2 != h1
	assert t.get(h1) == none
	v2 := t.get(h2) or { panic('expected value') }
	assert v2 == 2
}

fn test_handle_table_double_free() {
	mut t := core.new_handle_table[int]()
	h := t.alloc(5)
	assert t.free_handle(h) == true
	assert t.free_handle(h) == false
}

fn test_handle_table_invalid() {
	mut t := core.new_handle_table[int]()
	assert t.get(core.invalid_handle) == none
	assert t.free_handle(core.invalid_handle) == false
	assert t.is_alive(core.invalid_handle) == false
}
