// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.render mesh shaders: task/mesh dispatch descriptors with workgroup
// validation, capability queries, and a real CPU meshlet builder. The
// descriptors are data ready for a future GPU path; no backend in this tree
// exposes mesh or task shaders, so capability queries report gpu_supported =
// false and require_mesh_shaders() returns a clear error. Meshlet partitioning
// is pure V and works today.
module render

import rasmara.backend
import rasmara.maths
import rasmara.mesh

const max_mesh_workgroup_invocations = 1024

// default_meshlet_max_vertices matches the common mesh-shader guidance of at
// most 64 unique vertices per meshlet.
pub const default_meshlet_max_vertices = 64

// default_meshlet_max_triangles matches the common mesh-shader guidance of at
// most 124 primitives per meshlet.
pub const default_meshlet_max_triangles = 124

// MeshletConfig bounds a CPU meshlet's unique vertex and triangle counts.
pub struct MeshletConfig {
pub mut:
	max_vertices  int = default_meshlet_max_vertices
	max_triangles int = default_meshlet_max_triangles
}

// Meshlet is a CPU partition of an indexed mesh. vertices holds global vertex
// indices; indices holds triples of local indices into vertices, three per
// triangle. It is GPU-ready input data, not an uploaded meshlet.
pub struct Meshlet {
pub mut:
	vertices []u32
	indices  []u32
}

// TaskDispatchDesc describes a task-shader launch. Validation only: no
// dispatch is issued by this API.
pub struct TaskDispatchDesc {
pub mut:
	workgroups_x  u32
	workgroups_y  u32 = 1
	workgroups_z  u32 = 1
	local_size_x  u32 = 32
	local_size_y  u32 = 1
	local_size_z  u32 = 1
	meshlet_count u32
}

// MeshDispatchDesc describes a mesh-shader launch with explicit meshlet
// limits. Validation only: no dispatch is issued by this API.
pub struct MeshDispatchDesc {
pub mut:
	workgroups_x  u32
	workgroups_y  u32 = 1
	workgroups_z  u32 = 1
	local_size_x  u32 = 128
	local_size_y  u32 = 1
	local_size_z  u32 = 1
	meshlet_count u32
	max_vertices  u32 = default_meshlet_max_vertices
	max_triangles u32 = default_meshlet_max_triangles
}

// MeshShaderBackend names the backend whose capabilities are being queried.
pub enum MeshShaderBackend {
	sokol
	wgpu
	vulkan
	metal
	dx12
}

// MeshShaderCapability reports what is actually available for a backend.
// cpu_meshlet_builder is always true; GPU support is false until a backend
// wires task/mesh shader pipelines.
pub struct MeshShaderCapability {
pub:
	backend             MeshShaderBackend
	gpu_supported       bool
	task_supported      bool
	mesh_supported      bool
	cpu_meshlet_builder bool = true
	reason              string
}

// default_meshlet_config returns the conservative 64-vertex/124-triangle
// partitioning limits.
pub fn default_meshlet_config() MeshletConfig {
	return MeshletConfig{}
}

fn validate_workgroups(gx u32, gy u32, gz u32, label string) ! {
	if gx == 0 || gy == 0 || gz == 0 {
		return error('${label}: workgroup dimensions must all be non-zero')
	}
	if u64(gx) * u64(gy) * u64(gz) > u64(max_mesh_workgroup_invocations) {
		return error('${label}: workgroup exceeds ${max_mesh_workgroup_invocations} invocations')
	}
}

fn validate_local_size(lx u32, ly u32, lz u32, label string) ! {
	if lx == 0 || ly == 0 || lz == 0 {
		return error('${label}: local sizes must all be non-zero')
	}
	if u64(lx) * u64(ly) * u64(lz) > u64(max_mesh_workgroup_invocations) {
		return error('${label}: local size exceeds ${max_mesh_workgroup_invocations} invocations')
	}
}

// validate_task_dispatch checks a task dispatch descriptor. It never issues a
// GPU command; it only rejects invalid workgroup sizes or empty dispatches.
pub fn validate_task_dispatch(desc TaskDispatchDesc) ! {
	if desc.meshlet_count == 0 {
		return error('task dispatch needs at least one meshlet')
	}
	validate_workgroups(desc.workgroups_x, desc.workgroups_y, desc.workgroups_z, 'task dispatch')!
	validate_local_size(desc.local_size_x, desc.local_size_y, desc.local_size_z, 'task dispatch')!
}

