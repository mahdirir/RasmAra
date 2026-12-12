// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Rasm host-shareable layout algorithm (LANGUAGE_SPEC.md section 5.3).
//
// This file deliberately imports nothing from RasmAra: layout is a property of
// the language ABI, not of a renderer. The algorithm matches WGSL's
// host-shareable layout so the direct-WGSL path and the canonical Slang path
// (invoked with -matrix-layout-column-major) agree. It does not use V's struct
// layout or any undocumented compiler default.
module shader

// AddressSpace selects the layout constraints. `uniform` applies the stricter
// round-up(16, align) rule to arrays and structs; `storage` and `workgroup`
// use the base host-shareable rules; `function_` permits logical `bool`.
pub enum AddressSpace {
	uniform
	storage
	workgroup
	function_
}

pub struct LayoutInfo {
pub:
	align  int // byte alignment of the value
	size   int // occupied bytes, including trailing padding
	stride int // array element stride or matrix column stride; otherwise size
}

pub struct LayoutField {
pub:
	name string
	typ  LayoutType
	// align/size: 0 means "use the type's own values"; positive values are
	// explicit @align(n)/@size(n). Zero is the default for new structs.
	align int
	size  int
}

// LayoutType is a language-level type description independent of the parser's
// AST. `name` is one of: f32, i32, u32, bool, vecN, matN, array, struct.
// `elem` is the element/component type name; `count` is the array length.
pub struct LayoutType {
pub:
	name   string
	elem   string
	count  int
	fields []LayoutField
}

// round_up returns the smallest multiple of alignment that is >= value.
pub fn round_up(value int, alignment int) int {
	if alignment <= 0 {
		return value
	}
	return ((value + alignment - 1) / alignment) * alignment
}

fn scalar_layout(name string, space AddressSpace) !LayoutInfo {
	match name {
		'f32', 'i32', 'u32' {
			return LayoutInfo{ align: 4, size: 4, stride: 4 }
		}
		'f16' {
			return LayoutInfo{ align: 2, size: 2, stride: 2 }
		}
		'bool' {
			// bool has no fixed-width host representation in Rasm.
			if space != .function_ {
				return error('rasm: bool is not host-shareable in ${space.str()}')
			}
			return LayoutInfo{ align: 4, size: 4, stride: 4 }
		}
		'atomic' {
			return LayoutInfo{ align: 4, size: 4, stride: 4 }
		}
		else {}
	}
	return error('rasm: unknown scalar type `${name}`')
}

fn vec_layout(dim int, elem string) !LayoutInfo {
	if dim < 2 || dim > 4 {
		return error('rasm: vector dimension ${dim} is not 2, 3 or 4')
	}
	mut sa := 4
	mut ss := 4
	if elem == 'f16' {
		sa = 2
		ss = 2
	}
	match dim {
		2 {
			mut align := sa * 2
			if align < 4 {
				align = 4
			}
			return LayoutInfo{ align: align, size: ss * 2, stride: ss * 2 }
		}
		3 {
			mut align := sa * 3
			if align < 8 {
				align = 8
			}
			// round up align to power of two-ish: WGSL vec3<f32> align 16
			if elem == 'f16' {
				align = 8
			} else {
				align = 16
			}
			return LayoutInfo{ align: align, size: ss * 3, stride: align }
		}
		4 {
			mut align := sa * 4
			if elem == 'f16' {
				align = 8
			} else {
				align = 16
			}
			return LayoutInfo{ align: align, size: ss * 4, stride: align }
		}
		else {}
	}
	return error('rasm: unreachable vector dimension')
}

fn (s AddressSpace) str() string {
	match s {
		.uniform { return 'uniform' }
		.storage { return 'storage' }
		.workgroup { return 'workgroup' }
		.function_ { return 'function' }
	}
	return ''
}

// layout computes size, alignment and stride for one type in one address
// space. A bool in a host-shareable space, a non-positive array length, a
// matrix with a non-square dimension, or an unknown type is an error.
pub fn layout(t LayoutType, space AddressSpace) !LayoutInfo {
	match t.name {
		'f32', 'i32', 'u32', 'bool', 'atomic', 'f16' {
			return scalar_layout(t.name, space)
		}
		'vec2', 'vec3', 'vec4' {
			return vec_layout(t.name[3..4].int(), t.elem)
		}
		'mat2', 'mat3', 'mat4' {
			d := t.name[3..4].int()
			mut elem := 'f32'
			if t.elem != '' {
				elem = t.elem
			}
			col := vec_layout(d, elem) or { return err }
			return LayoutInfo{ align: col.align, size: d * col.stride, stride: col.stride }
		}
		'array' {
			if t.count < 1 {
				return error('rasm: array length must be positive')
			}
			el := layout(LayoutType{ name: t.elem }, space) or { return err }
			mut elem_align := el.align
			if space == .uniform {
				elem_align = round_up(el.align, 16)
			}
			stride := round_up(el.size, elem_align)
			return LayoutInfo{ align: elem_align, size: stride * t.count, stride: stride }
		}
		'struct' {
			if t.fields.len == 0 {
				return error('rasm: struct needs at least one field')
			}
			mut offset := 0
			mut max_align := 1
			for f in t.fields {
				fl := layout(f.typ, space) or { return err }
				mut fa := fl.align
				mut fs := fl.size
				if f.align > 0 {
					if f.align < fa || (f.align & (f.align - 1)) != 0 {
						return error('rasm: invalid @align(${f.align}) on `${f.name}`')
					}
					fa = f.align
				}
				if f.size > 0 {
					if f.size < fs {
						return error('rasm: @size(${f.size}) is smaller than `${f.name}`')
					}
					fs = f.size
				}
				max_align = if max_align > fa { max_align } else { fa }
				offset = round_up(offset, fa) + fs
			}
			mut sa := max_align
			if space == .uniform {
				sa = round_up(sa, 16)
			}
			return LayoutInfo{ align: sa, size: round_up(offset, sa), stride: round_up(offset, sa) }
		}
		else {}
	}
	return error('rasm: unknown layout type `${t.name}`')
}

// matrix_layout is a convenience for the three square matrix types.
pub fn matrix_layout(dim int, space AddressSpace) !LayoutInfo {
	return layout(LayoutType{ name: 'mat${dim}' }, space)
}

// from_rs converts a Tier-1 RsType into a LayoutType. RsType stores an array
// element as a string, so nested arrays are beyond the current frontend.
pub fn from_rs(t RsType, space AddressSpace) !LayoutInfo {
	if t.is_enum {
		return scalar_layout('i32', space)
	}
	if t.name == 'array' && t.elem != '' {
		if t.count < 0 {
			// Runtime-sized storage array: the bound resource supplies the
			// element count; only stride and alignment are statically known.
			el := layout(LayoutType{ name: t.elem }, space) or { return err }
			return LayoutInfo{ align: el.align, size: 0, stride: round_up(el.size, el.align) }
		}
		return layout(LayoutType{ name: 'array', elem: t.elem, count: t.count }, space)
	}
	return layout(LayoutType{ name: t.name, elem: t.elem }, space)
}
