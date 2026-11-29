// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.
//
// Coin Chase: a small playable demo built only on the shipped RasmAra API.
// Run from the repository root: v run examples/game.v
module main

import math
import os
import rasmara.audio
import rasmara.core
import rasmara.draw2d
import rasmara.input
import rasmara.material
import rasmara.maths
import rasmara.mesh
import rasmara.render
import rasmara.scene
import rasmara.text
import rasmara.window
import sokol.gfx
import sokol.sapp
import sokol.sgl

const round_seconds = f32(75)
const coin_total = 8
const player_speed = f32(6.0)
const arena_limit = f32(7.0)

pub enum Phase {
	playing
	won
	lost
}

struct Coin {
mut:
	node   &scene.Node
	base_y f32
	phase  f32
	active bool
}

struct Spinner {
mut:
	node  &scene.Node
	speed f32
}

struct App {
mut:
	scene         scene.Scene
	draw          draw2d.Draw2D
	audio_dev     audio.AudioDevice
	audio_ok      bool
	input_state   input.InputState
	text_renderer text.TextRenderer
	has_font      bool
	pass_action   gfx.PassAction
	phase         Phase       = .playing
	player        &scene.Node = unsafe { nil }
	coins         []Coin
	spinners      []Spinner
	player_pos    maths.Vec3
	score         int
	time_left     f32
	elapsed       f32
	frame         int
	cam_yaw       f32 = 15
	cam_pitch     f32 = 34
	cam_dist      f32 = 11
	mouse_held    bool
	key_left      bool
	key_right     bool
	key_fwd       bool
	key_back      bool
}

fn main() {
	mut app := &App{}
	window.run_app(
		window.WindowConfig{ title: 'RasmAra - Coin Chase', width: 960, height: 640 },
		window.AppCallbacks{ init: init, frame: frame, event: on_event, cleanup: cleanup },
		app,
	)
}

fn init(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	desc := sapp.create_desc()
	gfx.setup(&desc)
	app.pass_action = gfx.create_clear_pass_action(0.06, 0.08, 0.13, 1.0)

	app.draw = draw2d.Draw2D{ width: sapp.width(), height: sapp.height() }
	app.draw.setup()
	app.input_state = input.new_input_state()

	app.audio_dev = audio.new_audio_device(44100, 2)
	app.audio_ok = app.audio_dev.initialized

	// Text is optional: the shipped text module shapes and measures strings but
	// has no raster-to-quad draw call, so the HUD glyphs are stamped with a tiny
	// built-in bitmap font through draw2d. A font file only refines layout.
	font_path := os.getenv('RASMARA_FONT')
	if font_path != '' {
		app.text_renderer = text.new_text_renderer(font_path, 18) or {
			eprintln('demo: font not loaded: ${err.msg()}')
			text.TextRenderer{}
		}
		app.has_font = app.text_renderer.font != unsafe { nil }
	}

	build_scene(mut app)
	restart(mut app)
}

