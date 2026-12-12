import shader

fn sem_ok(src string, target shader.ShaderLang) string {
	return shader.compile_rasm(src, target) or { panic(err.msg()) }
}

fn sem_err(src string, target shader.ShaderLang) string {
	out := shader.compile_rasm(src, target) or { return err.msg() }
	panic('expected an error, got: ${out}')
}

const compute_base = 'var<workgroup> tile: array<f32, 16>\nvar<workgroup> counter: atomic<u32>\n@compute\n@workgroup_size(16, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n'

fn test_static_bounds_rejected() {
	base := 'let data: array<f32, 4>\n@vertex\nfn f(@builtin(vertex_index) gid: u32) -> @builtin(position) vec4<f32> {\n let v: f32 = data['
	for idx in ['4', '1.5'] {
		msg := sem_err('${base}${idx}]\n return vec4(v, 0.0, 0.0, 1.0)\n}\n', .wgsl)
		assert msg.contains('RS_BND_') || msg.contains('out of bounds'), 'idx ${idx}: ${msg}'
	}
}

fn test_dynamic_read_is_guarded_without_early_exit() {
	out := sem_ok('let data: array<f32, 4>\n@vertex\nfn f(@builtin(vertex_index) gid: u32) -> @builtin(position) vec4<f32> {\n let v: f32 = data[gid]\n return vec4(v, 0.0, 0.0, 1.0)\n}\n', .wgsl)
	assert out.contains('var v: f32 = 0.0;'), out
	assert out.contains('if u32(gid) < 4 { v = data[gid]; }'), out
	assert !out.contains('return;'), 'guard must not be an early exit'
}

fn test_compound_write_is_guarded() {
	src := '${compute_base} tile[gid.x] += 1.0\n}\n'
	out := sem_ok(src, .wgsl)
	assert out.contains('if u32(gid.x) < 16 {'), out
	assert out.contains('tile[gid.x] += 1.0;'), out
	assert !out.contains('return;'), 'guard must not introduce a return'
}

fn test_complex_dynamic_index_rejected() {
	src := '${compute_base} let v: f32 = tile[atomic_add(counter, 1)]\n}\n'
	msg := sem_err(src, .wgsl)
	assert msg.contains('RS_BND_COMPLEX'), msg
}

fn test_workgroup_size_validation() {
	msg := sem_err('@compute\n@workgroup_size(0, 1, 1)\nfn main() -> void {\n}\n', .wgsl)
	assert msg.contains('@workgroup_size'), msg
	msg2 := sem_err('@compute\n@workgroup_size(16, 16, 2)\nfn main() -> void {\n}\n', .wgsl)
	assert msg2.contains('portable limit'), msg2
}

fn test_compute_builtin_stage_validation() {
	msg := sem_err('@vertex\nfn v(@builtin(global_invocation_id) gid: vec3<u32>) -> @builtin(position) vec4<f32> {\n return vec4(0.0)\n}\n', .wgsl)
	assert msg.contains('RS_STAGE_BUILTIN'), msg
}

fn test_atomic_type_and_stage_validation() {
	msg := sem_err('${compute_base} atomic_add(tile, 1)\n}\n', .wgsl)
	assert msg.contains('RS_ATOM_TYPE'), msg
	msg2 := sem_err('struct A { x: f32 }\nlet c: atomic<u32>\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n atomic_add(c, 1)\n return vec4(0.0)\n}\n', .wgsl)
	assert msg2.contains('RS_ATOM_STAGE') || msg2.contains('undeclared'), msg2
}

fn test_barrier_stage_and_uniformity_validation() {
	msg := sem_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n workgroup_barrier()\n return vec4(0.0)\n}\n', .wgsl)
	assert msg.contains('RS_SYNC_STAGE'), msg
	msg2 := sem_err('${compute_base} if gid.x > 0.0 {\n workgroup_barrier()\n }\n}\n', .wgsl)
	assert msg2.contains('RS_UNIF_DIVERGENT'), msg2
	msg3 := sem_err('${compute_base} return;\n workgroup_barrier()\n}\n', .wgsl)
	assert msg3.contains('RS_UNIF_EARLY_EXIT'), msg3
	// Diagnostics point at the offending statement, not line 0.
	assert !msg3.contains('line 0'), msg3
	assert !msg2.contains('line 0'), msg2
}

