// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.asset glTF 2.0 loader (.glb and .gltf). Pure V; no cgltf needed for basic meshes.
module asset

import os
import json2
import encoding.binary
import encoding.base64
import rasmara.maths
import rasmara.mesh

// load_gltf loads a glTF 2.0 file (.glb binary container or .gltf JSON) and
// returns the first mesh primitive.
pub fn load_gltf(path string) !mesh.Mesh {
	mut json_text := ''
	mut buffers := [][]u8{}
	mut base_dir := os.dir(path)

	if path.ends_with('.glb') {
		data := os.read_bytes(path) or { return error('asset: cannot read glb: ${err}') }
		if data.len < 12 {
			return error('asset: glb too short')
		}
		magic := binary.little_endian_u32_at(data, 0)
		if magic != u32(0x46546C67) {
			return error('asset: not a glb (bad magic)')
		}
		mut off := 12
		for off + 8 <= data.len {
			chunk_len := int(binary.little_endian_u32_at(data, off))
			chunk_type := binary.little_endian_u32_at(data, off + 4)
			chunk_start := off + 8
			if chunk_start + chunk_len > data.len {
				break
			}
			chunk := data[chunk_start..chunk_start + chunk_len]
			if chunk_type == u32(0x4E4F534A) { // JSON
				json_text = chunk.bytestr().trim_space()
			} else if chunk_type == u32(0x004E4942) { // BIN
				buffers << chunk.clone()
			}
			off = chunk_start + chunk_len
		}
		if json_text == '' {
			return error('asset: glb has no JSON chunk')
		}
	} else if path.ends_with('.gltf') {
		json_text = os.read_file(path) or { return error('asset: cannot read gltf: ${err}') }
	} else {
		return error('asset: unsupported gltf format (expected .glb or .gltf): ${path}')
	}

	doc := json2.decode[json2.Any](json_text) or { return error('asset: invalid gltf JSON: ${err}') }
	root := doc.as_map()

	// resolve buffers for .gltf (external URIs / data URIs)
	if buffers.len == 0 {
		if buffs_val := root['buffers'] {
			for b in buffs_val.as_array() {
				bm := b.as_map()
				byte_length := int_field(bm, 'byteLength', 0)
				if uri_val := bm['uri'] {
					uri := uri_val.str()
					buffers << load_buffer_uri(uri, base_dir, byte_length) or {
						return error('asset: cannot load buffer: ${err}')
					}
				} else {
					buffers << []u8{len: byte_length}
				}
			}
		}
	}

	accessors := if av := root['accessors'] {
		av.as_array()
	} else {
		return error('asset: no accessors')
	}
	buffer_views := if bv := root['bufferViews'] {
		bv.as_array()
	} else {
		return error('asset: no bufferViews')
	}
	meshes := if mv := root['meshes'] { mv.as_array() } else { return error('asset: no meshes') }
	if meshes.len == 0 {
		return error('asset: no meshes')
	}
	prims := if pv := meshes[0].as_map()['primitives'] {
		pv.as_array()
	} else {
		return error('asset: no primitives')
	}
	if prims.len == 0 {
		return error('asset: no primitives')
	}
	prim := prims[0].as_map()
	attrs := if av := prim['attributes'] {
		av.as_map()
	} else {
		return error('asset: no attributes')
	}

	// POSITION (required)
	pos_acc_idx := int_attr(attrs, 'POSITION') or { return error('asset: no POSITION') }
	positions := read_vec3_f32(accessors[pos_acc_idx].as_map(), buffer_views, buffers)

	mut normals := []maths.Vec3{}
	if n_idx := int_attr(attrs, 'NORMAL') {
		normals = read_vec3_f32(accessors[n_idx].as_map(), buffer_views, buffers)
	}

	mut uvs := []f32{}
	if uv_idx := int_attr(attrs, 'TEXCOORD_0') {
		uvs = read_vec2_f32(accessors[uv_idx].as_map(), buffer_views, buffers)
	}

	// indices (optional)
	mut indices := []u32{}
	if ind_val := prim['indices'] {
		ind_acc := accessors[ind_val.int()].as_map()
		indices = read_indices(ind_acc, buffer_views, buffers)
	}

	if positions.len == 0 {
		return error('asset: gltf has no vertices')
	}
	// fill normals if missing
	if normals.len == 0 {
		for _ in positions {
			normals << maths.Vec3{0, 1, 0}
		}
	}
	// fill uvs if missing
	if uvs.len == 0 {
		for _ in positions {
			uvs << f32(0)
			uvs << f32(0)
		}
	}
	return mesh.Mesh{
		vertices: positions
		normals:  normals
		uvs:      uvs
		indices:  indices
	}
}