// validate_mesh_dispatch checks a mesh dispatch descriptor, including the
// per-meshlet vertex and triangle limits. It never issues a GPU command.
pub fn validate_mesh_dispatch(desc MeshDispatchDesc) ! {
	if desc.meshlet_count == 0 {
		return error('mesh dispatch needs at least one meshlet')
	}
	if desc.max_vertices < 3 {
		return error('mesh dispatch needs at least three vertices per meshlet')
	}
	if desc.max_triangles < 1 {
		return error('mesh dispatch needs at least one triangle per meshlet')
	}
	validate_workgroups(desc.workgroups_x, desc.workgroups_y, desc.workgroups_z, 'mesh dispatch')!
	validate_local_size(desc.local_size_x, desc.local_size_y, desc.local_size_z, 'mesh dispatch')!
}

// make_task_dispatch builds a task dispatch descriptor covering meshlet_count
// meshlets with the given local workgroup size on X. The returned descriptor
// is validated before it is returned.
pub fn make_task_dispatch(meshlet_count u32, workgroup_size u32) !TaskDispatchDesc {
	if meshlet_count == 0 || workgroup_size == 0 {
		return error('task dispatch needs a non-zero meshlet count and workgroup size')
	}
	mut groups := meshlet_count / workgroup_size
	if meshlet_count % workgroup_size != 0 {
		groups++
	}
	d := TaskDispatchDesc{
		workgroups_x:  groups
		local_size_x:  workgroup_size
		meshlet_count: meshlet_count
	}
	validate_task_dispatch(d)!
	return d
}

// make_mesh_dispatch builds a mesh dispatch descriptor covering meshlet_count
// meshlets with the given local workgroup size on X. The returned descriptor
// is validated before it is returned.
pub fn make_mesh_dispatch(meshlet_count u32, workgroup_size u32) !MeshDispatchDesc {
	if meshlet_count == 0 || workgroup_size == 0 {
		return error('mesh dispatch needs a non-zero meshlet count and workgroup size')
	}
	mut groups := meshlet_count / workgroup_size
	if meshlet_count % workgroup_size != 0 {
		groups++
	}
	d := MeshDispatchDesc{
		workgroups_x:  groups
		local_size_x:  workgroup_size
		meshlet_count: meshlet_count
	}
	validate_mesh_dispatch(d)!
	return d
}

fn sokol_mesh_reason() string {
	return 'sokol has no mesh or task shader stages (P1 forward renderer only); the CPU meshlet builder remains available'
}

fn wgpu_mesh_reason() string {
	$if wgpu_native ? {
		return 'wgpu-native is linked for device creation only; this tree exposes no mesh or task shader pipeline'
	} $else {
		return 'wgpu backend is not linked (build with -d wgpu_native), and mesh shaders are not exposed in this tree'
	}
}

fn vulkan_mesh_reason() string {
	$if vulkan_native ? {
		return 'native Vulkan is linked for device creation only; mesh/task shader extensions are not enabled or wired in this tree'
	} $else {
		return 'Vulkan backend is not linked (build with -d vulkan_native), and mesh/task shader extensions are not wired in this tree'
	}
}

// mesh_shader_capability queries honest support for a backend. False GPU
// flags are authoritative; use the CPU meshlet builder instead.
pub fn mesh_shader_capability(kind backend.BackendKind) MeshShaderCapability {
	return match kind {
		.wgpu {
			MeshShaderCapability{
				backend:        .wgpu
				gpu_supported:  false
				task_supported: false
				mesh_supported: false
				reason:         wgpu_mesh_reason()
			}
		}
		.vulkan {
			MeshShaderCapability{
				backend:        .vulkan
				gpu_supported:  false
				task_supported: false
				mesh_supported: false
				reason:         vulkan_mesh_reason()
			}
		}
		.metal {
			MeshShaderCapability{
				backend:        .metal
				gpu_supported:  false
				task_supported: false
				mesh_supported: false
				reason:         'Metal mesh shaders are not implemented in this tree; CPU meshlet builder remains available'
			}
		}
		.dx12 {
			MeshShaderCapability{
				backend:        .dx12
				gpu_supported:  false
				task_supported: false
				mesh_supported: false
				reason:         'DX12 mesh shaders are not implemented in this tree; CPU meshlet builder remains available'
			}
		}
		else {
			MeshShaderCapability{
				backend:        .sokol
				gpu_supported:  false
				task_supported: false
				mesh_supported: false
				reason:         sokol_mesh_reason()
			}
		}
	}
}

