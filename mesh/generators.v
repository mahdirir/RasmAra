// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.mesh generators (ported from gg-3d): plane, sphere.
module mesh

import math
import rasmara.maths

// gen_mesh_plane creates a segmented XZ plane facing upwards.
pub fn gen_mesh_plane(width f32, depth f32, segments int) Mesh {
	n := if segments < 1 { 1 } else { segments }
	mut vertices := []maths.Vec3{}
	mut normals := []maths.Vec3{}
	mut uvs := []f32{}
	for iz in 0 .. n + 1 {
		vz := f32(iz) / f32(n)
		z := depth * (vz - 0.5)
		for ix in 0 .. n + 1 {
			ux := f32(ix) / f32(n)
			vertices << maths.Vec3{width * (ux - 0.5), 0, z}
			normals << maths.Vec3{0, 1, 0}
			uvs << ux
			uvs << vz
		}
	}
	mut indices := []u32{}
	for iz in 0 .. n {
		for ix in 0 .. n {
			a := u32(iz * (n + 1) + ix)
			b := a + 1
			c := a + u32(n + 1)
			d := c + 1
			indices << a
			indices << d
			indices << b
			indices << a
			indices << c
			indices << d
		}
	}
	return Mesh{ vertices: vertices, normals: normals, uvs: uvs, indices: indices }
}

// gen_mesh_sphere creates a UV sphere centred at the origin.
pub fn gen_mesh_sphere(radius f32, rings int, slices int) Mesh {
	if radius <= 0 || rings < 1 || slices < 3 {
		return Mesh{}
	}
	verts := sphere_triangles(maths.Vec3{}, radius, rings, slices)
	mut normals := []maths.Vec3{cap: verts.len}
	mut uvs := []f32{cap: verts.len * 2}
	for v in verts {
		normals << v.normalized()
		mut yy := v.y / radius
		if yy > 1 { yy = 1 }
		if yy < -1 { yy = -1 }
		uvs << 0.5 + f32(math.atan2(f64(v.z), f64(v.x)) / (2.0 * math.pi))
		uvs << 0.5 - f32(math.asin(f64(yy)) / math.pi)
	}
	mut indices := []u32{len: verts.len}
	for i in 0 .. verts.len {
		indices[i] = u32(i)
	}
	return Mesh{ vertices: verts, normals: normals, uvs: uvs, indices: indices }
}

fn sphere_triangles(center maths.Vec3, radius f32, rings int, slices int) []maths.Vec3 {
	if rings < 1 || slices < 3 {
		return []maths.Vec3{}
	}
	pi := f32(math.pi)
	mut verts := []maths.Vec3{cap: rings * slices * 6}
	for i in 0 .. rings {
		theta0 := pi * f32(i) / f32(rings)
		theta1 := pi * f32(i + 1) / f32(rings)
		st0 := f32(math.sinf(theta0))
		ct0 := f32(math.cosf(theta0))
		st1 := f32(math.sinf(theta1))
		ct1 := f32(math.cosf(theta1))
		for j in 0 .. slices {
			phi0 := 2.0 * pi * f32(j) / f32(slices)
			phi1 := 2.0 * pi * f32(j + 1) / f32(slices)
			p00 := maths.Vec3{center.x + radius * st0 * f32(math.cosf(phi0)), center.y + radius * ct0, center.z + radius * st0 * f32(math.sinf(phi0))}
			p01 := maths.Vec3{center.x + radius * st0 * f32(math.cosf(phi1)), center.y + radius * ct0, center.z + radius * st0 * f32(math.sinf(phi1))}
			p10 := maths.Vec3{center.x + radius * st1 * f32(math.cosf(phi0)), center.y + radius * ct1, center.z + radius * st1 * f32(math.sinf(phi0))}
			p11 := maths.Vec3{center.x + radius * st1 * f32(math.cosf(phi1)), center.y + radius * ct1, center.z + radius * st1 * f32(math.sinf(phi1))}
			verts << p00
			verts << p11
			verts << p10
			verts << p00
			verts << p01
			verts << p11
		}
	}
	return verts
}
