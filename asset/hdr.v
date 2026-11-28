// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.asset Radiance RGBE (.hdr) equirectangular loader. Produces linear
// float RGB pixels suitable for IBL environment maps. Supports both flat and
// new-world RLE scanlines.
module asset

import os
import math

pub struct HdrImage {
pub:
	width  int
	height int
	// linear RGB, 3 f32 values per pixel (row-major, top row first)
	pixels []f32
}

// load_hdr reads a Radiance RGBE image from disk.
pub fn load_hdr(path string) !HdrImage {
	bytes := os.read_bytes(path) or { return error('asset: cannot read hdr: ${err}') }
	return parse_hdr(bytes)
}

// parse_hdr decodes Radiance RGBE bytes into linear float RGB.
pub fn parse_hdr(bytes []u8) !HdrImage {
	if bytes.len < 16 || !(bytes[0..10].bytestr() == '#?RADIANCE' || bytes[0..6].bytestr() == '#?RGBE') {
		return error('asset: not a Radiance HDR file')
	}
	mut pos := 0
	mut rgbe_format := false
	mut width := 0
	mut height := 0
	for pos < bytes.len {
		mut end := pos
		for end < bytes.len && bytes[end] != u8(10) {
			end++
		}
		if end >= bytes.len {
			return error('asset: truncated hdr header')
		}
		line := bytes[pos..end].bytestr().trim_space()
		pos = end + 1
		if line == '' {
			continue
		}
		if line.starts_with('FORMAT=') {
			rgbe_format = line == 'FORMAT=32-bit_rle_rgbe'
		} else if line.starts_with('-Y ') || line.starts_with('+Y ') {
			parts := line.split(' ')
			if parts.len < 4 {
				return error('asset: bad hdr resolution line')
			}
			height = parts[1].int()
			if height <= 0 {
				return error('asset: bad hdr height')
			}
			if parts[2] == '+X' || parts[2] == '-X' {
				width = parts[3].int()
			}
			break
		}
	}
	if !rgbe_format || width <= 0 || width >= 32768 {
		return error('asset: unsupported hdr format or dimensions')
	}

	mut pixels := []f32{len: width * height * 3}
	for y in 0 .. height {
		if pos + 4 > bytes.len {
			return error('asset: truncated hdr scanline')
		}
		if width >= 8 && width < 32768 && bytes[pos] == 2 && bytes[pos + 1] == 2
			&& (int(bytes[pos + 2]) << 8 | int(bytes[pos + 3])) == width {
			pos += 4
			mut channels := [][]u8{}
			for _ in 0 .. 4 {
				channels << []u8{len: width}
			}
			for c in 0 .. 4 {
				mut x := 0
				for x < width {
					if pos >= bytes.len {
						return error('asset: truncated hdr RLE run')
					}
					mut count := int(bytes[pos])
					pos++
					if count > 128 {
						count -= 128
						if count == 0 || pos >= bytes.len || x + count > width {
							return error('asset: bad hdr RLE run length')
						}
						value := bytes[pos]
						pos++
						for j in 0 .. count {
							channels[c][x + j] = value
						}
					} else {
						if count == 0 || pos + count > bytes.len || x + count > width {
							return error('asset: bad hdr RLE literal length')
						}
						for j in 0 .. count {
							channels[c][x + j] = bytes[pos + j]
						}
						pos += count
					}
					x += count
				}
			}
			for x in 0 .. width {
				set_rgbe(mut pixels, (y * width + x) * 3, channels[0][x], channels[1][x], channels[2][x], channels[3][x])
			}
		} else {
			if pos + width * 4 > bytes.len {
				return error('asset: truncated hdr flat scanline')
			}
			for x in 0 .. width {
				i := pos + x * 4
				set_rgbe(mut pixels, (y * width + x) * 3, bytes[i], bytes[i + 1], bytes[i + 2], bytes[i + 3])
			}
			pos += width * 4
		}
	}
	return HdrImage{ width: width, height: height, pixels: pixels }
}

fn set_rgbe(mut pixels []f32, i int, r u8, g u8, b u8, e u8) {
	if e == 0 {
		pixels[i] = 0
		pixels[i + 1] = 0
		pixels[i + 2] = 0
		return
	}
	scale := math.pow(2.0, f64(e) - 136.0)
	pixels[i] = f32((f64(r) + 0.5) * scale)
	pixels[i + 1] = f32((f64(g) + 0.5) * scale)
	pixels[i + 2] = f32((f64(b) + 0.5) * scale)
}