fn build_scene(mut app &App) {
	app.scene = scene.new_scene()

	mut ground_mesh := mesh.gen_mesh_plane(16.0, 16.0, 1)
	mut ground := scene.new_node('ground')
	app.scene.root.add(mut ground)
	app.scene.models << scene.Model{
		mesh:     &ground_mesh
		node:     ground
		material: material.Material{ albedo: core.Color{62, 86, 70, 255}, roughness: 0.95 }
	}

	mut player_mesh := mesh.gen_mesh_cube(maths.Vec3{0.9, 0.9, 0.9})
	mut player := scene.new_node('player')
	app.scene.root.add(mut player)
	app.scene.models << scene.Model{
		mesh:     &player_mesh
		node:     player
		material: material.Material{
			albedo:    core.Color{70, 150, 255, 255}
			roughness: 0.35
			metallic:  0.1
			emissive:  core.Color{10, 30, 60, 255}
		}
	}
	app.player = player

	mut coin_mesh := mesh.gen_mesh_sphere(0.36, 8, 12)
	coin_positions := [
		maths.Vec3{-5, 0.6, -5},
		maths.Vec3{0, 0.6, -5},
		maths.Vec3{5, 0.6, -5},
		maths.Vec3{-5, 0.6, 0},
		maths.Vec3{5, 0.6, 0},
		maths.Vec3{-5, 0.6, 5},
		maths.Vec3{0, 0.6, 5},
		maths.Vec3{5, 0.6, 5},
	]
	for i, pos in coin_positions {
		mut node := scene.new_node('coin_${i}')
		node.position = pos
		app.scene.root.add(mut node)
		app.scene.models << scene.Model{
			mesh:     &coin_mesh
			node:     node
			material: material.Material{
				albedo:    core.Color{255, 196, 64, 255}
				roughness: 0.25
				metallic:  0.6
				emissive:  core.Color{90, 55, 0, 255}
			}
		}
		app.coins << Coin{ node: node, base_y: pos.y, phase: f32(i) * 0.8, active: true }
	}

	mut spinner_mesh := mesh.gen_mesh_cube(maths.Vec3{0.5, 1.6, 0.5})
	spinner_positions := [maths.Vec3{-2.5, 0.8, -2.5}, maths.Vec3{2.5, 0.8, 2.5},
		maths.Vec3{0, 0.8, -2.5}]
	for i, pos in spinner_positions {
		mut node := scene.new_node('spinner_${i}')
		node.position = pos
		app.scene.root.add(mut node)
		app.scene.models << scene.Model{
			mesh:     &spinner_mesh
			node:     node
			material: material.Material{ albedo: core.Color{190, 80, 70, 255}, roughness: 0.7 }
		}
		app.spinners << Spinner{ node: node, speed: 45.0 + f32(i) * 25.0 }
	}

	app.scene.lights << scene.Light{
		direction: maths.Vec3{-0.4, -1, -0.5}
		color:     core.white
		intensity: 1.2
	}
	app.scene.lights << scene.Light{
		direction: maths.Vec3{0.6, -0.7, 0.4}
		color:     core.Color{150, 180, 255, 255}
		intensity: 0.5
	}
	app.scene.camera = scene.new_camera3d(maths.Vec3{0, 7, 11}, maths.Vec3{0, 0.5, 0})
}

fn restart(mut app &App) {
	app.phase = .playing
	app.score = 0
	app.time_left = round_seconds
	app.elapsed = 0
	app.player_pos = maths.Vec3{0, 0.55, 0}
	app.player.position = app.player_pos
	app.cam_yaw = 15
	app.cam_pitch = 34
	app.cam_dist = 11
	for i in 0 .. app.coins.len {
		app.coins[i].active = true
		app.coins[i].node.visible = true
	}
}

fn frame(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	mut dt := f32(sapp.frame_duration())
	if dt <= 0 || dt > 0.1 {
		dt = 1.0 / 60.0
	}
	app.frame++
	app.elapsed += dt

	if app.phase == .playing {
		app.time_left -= dt
		if app.time_left <= 0 {
			app.time_left = 0
			app.phase = .lost
			play_tone(mut app, 3)
		}
		if app.phase == .playing {
			move_player(mut app, dt)
			update_coins(mut app)
		}
	}
	animate(mut app, dt)
	update_camera(mut app)

	w := sapp.width()
	h := sapp.height()
	pass := sapp.create_default_pass(app.pass_action)
	gfx.begin_pass(&pass)
	render.render_scene_pbr(&app.scene, f32(w) / f32(h), true)

	// Overlay lives in the same pass as the 3D scene: begin() only resets sgl
	// state and sets an ortho projection, sgl.draw() submits without a new pass.
	mut d := &app.draw
	d.width = w
	d.height = h
	d.begin()
	draw_hud(mut app)
	sgl.draw()

	gfx.end_pass()
	gfx.commit()
}

fn cleanup(user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	if app.audio_ok {
		app.audio_dev.shutdown()
	}
	sgl.shutdown()
	gfx.shutdown()
}

