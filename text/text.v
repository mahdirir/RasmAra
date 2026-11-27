// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.text provides text rendering on top of harfara (shape/layout/raster).
module text

import harfara.shape
import harfara.layout
import rasmara.core

pub struct TextDrawOpts {
pub:
	size      f32        = 16
	color     core.Color = core.Color{255, 255, 255, 255}
	max_width f32        = 0 // 0 = no wrap
}

pub struct ShapedLine {
pub:
	text   string
	width  f32
	height f32
}

pub struct TextRenderer {
pub mut:
	font_size f32 = 16
	// font is held as a voidptr to avoid exposing harfara types in the public API;
	// real implementation stores &shape.Font.
	font voidptr = unsafe { nil }
}

// new_text_renderer creates a renderer bound to a font file.
pub fn new_text_renderer(font_path string, size f32) !TextRenderer {
	font := shape.load_font_file(font_path) or { return error('text: cannot load font: ${err}') }
	mut tr := TextRenderer{ font_size: size }
	tr.font = unsafe { voidptr(font) }
	return tr
}

// measure returns the (width, height) of text at the renderer's font size.
pub fn (tr &TextRenderer) measure(s string) (f32, f32) {
	if tr.font == unsafe { nil } {
		return 0, 0
	}
	font := unsafe { &shape.Font(tr.font) }
	ctx := shape.new_context()
	fs := shape.new_font_set()
	fs.add(font)
	line := layout.layout_paragraph(ctx, s.runes(), .ltr, fs, f64(tr.font_size))
	return f32(line.width), f32(line.line_height)
}

// shape_paragraph returns shaped lines (no wrapping for now; max_width ignored).
pub fn (tr &TextRenderer) shape_paragraph(s string, max_width f32) []ShapedLine {
	if tr.font == unsafe { nil } {
		return []
	}
	font := unsafe { &shape.Font(tr.font) }
	ctx := shape.new_context()
	fs := shape.new_font_set()
	fs.add(font)
	line := layout.layout_paragraph(ctx, s.runes(), .ltr, fs, f64(tr.font_size))
	return [ShapedLine{ text: s, width: f32(line.width), height: f32(line.line_height) }]
}
