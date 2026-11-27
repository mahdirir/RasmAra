// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.asset glTF 2.0 loader (.glb). Pure V; no cgltf needed for basic meshes.
module asset

import os
import json2
import encoding.binary
import rasmara.maths
import rasmara.mesh

// load_gltf loads a binary glTF (.glb) and returns the first mesh primitive.
pub fn load_gltf(path string) !mesh.Mesh {
	if !path.ends_with('.glb') {
		return error('asset: only .glb supported for now (use load_obj for .obj)')
	}
	data := os.read_bytes(path) or { return error('asset: cannot read glb: ${err}') }
	if data.len < 12 {
		return error('asset: glb too short')
	}
	magic := binary.little_endian_u32_at(data, 0)
	if magic != u32(0x46546C67) {
		return error('asset: not a glb (bad magic)')
	}
	// chunks
	mut json_text := ''
	mut bin_data := []u8{}
	mut off := 12
	for off + 8 <= data.len {
		chunk_len := int(binary.little_endian_u32_at(data, off))
		chunk_type := binary.little_endian_u32_at(data, off + 4)
		chunk_start := off + 8
		if chunk_start + chunk_len > data.len {
			break
		}
		chunk := data[chunk_start..chunk_start + chunk_len]
		if chunk_type == u32(0x4E4F534A) {
			json_text = chunk.bytestr().trim_space()
		} else if chunk_type == u32(0x004E4942) {
			bin_data = chunk.clone()
		}
		off = chunk_start + chunk_len
	}
	if json_text == '' {
		return error('asset: glb has no JSON chunk')
	}
	doc := json2.decode[json2.Any](json_text) or { return error('asset: invalid glb JSON: ${err}') }
	root := doc.as_map()

	accessors := (root['accessors'] or { return error('asset: no accessors') }).as_array()
	buffer_views := (root['bufferViews'] or { return error('asset: no bufferViews') }).as_array()
	meshes := (root['meshes'] or { return error('asset: no meshes') }).as_array()
	if meshes.len == 0 {
		return error('asset: no meshes')
	}
	prims := (meshes[0].as_map()['primitives'] or { return error('asset: no primitives') }).as_array()
	if prims.len == 0 {
		return error('asset: no primitives')
	}
	prim := prims[0].as_map()
	attrs := (prim['attributes'] or { return error('asset: no attributes') }).as_map()

	// POSITION (required)
	pos_acc_idx := int_attr(attrs, 'POSITION') or { return error('asset: no POSITION') }
	pos_acc := accessors[pos_acc_idx].as_map()
	positions := read_vec3_f32(pos_acc, buffer_views, bin_data)

	mut normals := []maths.Vec3{}
	if n_idx := int_attr(attrs, 'NORMAL') {
		normals = read_vec3_f32(accessors[n_idx].as_map(), buffer_views, bin_data)
	}

	mut uvs := []f32{}
	if uv_idx := int_attr(attrs, 'TEXCOORD_0') {
		uvs = read_vec2_f32(accessors[uv_idx].as_map(), buffer_views, bin_data)
	}

	// indices (optional)
	mut indices := []u32{}
	if ind_val := prim['indices'] {
		ind_acc := accessors[ind_val.int()].as_map()
		indices = read_indices(ind_acc, buffer_views, bin_data)
	}

	return mesh.Mesh{
		vertices: positions
		normals:  normals
		uvs:      uvs
		indices:  indices
	}
}

fn int_attr(attrs map[string]json2.Any, key string) ?int {
	if v := attrs[key] {
		return v.int()
	}
	return none
}

fn read_vec3_f32(acc map[string]json2.Any, views []json2.Any, bin []u8) []maths.Vec3 {
	view := views[acc['bufferView'].int()].as_map()
	byte_offset := int_field(view, 'byteOffset', 0) + int_field(acc, 'byteOffset', 0)
	count := acc['count'].int()
	byte_stride := int_field(view, 'byteStride', 12)
	mut out := []maths.Vec3{cap: count}
	mut i := 0
	for i < count {
		o := byte_offset + i * byte_stride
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

fn read_vec2_f32(acc map[string]json2.Any, views []json2.Any, bin []u8) []f32 {
	view := views[acc['bufferView'].int()].as_map()
	byte_offset := int_field(view, 'byteOffset', 0) + int_field(acc, 'byteOffset', 0)
	count := acc['count'].int()
	byte_stride := int_field(view, 'byteStride', 8)
	mut out := []f32{cap: count * 2}
	mut i := 0
	for i < count {
		o := byte_offset + i * byte_stride
		if o + 8 > bin.len {
			break
		}
		out << binary.little_endian_f32_at(bin, o)
		out << binary.little_endian_f32_at(bin, o + 4)
		i++
	}
	return out
}

fn read_indices(acc map[string]json2.Any, views []json2.Any, bin []u8) []u32 {
	view := views[acc['bufferView'].int()].as_map()
	byte_offset := int_field(view, 'byteOffset', 0) + int_field(acc, 'byteOffset', 0)
	count := acc['count'].int()
	component_type := acc['componentType'].int()
	byte_stride := int_field(view, 'byteStride', 0)
	mut out := []u32{cap: count}
	mut i := 0
	for i < count {
		o := byte_offset + i * if byte_stride != 0 {
			byte_stride
		} else {
			component_size(component_type)
		}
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
