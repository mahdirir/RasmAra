import os

fn read_src(name string) string {
	path := os.join_path(os.dir(@FILE), '..', name)
	return os.read_file(path) or { panic(err.msg()) }
}

// Mesh indices are []u32. A pipeline whose index_type is the default NONE
// together with an index buffer triggers VALIDATE_ABND_IB and the draw is
// silently dropped; sokol then asserts on the next sg_apply_pipeline().
fn test_indexed_pipelines_use_uint32_indices() {
	for f in ['render/pbr.v', 'shadows/shadows.v', 'render/deferred.v'] {
		src := read_src(f)
		assert src.contains('.index_type = .uint32'), '${f}: indexed pipeline needs index_type = .uint32'
	}
}

// sg_buffer_desc.type defaults to VERTEXBUFFER unless usage says otherwise;
// bind.fs.index_buffer then fails VALIDATE_ABND_IB_TYPE.
fn test_index_buffers_are_typed_as_index_buffers() {
	for f in ['render/pbr.v', 'shadows/shadows.v'] {
		src := read_src(f)
		assert src.contains('.type = .indexbuffer'), '${f}: index buffer needs type = .indexbuffer'
		assert src.contains('.type = .vertexbuffer'), '${f}: vertex buffer needs type = .vertexbuffer'
	}
}

// sg_pipeline_desc.color_count defaults to 1; the G-buffer has 3 color
// attachments, otherwise sg_apply_pipeline fails VALIDATE_APIP_ATT_COUNT.
fn test_deferred_gbuffer_declares_three_color_attachments() {
	src := read_src('render/deferred.v')
	assert src.contains('gp.color_count = 3'), 'deferred G-buffer pipeline must set color_count = 3'
	assert src.contains('gp.colors[2].pixel_format'), 'deferred G-buffer must bind the third color target'
}

// Depth textures require a comparison sampler on some backends; the shadow
// pass stores gl_FragCoord.z into an RGBA8 target so pbr can sample it as a
// regular FLOAT image (3x3 PCF is done manually in shadow_factor()).
fn test_shadow_map_exposes_filterable_depth_target() {
	shadows := read_src('shadows/shadows.v')
	assert shadows.contains('color_target gfx.Image'), 'ShadowMap needs a color depth target'
	assert shadows.contains('att_desc.colors[0].image = sm.color_target'), 'shadow pass must attach its color target'
	shader := read_src('shader/glsl/shadow_depth.glsl')
	assert shader.contains('frag_color = vec4(gl_FragCoord.z'), 'shadow shader must write depth into the color target'
	pbr := read_src('render/pbr.v')
	assert pbr.contains('sm.color_target'), 'PBR shadow pass must sample the filterable depth target'
}

// Deferred IBL samples prefiltered cubemaps: convolved irradiance for diffuse
// and roughness-selected mips for specular.
fn test_deferred_lighting_has_ibl() {
	src := read_src('shader/glsl/deferred_light.glsl')
	assert src.contains('uniform textureCube irradiance_tex;'), 'missing irradiance cubemap'
	assert src.contains('uniform textureCube prefiltered_tex;'), 'missing prefiltered cubemap'
	assert src.contains('env_irradiance(n)'), 'missing IBL diffuse irradiance'
	assert src.contains('env_prefiltered(reflected, roughness)'), 'missing roughness-filtered specular'
	deferred := read_src('render/deferred.v')
	assert deferred.contains('make_ibl_maps('), 'IBL cubemaps must be generated at runtime'
	ibl := read_src('render/ibl.v')
	assert ibl.contains('desc.type = .cube'), 'IBL targets must be cubemaps'
	assert ibl.contains('desc.num_mipmaps = mips'), 'specular cubemap needs roughness mips'
	assert ibl.contains('faces[mip * 6 + face]'), 'cubemap data must be mip-major'
}

// One shader/pipeline/image per frame exhausts sokol's finite pools; every
// render pass must release what it created.
fn test_render_passes_release_resources() {
	pbr := read_src('render/pbr.v')
	assert pbr.contains('gfx.destroy_shader(shader)'), 'pbr_pass leaks shaders'
	assert pbr.contains('gfx.destroy_pipeline(pipeline)'), 'pbr_pass leaks pipelines'
	sh := read_src('shadows/shadows.v')
	assert sh.contains('gfx.destroy_attachments(attachments)'), 'render_shadow_map leaks attachments'
	assert sh.contains('gfx.destroy_shader(shader)'), 'render_shadow_map leaks shaders'
}
