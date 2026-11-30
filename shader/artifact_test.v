import shader

fn test_artifact_schema_version_and_support() {
	a := shader.new_artifact('wgsl')
	assert a.schema_version == shader.artifact_schema_version
	assert a.language_version == shader.rasm_language_version
	assert a.supported()
	assert !shader.new_artifact('').supported()
	bad := shader.ShaderArtifact{ schema_version: shader.artifact_schema_version + 1, target: 'wgsl' }
	assert !bad.supported()
}

fn test_artifact_lookup() {
	a := shader.ShaderArtifact{
		target:       'wgsl'
		entry_points: [shader.EntryPointInfo{ name: 'vs_main', stage: .vertex }]
		resources:    [shader.ResourceInfo{ name: 'albedo', kind: .texture, group: 2, binding: 1 }]
	}
	ep := a.entry_point('vs_main') or { panic('missing entry point') }
	assert ep.stage == .vertex
	r := a.resource('albedo') or { panic('missing resource') }
	assert r.kind == .texture
	assert r.group == 2 && r.binding == 1
	assert a.entry_point('missing') == none
	assert a.resource('missing') == none
}

fn test_parse_diagnostic_keeps_source_location() {
	d := shader.parse_diagnostic('rasm: line 3, col 7: unknown attribute') or {
		panic('source diagnostic was not parsed')
	}
	assert d.severity == .failure
	assert d.line == 3 && d.col == 7
	assert d.message == 'unknown attribute'
	assert shader.parse_diagnostic('slang: slangc not found') == none
}

fn test_slang_reflection_to_portable_artifact() {
	r := shader.SlangReflection{
		version:      '1.1'
		global_scope: shader.SlangReflectionScope{
			parameters: [shader.SlangReflectionParameter{
				name:    'Params'
				binding: shader.SlangReflectionBinding{ kind: 'constantBuffer', space: 0, index: 0 }
			}]
		}
		entry_points: [shader.SlangReflectionEntryPoint{
			name:     'vs_main'
			stage:    'vertex'
			bindings: [shader.SlangReflectionParameter{
				name:    'albedo'
				binding: shader.SlangReflectionBinding{ kind: 'descriptorTableSlot', space: 2, index: 1 }
			}]
		}]
	}
	a := r.to_artifact(.spirv)
	assert a.supported()
	assert a.generator == 'slangc'
	assert a.target == 'spirv'
	ep := a.entry_point('vs_main') or { panic('missing entry point') }
	assert ep.stage == .vertex
	cb := a.resource('Params') or { panic('missing constant buffer') }
	assert cb.kind == .constant_buffer && cb.group == 0 && cb.binding == 0
	tex := a.resource('albedo') or { panic('missing texture binding') }
	assert tex.group == 2 && tex.binding == 1
	assert tex.tool_kind == 'descriptorTableSlot'
	assert tex.kind == .unknown // slangc did not report a concrete type
}
