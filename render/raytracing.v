// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render raytracing: acceleration-structure and ray-dispatch
// descriptors, capability queries, and a real CPU-side BVH over mesh
// triangles. The descriptors are data only: no backend in this tree wires a
// GPU ray-tracing pipeline, so capability queries report gpu_supported = false
// and require_raytracing() returns a clear error. The BVH, ray-AABB and
// ray-triangle tests are fully implemented and runnable on the CPU.
module render

import rasmara.backend
import rasmara.maths
import rasmara.mesh

const rt_far_limit = 1.0e30
const rt_epsilon = 1.0e-6
const rt_stack_capacity = 128
const rt_default_leaf_size = 4

// AccelerationStructureKind selects a bottom-level (geometry) or top-level
// (instances) acceleration structure.
pub enum AccelerationStructureKind {
	bottom_level
	top_level
}

// AccelerationStructureDesc describes a GPU acceleration structure build. It
// is a descriptor for a future backend, not a built GPU object.
pub struct AccelerationStructureDesc {
pub mut:
	kind           AccelerationStructureKind = .bottom_level
	triangle_count u32
	vertex_count   u32
	instance_count u32
	index_offset   u64
	vertex_offset  u64
	allow_update   bool
}

// RayDispatchDesc describes a ray tracing dispatch: group dimensions and the
// number of rays and shader groups involved. No GPU command is issued here.
pub struct RayDispatchDesc {
pub mut:
	ray_count   u32
	group_x     u32 = 1
	group_y     u32 = 1
	group_z     u32 = 1
	hit_groups  u32 = 1
	miss_groups u32 = 1
	accel_id    u64
}

// RaytracingBackend names the backend whose capabilities are being queried.
pub enum RaytracingBackend {
	sokol
	wgpu
	vulkan
	metal
	dx12
}

// RaytracingCapability reports what is actually available for a backend.
// gpu_supported is false until a backend wires ray tracing; cpu_bvh_supported
// is always true because the BVH builder is pure V.
pub struct RaytracingCapability {
pub:
	backend           RaytracingBackend
	gpu_supported     bool
	cpu_bvh_supported bool = true
	reason            string
}

// Aabb is an axis-aligned bounding box used by the CPU BVH.
pub struct Aabb {
pub mut:
	min maths.Vec3
	max maths.Vec3
}

// Triangle is a CPU-side indexed triangle. primitive_id is carried through
// ray hits so callers can map a hit back to their own geometry.
pub struct Triangle {
pub mut:
	a            maths.Vec3
	b            maths.Vec3
	c            maths.Vec3
	primitive_id u32
}

// BvhNode is one node of a CPU BVH. Leaves have left < 0 and store a range in
// Bvh.order; internal nodes have triangle_count == 0 and two children.
pub struct BvhNode {
pub mut:
	bounds         Aabb
	left           int = -1
	right          int = -1
	first_triangle int
	triangle_count int
}

// RayHit is the closest hit returned by Bvh.intersect_ray.
pub struct RayHit {
pub:
	distance     f32
	primitive_id u32
}

// Bvh is a CPU bounding-volume hierarchy built from triangles. order stores
// triangle indices in leaf order; nodes[0] is the root when triangles exist.
pub struct Bvh {
pub mut:
	nodes     []BvhNode
	triangles []Triangle
	order     []u32
	root      int = -1
}

fn absf(x f32) f32 {
	return if x < 0 { -x } else { x }
}

// make_bottom_level_desc builds a bottom-level build descriptor for a mesh.
pub fn make_bottom_level_desc(triangle_count u32, vertex_count u32) AccelerationStructureDesc {
	return AccelerationStructureDesc{
		kind:           .bottom_level
		triangle_count: triangle_count
		vertex_count:   vertex_count
	}
}

// make_top_level_desc builds a top-level (instance) build descriptor.
pub fn make_top_level_desc(instance_count u32) AccelerationStructureDesc {
	return AccelerationStructureDesc{
		kind:           .top_level
		instance_count: instance_count
	}
}

// validate_acceleration_structure_desc rejects impossible build descriptors.
pub fn validate_acceleration_structure_desc(desc AccelerationStructureDesc) ! {
	if desc.kind == .bottom_level {
		if desc.triangle_count == 0 {
			return error('bottom-level acceleration structure needs at least one triangle')
		}
		if desc.vertex_count < 3 {
			return error('bottom-level acceleration structure needs at least three vertices')
		}
		return
	}
	if desc.instance_count == 0 {
		return error('top-level acceleration structure needs at least one instance')
	}
}