fn on_event(e &sapp.Event, user_data voidptr) {
	mut app := unsafe { &App(user_data) }
	match e.type {
		.key_down {
			match e.key_code {
				.w, .up { app.key_fwd = true }
				.s, .down { app.key_back = true }
				.a, .left { app.key_left = true }
				.d, .right { app.key_right = true }
				.r, .enter { restart(mut app) }
				else {}
			}
		}
		.key_up {
			match e.key_code {
				.w, .up { app.key_fwd = false }
				.s, .down { app.key_back = false }
				.a, .left { app.key_left = false }
				.d, .right { app.key_right = false }
				else {}
			}
		}
		.mouse_down {
			if e.mouse_button == .left {
				app.mouse_held = true
			}
		}
		.mouse_up {
			if e.mouse_button == .left {
				app.mouse_held = false
			}
		}
		.mouse_move {
			if app.mouse_held {
				app.cam_yaw -= e.mouse_dx * 0.25
				app.cam_pitch += e.mouse_dy * 0.25
				if app.cam_pitch < 5 { app.cam_pitch = 5 }
				if app.cam_pitch > 80 { app.cam_pitch = 80 }
			}
		}
		.mouse_scroll {
			app.cam_dist -= e.scroll_y
			if app.cam_dist < 5 { app.cam_dist = 5 }
			if app.cam_dist > 18 { app.cam_dist = 18 }
		}
		else {}
	}
}

fn move_player(mut app &App, dt f32) {
	mut dx := f32(0)
	mut dz := f32(0)
	yaw := app.cam_yaw * math.pi / 180.0
	fx := -math.sinf(yaw)
	fz := -math.cosf(yaw)
	rx := math.cosf(yaw)
	rz := -math.sinf(yaw)
	if app.key_fwd {
		dx += fx
		dz += fz
	}
	if app.key_back {
		dx -= fx
		dz -= fz
	}
	if app.key_right {
		dx += rx
		dz += rz
	}
	if app.key_left {
		dx -= rx
		dz -= rz
	}
	len := math.sqrtf(dx * dx + dz * dz)
	if len > 0 {
		dx /= len
		dz /= len
		app.player.rotation.y = f32(app.frame) * 2.0
	}
	app.player_pos.x += dx * player_speed * dt
	app.player_pos.z += dz * player_speed * dt
	if app.player_pos.x > arena_limit { app.player_pos.x = arena_limit }
	if app.player_pos.x < -arena_limit { app.player_pos.x = -arena_limit }
	if app.player_pos.z > arena_limit { app.player_pos.z = arena_limit }
	if app.player_pos.z < -arena_limit { app.player_pos.z = -arena_limit }
	app.player.position = app.player_pos
}

fn update_coins(mut app &App) {
	for i in 0 .. app.coins.len {
		if !app.coins[i].active {
			continue
		}
		mut c := &app.coins[i]
		c.node.rotation.y = f32(app.frame) * 1.5 + c.phase
		c.node.position.y = c.base_y + 0.18 * f32(math.sin(f64(app.elapsed * 2.5 + c.phase)))
		diff := c.node.position - app.player_pos
		if math.sqrtf(diff.x * diff.x + diff.y * diff.y + diff.z * diff.z) < 0.9 {
			c.active = false
			c.node.visible = false
			app.score++
			play_tone(mut app, 1)
			if app.score >= coin_total {
				app.phase = .won
				play_tone(mut app, 2)
			}
		}
	}
}

fn animate(mut app &App, dt f32) {
	for mut s in app.spinners {
		s.node.rotation.y += s.speed * dt
		s.node.rotation.x = 18.0 * f32(math.sin(f64(app.elapsed + s.speed)))
	}
}

fn update_camera(mut app &App) {
	app.scene.camera.target = app.player_pos + maths.Vec3{0, 0.7, 0}
	app.scene.camera.orbit(app.cam_yaw, app.cam_pitch, app.cam_dist)
}

// play_tone synthesises a short envelope and pushes it through the shipped
// streaming audio device. No asset files are needed.
fn play_tone(mut app &App, kind int) {
	if !app.audio_ok {
		return
	}
	sr := app.audio_dev.get_sample_rate()
	if sr <= 0 {
		return
	}
	mut freq := f32(880)
	if kind == 2 {
		freq = 1320
	} else if kind == 3 {
		freq = 220
	}
	frames := sr / 5
	mut samples := []f32{cap: frames * 2}
	for i in 0 .. frames {
		t := f32(i) / f32(sr)
		env := 1.0 - f32(i) / f32(frames)
		v := 0.18 * env * f32(math.sin(2.0 * math.pi * f64(freq) * t))
		samples << v
		samples << v
	}
	_ = app.audio_dev.push(samples, frames) or { 0 }
}

