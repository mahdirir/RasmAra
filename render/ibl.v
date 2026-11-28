// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render IBL prefiltering: convolves an equirectangular HDR image into
// a diffuse irradiance cubemap and a roughness-mip specular cubemap. Small
// fixed sample counts keep this fast enough to run at startup / on env change.
module render

import asset
import math
import sokol.gfx
import rasmara.maths

pub const ibl_probe_size = 32
pub const ibl_irradiance_size = 16
pub const ibl_mip_count = 5

const ibl_diffuse_samples = 48
const ibl_spec_samples = 40

pub struct IblMaps {
pub mut:
	irradiance  gfx.Image
	prefiltered gfx.Image
	sampler     gfx.Sampler
}

// make_ibl_maps builds the diffuse and specular environment cubemaps.
pub fn make_ibl_maps(hdr &asset.HdrImage) !IblMaps {
	if hdr.width <= 0 || hdr.height <= 0 {
		return error('render: empty HDR environment')
	}
	mut maps := IblMaps{}
	maps.irradiance = make_cube_image(convolve_irradiance(hdr), ibl_irradiance_size, 1)
	maps.prefiltered = make_cube_image(prefilter_specular(hdr), ibl_probe_size, ibl_mip_count)

	mut desc := gfx.SamplerDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.min_filter = .linear
	desc.mag_filter = .linear
	desc.mipmap_filter = .linear
	desc.wrap_u = .repeat
	desc.wrap_v = .clamp_to_edge
	maps.sampler = gfx.make_sampler(&desc)
	return maps
}

// destroy releases the cubemaps and sampler.
pub fn (m &IblMaps) destroy() {
	gfx.destroy_image(m.irradiance)
	gfx.destroy_image(m.prefiltered)
	gfx.destroy_sampler(m.sampler)
}

fn cube_dir(face int, su f32, sv f32) maths.Vec3 {
	d := match face {
		0 { maths.Vec3{1, -sv, -su} }
		1 { maths.Vec3{-1, -sv, su} }
		2 { maths.Vec3{su, 1, sv} }
		3 { maths.Vec3{su, -1, -sv} }
		4 { maths.Vec3{su, -sv, 1} }
		else { maths.Vec3{-su, -sv, -1} }
	}
	return d.normalized()
}

fn sample_hdr(hdr &asset.HdrImage, dir maths.Vec3) [3]f32 {
	mut dy := f64(dir.y)
	if dy < -1.0 {
		dy = -1.0
	}
	if dy > 1.0 {
		dy = 1.0
	}
	u := math.atan2(f64(dir.z), f64(dir.x)) / (2.0 * math.pi) + 0.5
	v := math.acos(dy) / math.pi
	x := u * f64(hdr.width - 1)
	y := v * f64(hdr.height - 1)
	x0 := int(x)
	y0 := int(y)
	x1 := if x0 + 1 < hdr.width { x0 + 1 } else { x0 }
	y1 := if y0 + 1 < hdr.height { y0 + 1 } else { y0 }
	fx := f32(x - f64(x0))
	fy := f32(y - f64(y0))

	mut out := [f32(0), 0, 0]!
	for c in 0 .. 3 {
		a := hdr.pixels[(y0 * hdr.width + x0) * 3 + c]
		b := hdr.pixels[(y0 * hdr.width + x1) * 3 + c]
		d := hdr.pixels[(y1 * hdr.width + x0) * 3 + c]
		e := hdr.pixels[(y1 * hdr.width + x1) * 3 + c]
		out[c] = (a * (1 - fx) + b * fx) * (1 - fy) + (d * (1 - fx) + e * fx) * fy
	}
	return out
}

fn basis_from(n maths.Vec3) (maths.Vec3, maths.Vec3) {
	ay := if n.y < 0 { -n.y } else { n.y }
	up := if ay > 0.99 { maths.Vec3{1, 0, 0} } else { maths.Vec3{0, 1, 0} }
	t := up.cross(n).normalized()
	b := n.cross(t)
	return t, b
}

