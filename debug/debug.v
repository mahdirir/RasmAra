// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.debug provides validation helpers, GPU markers and capture hooks.
module debug

import sokol.gfx

pub fn push_marker(name string) {
	C.sg_push_debug_group(name.str)
}

// pop_marker pops the most recent debug marker.
pub fn pop_marker() {
	C.sg_pop_debug_group()
}