fn test_workgroup_is_not_zero_initialized() {
	msg := sem_err('var<workgroup> tile: array<f32, 16> = 0.0\n@compute\n@workgroup_size(16, 1, 1)\nfn main() -> void {\n}\n', .wgsl)
	assert msg.contains('no initializer'), msg
}

fn test_matrix_scalar_constructor_expansion() {
	for n in [2, 3, 4] {
		src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat${n}<f32> = mat${n}<f32>(2.0)\n return vec4(in.x, 0.0, 0.0, 1.0)\n}\n'
		out := sem_ok(src, .wgsl)
		assert out.contains('mat${n}x${n}<f32>('), out
		assert out.contains('vec${n}<f32>('), 'column vectors for mat${n}: ${out}'
	}
}

fn test_matrix_transpose_validation() {
	src := 'struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let t: mat2<f32> = transpose(mat2<f32>(1.0))\n return vec4(in.x, 0.0, 0.0, 1.0)\n}\n'
	out := sem_ok(src, .wgsl)
	assert out.contains('transpose('), out
	msg := sem_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let t: f32 = transpose(in.x)\n return vec4(in.x, 0.0, 0.0, 1.0)\n}\n', .wgsl)
	assert msg.contains('RS_MAT_TYPE'), msg
}

fn test_bool_not_host_shareable() {
	msg := sem_err('struct A { flag: bool }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return vec4(0.0)\n}\n', .wgsl)
	assert msg.contains('RS_ABI_BOOL'), msg
}

fn test_slang_lowers_portable_atomics_and_barriers() {
	out := sem_ok('${compute_base} atomic_add(counter, 1)\n workgroup_barrier()\n}\n', .slang)
	assert out.contains('counter.add(1)'), out
	assert out.contains('GroupMemoryBarrierWithGroupSync()'), out
	assert out.contains('groupshared Atomic<uint> counter'), out
}

fn test_slang_lowers_explicit_matrix_components() {
	out := sem_ok('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(1.0, 3.0, 2.0, 4.0)\n return vec4(m[0][0], 0.0, 0.0, 1.0)\n}\n', .slang)
	assert out.contains('float2x2(float2(1.0, 3.0), float2(2.0, 4.0))'), out
}

fn test_runtime_storage_array_uses_array_length_guard() {
	src := '@group(0) @binding(0) var<storage, read_write> data: array<f32>\n@compute\n@workgroup_size(16, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n data[gid.x] = data[gid.x] + 1.0\n}\n'
	out := sem_ok(src, .wgsl)
	assert out.contains('var<storage, read_write> data: array<f32>;'), out
	assert out.contains('u32(gid.x) < arrayLength(&data)'), out
	slang_out := sem_ok(src, .slang)
	assert slang_out.contains('RWStructuredBuffer<float> data'), slang_out
	assert slang_out.contains('_rasm_len(data)'), slang_out
}

fn test_uniformity_propagates_through_bindings_and_loops() {
	msg := sem_err('${compute_base} let x: u32 = gid.x\n if x > 0 {\n workgroup_barrier()\n }\n}\n', .wgsl)
	assert msg.contains('RS_UNIF_DIVERGENT'), msg
	msg2 := sem_err('${compute_base} for i in gid.x .. gid.x + 1 {\n workgroup_barrier()\n }\n}\n', .wgsl)
	assert msg2.contains('RS_UNIF_DIVERGENT'), msg2
	out := sem_ok('${compute_base} let x: u32 = 1\n if x > 0 {\n workgroup_barrier()\n }\n}\n', .wgsl)
	assert out.contains('workgroupBarrier();'), out
}

fn test_exit_after_all_barriers_is_allowed() {
	out := sem_ok('${compute_base} workgroup_barrier()\n return\n}\n', .wgsl)
	assert out.contains('workgroupBarrier();') && out.contains('return;'), out
}

fn test_matrix_constructor_arity_rejected() {
	msg := sem_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let m: mat2<f32> = mat2<f32>(1.0, 2.0, 3.0)\n return vec4(in.x, 0.0, 0.0, 1.0)\n}\n', .wgsl)
	assert msg.contains('RS_MAT_ARGS'), msg
}