// make_ray_dispatch builds a dispatch descriptor for `ray_count` rays split
// into the given ray-generation group dimensions.
pub fn make_ray_dispatch(ray_count u32, group_x u32, group_y u32, group_z u32) RayDispatchDesc {
	return RayDispatchDesc{
		ray_count: ray_count
		group_x:   group_x
		group_y:   group_y
		group_z:   group_z
	}
}

// validate_ray_dispatch rejects dispatches with no rays, no groups, or a
// nonsensical shader-group count. It does not issue any GPU command.
pub fn validate_ray_dispatch(desc RayDispatchDesc) ! {
	if desc.ray_count == 0 {
		return error('ray dispatch needs at least one ray')
	}
	if desc.group_x == 0 || desc.group_y == 0 || desc.group_z == 0 {
		return error('ray dispatch group dimensions must all be non-zero')
	}
	if desc.hit_groups == 0 {
		return error('ray dispatch needs at least one hit group')
	}
}

fn sokol_rt_reason() string {
	return 'sokol has no ray tracing command API (P1 forward renderer only); CPU BVH builders remain available'
}

fn wgpu_rt_reason() string {
	$if wgpu_native ? {
		return 'wgpu-native is linked for device creation only; this tree exposes no ray tracing pipeline or acceleration-structure commands'
	} $else {
		return 'wgpu backend is not linked (build with -d wgpu_native), and even linked builds expose no ray tracing commands in this tree'
	}
}

fn vulkan_rt_reason() string {
	$if vulkan_native ? {
		return 'native Vulkan is linked for device creation only; ray tracing extensions are not enabled or wired in this tree'
	} $else {
		return 'Vulkan backend is not linked (build with -d vulkan_native), and ray tracing extensions are not wired in this tree'
	}
}

// raytracing_capability queries honest support for a backend kind. A false
// gpu_supported is authoritative: callers must not build GPU ray pipelines or
// dispatch rays based on a descriptor alone.
pub fn raytracing_capability(kind backend.BackendKind) RaytracingCapability {
	return match kind {
		.wgpu {
			RaytracingCapability{ backend: .wgpu, gpu_supported: false, reason: wgpu_rt_reason() }
		}
		.vulkan {
			RaytracingCapability{ backend: .vulkan, gpu_supported: false, reason: vulkan_rt_reason() }
		}
		.metal {
			RaytracingCapability{
				backend:       .metal
				gpu_supported: false
				reason:        'Metal ray tracing is not implemented in this tree; CPU BVH builders remain available'
			}
		}
		.dx12 {
			RaytracingCapability{
				backend:       .dx12
				gpu_supported: false
				reason:        'DX12 ray tracing is not implemented in this tree; CPU BVH builders remain available'
			}
		}
		else {
			RaytracingCapability{ backend: .sokol, gpu_supported: false, reason: sokol_rt_reason() }
		}
	}
}

// require_raytracing returns an error with the exact reason when the backend
// cannot dispatch GPU rays. Use the CPU BVH API when this fails.
pub fn require_raytracing(kind backend.BackendKind) ! {
	cap := raytracing_capability(kind)
	if !cap.gpu_supported {
		return error('GPU ray tracing unsupported on ${cap.backend}: ${cap.reason}')
	}
}

// empty_aabb returns a box that any point will expand into a finite box.
pub fn empty_aabb() Aabb {
	return Aabb{
		min: maths.Vec3{f32(rt_far_limit), f32(rt_far_limit), f32(rt_far_limit)}
		max: maths.Vec3{-f32(rt_far_limit), -f32(rt_far_limit), -f32(rt_far_limit)}
	}
}

// expand grows a box to include a point.
pub fn (mut b Aabb) expand(p maths.Vec3) {
	if p.x < b.min.x {
		b.min.x = p.x
	}
	if p.y < b.min.y {
		b.min.y = p.y
	}
	if p.z < b.min.z {
		b.min.z = p.z
	}
	if p.x > b.max.x {
		b.max.x = p.x
	}
	if p.y > b.max.y {
		b.max.y = p.y
	}
	if p.z > b.max.z {
		b.max.z = p.z
	}
}

fn axis_value(v maths.Vec3, axis int) f32 {
	return if axis == 0 {
		v.x
	} else if axis == 1 {
		v.y
	} else {
		v.z
	}
}

// largest_axis returns the index (0=x, 1=y, 2=z) of the box's widest extent.
pub fn (b Aabb) largest_axis() int {
	dx := b.max.x - b.min.x
	dy := b.max.y - b.min.y
	dz := b.max.z - b.min.z
	if dy > dx {
		return if dz > dy { 2 } else { 1 }
	}
	return if dz > dx { 2 } else { 0 }
}

