// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.window provides Window creation and a sokol-backed app runner.
module window

import sokol.sapp

pub struct WindowConfig {
pub:
	title     string = 'RasmAra'
	width     int    = 1280
	height    int    = 720
	resizable bool   = true
	vsync     bool   = true
	high_dpi  bool   = true
}

pub struct Window {
pub mut:
	config WindowConfig
	width  int
	height int
}

pub struct AppCallbacks {
pub:
	init    fn (user_data voidptr)                = unsafe { nil }
	frame   fn (user_data voidptr)                = unsafe { nil }
	event   fn (e &sapp.Event, user_data voidptr) = unsafe { nil }
	cleanup fn (user_data voidptr)                = unsafe { nil }
}

// run_app runs a sokol-backed application with the given callbacks.
// user_data is passed to every callback.
pub fn run_app(cfg WindowConfig, callbacks AppCallbacks, user_data voidptr) {
	sapp.run(
		window_title:        cfg.title.str
		width:               cfg.width
		height:              cfg.height
		high_dpi:            cfg.high_dpi
		swap_interval:       if cfg.vsync { 1 } else { 0 }
		init_userdata_cb:    callbacks.init
		frame_userdata_cb:   callbacks.frame
		event_userdata_cb:   callbacks.event
		cleanup_userdata_cb: callbacks.cleanup
		user_data:           user_data
	)
}

// new_window returns a (non-running) Window descriptor.
pub fn new_window(cfg WindowConfig) Window {
	return Window{ config: cfg, width: cfg.width, height: cfg.height }
}
