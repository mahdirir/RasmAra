// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.backend.sokol wraps sokol gfx + sapp behind the Backend interface. (P1)
module backend

pub struct SokolBackend {
pub:
	name string = 'sokol'
}

pub fn new() SokolBackend {
	return SokolBackend{}
}
