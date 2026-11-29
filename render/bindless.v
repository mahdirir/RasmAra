// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render bindless: CPU-side descriptor slots, stable generation-checked
// handles and a queryable descriptor table. This is pure V bookkeeping; it does
// not create GPU descriptors or bind resources in a pass. A backend with real
// bindless support can consume descriptor_table() when that device path lands.
module render

// BindlessHandle is an opaque handle: the low 32 bits are the slot index and
// the high 32 bits are the generation. Handles stay stable while a slot is
// live, and a freed slot's old handle becomes stale instead of aliasing a new
// resource.
pub type BindlessHandle = u64

// invalid_bindless_handle is never returned by a successful allocation.
pub const invalid_bindless_handle = BindlessHandle(0)

// default_bindless_capacity is the table size used by
// new_bindless_heap_default().
pub const default_bindless_capacity = 4096

// DescriptorKind identifies the kind of resource recorded in a slot.
// `unknown` is the zero value so an unused slot never claims a resource type.
pub enum DescriptorKind {
	unknown
	buffer
	texture
	sampler
}

// Descriptor is a read-only view of one live bindless slot, as exposed by
// lookup() and descriptor_table().
pub struct Descriptor {
pub:
	handle      BindlessHandle
	slot        u32
	generation  u32
	kind        DescriptorKind
	resource_id u64
}

struct BindlessSlot {
mut:
	generation  u32
	kind        DescriptorKind
	resource_id u64
	alive       bool
}

// BindlessHeap is a fixed-capacity pool of descriptor slots with a free list.
// Freeing a slot bumps its generation, so stale handles can be detected by
// lookup() without crashing or accidentally resolving to a recycled slot.
pub struct BindlessHeap {
mut:
	capacity   int
	slots      []BindlessSlot
	free_slots []u32
	live       int
}

// make_bindless_handle packs a slot index and generation into a handle.
fn make_bindless_handle(slot u32, generation u32) BindlessHandle {
	return (BindlessHandle(generation) << 32) | BindlessHandle(slot)
}

// bindless_slot extracts the slot index from a handle.
pub fn bindless_slot(h BindlessHandle) u32 {
	return u32(h & 0xffffffff)
}

// bindless_generation extracts the generation from a handle.
pub fn bindless_generation(h BindlessHandle) u32 {
	return u32(h >> 32)
}

// is_valid_bindless reports whether a handle is non-zero. It does not check
// liveness; use lookup() or is_alive() on the heap for that.
pub fn is_valid_bindless(h BindlessHandle) bool {
	return h != invalid_bindless_handle
}

// new_bindless_heap creates an empty heap with room for `capacity` slots.
// Non-positive capacities are rejected rather than silently clamped.
pub fn new_bindless_heap(capacity int) !BindlessHeap {
	if capacity <= 0 {
		return error('bindless heap capacity must be positive, got ${capacity}')
	}
	return BindlessHeap{
		capacity:   capacity
		slots:      []BindlessSlot{cap: capacity}
		free_slots: []u32{cap: capacity}
	}
}

// new_bindless_heap_default creates a heap of default_bindless_capacity slots.
pub fn new_bindless_heap_default() BindlessHeap {
	return new_bindless_heap(default_bindless_capacity) or { panic(err.msg()) }
}

// allocate reserves a slot for a resource id and kind. Generation 0 is
// reserved for the invalid handle, so it is skipped when a generation wraps
// around. Most callers should prefer the typed register_* methods.
pub fn (mut h BindlessHeap) allocate(kind DescriptorKind, resource_id u64) !BindlessHandle {
	if kind == .unknown {
		return error('bindless descriptor kind cannot be unknown')
	}
	if h.live >= h.capacity || h.capacity <= 0 {
		return error('bindless heap is full (capacity ${h.capacity})')
	}
	mut slot := u32(0)
	if h.free_slots.len > 0 {
		slot = h.free_slots.pop()
		mut s := &h.slots[slot]
		s.generation += 1
		if s.generation == 0 {
			s.generation = 1
		}
		s.kind = kind
		s.resource_id = resource_id
		s.alive = true
	} else {
		slot = u32(h.slots.len)
		h.slots << BindlessSlot{
			generation:  1
			kind:        kind
			resource_id: resource_id
			alive:       true
		}
	}
	h.live++
	return make_bindless_handle(slot, h.slots[slot].generation)
}

// register_buffer reserves a slot for a buffer resource id.
pub fn (mut h BindlessHeap) register_buffer(resource_id u64) !BindlessHandle {
	return h.allocate(.buffer, resource_id)
}

