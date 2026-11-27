// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.window provides Window creation and event polling.
module window

pub struct WindowConfig {
pub:
	title     string = 'RasmAra'
	width     int    = 1280
	height    int    = 720
	resizable bool   = true
	vsync     bool   = true
}

pub struct Window {
pub mut:
	config WindowConfig
}

pub fn new_window(cfg WindowConfig) !Window {
	return Window{ config: cfg }
}
