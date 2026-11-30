import shader

fn expect(cond bool, msg string) {
	if !cond {
		panic(msg)
	}
}

fn test_scalar_layout() {
	for name in ['f32', 'i32', 'u32'] {
		l := shader.layout(shader.LayoutType{ name: name }, .storage) or { panic(err) }
		expect(l.align == 4 && l.size == 4 && l.stride == 4, 'scalar ${name}')
	}
}

fn test_vector_layout() {
	l2 := shader.layout(shader.LayoutType{ name: 'vec2' }, .storage) or { panic(err) }
	l3 := shader.layout(shader.LayoutType{ name: 'vec3' }, .storage) or { panic(err) }
	l4 := shader.layout(shader.LayoutType{ name: 'vec4' }, .storage) or { panic(err) }
	expect(l2.align == 8 && l2.size == 8, 'vec2 align/size')
	expect(l3.align == 16 && l3.size == 12 && l3.stride == 16, 'vec3 padded stride')
	expect(l4.align == 16 && l4.size == 16, 'vec4 align/size')
}

fn test_matrix_layout_matches_wgsl() {
	l2 := shader.matrix_layout(2, .storage) or { panic(err) }
	l3 := shader.matrix_layout(3, .storage) or { panic(err) }
	l4 := shader.matrix_layout(4, .storage) or { panic(err) }
	expect(l2.align == 8 && l2.stride == 8 && l2.size == 16, 'mat2 8/8/16')
	expect(l3.align == 16 && l3.stride == 16 && l3.size == 48, 'mat3 16/16/48')
	expect(l4.align == 16 && l4.stride == 16 && l4.size == 64, 'mat4 16/16/64')
	u := shader.matrix_layout(4, .uniform) or { panic(err) }
	expect(u.size == 64 && u.stride == 16, 'mat4 uniform')
}

fn test_array_stride_storage_and_uniform() {
	a := shader.layout(shader.LayoutType{ name: 'array', elem: 'f32', count: 8 }, .storage) or {
		panic(err)
	}
	expect(a.align == 4 && a.stride == 4 && a.size == 32, 'storage array<f32,8>')
	au := shader.layout(shader.LayoutType{ name: 'array', elem: 'f32', count: 8 }, .uniform) or {
		panic(err)
	}
	expect(au.align == 16 && au.stride == 16 && au.size == 128, 'uniform array<f32,8>')
	av := shader.layout(shader.LayoutType{ name: 'array', elem: 'vec3', count: 4 }, .storage) or {
		panic(err)
	}
	expect(av.stride == 16 && av.size == 64, 'array<vec3,4>')
}

fn test_struct_offsets_and_explicit_attrs() {
	fields := [
		shader.LayoutField{ name: 'a', typ: shader.LayoutType{ name: 'f32' } },
		shader.LayoutField{ name: 'b', typ: shader.LayoutType{ name: 'vec3' } },
		shader.LayoutField{ name: 'c', typ: shader.LayoutType{ name: 'f32' } },
	]
	s := shader.layout(shader.LayoutType{ name: 'struct', fields: fields }, .storage) or {
		panic(err)
	}
	expect(s.align == 16 && s.size == 32, 'struct f32/vec3/f32 = align16 size32')

	aligned := [
		shader.LayoutField{ name: 'a', typ: shader.LayoutType{ name: 'f32' } },
		shader.LayoutField{
			name:  'b'
			typ:   shader.LayoutType{ name: 'f32' }
			align: 16
			size:  32
		},
	]
	sa := shader.layout(shader.LayoutType{ name: 'struct', fields: aligned }, .storage) or {
		panic(err)
	}
	expect(sa.align == 16 && sa.size == 48, 'explicit @align/@size')
}

fn test_bool_is_not_host_shareable() {
	b := shader.layout(shader.LayoutType{ name: 'bool' }, .function_) or { panic(err) }
	expect(b.size == 4, 'logical bool in function space')
	if _ := shader.layout(shader.LayoutType{ name: 'bool' }, .storage) {
		panic('bool must be rejected in storage')
	} else {
		expect(err.msg().contains('not host-shareable'), 'bool diagnostic')
	}
}

fn test_invalid_layouts_rejected() {
	if _ := shader.layout(shader.LayoutType{ name: 'array', elem: 'f32', count: 0 }, .storage) {
		panic('zero-length array must be rejected')
	}
	if _ := shader.layout(shader.LayoutType{ name: 'mat5' }, .storage) {
		panic('mat5 must be rejected')
	}
	if _ := shader.layout(shader.LayoutType{ name: 'f64' }, .storage) {
		panic('f64 needs a capability')
	}
}
