// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.core provides Color, Rect, handles and error types.
module core

// Color is an RGBA color with 8-bit channels.
pub struct Color {
pub mut:
	r u8
	g u8
	b u8
	a u8 = 255
}

// white, black and friends.
pub const white = Color{255, 255, 255, 255}
pub const black = Color{0, 0, 0, 255}
pub const red = Color{255, 0, 0, 255}
pub const green = Color{0, 255, 0, 255}
pub const blue = Color{0, 0, 255, 255}
pub const transparent = Color{0, 0, 0, 0}

// Rect is an axis-aligned rectangle.
pub struct Rect {
pub mut:
	x f32
	y f32
	w f32
	h f32
}