fn triangle_centroid(t Triangle) maths.Vec3 {
	return maths.Vec3{(t.a.x + t.b.x + t.c.x) / 3.0, (t.a.y + t.b.y + t.c.y) / 3.0, (t.a.z + t.b.z + t.c.z) / 3.0}
}

// triangle_bounds returns the tight AABB of a triangle.
pub fn triangle_bounds(t Triangle) Aabb {
	mut b := empty_aabb()
	b.expand(t.a)
	b.expand(t.b)
	b.expand(t.c)
	return b
}

struct Slab {
mut:
	t_near f32
	t_far  f32
}

fn slab_axis(o f32, d f32, lo f32, hi f32, mut slab Slab) bool {
	if absf(d) < f32(rt_epsilon) {
		// Ray parallel to the slab: it intersects only if the origin is inside.
		return o >= lo - f32(rt_epsilon) && o <= hi + f32(rt_epsilon)
	}
	mut t1 := (lo - o) / d
	mut t2 := (hi - o) / d
	if t1 > t2 {
		tmp := t1
		t1 = t2
		t2 = tmp
	}
	if t1 > slab.t_near {
		slab.t_near = t1
	}
	if t2 < slab.t_far {
		slab.t_far = t2
	}
	return slab.t_far >= slab.t_near
}

// ray_aabb tests a ray slab intersection against a box over [tmin, tmax].
// Directions near zero are treated as parallel to the corresponding slab.
pub fn ray_aabb(origin maths.Vec3, dir maths.Vec3, box Aabb, tmin f32, tmax f32) bool {
	mut slab := Slab{ t_near: tmin, t_far: tmax }
	if !slab_axis(origin.x, dir.x, box.min.x, box.max.x, mut slab) {
		return false
	}
	if !slab_axis(origin.y, dir.y, box.min.y, box.max.y, mut slab) {
		return false
	}
	if !slab_axis(origin.z, dir.z, box.min.z, box.max.z, mut slab) {
		return false
	}
	return slab.t_far >= slab.t_near
}

// ray_triangle intersects a ray with a triangle using Moller-Trumbore. It
// returns the distance t (the ray direction need not be normalized) or none
// for a miss, a degenerate triangle or a hit outside [tmin, tmax]. Both face
// orientations are accepted.
pub fn ray_triangle(origin maths.Vec3, dir maths.Vec3, tri Triangle, tmin f32, tmax f32) ?f32 {
	e1 := tri.b - tri.a
	e2 := tri.c - tri.a
	p := dir.cross(e2)
	det := e1.dot(p)
	if absf(det) < f32(rt_epsilon) {
		return none
	}
	inv_det := 1.0 / det
	tvec := origin - tri.a
	u := tvec.dot(p) * inv_det
	if u < 0 || u > 1 {
		return none
	}
	q := tvec.cross(e1)
	v := dir.dot(q) * inv_det
	if v < 0 || u + v > 1 {
		return none
	}
	t := e2.dot(q) * inv_det
	if t < tmin || t > tmax {
		return none
	}
	return t
}

fn (mut b Bvh) build_node(ids []u32, leaf_size int) int {
	node_idx := b.nodes.len
	b.nodes << BvhNode{}
	if ids.len <= leaf_size || ids.len <= 1 {
		mut box := empty_aabb()
		for id in ids {
			box.expand(b.triangles[id].a)
			box.expand(b.triangles[id].b)
			box.expand(b.triangles[id].c)
		}
		b.nodes[node_idx].bounds = box
		b.nodes[node_idx].first_triangle = b.order.len
		b.nodes[node_idx].triangle_count = ids.len
		for id in ids {
			b.order << id
		}
		return node_idx
	}

	mut centroid_box := empty_aabb()
	for id in ids {
		centroid_box.expand(triangle_centroid(b.triangles[id]))
	}
	axis := centroid_box.largest_axis()
	split := (axis_value(centroid_box.min, axis) + axis_value(centroid_box.max, axis)) * 0.5
	mut left := []u32{cap: ids.len}
	mut right := []u32{cap: ids.len}
	for id in ids {
		if axis_value(triangle_centroid(b.triangles[id]), axis) < split {
			left << id
		} else {
			right << id
		}
	}
	if left.len == 0 || right.len == 0 {
		// Coincident centroids: split by count so recursion always makes progress.
		half := ids.len / 2
		left = ids[..half].clone()
		right = ids[half..].clone()
	}

	mut box := empty_aabb()
	for id in ids {
		box.expand(b.triangles[id].a)
		box.expand(b.triangles[id].b)
		box.expand(b.triangles[id].c)
	}
	// Do not keep a pointer to nodes[node_idx] across the recursive calls:
	// appending child nodes can reallocate the backing array.
	b.nodes[node_idx].bounds = box
	li := b.build_node(left, leaf_size)
	ri := b.build_node(right, leaf_size)
	b.nodes[node_idx].left = li
	b.nodes[node_idx].right = ri
	return node_idx
}

