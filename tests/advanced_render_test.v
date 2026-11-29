import rasmara.maths
import rasmara.mesh
import rasmara.render

fn f32_near(a f32, b f32, tol f32) bool {
	mut d := a - b
	if d < 0 {
		d = -d
	}
	return d <= tol
}

fn test_bindless_allocate_lookup_free_stale() {
	mut heap := render.new_bindless_heap(4) or { panic(err.msg()) }
	assert heap.capacity() == 4
	assert heap.len() == 0
	assert heap.available() == 4

	h1 := heap.register_buffer(100) or { panic(err.msg()) }
	h2 := heap.register_texture(200) or { panic(err.msg()) }
	h3 := heap.register_sampler(300) or { panic(err.msg()) }
	assert render.is_valid_bindless(h1)
	assert h1 != h2 && h2 != h3
	assert heap.len() == 3
	assert render.bindless_slot(h1) == 0
	assert render.bindless_generation(h1) == 1

	d1 := heap.lookup(h1) or { panic('live handle must resolve') }
	assert d1.kind == .buffer
	assert d1.resource_id == 100
	v1 := heap.get_buffer(h1) or { 0 }
	v2 := heap.get_texture(h2) or { 0 }
	v3 := heap.get_sampler(h3) or { 0 }
	assert v1 == 100
	assert v2 == 200
	assert v3 == 300
	// kind mismatch must not resolve
	assert heap.get_buffer(h2) == none

	assert heap.free_handle(h1)
	assert heap.free_handle(h1) == false
	assert heap.lookup(h1) == none
	assert heap.is_alive(h1) == false
	assert heap.len() == 2

	// slot 0 is reused with a new generation: the old handle stays stale
	h4 := heap.register_buffer(400) or { panic(err.msg()) }
	assert render.bindless_slot(h4) == 0
	assert h4 != h1
	assert heap.get_buffer(h1) == none
	v4 := heap.get_buffer(h4) or { 0 }
	assert v4 == 400
}

fn test_bindless_capacity_and_descriptor_table() {
	mut heap := render.new_bindless_heap(2) or { panic(err.msg()) }
	h1 := heap.register_texture(11) or { panic(err.msg()) }
	h2 := heap.register_buffer(22) or { panic(err.msg()) }

	mut full := false
	heap.register_sampler(33) or { full = true }
	assert full
	assert heap.len() == 2
	assert heap.available() == 0

	table := heap.descriptor_table()
	assert table.len == 2
	assert table[0].slot == render.bindless_slot(h1)
	assert table[0].handle == h1
	assert table[1].handle == h2
	at := heap.descriptor_at(render.bindless_slot(h2)) or { panic('slot must be live') }
	assert at.resource_id == 22
	assert heap.descriptor_at(99) == none

	assert heap.free_handle(h1)
	assert heap.descriptor_at(render.bindless_slot(h1)) == none
	assert heap.descriptor_table().len == 1
	h3 := heap.register_sampler(44) or { panic(err.msg()) }
	assert heap.descriptor_table().len == 2
	v5 := heap.get_sampler(h3) or { 0 }
	assert v5 == 44
}

fn test_bindless_rejects_invalid_capacity() {
	mut bad := false
	render.new_bindless_heap(0) or { bad = true }
	assert bad
	bad = false
	render.new_bindless_heap(-1) or { bad = true }
	assert bad

	mut heap := render.new_bindless_heap_default()
	assert heap.capacity() == render.default_bindless_capacity
	h := heap.allocate(.texture, 55) or { panic(err.msg()) }
	v := heap.get_texture(h) or { 0 }
	assert v == 55
	bad = false
	heap.allocate(.unknown, 0) or { bad = true }
	assert bad
}

fn test_raytracing_capability_and_descriptors() {
	caps := [
		render.raytracing_capability(.sokol),
		render.raytracing_capability(.wgpu),
		render.raytracing_capability(.vulkan),
	]
	for cap in caps {
		assert cap.gpu_supported == false
		assert cap.cpu_bvh_supported == true
		assert cap.reason.len > 0
	}

	mut rejected := false
	render.require_raytracing(.vulkan) or {
		rejected = err.msg().contains('GPU ray tracing unsupported')
	}
	assert rejected

	blas := render.make_bottom_level_desc(12, 24)
	render.validate_acceleration_structure_desc(blas) or { panic(err.msg()) }
	tlas := render.make_top_level_desc(2)
	render.validate_acceleration_structure_desc(tlas) or { panic(err.msg()) }

	mut bad_blas := blas
	bad_blas.triangle_count = 0
	mut got_error := false
	render.validate_acceleration_structure_desc(bad_blas) or { got_error = true }
	assert got_error

	dispatch := render.make_ray_dispatch(64, 4, 1, 1)
	render.validate_ray_dispatch(dispatch) or { panic(err.msg()) }
	assert dispatch.ray_count == 64
	mut bad_dispatch := dispatch
	bad_dispatch.group_x = 0
	got_error = false
	render.validate_ray_dispatch(bad_dispatch) or { got_error = true }
	assert got_error
}

