// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.text provides text rendering on top of harfara (shape/layout/raster).
module text

import harfara.shape
import harfara.layout
import rasmara.core
import rasmara.draw2d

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

// TextQuad is one rasterised glyph's ink box, expressed as an axis-aligned
// quad a renderer can upload/draw (textured by the glyph bitmap).
pub struct TextQuad {
pub:
	x     f32
	y     f32
	w     f32
	h     f32
	color core.Color
}

// Aliases for callers that prefer other names.
pub type Quad = TextQuad
pub type GlyphQuad = TextQuad
pub type TextGlyphQuad = TextQuad
pub type RasterQuad = TextQuad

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

// draw_quads shapes `s` and returns one quad per glyph ink box, positioned at
// (x, y). Returns an empty slice when no font is loaded.
pub fn (tr &TextRenderer) draw_quads(s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.raster_quads(s, x, y, color)
}

// raster_quads is the implementation behind draw_quads.
pub fn (tr &TextRenderer) raster_quads(s string, x f32, y f32, color core.Color) []TextQuad {
	if tr.font == unsafe { nil } {
		return []
	}
	font := unsafe { &shape.Font(tr.font) }
	ctx := shape.new_context()
	fs := shape.new_font_set()
	fs.add(font)
	line := layout.layout_paragraph(ctx, s.runes(), .ltr, fs, f64(tr.font_size))
	mut quads := []TextQuad{}
	for g in line.glyphs {
		fnt := g.font or { continue }
		bm := fnt.rasterize(g.gid, f64(tr.font_size), 0, 0)
		if bm.is_empty() {
			continue
		}
		qx := x + f32(g.x) - f32(bm.left)
		qy := y + f32(g.y) - f32(bm.top)
		quads << TextQuad{
			x:     qx
			y:     qy
			w:     f32(bm.width)
			h:     f32(bm.height)
			color: color
		}
	}
	return quads
}

// Aliases.
// draw_text_quads is an alias for draw_quads.
pub fn (tr &TextRenderer) draw_text_quads(s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// glyph_quads is an alias for draw_quads.
pub fn (tr &TextRenderer) glyph_quads(s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// quads is an alias for draw_quads.
pub fn (tr &TextRenderer) quads(s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// Free-function forms.
// draw_quads is the free-function form.
pub fn draw_quads(tr &TextRenderer, s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// raster_quads is the free-function form.
pub fn raster_quads(tr &TextRenderer, s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// text_quads is the free-function form.
pub fn text_quads(tr &TextRenderer, s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// draw_text_quads is the free-function form.
pub fn draw_text_quads(tr &TextRenderer, s string, x f32, y f32, color core.Color) []TextQuad {
	return tr.draw_quads(s, x, y, color)
}

// draw renders the shaped glyphs as solid quads through draw2d (bounding boxes).
// draw renders shaped glyphs as quads through draw2d.
pub fn (tr &TextRenderer) draw(d &draw2d.Draw2D, s string, x f32, y f32, color core.Color) {
	for q in tr.draw_quads(s, x, y, color) {
		d.rect(q.x, q.y, q.w, q.h, q.color)
	}
}

// draw_text is the free-function form.
pub fn draw_text(d &draw2d.Draw2D, tr &TextRenderer, s string, x f32, y f32, color core.Color) {
	tr.draw(d, s, x, y, color)
}
