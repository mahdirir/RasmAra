// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.material provides Material / PBR descriptions.
module material

import rasmara.core

pub struct Material {
pub mut:
	albedo    core.Color = core.white
	roughness f32        = 0.5
	metallic  f32        = 0.0
	ao        f32        = 1.0
	emissive  core.Color = core.black
	// texture slots (sokol image ids; 0 = none). Wired into shader in P4.
	albedo_tex    u64 = 0
	normal_tex    u64 = 0
	roughness_tex u64 = 0
	metallic_tex  u64 = 0
}

// default_material returns a plain white non-metallic PBR material.
pub fn default_material() Material {
	return Material{}
}