fn load_buffer_uri(uri string, base_dir string, byte_length int) ![]u8 {
	mut data := []u8{}
	if uri.starts_with('data:') {
		// data:[mediatype][;base64],<data>
		comma := uri.index(',') or { return error('asset: bad data uri') }
		payload := uri[comma + 1..]
		if uri[..comma].contains('base64') {
			data = base64.decode(payload)
		} else {
			// raw percent? not supported; return bytes of payload
			data = payload.bytes()
		}
	} else {
		// external file
		mut path := uri
		if !os.is_abs_path(path) {
			path = os.join_path(base_dir, uri)
		}
		data = os.read_bytes(path) or { return error('cannot read buffer file: ${err}') }
	}
	// The glTF byteLength is authoritative: a shorter buffer is corrupt, and
	// base64 padding beyond the declared size is not part of the data.
	if byte_length > 0 {
		if data.len < byte_length {
			return error('asset: buffer has ${data.len} bytes but declares ${byte_length}')
		}
		return data[..byte_length]
	}
	return data
}

fn int_attr(attrs map[string]json2.Any, key string) ?int {
	if v := attrs[key] {
		return v.int()
	}
	return none
}

fn read_vec3_f32(acc map[string]json2.Any, views []json2.Any, buffers [][]u8) []maths.Vec3 {
	view := views[int_field(acc, 'bufferView', 0)].as_map()
	buf_idx := int_field(view, 'buffer', 0)
	bin := if buf_idx >= 0 && buf_idx < buffers.len { buffers[buf_idx] } else { []u8{} }
	byte_offset := int_field(view, 'byteOffset', 0) + int_field(acc, 'byteOffset', 0)
	count := int_field(acc, 'count', 0)
	mut stride := int_field(view, 'byteStride', 0)
	if stride == 0 {
		stride = 12
	}
	mut out := []maths.Vec3{cap: count}
	mut i := 0
	for i < count {
		o := byte_offset + i * stride
		if o + 12 > bin.len {
			break
		}
		out << maths.Vec3{
			x: binary.little_endian_f32_at(bin, o)
			y: binary.little_endian_f32_at(bin, o + 4)
			z: binary.little_endian_f32_at(bin, o + 8)
		}
		i++
	}
	return out
}

fn read_vec2_f32(acc map[string]json2.Any, views []json2.Any, buffers [][]u8) []f32 {
	view := views[int_field(acc, 'bufferView', 0)].as_map()
	buf_idx := int_field(view, 'buffer', 0)
	bin := if buf_idx >= 0 && buf_idx < buffers.len { buffers[buf_idx] } else { []u8{} }
	byte_offset := int_field(view, 'byteOffset', 0) + int_field(acc, 'byteOffset', 0)
	count := int_field(acc, 'count', 0)
	mut stride := int_field(view, 'byteStride', 0)
	if stride == 0 {
		stride = 8
	}
	mut out := []f32{cap: count * 2}
	mut i := 0
	for i < count {
		o := byte_offset + i * stride
		if o + 8 > bin.len {
			break
		}
		out << binary.little_endian_f32_at(bin, o)
		out << binary.little_endian_f32_at(bin, o + 4)
		i++
	}
	return out
}

fn read_indices(acc map[string]json2.Any, views []json2.Any, buffers [][]u8) []u32 {
	view := views[int_field(acc, 'bufferView', 0)].as_map()
	buf_idx := int_field(view, 'buffer', 0)
	bin := if buf_idx >= 0 && buf_idx < buffers.len { buffers[buf_idx] } else { []u8{} }
	byte_offset := int_field(view, 'byteOffset', 0) + int_field(acc, 'byteOffset', 0)
	count := int_field(acc, 'count', 0)
	component_type := int_field(acc, 'componentType', 0)
	mut stride := int_field(view, 'byteStride', 0)
	if stride == 0 {
		stride = component_size(component_type)
	}
	mut out := []u32{cap: count}
	mut i := 0
	for i < count {
		o := byte_offset + i * stride
		match component_type {
			5125 { // u32
				if o + 4 > bin.len { break }
				out << binary.little_endian_u32_at(bin, o)
			}
			5123 { // u16
				if o + 2 > bin.len { break }
				out << u32(binary.little_endian_u16_at(bin, o))
			}
			5121 { // u8
				if o + 1 > bin.len { break }
				out << u32(bin[o])
			}
			else {}
		}
		i++
	}
	return out
}

fn component_size(ct int) int {
	return match ct {
		5126 { 4 } // f32
		5125 { 4 } // u32
		5123 { 2 } // u16
		5121 { 1 } // u8
		5122 { 2 } // i16
		5120 { 1 } // i8
		else { 4 }
	}
}

fn int_field(m map[string]json2.Any, key string, default int) int {
	if v := m[key] {
		return v.int()
	}
	return default
}
