// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.core provides generation-checked handles and handle tables.
// A handle packs an index (low 32 bits) and a generation (high 32 bits).
// Freeing increments the generation so stale handles are detected.
module core

// Handle is an opaque, generation-checked resource handle.
pub type Handle = u64

// invalid_handle is the zero handle (never allocated).
pub const invalid_handle = Handle(0)

// pack_handle combines index and generation into a Handle.
pub fn pack_handle(index u32, gen u32) Handle {
	return (Handle(gen) << 32) | Handle(index)
}

// handle_index extracts the index from a Handle.
pub fn handle_index(h Handle) u32 {
	return u32(h & 0xffffffff)
}

// handle_gen extracts the generation from a Handle.
pub fn handle_gen(h Handle) u32 {
	return u32((h >> 32) & 0xffffffff)
}

// is_valid_handle reports whether h is not the zero handle.
pub fn is_valid_handle(h Handle) bool {
	return h != 0
}

// HandleEntry is one slot in a handle table.
pub struct HandleEntry[T] {
pub mut:
	gen   u32
	value ?T
	alive bool
}

// HandleTable is a generation-checked pool of values of type T.
pub struct HandleTable[T] {
pub mut:
	entries   []HandleEntry[T]
	free_list []u32
}

// new_handle_table creates an empty table.
pub fn new_handle_table[T]() HandleTable[T] {
	return HandleTable[T]{}
}

// alloc inserts value and returns a fresh handle.
pub fn (mut t HandleTable[T]) alloc(value T) Handle {
	if t.free_list.len > 0 {
		idx := t.free_list.pop()
		mut e := &t.entries[idx]
		e.gen++
		if e.gen == 0 {
			e.gen = 1
		}
		e.value = value
		e.alive = true
		return pack_handle(idx, e.gen)
	}
	idx := u32(t.entries.len)
	t.entries << HandleEntry[T]{ gen: 1, value: value, alive: true }
	return pack_handle(idx, 1)
}

// get returns the value for a live handle, or none if stale/invalid.
pub fn (t &HandleTable[T]) get(h Handle) ?T {
	if h == 0 {
		return none
	}
	idx := handle_index(h)
	gen := handle_gen(h)
	if int(idx) >= t.entries.len {
		return none
	}
	e := t.entries[idx]
	if !e.alive || e.gen != gen {
		return none
	}
	if v := e.value {
		return v
	}
	return none
}

// free_handle marks a handle's slot free and bumps generation.
pub fn (mut t HandleTable[T]) free_handle(h Handle) bool {
	if h == 0 {
		return false
	}
	idx := handle_index(h)
	gen := handle_gen(h)
	if int(idx) >= t.entries.len {
		return false
	}
	mut e := &t.entries[idx]
	if !e.alive || e.gen != gen {
		return false
	}
	e.alive = false
	e.value = none
	e.gen++
	if e.gen == 0 {
		e.gen = 1
	}
	t.free_list << idx
	return true
}

// is_alive reports whether h refers to a live entry.
pub fn (t &HandleTable[T]) is_alive(h Handle) bool {
	if h == 0 {
		return false
	}
	idx := handle_index(h)
	gen := handle_gen(h)
	if int(idx) >= t.entries.len {
		return false
	}
	e := t.entries[idx]
	return e.alive && e.gen == gen
}

// len returns the number of live entries.
pub fn (t &HandleTable[T]) len() int {
	mut n := 0
	for e in t.entries {
		if e.alive {
			n++
		}
	}
	return n
}