// require_mesh_shaders returns an error with the exact reason when the
// backend cannot dispatch mesh or task shaders.
pub fn require_mesh_shaders(kind backend.BackendKind) ! {
	cap := mesh_shader_capability(kind)
	if !cap.gpu_supported || !cap.mesh_supported {
		return error('mesh shaders unsupported on ${cap.backend}: ${cap.reason}')
	}
}

// meshlet_vertex_count returns the number of unique vertices in a meshlet.
pub fn meshlet_vertex_count(m Meshlet) int {
	return m.vertices.len
}

// meshlet_triangle_count returns the number of triangle index triples in a
// meshlet.
pub fn meshlet_triangle_count(m Meshlet) int {
	return m.indices.len / 3
}

// validate_meshlet checks a meshlet's bounds and local index references. It
// does not require the global vertex ids to be in any particular range.
pub fn validate_meshlet(m Meshlet, cfg MeshletConfig) ! {
	if m.vertices.len > cfg.max_vertices {
		return error('meshlet has ${m.vertices.len} vertices, limit is ${cfg.max_vertices}')
	}
	if m.indices.len % 3 != 0 {
		return error('meshlet index count ${m.indices.len} is not a multiple of three')
	}
	if meshlet_triangle_count(m) > cfg.max_triangles {
		return error('meshlet has ${meshlet_triangle_count(m)} triangles, limit is ${cfg.max_triangles}')
	}
	for i, idx in m.indices {
		if int(idx) >= m.vertices.len {
			return error('meshlet local index ${i} (${idx}) is out of range')
		}
	}
}

// build_meshlets partitions an indexed mesh into meshlets bounded by cfg.
// Triangles are consumed in index order; a meshlet is flushed when the next
// triangle would exceed a vertex or triangle limit. Each meshlet keeps only
// the unique global vertices it references and stores triangle corners as
// local indices into that compact list. No triangle is dropped or reordered.
pub fn build_meshlets(m &mesh.Mesh, cfg MeshletConfig) ![]Meshlet {
	return build_meshlets_from_indices(m.vertices.len, m.indices, cfg)
}

// build_meshlets_from_indices partitions a triangle list (indices plus a
// vertex count) using the same greedy algorithm as build_meshlets.
pub fn build_meshlets_from_indices(vertex_count int, indices []u32, cfg MeshletConfig) ![]Meshlet {
	if cfg.max_vertices < 3 {
		return error('meshlet vertex limit must be at least three')
	}
	if cfg.max_triangles < 1 {
		return error('meshlet triangle limit must be at least one')
	}
	if vertex_count < 0 {
		return error('meshlet vertex count must be non-negative')
	}
	if indices.len % 3 != 0 {
		return error('meshlet build: index count ${indices.len} is not a multiple of three')
	}
	for i, idx in indices {
		if int(idx) >= vertex_count {
			return error('meshlet build: index ${i} (${idx}) is out of range for ${vertex_count} vertices')
		}
	}

	mut out := []Meshlet{}
	mut cur := Meshlet{}
	mut remap := map[u32]u32{}
	for base in 0 .. indices.len / 3 {
		tri := [indices[base * 3], indices[base * 3 + 1], indices[base * 3 + 2]]
		mut needed := 0
		for k in 0 .. 3 {
			v := tri[k]
			if v in remap {
				continue
			}
			mut duplicate := false
			for j in 0 .. k {
				if tri[j] == v {
					duplicate = true
				}
			}
			if !duplicate {
				needed++
			}
		}
		if cur.vertices.len + needed > cfg.max_vertices || meshlet_triangle_count(cur) >= cfg.max_triangles {
			if cur.vertices.len > 0 {
				out << cur
				cur = Meshlet{}
				remap = map[u32]u32{}
			}
		}
		for k in 0 .. 3 {
			v := tri[k]
			mut local := u32(0)
			if v in remap {
				local = remap[v]
			} else {
				local = u32(cur.vertices.len)
				cur.vertices << v
				remap[v] = local
			}
			cur.indices << local
		}
	}
	if cur.vertices.len > 0 {
		out << cur
	}
	return out
}

// meshlets_from_arrays is a convenience wrapper around
// build_meshlets_from_indices for plain vertex/index arrays. Vertex positions
// are not inspected; only the index topology matters for partitioning.
pub fn meshlets_from_arrays(vertices []maths.Vec3, indices []u32, cfg MeshletConfig) ![]Meshlet {
	return build_meshlets_from_indices(vertices.len, indices, cfg)
}
