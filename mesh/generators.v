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

// gen_mesh_cylinder creates a capped cylinder between two points.
pub fn gen_mesh_cylinder(start maths.Vec3, end maths.Vec3, radius f32, slices int) Mesh {
	verts := cylinder_triangles(start, end, radius, slices)
	axis := (end - start).normalized()
	mut uvs := []f32{len: verts.len * 2}
	if verts.len == slices * 12 {
		for j in 0 .. slices {
			u0 := f32(j) / f32(slices)
			u1 := f32(j + 1) / f32(slices)
			phi0 := 2.0 * f32(math.pi) * u0
			phi1 := 2.0 * f32(math.pi) * u1
			cap0x := 0.5 + 0.5 * f32(math.cosf(phi0))
			cap0y := 0.5 + 0.5 * f32(math.sinf(phi0))
			cap1x := 0.5 + 0.5 * f32(math.cosf(phi1))
			cap1y := 0.5 + 0.5 * f32(math.sinf(phi1))
			base := j * 24
			side_uv := [f32(u0), 0, u1, 1, u0, 1, u0, 0, u1, 0, u1, 1]!
			cap_uv := [f32(0.5), 0.5, cap1x, cap1y, cap0x, cap0y, 0.5, 0.5, cap0x, cap0y, cap1x,
				cap1y]!
			for k, value in side_uv { uvs[base + k] = value }
			for k, value in cap_uv { uvs[base + 12 + k] = value }
		}
	}
	mut normals := []maths.Vec3{cap: verts.len}
	for i, v in verts {
		part := i % 12
		if verts.len == slices * 12 && part >= 6 {
			normals << if part <= 8 { axis.scale(-1) } else { axis }
			continue
		}
		d := v - start
		radial := d - axis.scale(axis.dot(d))
		n := radial.normalized()
		normals << if n.dot(n) < 0.5 { axis } else { n }
	}
	mut indices := []u32{len: verts.len}
	for i in 0 .. verts.len { indices[i] = u32(i) }
	return Mesh{ vertices: verts, normals: normals, uvs: uvs, indices: indices }
}

fn cylinder_triangles(start maths.Vec3, end maths.Vec3, radius f32, slices int) []maths.Vec3 {
	if slices < 3 { return []maths.Vec3{} }
	axis := (end - start).normalized()
	if axis.x == 0 && axis.y == 0 && axis.z == 0 { return []maths.Vec3{} }
	helper := if math.abs(axis.y) < 0.9 { maths.Vec3{0, 1, 0} } else { maths.Vec3{1, 0, 0} }
	u := helper.cross(axis).normalized()
	v := axis.cross(u)
	pi := f32(math.pi)
	mut verts := []maths.Vec3{cap: slices * 12}
	for j in 0 .. slices {
		phi0 := 2.0 * pi * f32(j) / f32(slices)
		phi1 := 2.0 * pi * f32(j + 1) / f32(slices)
		c0 := radius * f32(math.cosf(phi0))
		s0sin := radius * f32(math.sinf(phi0))
		c1 := radius * f32(math.cosf(phi1))
		s1sin := radius * f32(math.sinf(phi1))
		s0 := start + u.scale(c0) + v.scale(s0sin)
		s1 := start + u.scale(c1) + v.scale(s1sin)
		e0 := end + u.scale(c0) + v.scale(s0sin)
		e1 := end + u.scale(c1) + v.scale(s1sin)
		verts << s0
		verts << e1
		verts << e0
		verts << s0
		verts << s1
		verts << e1
		verts << start
		verts << s1
		verts << s0
		verts << end
		verts << e0
		verts << e1
	}
	return verts
}
