import rasmara

fn test_version() {
	assert rasmara.version == '0.0.30'
}

fn test_backend_name() {
	assert rasmara.backend_name() == 'sokol'
}
