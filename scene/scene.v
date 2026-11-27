// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.scene provides Node, Camera, Light, Model, Scene, App/System.
module scene

import rasmara.maths
import rasmara.core
import rasmara.mesh
import rasmara.material
import math

pub struct Node {
pub mut:
	name     string
	position maths.Vec3
	rotation maths.Vec3
	scale    maths.Vec3 = maths.Vec3{1, 1, 1}
	visible  bool       = true
}

pub fn new_node(name string) &Node {
	return &Node{ name: name }
}

pub struct Camera3D {
pub mut:
	position maths.Vec3 = maths.Vec3{3.2889, 2.3941, 5.6954}
	target   maths.Vec3
	up       maths.Vec3 = maths.Vec3{0, 1, 0}
	fovy     f32        = 60
	near     f32        = 0.1
	far      f32        = 1000.0
}

pub fn default_camera3d() Camera3D {
	return Camera3D{}
}

// forward returns the normalized view direction.
pub fn (c Camera3D) forward() maths.Vec3 {
	d := c.target - c.position
	len := math.sqrtf(d.x * d.x + d.y * d.y + d.z * d.z)
	if len == 0 {
		return maths.Vec3{0, 0, 1}
	}
	return d.scale(1.0 / len)
}

pub fn (c Camera3D) view_matrix() maths.Mat4 {
	return maths.look_at(c.position, c.target, c.up)
}

pub fn (c Camera3D) proj_matrix(aspect f32) maths.Mat4 {
	return maths.perspective(c.fovy, aspect, c.near, c.far)
}

pub struct Light {
pub mut:
	direction maths.Vec3 = maths.Vec3{0, -1, 0}
	color     core.Color = core.white
	intensity f32        = 1
}

pub struct Model {
pub mut:
	mesh     &mesh.Mesh = unsafe { nil }
	material material.Material
	pos      maths.Vec3
	rotation maths.Vec3
	scale    maths.Vec3 = maths.Vec3{1, 1, 1}
}

pub struct Scene {
pub mut:
	root   &Node = unsafe { nil }
	camera Camera3D
	lights []Light
	models []Model
}

pub fn new_scene() Scene {
	return Scene{ root: new_node('root') }
}