fn convolve_irradiance(hdr &asset.HdrImage) [][]u16 {
	mut faces := [][]u16{}
	samples := ibl_diffuse_samples
	for face in 0 .. 6 {
		mut px := []u16{len: ibl_irradiance_size * ibl_irradiance_size * 4}
		for y in 0 .. ibl_irradiance_size {
			for x in 0 .. ibl_irradiance_size {
				su := 2.0 * f32(x) / f32(ibl_irradiance_size - 1) - 1.0
				sv := 2.0 * f32(y) / f32(ibl_irradiance_size - 1) - 1.0
				n := cube_dir(face, su, sv)
				t, b := basis_from(n)
				mut sum := [f32(0), 0, 0]!
				for k in 0 .. samples {
					cos_theta := 1.0 - (f32(k) + 0.5) / f32(samples)
					sin_theta := math.sqrtf(1.0 - cos_theta * cos_theta)
					phi := 2.0 * math.pi * f32(k) * 0.61803398875
					l := t.scale(math.cosf(phi) * sin_theta) + b.scale(math.sinf(phi) * sin_theta) + n.scale(cos_theta)
					c := sample_hdr(hdr, l)
					for ch in 0 .. 3 {
						sum[ch] += c[ch]
					}
				}
				i := (y * ibl_irradiance_size + x) * 4
				for ch in 0 .. 3 {
					px[i + ch] = to_half(sum[ch] / f32(samples))
				}
				px[i + 3] = to_half(1.0)
			}
		}
		faces << px
	}
	return faces
}

fn prefilter_specular(hdr &asset.HdrImage) [][]u16 {
	mut faces := [][]u16{}
	samples := ibl_spec_samples
	for mip in 0 .. ibl_mip_count {
		size := ibl_probe_size >> mip
		roughness := f32(mip) / f32(ibl_mip_count - 1)
		cone := 0.15 + roughness * 1.35
		for face in 0 .. 6 {
			mut px := []u16{len: size * size * 4}
			for y in 0 .. size {
				for x in 0 .. size {
					su := 2.0 * f32(x) / f32(size - 1) - 1.0
					sv := 2.0 * f32(y) / f32(size - 1) - 1.0
					n := cube_dir(face, su, sv)
					t, b := basis_from(n)
					mut sum := [f32(0), 0, 0]!
					mut weight_sum := f32(0)
					for k in 0 .. samples {
						r1 := randf(k * 37 + face * 11 + mip * 101)
						r2 := randf(k * 91 + face * 53 + mip * 17)
						cos_theta := 1.0 - r1 * (1.0 - math.cosf(cone))
						sin_theta := math.sqrtf(1.0 - cos_theta * cos_theta)
						phi := 2.0 * math.pi * r2
						l := t.scale(math.cosf(phi) * sin_theta) + b.scale(math.sinf(phi) * sin_theta) + n.scale(cos_theta)
						weight := if cos_theta > 0.001 { cos_theta } else { 0.001 }
						c := sample_hdr(hdr, l)
						for ch in 0 .. 3 {
							sum[ch] += c[ch] * weight
						}
						weight_sum += weight
					}
					i := (y * size + x) * 4
					for ch in 0 .. 3 {
						px[i + ch] = to_half(sum[ch] / weight_sum)
					}
					px[i + 3] = to_half(1.0)
				}
			}
			faces << px
		}
	}
	return faces
}

fn randf(seed int) f32 {
	x := (u32(seed) * 1664525 + 1013904223) & 0x7fffffff
	return f32(x) / f32(0x7fffffff)
}

fn to_half(v f32) u16 {
	return C.rasmara_f32_to_f16(v)
}

fn make_cube_image(faces [][]u16, size int, mips int) gfx.Image {
	mut desc := gfx.ImageDesc{}
	unsafe { vmemset(&desc, 0, int(sizeof(desc))) }
	desc.type = .cube
	desc.width = size
	desc.height = size
	desc.num_mipmaps = mips
	desc.pixel_format = .rgba16f
	// faces are stored mip-major (see prefilter_specular)
	for face in 0 .. 6 {
		for mip in 0 .. mips {
			px := faces[mip * 6 + face]
			desc.data.subimage[face][mip] = gfx.Range{ ptr: px.data, size: uint(px.len * 2) }
		}
	}
	desc.label = c'ibl-cubemap'
	return gfx.make_image(&desc)
}
