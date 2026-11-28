import asset
import math

fn hdr_header(w int, h int) string {
	return '#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y ${h} +X ${w}\n'
}

fn append_bytes(mut dst []u8, vals []u8) {
	for v in vals {
		dst << v
	}
}

fn test_parse_flat_hdr() {
	mut bytes := []u8{}
	append_bytes(mut bytes, hdr_header(2, 2).bytes())
	// row 0: white (e=136 -> scale 1) then black (e=0)
	append_bytes(mut bytes, [u8(255), 255, 255, 136, 0, 0, 0, 0])
	// row 1: red with e=137 -> scale 2
	append_bytes(mut bytes, [u8(10), 0, 0, 137, 20, 20, 20, 136])
	img := asset.parse_hdr(bytes) or { panic(err.msg()) }
	assert img.width == 2 && img.height == 2
	assert img.pixels.len == 12
	assert math.abs(img.pixels[0] - 255.5) < 0.001
	assert img.pixels[3] == 0
	assert math.abs(img.pixels[6] - 21.0) < 0.001 // (10+0.5)*2
}

fn test_parse_rle_hdr() {
	mut bytes := []u8{}
	append_bytes(mut bytes, hdr_header(8, 1).bytes())
	// new-world RLE marker 2,2,width_hi,width_lo, then one run per channel
	append_bytes(mut bytes, [u8(2), 2, 0, 8])
	for val in [u8(100), 50, 25, 136] {
		append_bytes(mut bytes, [u8(128 + 8), val])
	}
	img := asset.parse_hdr(bytes) or { panic(err.msg()) }
	assert img.width == 8 && img.height == 1
	for x in 0 .. 8 {
		i := x * 3
		assert math.abs(img.pixels[i] - 100.5) < 0.001
		assert math.abs(img.pixels[i + 1] - 50.5) < 0.001
		assert math.abs(img.pixels[i + 2] - 25.5) < 0.001
	}
}

fn test_reject_non_hdr() {
	_ = asset.parse_hdr('not an hdr'.bytes()) or { return }
	panic('expected parse_hdr to reject non-HDR data')
}
