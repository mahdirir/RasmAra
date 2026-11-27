module main

import rasmara.asset

fn main() {
	img := asset.load_image('C:/Users/MR/Projects/baseline31462/cmd/tools/vdoc/theme/favicons/apple-touch-icon.png') or {
		println('load failed: ${err}')
		return
	}
	println('loaded ${img.width}x${img.height} ch=${img.channels}')
}
