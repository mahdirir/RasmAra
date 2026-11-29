// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.debug provides GPU debug groups, CPU-side scoped markers, frame
// timing/counters and snapshots built from sokol.gfx frame stats.
//
// The marker stack is owned by Profiler, so it survives gfx.setup() and
// gfx.shutdown(): when the backend disappears the C groups are simply not
// submitted, and when it returns the still-open markers are re-submitted.
module debug

import sokol.gfx
import time

// Marker is one open scoped marker. pushed records whether a matching sokol
// debug group currently exists in the backend.
pub struct Marker {
pub:
	name    string
	started i64
pub mut:
	pushed bool
}

// StatsSnapshot is a queryable view of profiler counters and gfx frame stats.
// A snapshot taken without a live backend contains zero GPU fields.
pub struct StatsSnapshot {
pub mut:
	frame_index         u64
	frame_count         u64
	last_frame_us       f64
	avg_frame_us        f64
	active_markers      int
	draw_calls          u32
	passes              u32
	apply_pipelines     u32
	frame_stats_enabled bool
}

// Profiler owns markers, counters and frame timing for one profiling session.
pub struct Profiler {
pub mut:
	markers        []Marker
	counters       map[string]u64
	frame_count    u64
	frame_start    i64
	last_frame_ns  i64
	total_frame_ns i64
	capture        bool
	history        []StatsSnapshot
	gfx_valid      bool
}

// sync_gfx reconciles the marker stack with the current backend validity.
pub fn (mut p Profiler) sync_gfx() {
	valid := gfx.is_valid()
	p.gfx_valid = valid
	for i in 0 .. p.markers.len {
		mut marker := &p.markers[i]
		if !valid {
			// gfx discarded its groups; never call sg_pop_debug_group for them.
			marker.pushed = false
		} else if !marker.pushed {
			C.sg_push_debug_group(marker.name.str)
			marker.pushed = true
		}
	}
}

// begin_marker opens a named marker and returns its start tick in nanoseconds.
pub fn (mut p Profiler) begin_marker(name string) i64 {
	p.sync_gfx()
	mut marker := Marker{
		name:    name
		started: time.ticks()
	}
	if p.gfx_valid {
		C.sg_push_debug_group(name.str)
		marker.pushed = true
	}
	p.markers << marker
	return marker.started
}

// end_marker closes the most recent marker and returns its duration in
// microseconds. It fails when no marker is open.
pub fn (mut p Profiler) end_marker() !f64 {
	if p.markers.len == 0 {
		return error('debug: no active marker to pop')
	}
	idx := p.markers.len - 1
	marker := p.markers[idx]
	if marker.pushed && gfx.is_valid() {
		C.sg_pop_debug_group()
	}
	p.markers = p.markers[..idx]
	p.gfx_valid = gfx.is_valid()
	elapsed := time.ticks() - marker.started
	if elapsed > 0 {
		p.counters['marker.' + marker.name] += u64(elapsed)
	}
	return f64(elapsed) / 1000.0
}

// pop_marker_unchecked closes a marker, returning 0 when none is open. The
// module-level compatibility wrapper uses it so a missing pop is not an error
// hidden behind a void return type.
fn (mut p Profiler) pop_marker_unchecked() f64 {
	return p.end_marker() or { 0.0 }
}

// count adds amount to a named counter.
pub fn (mut p Profiler) count(name string, amount u64) {
	p.counters[name] += amount
}

// counter returns the current value of a named counter (0 when absent).
pub fn (p &Profiler) counter(name string) u64 {
	return p.counters[name]
}

// active_marker_depth returns the number of markers still open.
pub fn (p &Profiler) active_marker_depth() int {
	return p.markers.len
}

// clear_counters resets all named counters.
pub fn (mut p Profiler) clear_counters() {
	p.counters = map[string]u64{}
}

// begin_frame starts timing the current frame.
pub fn (mut p Profiler) begin_frame() {
	p.sync_gfx()
	p.frame_start = time.ticks()
}

// end_frame finishes timing, advances the frame counter and, when capture is
// enabled, stores one snapshot. The history is bounded to 256 frames.
pub fn (mut p Profiler) end_frame() {
	now := time.ticks()
	if p.frame_start != 0 {
		elapsed := now - p.frame_start
		if elapsed > 0 {
			p.last_frame_ns = elapsed
			p.total_frame_ns += elapsed
		}
	}
	p.frame_start = now
	p.frame_count++
	if p.capture {
		p.history << p.snapshot()
		if p.history.len > 256 {
			p.history = p.history[1..]
		}
	}
}

// set_capture enables or disables storing a snapshot per finished frame.
pub fn (mut p Profiler) set_capture(enabled bool) {
	p.capture = enabled
}

// captured returns a copy of the stored per-frame snapshots.
pub fn (p &Profiler) captured() []StatsSnapshot {
	return p.history.clone()
}

// snapshot returns the current counters, timing and gfx frame statistics.
pub fn (p &Profiler) snapshot() StatsSnapshot {
	mut result := StatsSnapshot{
		frame_count:    p.frame_count
		active_markers: p.markers.len
	}
	if p.last_frame_ns > 0 {
		result.last_frame_us = f64(p.last_frame_ns) / 1000.0
	}
	if p.frame_count > 0 && p.total_frame_ns > 0 {
		result.avg_frame_us = f64(p.total_frame_ns) / f64(p.frame_count) / 1000.0
	}
	if gfx.is_valid() {
		result.frame_stats_enabled = gfx.frame_stats_enabled()
		stats := gfx.query_frame_stats()
		result.frame_index = u64(stats.frame_index)
		result.draw_calls = stats.num_draw
		result.passes = stats.num_passes
		result.apply_pipelines = stats.num_apply_pipeline
	}
	return result
}

// The module-level helpers below share one Profiler. V forbids global mutable
// variables, so the profiler lives behind a const void pointer; all access
// goes through global_profiler() and its owned methods.
const global_profiler_ptr = voidptr(&Profiler{})

fn global_profiler() &Profiler {
	return unsafe { &Profiler(global_profiler_ptr) }
}

// push_marker opens a GPU debug group (and a profiler marker) when gfx is live.
pub fn push_marker(name string) {
	mut profiler := global_profiler()
	profiler.begin_marker(name)
}

// pop_marker closes the most recent marker, doing nothing when none is open
// or the backend has been shut down.
pub fn pop_marker() {
	mut profiler := global_profiler()
	profiler.pop_marker_unchecked()
}

// begin_frame starts timing the frame in the shared profiler.
pub fn begin_frame() {
	mut profiler := global_profiler()
	profiler.begin_frame()
}

// end_frame finishes timing and updates the shared profiler's frame counters.
pub fn end_frame() {
	mut profiler := global_profiler()
	profiler.end_frame()
}

// count adds amount to a named counter in the shared profiler.
pub fn count(name string, amount u64) {
	mut profiler := global_profiler()
	profiler.count(name, amount)
}

// set_capture enables or disables per-frame snapshots in the shared profiler.
pub fn set_capture(enabled bool) {
	mut profiler := global_profiler()
	profiler.set_capture(enabled)
}

// snapshot returns a stats snapshot from the shared profiler.
pub fn snapshot() StatsSnapshot {
	return global_profiler().snapshot()
}

// captured returns the shared profiler's captured snapshots.
pub fn captured() []StatsSnapshot {
	return global_profiler().captured()
}
