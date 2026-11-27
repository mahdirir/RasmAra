// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.scene provides Node, Camera, Light, Model, Scene, App/System.
module scene

import rasmara.math
import rasmara.core
import rasmara.mesh
import rasmara.material

pub struct Node {
pub mut:
	name     string
	position math.Vec3
	rotation math.Vec3
	scale    math.Vec3 = math.Vec3{1, 1, 1}
	visible  bool      = true
}

pub fn new_node(name string) &Node {
	return &Node{ name: name }
}

pub struct Camera3D {
pub mut:
	position math.Vec3 = math.Vec3{3.2889, 2.3941, 5.6954}
	target   math.Vec3
	up       math.Vec3 = math.Vec3{0, 1, 0}
	fovy     f32       = 60
	near     f32       = 0.1
	far      f32       = 1000.0
}

pub fn default_camera3d() Camera3D {
	return Camera3D{}
}

pub struct Light {
pub mut:
	direction math.Vec3  = math.Vec3{0, -1, 0}
	color     core.Color = core.white
	intensity f32        = 1
}

pub struct Model {
pub mut:
	mesh     &mesh.Mesh = unsafe { nil }
	material material.Material
	pos      math.Vec3
	rotation math.Vec3
	scale    math.Vec3 = math.Vec3{1, 1, 1}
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