fn draw_hud(mut app &App) {
	d := &app.draw
	score_line := 'SCORE ' + pad2(app.score)
	time_line := 'TIME ' + pad2(int(app.time_left))
	coin_line := 'COINS ' + pad2(app.score) + '/' + coin_total.str()
	lines := [score_line, time_line, coin_line]

	// Width/height come from the text module when a font is available; without
	// one the metrics fall back to the bitmap font's fixed advance.
	mut widest := f32(lines[0].len) * 12.0
	mut line_h := f32(20)
	if app.has_font {
		widest = 0
		for s in lines {
			w, h := app.text_renderer.measure(s)
			if w > widest { widest = w }
			if h > line_h { line_h = h }
		}
	} else {
		for s in lines {
			if f32(s.len) * 12.0 > widest { widest = f32(s.len) * 12.0 }
		}
	}
	panel_w := widest + 26
	panel_h := line_h * f32(lines.len) + 16
	d.rect(14, 14, panel_w, panel_h, core.Color{8, 12, 20, 210})
	d.rect_lines(14, 14, panel_w, panel_h, 1, core.Color{120, 160, 210, 255})

	for i, raw in lines {
		mut shown := raw
		if app.has_font {
			shaped := app.text_renderer.shape_paragraph(raw, 0)
			if shaped.len > 0 { shown = shaped[0].text }
		}
		draw_bitmap_text(d, shown, 26, 22 + f32(i) * line_h, 2.0, core.white)
	}

	if app.phase != .playing {
		d.rect(240, 250, 480, 140, core.Color{8, 12, 20, 235})
		d.rect_lines(240, 250, 480, 140, 1, core.Color{200, 170, 80, 255})
		if app.phase == .won {
			draw_bitmap_text(d, 'YOU WIN!', 300, 280, 4.0, core.Color{255, 210, 90, 255})
		} else {
			draw_bitmap_text(d, 'TIME UP', 310, 280, 4.0, core.Color{255, 120, 100, 255})
		}
		draw_bitmap_text(d, 'PRESS R TO RESTART', 285, 340, 2.0, core.white)
	}
}

fn pad2(n int) string {
	if n < 10 {
		return '0' + n.str()
	}
	return n.str()
}

// draw_bitmap_text stamps a 5x7 bitmap font through draw2d rects. The shipped
// text module exposes shaping and measurement but no draw primitive, so the
// pixels come from here while the strings and their metrics come from text.
fn draw_bitmap_text(d &draw2d.Draw2D, s string, x f32, y f32, scale f32, color core.Color) {
	mut cx := x
	for i in 0 .. s.len {
		rows := glyph(s[i])
		for row in 0 .. 7 {
			bits := rows[row]
			for col in 0 .. 5 {
				if bits & u8(1 << (4 - col)) != 0 {
					d.rect(cx + f32(col) * scale, y + f32(row) * scale, scale, scale, color)
				}
			}
		}
		cx += 6 * scale
	}
}