fn test_artifact_reports_capabilities_layout_and_workgroup() {
	src := '${compute_base} atomic_add(counter, 1)\n workgroup_barrier()\n}\n'
	_, art := shader.compile_rasm_artifact(src, .wgsl) or { panic(err.msg()) }
	assert art.schema_version == shader.artifact_schema_version
	assert art.required_capabilities.len == 0, 'portable atomics/barriers need no capability'
	assert art.workgroup_size[0] == 16 && art.workgroup_size[1] == 1 && art.workgroup_size[2] == 1
	assert art.layouts.len == 2
	for l in art.layouts {
		assert l.name == 'tile' || l.name == 'counter'
		assert l.align == 16 || l.align == 4
	}
}

fn test_texture_store_reports_capability() {
	src := '@group(0) @binding(0) let tex: texture_storage_2d<rgba8unorm, write>\n@compute\n@workgroup_size(1, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n texture_store(tex, vec2<i32>(0, 0), vec4<f32>(1.0, 0.0, 0.0, 1.0))\n}\n'
	_, art := shader.compile_rasm_artifact(src, .wgsl) or { panic(err.msg()) }
	assert art.required_capabilities.contains('texture_storage'), art.required_capabilities.str()
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('textureStore(tex, vec2<i32>(0, 0), vec4<f32>(1.0, 0.0, 0.0, 1.0));'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('tex.Store(int2(0, 0), float4(1.0, 0.0, 0.0, 1.0));'), slang
	assert slang.contains('RWTexture2D<float4> tex : register(u0'), slang
}

fn test_binding_uniqueness_is_per_group() {
	src := '@group(0) @binding(0) let tex: texture2d<f32>\n@group(1) @binding(0) let tex2: texture2d<f32>\n@group(0) @binding(1) let samp: sampler\nstruct A { uv: vec2<f32> }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return texture(tex, samp, in.uv)\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('@group(1) @binding(0) var tex2'), wgsl
	dup := '@group(0) @binding(0) let a: texture2d<f32>\n@group(0) @binding(0) let b: texture2d<f32>\n@group(0) @binding(1) let s: sampler\nstruct A { uv: vec2<f32> }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n return texture(a, s, in.uv)\n}\n'
	msg := sem_err(dup, .wgsl)
	assert msg.contains('duplicate resource binding'), msg
}

fn test_storage_arrays_use_structured_buffers_on_slang() {
	src := '@group(0) @binding(0) var<storage, read_write> dst: array<f32, 4>\n@group(0) @binding(1) var<storage, read> src: array<f32, 4>\n@compute\n@workgroup_size(1, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n dst[gid.x] = src[gid.x]\n}\n'
	slang := sem_ok(src, .slang)
	assert slang.contains('RWStructuredBuffer<float> dst : register(u0, space0)'), slang
	assert slang.contains('StructuredBuffer<float> src : register(t1, space0)'), slang
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('var<storage, read_write> dst: array<f32, 4>;'), wgsl
}

fn test_texture_store_type_checks() {
	msg := sem_err('@compute\n@workgroup_size(1, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n texture_store(0, vec2<i32>(0, 0), vec4<f32>(1.0, 0.0, 0.0, 1.0))\n}\n', .wgsl)
	assert msg.contains('RS_TEXTURE_TYPE'), msg
	msg2 := sem_err('@group(0) @binding(0) let tex: texture_storage_2d<rgba8unorm, write>\n@compute\n@workgroup_size(1, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n texture_store(tex, vec2<f32>(0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 1.0))\n}\n', .wgsl)
	assert msg2.contains('RS_TEXTURE_TYPE'), msg2
}

fn test_uniform_array_stride_must_be_wgsl_compatible() {
	msg := sem_err('@group(0) @binding(0) var<uniform> u: array<f32, 4>\n@vertex\nfn vs_main(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {\n return vec4<f32>(u[0], 0.0, 0.0, 1.0)\n}\n', .wgsl)
	assert msg.contains('RS_ABI_UNIFORM'), msg
	ok := sem_ok('@group(0) @binding(0) var<uniform> u: array<vec4, 4>\n@vertex\nfn vs_main(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {\n return u[0]\n}\n', .wgsl)
	assert ok.contains('var<uniform> u: array<vec4<f32>, 4>;'), ok
}

fn test_texture_sampling_is_fragment_only() {
	msg := sem_err('struct In { uv: vec2<f32> }\n@group(0) @binding(0) let tex: texture2d<f32>\n@group(0) @binding(1) let samp: sampler\n@vertex\nfn vs_main(in: In) -> @builtin(position) vec4<f32> {\n return texture(tex, samp, in.uv)\n}\n', .wgsl)
	assert msg.contains('fragment-only'), msg
}

fn test_runtime_array_of_structs_is_guarded() {
	src := 'struct P { x: f32 }\n@group(0) @binding(0) var<storage, read_write> data: array<P>\n@compute\n@workgroup_size(1, 1, 1)\nfn main(@builtin(global_invocation_id) gid: vec3<u32>) -> void {\n let p: P = data[gid.x]\n data[gid.x] = p\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('P()'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('P()'), slang
}

fn test_f16_preamble_uses_real_newlines() {
	out := sem_ok('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n let h: vec2<f16> = vec2<f16>(0.5, 0.25)\n return vec4<f32>(f32(h.x), f32(h.y), 0.0, 1.0)\n}\n', .wgsl)
	assert out.starts_with('enable f16;\n\n'), out
	assert !out.contains('\\n'), out
}

fn test_matrix_products_use_mul_on_slang() {
	src := 'struct P { m: mat4<f32> }\n@group(0) @binding(0) var<uniform> params: P\n@vertex\nfn vs_main(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {\n return params.m * vec4<f32>(f32(i), 0.0, 0.0, 1.0)\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('params.m * vec4<f32>'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('mul(params.m, float4'), slang
	scale := 'struct P { m: mat4<f32> }\n@group(0) @binding(0) var<uniform> params: P\n@vertex\nfn vs_main(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {\n return params.m * 2.0\n}\n'
	slang_scale := sem_ok(scale, .slang)
	assert slang_scale.contains('params.m * 2.0'), slang_scale
}

fn test_matrix_product_operand_order_is_preserved() {
	src := 'struct P { m: mat4<f32> }\n@group(0) @binding(0) var<uniform> params: P\n@vertex\nfn vs_main(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {\n let v: vec4<f32> = vec4<f32>(f32(i), 0.0, 0.0, 1.0)\n let a: vec4<f32> = v * params.m\n let b: vec4<f32> = params.m * v\n return a + b\n}\n'
	slang := sem_ok(src, .slang)
	assert slang.contains('mul(v, params.m)'), slang
	assert slang.contains('mul(params.m, v)'), slang
}

fn test_cas_result_struct_is_inferred_only() {
	src := '${compute_base} let r = atomic_compare_exchange(counter, u32(0), u32(1))\n let old: u32 = r.old_value\n let ok: bool = r.exchanged\n if ok { atomic_add(counter, old) }\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('let r = atomicCompareExchangeWeak(&counter, u32(0), u32(1))'), wgsl
	assert wgsl.contains('r.old_value') && wgsl.contains('r.exchanged'), wgsl
	msg := sem_err(src, .slang)
	assert msg.contains('RS_CAS_RESULT'), msg
	decl := '${compute_base} let r: atomic_cas_result<u32> = atomic_compare_exchange(counter, u32(0), u32(1))\n}\n'
	assert sem_err(decl, .wgsl).contains('RS_CAS_RESULT')
}

fn test_integer_vector_constructor_keeps_element_type() {
	src := '${compute_base} let a: vec2<i32> = vec2<i32>(0, 0)\n let b: vec2<u32> = vec2<u32>(1, 1)\n tile[0] = f32(a.x) + f32(b.x)\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('vec2<i32>(0, 0)'), wgsl
	assert wgsl.contains('vec2<u32>(1, 1)'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('int2(0, 0)'), slang
	assert slang.contains('uint2(1, 1)'), slang
}

fn test_artifact_reports_atomic_order_strong_capability() {
	src := '${compute_base} atomic_fence()\n}\n'
	_, art := shader.compile_rasm_artifact(src, .slang) or { panic(err.msg()) }
	assert 'atomic_order_strong' in art.required_capabilities, 'atomic_fence should require atomic_order_strong: ${art.required_capabilities}'
}

fn test_explicit_relaxed_order_is_the_portable_default() {
	src := '${compute_base} atomic_add(counter, 1, relaxed)\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('atomicAdd(&counter, 1);'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('counter.add(1, MemoryOrder::Relaxed);'), slang
}

fn test_strong_orders_lower_on_slang() {
	orders := {
		'acquire': 'MemoryOrder::Acquire'
		'release': 'MemoryOrder::Release'
		'acq_rel': 'MemoryOrder::AcquireRelease'
		'seq_cst': 'MemoryOrder::SeqCst'
	}
	for order, expected in orders {
		out := sem_ok('${compute_base} atomic_add(counter, 1, ${order})\n}\n', .slang)
		assert out.contains('counter.add(1, ${expected});'), '${order}: ${out}'
	}
}

fn test_strong_order_is_rejected_on_wgsl_not_weakened() {
	msg := sem_err('${compute_base} atomic_add(counter, 1, acquire)\n}\n', .wgsl)
	assert msg.contains('RS_ATOM_ORDER'), msg
}

fn test_order_must_match_the_operation() {
	msg := sem_err('${compute_base} atomic_store(counter, 1, acquire)\n}\n', .wgsl)
	assert msg.contains('RS_ATOM_ORDER'), msg
	msg2 := sem_err('${compute_base} atomic_load(counter, release)\n}\n', .wgsl)
	assert msg2.contains('RS_ATOM_ORDER'), msg2
}

fn test_atomic_fence_lowers_on_slang_and_is_rejected_on_wgsl() {
	out := sem_ok('${compute_base} atomic_fence(seq_cst)\n}\n', .slang)
	assert out.contains('AllMemoryBarrier();'), out
	msg := sem_err('${compute_base} atomic_fence()\n}\n', .wgsl)
	assert msg.contains('RS_ATOM_ORDER'), msg
}

fn test_explicit_relaxed_order_needs_no_capability() {
	src := '${compute_base} atomic_add(counter, 1, relaxed)\n}\n'
	_, art := shader.compile_rasm_artifact(src, .slang) or { panic(err.msg()) }
	assert 'atomic_order_strong' !in art.required_capabilities, art.required_capabilities.str()
	src2 := '${compute_base} atomic_add(counter, 1, acquire)\n}\n'
	_, art2 := shader.compile_rasm_artifact(src2, .slang) or { panic(err.msg()) }
	assert 'atomic_order_strong' in art2.required_capabilities, art2.required_capabilities.str()
}

fn test_subgroup_ops_lower_per_target() {
	src := '${compute_base} let s: u32 = subgroup_add(gid.x)\n let lane: u32 = subgroup_invocation_id()\n let n: u32 = subgroup_size()\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.starts_with('enable subgroups;'), wgsl
	assert wgsl.contains('subgroupAdd(gid.x)'), wgsl
	assert wgsl.contains('subgroupInvocationId'), wgsl
	assert wgsl.contains('subgroupSize'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('WaveActiveSum(gid.x)'), slang
	assert slang.contains('WaveGetLaneIndex()'), slang
	assert slang.contains('WaveGetLaneCount()'), slang
}

fn test_subgroup_barrier_target_limits() {
	wgsl := sem_ok('${compute_base} subgroup_barrier()\n}\n', .wgsl)
	assert wgsl.contains('subgroupBarrier();'), wgsl
	msg := sem_err('${compute_base} subgroup_barrier()\n}\n', .slang)
	assert msg.contains('RS_SUBGROUP_TARGET'), msg
}

fn test_subgroup_arity() {
	msg := sem_err('${compute_base} let x: u32 = subgroup_invocation_id(1)\n}\n', .wgsl)
	assert msg.contains('RS_SUBGROUP_ARGS'), msg
	msg2 := sem_err('${compute_base} let x: u32 = subgroup_add()\n}\n', .wgsl)
	assert msg2.contains('RS_SUBGROUP_ARGS'), msg2
}

fn test_texture_barrier_lowers_per_target() {
	src := '${compute_base} texture_barrier()\n}\n'
	wgsl := sem_ok(src, .wgsl)
	assert wgsl.contains('textureBarrier();'), wgsl
	slang := sem_ok(src, .slang)
	assert slang.contains('DeviceMemoryBarrier();'), slang
	_, art := shader.compile_rasm_artifact(src, .wgsl) or { panic(err.msg()) }
	assert 'texture_barrier' in art.required_capabilities, art.required_capabilities.str()
}

fn test_texture_barrier_stage_and_args() {
	msg := sem_err('struct A { x: f32 }\n@fragment\nfn f(in: A) -> @location(0) vec4<f32> {\n texture_barrier()\n return vec4(in.x, 0.0, 0.0, 1.0)\n}\n', .wgsl)
	assert msg.contains('RS_SYNC_STAGE'), msg
	msg2 := sem_err('${compute_base} texture_barrier(1)\n}\n', .wgsl)
	assert msg2.contains('RS_SYNC_ARGS'), msg2
}
