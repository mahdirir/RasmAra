// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.asset provides image/model/font/shader loaders.
module asset

import stbi
import sokol.gfx

pub struct Image {
pub:
	width    int
	height   int
	channels int
	data     &u8
}

// load_image loads an image from disk via stbi (RGBA).
pub fn load_image(path string) !Image {
	params := stbi.LoadParams{ desired_channels: 4 }
	img := stbi.load(path, params) or { return error('asset: cannot load image: ${err}') }
	return Image{
		width:    img.width
		height:   img.height
		channels: img.nr_channels
		data:     img.data
	}
}

// load_texture loads an image and uploads it as a sokol texture.
pub fn load_texture(path string) !gfx.Image {
	img := load_image(path) or { return error('asset: ${err}') }
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.width = img.width
	desc.height = img.height
	desc.num_mipmaps = 0
	desc.usage = .immutable
	desc.pixel_format = .rgba8
	desc.data.subimage[0][0] = gfx.Range{
		ptr:  img.data
		size: uint(img.width * img.height * 4)
	}
	tex := gfx.make_image(&desc)
	return tex
}
