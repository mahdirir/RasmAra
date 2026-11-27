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
}
