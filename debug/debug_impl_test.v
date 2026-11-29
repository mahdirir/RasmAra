// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// These tests use the profiler's own marker/counter state and never require a
// GPU: C debug groups are only submitted when sokol.gfx reports it is live.
module debug

import sokol.gfx

fn test_debug_empty_marker_pop() {
	mut p := Profiler{}
	mut got_error := false
	p.end_marker() or { got_error = err.msg().contains('no active marker') }
	assert got_error
	assert p.pop_marker_unchecked() == 0.0
	assert p.active_marker_depth() == 0
}

fn test_debug_marker_stack_and_counters() {
	mut p := Profiler{}
	p.begin_marker('outer')
	p.begin_marker('inner')
	assert p.active_marker_depth() == 2

	inner_us := p.end_marker() or {
		assert false, err.msg()
		0.0
	}
	assert inner_us >= 0
	assert p.active_marker_depth() == 1
	assert p.counter('marker.inner') >= 0

	p.end_marker() or { assert false, err.msg() }
	assert p.active_marker_depth() == 0

	p.count('draws', 3)
	p.count('draws', 2)
	assert p.counter('draws') == 5
	assert p.counter('missing') == 0
	p.clear_counters()
	assert p.counter('draws') == 0
}

fn test_debug_frame_timing_and_snapshot() {
	mut p := Profiler{}
	p.begin_frame()
	p.end_frame()
	p.begin_frame()
	p.end_frame()
	assert p.frame_count == 2
	snapshot := p.snapshot()
	assert snapshot.frame_count == 2
	assert snapshot.active_markers == 0
}

fn test_debug_capture_history() {
	mut p := Profiler{}
	p.set_capture(true)
	p.begin_frame()
	p.end_frame()
	p.begin_frame()
	p.end_frame()
	frames := p.captured()
	assert frames.len == 2
	assert frames[1].frame_count == 2
	p.set_capture(false)
	p.begin_frame()
	p.end_frame()
	assert p.captured().len == 2
}

fn test_debug_sync_gfx_keeps_marker_stack() {
	mut p := Profiler{}
	p.markers << Marker{
		name:    'held'
		started: 1
		pushed:  true
	}
	p.sync_gfx()
	// Whether gfx is live is environment-dependent; the stack itself must
	// always survive the validity change.
	assert p.markers.len == 1
	assert p.markers[0].name == 'held'
	if gfx.is_valid() {
		assert p.markers[0].pushed
	} else {
		assert !p.markers[0].pushed
	}
}
