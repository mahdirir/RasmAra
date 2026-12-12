// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.asset provides image/model/font/shader loaders.
module asset

import os
import stbi
import sokol.gfx
import rasmara.maths
import rasmara.mesh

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

// load_obj parses a Wavefront OBJ file into a Mesh (positions, normals, uvs, indices).
// Triangulates quads. Only the first object is returned.
pub fn load_obj(path string) !mesh.Mesh {
	content := os.read_file(path) or { return error('asset: cannot read obj: ${err}') }
	mut positions := []maths.Vec3{}
	mut normals := []maths.Vec3{}
	mut uvs := []f32{}
	mut out_verts := []maths.Vec3{}
	mut out_norms := []maths.Vec3{}
	mut out_uvs := []f32{}
	mut indices := []u32{}
	// vertex index cache: key "vi/vti/vni" -> output index
	mut cache := map[string]u32{}

	for raw_line in content.split('\n') {
		line := raw_line.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		parts := line.split(' ')
		if parts.len == 0 {
			continue
		}
		if parts[0] == 'v' && parts.len >= 4 {
			x := parts[1].f32()
			y := parts[2].f32()
			z := parts[3].f32()
			positions << maths.Vec3{x, y, z}
		} else if parts[0] == 'vn' && parts.len >= 4 {
			x := parts[1].f32()
			y := parts[2].f32()
			z := parts[3].f32()
			normals << maths.Vec3{x, y, z}
		} else if parts[0] == 'vt' && parts.len >= 3 {
			u := parts[1].f32()
			v := parts[2].f32()
			uvs << u
			uvs << v
		} else if parts[0] == 'f' {
			// collect vertex indices for this face
			mut face_idx := []string{}
			for k in 1 .. parts.len {
				if parts[k] == '' {
					continue
				}
				face_idx << parts[k]
			}
			if face_idx.len < 3 {
				continue
			}
			// triangulate fan
			for t in 1 .. face_idx.len - 1 {
				for vi_str in [face_idx[0], face_idx[t], face_idx[t + 1]] {
					if idx := cache[vi_str] {
						indices << idx
					} else {
						// parse "v/vt/vn"
						segs := vi_str.split('/')
						mut vi := 0
						mut vti := -1
						mut vni := -1
						if segs.len >= 1 && segs[0] != '' {
							vi = segs[0].int() - 1
						}
						if segs.len >= 2 && segs[1] != '' {
							vti = segs[1].int() - 1
						}
						if segs.len >= 3 && segs[2] != '' {
							vni = segs[2].int() - 1
						}
						if vi < 0 || vi >= positions.len {
							continue
						}
						out_verts << positions[vi]
						if vni >= 0 && vni < normals.len {
							out_norms << normals[vni]
						} else {
							out_norms << maths.Vec3{0, 1, 0}
						}
						if vti >= 0 && vti * 2 + 1 < uvs.len {
							out_uvs << uvs[vti * 2]
							out_uvs << uvs[vti * 2 + 1]
						} else {
							out_uvs << f32(0)
							out_uvs << f32(0)
						}
						new_idx := u32(out_verts.len - 1)
						cache[vi_str] = new_idx
						indices << new_idx
					}
				}
			}
		}
	}
	if out_verts.len == 0 {
		return error('asset: obj has no vertices')
	}
	return mesh.Mesh{
		vertices: out_verts
		normals:  out_norms
		uvs:      out_uvs
		indices:  indices
	}
}

// load_mesh loads a mesh from disk. Supports .obj, .gltf and .glb.
pub fn load_mesh(path string) !mesh.Mesh {
	if path.ends_with('.obj') {
		return load_obj(path)
	}
	if path.ends_with('.glb') || path.ends_with('.gltf') {
		return load_gltf(path)
	}
	return error('asset: unsupported mesh format (.obj, .gltf, .glb): ${path}')
}
