// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.scene provides Node, Camera, Light, Model, Scene, App/System.
module scene

import math
import rasmara.maths
import rasmara.core
import rasmara.mesh
import rasmara.material

// Node is one transform in a parent-relative scene tree (ported from gg-3d).
@[heap]
pub struct Node {
pub mut:
	name     string
	position maths.Vec3
	rotation maths.Vec3 // Euler angles in degrees
	scale    maths.Vec3 = maths.Vec3{1, 1, 1}
	visible  bool       = true
	parent   &Node      = unsafe { nil }
	children []&Node
}

// new_node creates a named scene node.
pub fn new_node(name string) &Node {
	return &Node{ name: name }
}

// add attaches child to this node. Re-adding moves the child.
pub fn (mut n Node) add(mut child &Node) {
	if child == n {
		return
	}
	// reject cycles
	mut ancestor := n.parent
	for !isnil(ancestor) {
		if ancestor == child {
			return
		}
		ancestor = ancestor.parent
	}
	if !isnil(child.parent) {
		child.parent.remove(mut child)
	}
	child.parent = n
	n.children << child
}

// remove detaches child from this node.
pub fn (mut n Node) remove(mut child &Node) {
	for i, c in n.children {
		if c == child {
			n.children.delete(i)
			child.parent = unsafe { nil }
			return
		}
	}
}

// find returns the first descendant with the given name, including self.
pub fn (n &Node) find(name string) ?&Node {
	if n.name == name {
		return n
	}
	for child in n.children {
		if found := child.find(name) {
			return found
		}
	}
	return none
}

// traverse calls visit for this node and every descendant in depth-first order.
pub fn (n &Node) traverse(visit fn (&Node)) {
	visit(n)
	for child in n.children {
		child.traverse(visit)
	}
}

// local_transform builds the local transformation matrix as T * R * S.
// rotation is Euler angles in degrees (X then Y then Z), R = Rz * Ry * Rx.
pub fn (n &Node) local_transform() maths.Mat4 {
	rx := n.rotation.x * math.pi / 180.0
	ry := n.rotation.y * math.pi / 180.0
	rz := n.rotation.z * math.pi / 180.0
	cx := f32(math.cosf(rx))
	sx := f32(math.sinf(rx))
	cy := f32(math.cosf(ry))
	sy := f32(math.sinf(ry))
	cz := f32(math.cosf(rz))
	sz := f32(math.sinf(rz))
	// Rx, Ry, Rz (3x3). R = Rz * Ry * Rx
	// Rx = [[1,0,0],[0,cx,-sx],[0,sx,cx]]
	// Ry = [[cy,0,sy],[0,1,0],[-sy,0,cy]]
	// Rz = [[cz,-sz,0],[sz,cz,0],[0,0,1]]
	// Compute R = Rz*Ry*Rx (column-major 3x3 basis)
	// first Ry*Rx:
	ryx00 := cy
	ryx01 := sy * sx
	ryx02 := sy * cx
	ryx10 := 0.0
	ryx11 := cx
	ryx12 := -sx
	ryx20 := -sy
	ryx21 := cy * sx
	ryx22 := cy * cx
	// then Rz * (Ry*Rx):
	r00 := cz * ryx00 - sz * ryx10
	r01 := cz * ryx01 - sz * ryx11
	r02 := cz * ryx02 - sz * ryx12
	r10 := sz * ryx00 + cz * ryx10
	r11 := sz * ryx01 + cz * ryx11
	r12 := sz * ryx02 + cz * ryx12
	r20 := ryx20
	r21 := ryx21
	r22 := ryx22
	// column-major: m[col*4+row]; scale columns
	sxv := n.scale.x
	syv := n.scale.y
	szv := n.scale.z
	mut t := maths.identity()
	t.m[0] = r00 * sxv
	t.m[1] = r10 * sxv
	t.m[2] = r20 * sxv
	t.m[4] = r01 * syv
	t.m[5] = r11 * syv
	t.m[6] = r21 * syv
	t.m[8] = r02 * szv
	t.m[9] = r12 * szv
	t.m[10] = r22 * szv
	t.m[3] = n.position.x
	t.m[7] = n.position.y
	t.m[11] = n.position.z
	t.m[15] = 1.0
	return t
}

// world_transform returns the accumulated transform matrix.
pub fn (n &Node) world_transform() maths.Mat4 {
	mut result := n.local_transform()
	mut parent := n.parent
	for !isnil(parent) {
		result = parent.local_transform().mul(result)
		parent = parent.parent
	}
	return result
}

// is_visible reports whether this node and all ancestors are visible.
pub fn (n &Node) is_visible() bool {
	if !n.visible {
		return false
	}
	mut parent := n.parent
	for !isnil(parent) {
		if !parent.visible {
			return false
		}
		parent = parent.parent
	}
	return true
}

