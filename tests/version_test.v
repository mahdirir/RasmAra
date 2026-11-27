import rasmara

fn test_version() {
	assert rasmara.version == '0.0.11'
}

fn test_backend_name() {
	assert rasmara.backend_name() == 'sokol'
}