// register_texture reserves a slot for a texture resource id.
pub fn (mut h BindlessHeap) register_texture(resource_id u64) !BindlessHandle {
	return h.allocate(.texture, resource_id)
}

// register_sampler reserves a slot for a sampler resource id.
pub fn (mut h BindlessHeap) register_sampler(resource_id u64) !BindlessHandle {
	return h.allocate(.sampler, resource_id)
}

// lookup resolves a handle to its descriptor, or none if the handle is
// invalid, stale, out of range or its slot is free.
pub fn (h &BindlessHeap) lookup(handle BindlessHandle) ?Descriptor {
	if !is_valid_bindless(handle) {
		return none
	}
	slot := int(bindless_slot(handle))
	if slot < 0 || slot >= h.slots.len {
		return none
	}
	s := h.slots[slot]
	if !s.alive || s.generation != bindless_generation(handle) {
		return none
	}
	return Descriptor{
		handle:      handle
		slot:        u32(slot)
		generation:  s.generation
		kind:        s.kind
		resource_id: s.resource_id
	}
}

// is_alive reports whether a handle currently resolves to a live slot.
pub fn (h &BindlessHeap) is_alive(handle BindlessHandle) bool {
	return h.lookup(handle) != none
}

// get_buffer returns the buffer id stored at a handle, provided the slot holds
// a buffer and the handle is current.
pub fn (h &BindlessHeap) get_buffer(handle BindlessHandle) ?u64 {
	d := h.lookup(handle) or { return none }
	if d.kind != .buffer {
		return none
	}
	return d.resource_id
}

// get_texture returns the texture id stored at a handle, provided the slot
// holds a texture and the handle is current.
pub fn (h &BindlessHeap) get_texture(handle BindlessHandle) ?u64 {
	d := h.lookup(handle) or { return none }
	if d.kind != .texture {
		return none
	}
	return d.resource_id
}

// get_sampler returns the sampler id stored at a handle, provided the slot
// holds a sampler and the handle is current.
pub fn (h &BindlessHeap) get_sampler(handle BindlessHandle) ?u64 {
	d := h.lookup(handle) or { return none }
	if d.kind != .sampler {
		return none
	}
	return d.resource_id
}

// descriptor_at returns the live descriptor in a slot, or none when the slot
// is free or out of range. Slots indices are stable while occupied.
pub fn (h &BindlessHeap) descriptor_at(slot u32) ?Descriptor {
	i := int(slot)
	if i < 0 || i >= h.slots.len {
		return none
	}
	s := h.slots[i]
	if !s.alive {
		return none
	}
	return Descriptor{
		handle:      make_bindless_handle(slot, s.generation)
		slot:        slot
		generation:  s.generation
		kind:        s.kind
		resource_id: s.resource_id
	}
}

// descriptor_table returns all live descriptors in slot order. A GPU backend
// can upload this array as a bindless descriptor table; the array itself is
// CPU-side data owned by the caller.
pub fn (h &BindlessHeap) descriptor_table() []Descriptor {
	mut out := []Descriptor{cap: h.live}
	for i, s in h.slots {
		if !s.alive {
			continue
		}
		out << Descriptor{
			handle:      make_bindless_handle(u32(i), s.generation)
			slot:        u32(i)
			generation:  s.generation
			kind:        s.kind
			resource_id: s.resource_id
		}
	}
	return out
}

// free_handle releases a slot and invalidates every handle previously issued
// for it. It returns false for invalid, stale or already-free handles. The
// name avoids V's reserved zero-argument .free() destructor convention.
pub fn (mut h BindlessHeap) free_handle(handle BindlessHandle) bool {
	if !is_valid_bindless(handle) {
		return false
	}
	slot := int(bindless_slot(handle))
	if slot < 0 || slot >= h.slots.len {
		return false
	}
	mut s := &h.slots[slot]
	if !s.alive || s.generation != bindless_generation(handle) {
		return false
	}
	s.alive = false
	s.generation += 1
	if s.generation == 0 {
		s.generation = 1
	}
	s.kind = .unknown
	s.resource_id = 0
	h.live--
	h.free_slots << u32(slot)
	return true
}

// len returns the number of live slots.
pub fn (h &BindlessHeap) len() int {
	return h.live
}

// capacity returns the maximum number of simultaneously live slots.
pub fn (h &BindlessHeap) capacity() int {
	return h.capacity
}

// available returns how many more resources can be registered before the heap
// is full.
pub fn (h &BindlessHeap) available() int {
	return h.capacity - h.live
}