pub struct Camera3D {
pub mut:
	position   maths.Vec3 = maths.Vec3{3.2889, 2.3941, 5.6954}
	target     maths.Vec3
	up         maths.Vec3 = maths.Vec3{0, 1, 0}
	fovy       f32        = 60
	near       f32        = 0.1
	far        f32        = 1000.0
	ortho_size f32        = 10
	projection Projection = .perspective
	yaw        f32        = 30
	pitch      f32        = 20
	distance   f32        = 7
}

pub enum Projection {
	perspective
	orthographic
}

// default_camera3d returns a camera with default 3D settings.
pub fn default_camera3d() Camera3D {
	return Camera3D{}
}

// new_camera3d creates a camera looking from pos toward target.
pub fn new_camera3d(pos maths.Vec3, target maths.Vec3) Camera3D {
	return Camera3D{ position: pos, target: target }
}

// forward returns the normalized camera forward direction.
pub fn (c Camera3D) forward() maths.Vec3 {
	d := c.target - c.position
	len := math.sqrtf(d.x * d.x + d.y * d.y + d.z * d.z)
	if len == 0 {
		return maths.Vec3{0, 0, 1}
	}
	return d.scale(1.0 / len)
}

// view_matrix computes the camera view matrix.
pub fn (c Camera3D) view_matrix() maths.Mat4 {
	return maths.look_at(c.position, c.target, c.up)
}

// orbit places the camera on a sphere around its target using degrees.
pub fn (mut c Camera3D) orbit(yaw f32, pitch f32, distance f32) {
	c.yaw = yaw
	c.pitch = pitch
	c.distance = distance
	yaw_rad := yaw * math.pi / 180.0
	pitch_rad := pitch * math.pi / 180.0
	cp := f32(math.cosf(pitch_rad))
	c.position = maths.Vec3{
		x: c.target.x + distance * cp * f32(math.sinf(yaw_rad))
		y: c.target.y + distance * f32(math.sinf(pitch_rad))
		z: c.target.z + distance * cp * f32(math.cosf(yaw_rad))
	}
}

// orbit_by adjusts orbit angles + zoom from mouse/scroll deltas.
pub fn (mut c Camera3D) orbit_by(dx f32, dy f32, zoom f32) {
	c.yaw -= dx * 0.3
	c.pitch += dy * 0.3
	if c.pitch > 89 { c.pitch = 89 }
	if c.pitch < -89 { c.pitch = -89 }
	c.distance -= zoom
	if c.distance < 0.1 { c.distance = 0.1 }
	c.orbit(c.yaw, c.pitch, c.distance)
}

// proj_matrix computes the camera projection matrix for the given aspect.
pub fn (c Camera3D) proj_matrix(aspect f32) maths.Mat4 {
	if c.projection == .orthographic {
		h := c.ortho_size
		w := h * aspect
		return maths.ortho(-w, w, -h, h, c.near, c.far)
	}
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
	node     &Node = unsafe { nil }
}

pub struct Scene {
pub mut:
	root   &Node = unsafe { nil }
	camera Camera3D
	lights []Light
	models []Model
}

// new_scene creates an empty scene.
pub fn new_scene() Scene {
	return Scene{ root: new_node('root') }
}

// add_model adds a model to the scene and returns its node.
pub fn (mut s Scene) add_model(m Model) &Node {
	mut n := new_node('model')
	n.parent = s.root
	s.root.children << n
	s.models << m
	return n
}

// System is one composable addon with optional lifecycle hooks (from gg-3d).
pub struct System {
pub:
	name    string
	init    fn (mut App)      = noop
	frame   fn (mut App, f32) = frame_noop
	cleanup fn (mut App)      = noop
}

fn noop(mut a App) {
	_ = a
}

fn frame_noop(mut a App, dt f32) {
	_ = a
	_ = dt
}

// App runs a list of systems in registration order.
pub struct App {
pub mut:
	systems []System
	running bool
	elapsed f32
}

// new_app creates an empty app with no systems.
pub fn new_app() App {
	return App{}
}

// add registers a system with the app and returns its index.
pub fn (mut a App) add(system System) int {
	a.systems << system
	return a.systems.len - 1
}

// start starts all registered systems.
pub fn (mut a App) start() {
	for s in a.systems {
		s.init(mut a)
	}
	a.running = true
}

// update updates all registered systems for this frame.
pub fn (mut a App) update(dt f32) {
	if !a.running {
		return
	}
	a.elapsed += dt
	for s in a.systems {
		s.frame(mut a, dt)
	}
}

// stop stops all registered systems.
pub fn (mut a App) stop() {
	if !a.running {
		return
	}
	for i := a.systems.len - 1; i >= 0; i-- {
		a.systems[i].cleanup(mut a)
	}
	a.running = false
}