// build_bvh builds a CPU BVH over triangles. leaf_size is the maximum number
// of triangles per leaf (values below 1 use rt_default_leaf_size). Splits use the
// widest centroid axis with a count fallback for coincident centroids.
pub fn build_bvh(triangles []Triangle, leaf_size int) Bvh {
	mut b := Bvh{
		nodes:     []BvhNode{cap: triangles.len * 2 + 1}
		triangles: triangles.clone()
		order:     []u32{cap: triangles.len}
	}
	if triangles.len == 0 {
		return b
	}
	size := if leaf_size < 1 { rt_default_leaf_size } else { leaf_size }
	mut ids := []u32{cap: triangles.len}
	for i in 0 .. triangles.len {
		ids << u32(i)
	}
	b.root = b.build_node(ids, size)
	return b
}

// build_bvh_from_mesh builds a CPU BVH from an indexed mesh. Triangle ids are
// the indices of their first element in mesh.indices divided by three.
// Malformed meshes (non-multiple-of-three index count or out-of-range indices)
// are rejected with an error instead of being silently skipped.
pub fn build_bvh_from_mesh(m &mesh.Mesh, leaf_size int) !Bvh {
	if m.indices.len % 3 != 0 {
		return error('BVH build: mesh index count ${m.indices.len} is not a multiple of three')
	}
	for i, idx in m.indices {
		if int(idx) >= m.vertices.len {
			return error('BVH build: mesh index ${i} (${idx}) is out of range')
		}
	}
	mut tris := []Triangle{cap: m.indices.len / 3}
	for i in 0 .. m.indices.len / 3 {
		a := m.vertices[m.indices[i * 3]]
		b := m.vertices[m.indices[i * 3 + 1]]
		c := m.vertices[m.indices[i * 3 + 2]]
		tris << Triangle{ a: a, b: b, c: c, primitive_id: u32(i) }
	}
	return build_bvh(tris, leaf_size)
}

// intersect_ray returns the closest triangle hit along a ray within
// [tmin, tmax], or none. It walks the CPU BVH with an explicit stack and tests
// every leaf triangle against ray_triangle().
pub fn (b &Bvh) intersect_ray(origin maths.Vec3, dir maths.Vec3, tmin f32, tmax f32) ?RayHit {
	if b.root < 0 || b.root >= b.nodes.len || tmax < tmin {
		return none
	}
	mut stack := []int{cap: rt_stack_capacity}
	stack << b.root
	mut best := tmax
	mut found := RayHit{}
	mut any := false
	for stack.len > 0 {
		idx := stack.pop()
		node := b.nodes[idx]
		if !ray_aabb(origin, dir, node.bounds, tmin, best) {
			continue
		}
		if node.left >= 0 {
			if node.right >= 0 {
				stack << node.right
			}
			stack << node.left
			continue
		}
		end := node.first_triangle + node.triangle_count
		for k := node.first_triangle; k < end; k++ {
			if k < 0 || k >= b.order.len {
				continue
			}
			tri := b.triangles[b.order[k]]
			t := ray_triangle(origin, dir, tri, tmin, best) or { continue }
			if t < best {
				best = t
				found = RayHit{ distance: t, primitive_id: tri.primitive_id }
				any = true
			}
		}
	}
	if any {
		return found
	}
	return none
}

// closest_hit is an alias for intersect_ray using the same CPU traversal.
pub fn (b &Bvh) closest_hit(origin maths.Vec3, dir maths.Vec3, tmin f32, tmax f32) ?RayHit {
	return b.intersect_ray(origin, dir, tmin, tmax)
}

// build_acceleration_structure_desc_from_bvh derives geometry counts for a
// bottom-level descriptor from an already built CPU BVH. The GPU build itself
// is not performed.
pub fn build_acceleration_structure_desc_from_bvh(b &Bvh) AccelerationStructureDesc {
	return make_bottom_level_desc(u32(b.triangles.len), u32(b.triangles.len * 3))
}