fn test_ray_aabb_and_triangle() {
	box := render.Aabb{
		min: maths.Vec3{-1, -1, 4}
		max: maths.Vec3{3, 3, 6}
	}
	assert render.ray_aabb(maths.Vec3{0, 0, 0}, maths.Vec3{0, 0, 1}, box, 0.0, 20.0)
	assert !render.ray_aabb(maths.Vec3{0, 0, 0}, maths.Vec3{0, 0, -1}, box, 0.0, 20.0)
	assert !render.ray_aabb(maths.Vec3{10, 0, 0}, maths.Vec3{0, 0, 1}, box, 0.0, 20.0)
	assert render.ray_aabb(maths.Vec3{0, 0, 0}, maths.Vec3{0, 1, 0}, box, 0.0, 1.0) == false

	tri := render.Triangle{
		a:            maths.Vec3{0, 0, 5}
		b:            maths.Vec3{2, 0, 5}
		c:            maths.Vec3{0, 2, 5}
		primitive_id: 7
	}
	bounds := render.triangle_bounds(tri)
	assert f32_near(bounds.min.x, 0, 0.001)
	assert f32_near(bounds.max.y, 2, 0.001)
	t := render.ray_triangle(maths.Vec3{0.25, 0.25, 0}, maths.Vec3{0, 0, 1}, tri, 0.0, 20.0) or {
		panic('triangle should be hit')
	}
	assert f32_near(t, 5.0, 0.001)
	assert render.ray_triangle(maths.Vec3{0.25, 0.25, 0}, maths.Vec3{0, 0, -1}, tri, 0.0, 20.0) == none
	assert render.ray_triangle(maths.Vec3{5, 5, 0}, maths.Vec3{0, 0, 1}, tri, 0.0, 20.0) == none
}

fn test_bvh_from_mesh_and_closest_hit() {
	m := mesh.gen_mesh_cube(maths.Vec3{2, 2, 2})
	bvh := render.build_bvh_from_mesh(&m, 2) or { panic(err.msg()) }
	assert bvh.root == 0
	assert bvh.nodes.len > 1
	assert bvh.triangles.len == 12

	mut leaf_tris := 0
	for node in bvh.nodes {
		if node.left < 0 {
			leaf_tris += node.triangle_count
		}
	}
	assert leaf_tris == 12

	hit := bvh.intersect_ray(maths.Vec3{0, 0, 8}, maths.Vec3{0, 0, -1}, 0.0, 20.0) or {
		panic('cube must be hit')
	}
	assert f32_near(hit.distance, 7.0, 0.01)
	other := bvh.closest_hit(maths.Vec3{0, 0, -8}, maths.Vec3{0, 0, 1}, 0.0, 20.0) or {
		panic('cube must be hit from behind')
	}
	assert f32_near(other.distance, 7.0, 0.01)
	assert bvh.intersect_ray(maths.Vec3{10, 0, 0}, maths.Vec3{0, 0, -1}, 0.0, 20.0) == none

	empty := render.build_bvh([]render.Triangle{}, 4)
	assert empty.root == -1
	assert empty.intersect_ray(maths.Vec3{}, maths.Vec3{0, 0, 1}, 0.0, 1.0) == none

	desc := render.build_acceleration_structure_desc_from_bvh(&bvh)
	render.validate_acceleration_structure_desc(desc) or { panic(err.msg()) }
	assert desc.triangle_count == 12
}

fn test_bvh_closest_triangle_wins() {
	near := render.Triangle{
		a:            maths.Vec3{-1, -1, 2}
		b:            maths.Vec3{1, -1, 2}
		c:            maths.Vec3{0, 1, 2}
		primitive_id: 11
	}
	far := render.Triangle{
		a:            maths.Vec3{-1, -1, 6}
		b:            maths.Vec3{1, -1, 6}
		c:            maths.Vec3{0, 1, 6}
		primitive_id: 22
	}
	bvh := render.build_bvh([near, far], 1)
	hit := bvh.intersect_ray(maths.Vec3{0, 0, 0}, maths.Vec3{0, 0, 1}, 0.0, 20.0) or {
		panic('ray must hit both triangles')
	}
	assert hit.primitive_id == 11
	assert f32_near(hit.distance, 2.0, 0.001)
}