fn glyph(raw u8) [7]u8 {
	mut c := raw
	if c >= 97 && c <= 122 {
		c -= 32
	}
	match c {
		0 { return [u8(0), 0, 0, 0, 0, 0, 0]! }
		32 { return [u8(0), 0, 0, 0, 0, 0, 0]! }
		33 { return [u8(0), 0x04, 0x04, 0x04, 0x04, 0x00, 0x04]! }
		45 { return [u8(0), 0x00, 0x00, 0x1f, 0x00, 0x00, 0x00]! }
		46 { return [u8(0), 0x00, 0x00, 0x00, 0x00, 0x00, 0x40]! }
		47 { return [u8(0), 0x01, 0x02, 0x04, 0x08, 0x10, 0x00]! }
		58 { return [u8(0), 0x00, 0x36, 0x36, 0x00, 0x00, 0x00]! }
		63 { return [u8(0), 0x1c, 0x22, 0x02, 0x04, 0x00, 0x04]! }
		48 { return [u8(0), 0x3e, 0x51, 0x49, 0x45, 0x3e, 0x00]! }
		49 { return [u8(0), 0x00, 0x42, 0x7f, 0x40, 0x00, 0x00]! }
		50 { return [u8(0), 0x42, 0x61, 0x51, 0x49, 0x46, 0x00]! }
		51 { return [u8(0), 0x21, 0x41, 0x45, 0x4b, 0x31, 0x00]! }
		52 { return [u8(0), 0x18, 0x14, 0x12, 0x7f, 0x10, 0x00]! }
		53 { return [u8(0), 0x27, 0x45, 0x45, 0x45, 0x39, 0x00]! }
		54 { return [u8(0), 0x3c, 0x4a, 0x49, 0x49, 0x30, 0x00]! }
		55 { return [u8(0), 0x01, 0x71, 0x09, 0x05, 0x03, 0x00]! }
		56 { return [u8(0), 0x36, 0x49, 0x49, 0x49, 0x36, 0x00]! }
		57 { return [u8(0), 0x06, 0x49, 0x49, 0x29, 0x1e, 0x00]! }
		65 { return [u8(0), 0x7e, 0x11, 0x11, 0x11, 0x7e, 0x00]! }
		66 { return [u8(0), 0x7f, 0x49, 0x49, 0x49, 0x36, 0x00]! }
		67 { return [u8(0), 0x3e, 0x41, 0x41, 0x41, 0x22, 0x00]! }
		68 { return [u8(0), 0x7f, 0x41, 0x41, 0x22, 0x1c, 0x00]! }
		69 { return [u8(0), 0x7f, 0x49, 0x49, 0x49, 0x41, 0x00]! }
		70 { return [u8(0), 0x7f, 0x09, 0x09, 0x01, 0x01, 0x00]! }
		71 { return [u8(0), 0x3e, 0x41, 0x49, 0x49, 0x7a, 0x00]! }
		72 { return [u8(0), 0x7f, 0x08, 0x08, 0x08, 0x7f, 0x00]! }
		73 { return [u8(0), 0x00, 0x41, 0x7f, 0x41, 0x00, 0x00]! }
		74 { return [u8(0), 0x20, 0x40, 0x41, 0x3f, 0x01, 0x00]! }
		75 { return [u8(0), 0x7f, 0x08, 0x14, 0x22, 0x41, 0x00]! }
		76 { return [u8(0), 0x7f, 0x40, 0x40, 0x40, 0x40, 0x00]! }
		77 { return [u8(0), 0x7f, 0x02, 0x04, 0x02, 0x7f, 0x00]! }
		78 { return [u8(0), 0x7f, 0x04, 0x08, 0x10, 0x7f, 0x00]! }
		79 { return [u8(0), 0x3e, 0x41, 0x41, 0x41, 0x3e, 0x00]! }
		80 { return [u8(0), 0x7f, 0x09, 0x09, 0x09, 0x06, 0x00]! }
		81 { return [u8(0), 0x3e, 0x41, 0x51, 0x21, 0x5e, 0x00]! }
		82 { return [u8(0), 0x7f, 0x09, 0x19, 0x29, 0x46, 0x00]! }
		83 { return [u8(0), 0x46, 0x49, 0x49, 0x49, 0x31, 0x00]! }
		84 { return [u8(0), 0x01, 0x01, 0x7f, 0x01, 0x01, 0x00]! }
		85 { return [u8(0), 0x3f, 0x40, 0x40, 0x40, 0x3f, 0x00]! }
		86 { return [u8(0), 0x1f, 0x20, 0x40, 0x20, 0x1f, 0x00]! }
		87 { return [u8(0), 0x3f, 0x40, 0x38, 0x40, 0x3f, 0x00]! }
		88 { return [u8(0), 0x63, 0x14, 0x08, 0x14, 0x63, 0x00]! }
		89 { return [u8(0), 0x03, 0x04, 0x78, 0x04, 0x03, 0x00]! }
		90 { return [u8(0), 0x61, 0x51, 0x49, 0x45, 0x43, 0x00]! }
		else { return [u8(0), 0, 0, 0, 0, 0, 0]! }
	}
}