fn test_meshlet_builder_bounds_and_coverage() {
	m := mesh.gen_mesh_cube(maths.Vec3{2, 2, 2})
	cfg := render.default_meshlet_config()
	meshlets := render.build_meshlets(&m, cfg) or { panic(err.msg()) }
	// A cube has 24 unique vertices and 12 triangles, so it fits one meshlet.
	assert meshlets.len == 1
	assert render.meshlet_triangle_count(meshlets[0]) == 12
	assert meshlets[0].vertices.len == 24

	mut seen_triangles := 0
	for ml in meshlets {
		render.validate_meshlet(ml, cfg) or { panic(err.msg()) }
		assert ml.vertices.len <= cfg.max_vertices
		assert render.meshlet_triangle_count(ml) <= cfg.max_triangles
		assert render.meshlet_vertex_count(ml) == ml.vertices.len
		assert ml.indices.len % 3 == 0
		for t in 0 .. render.meshlet_triangle_count(ml) {
			for k in 0 .. 3 {
				local := ml.indices[t * 3 + k]
				assert int(local) < ml.vertices.len
				global := ml.vertices[local]
				assert global == m.indices[seen_triangles * 3 + k]
			}
			seen_triangles++
		}
	}
	assert seen_triangles == 12
}

fn test_meshlet_builder_splits_large_mesh() {
	mut big := mesh.Mesh{}
	for t in 0 .. 10 {
		base := u32(t * 3)
		big.vertices << maths.Vec3{f32(t), 0, 0}
		big.vertices << maths.Vec3{0, f32(t), 0}
		big.vertices << maths.Vec3{0, 0, f32(t)}
		big.indices << base
		big.indices << base + 1
		big.indices << base + 2
	}
	cfg := render.MeshletConfig{ max_vertices: 9, max_triangles: 2 }
	meshlets := render.build_meshlets(&big, cfg) or { panic(err.msg()) }
	assert meshlets.len == 5
	mut total := 0
	for ml in meshlets {
		render.validate_meshlet(ml, cfg) or { panic(err.msg()) }
		assert render.meshlet_triangle_count(ml) <= 2
		assert ml.vertices.len <= 9
		total += render.meshlet_triangle_count(ml)
	}
	assert total == 10
}

fn test_meshlet_builder_small_limits() {
	m := mesh.gen_mesh_cube(maths.Vec3{1, 1, 1})
	cfg := render.MeshletConfig{ max_vertices: 3, max_triangles: 1 }
	meshlets := render.build_meshlets(&m, cfg) or { panic(err.msg()) }
	assert meshlets.len == 12
	for ml in meshlets {
		render.validate_meshlet(ml, cfg) or { panic(err.msg()) }
		assert ml.vertices.len == 3
		assert render.meshlet_triangle_count(ml) == 1
	}
	raw := render.meshlets_from_arrays(m.vertices, m.indices, cfg) or { panic(err.msg()) }
	assert raw.len == 12
}

fn test_meshlet_builder_rejects_bad_input() {
	m := mesh.gen_mesh_cube(maths.Vec3{1, 1, 1})
	bad_cfg := render.MeshletConfig{ max_vertices: 2, max_triangles: 1 }
	mut got_error := false
	render.build_meshlets(&m, bad_cfg) or { got_error = true }
	assert got_error

	bad_cfg2 := render.MeshletConfig{ max_vertices: 8, max_triangles: 0 }
	got_error = false
	render.build_meshlets(&m, bad_cfg2) or { got_error = true }
	assert got_error

	got_error = false
	render.build_meshlets_from_indices(4, [u32(0), 1, 99], render.default_meshlet_config()) or {
		got_error = true
	}
	assert got_error

	got_error = false
	render.build_meshlets_from_indices(4, [u32(0), 1], render.default_meshlet_config()) or {
		got_error = true
	}
	assert got_error
}

fn test_mesh_shader_capability_and_dispatch() {
	caps := [
		render.mesh_shader_capability(.sokol),
		render.mesh_shader_capability(.wgpu),
		render.mesh_shader_capability(.vulkan),
	]
	for cap in caps {
		assert cap.gpu_supported == false
		assert cap.task_supported == false
		assert cap.mesh_supported == false
		assert cap.cpu_meshlet_builder == true
		assert cap.reason.len > 0
	}

	mut rejected := false
	render.require_mesh_shaders(.vulkan) or {
		rejected = err.msg().contains('mesh shaders unsupported')
	}
	assert rejected

	task := render.make_task_dispatch(10, 4) or { panic(err.msg()) }
	render.validate_task_dispatch(task) or { panic(err.msg()) }
	assert task.workgroups_x == 3
	assert task.meshlet_count == 10

	md := render.make_mesh_dispatch(9, 128) or { panic(err.msg()) }
	render.validate_mesh_dispatch(md) or { panic(err.msg()) }
	assert md.workgroups_x == 1

	mut got_error := false
	render.make_task_dispatch(4, 2048) or { got_error = true }
	assert got_error

	got_error = false
	render.make_mesh_dispatch(0, 32) or { got_error = true }
	assert got_error

	mut bad := task
	bad.local_size_y = 0
	got_error = false
	render.validate_task_dispatch(bad) or { got_error = true }
	assert got_error
}
