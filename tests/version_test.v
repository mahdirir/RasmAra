import rasmara

fn test_version() {
	assert rasmara.version == '0.0.10'
}

fn test_backend_name() {
	assert rasmara.backend_name() == 'sokol'
}
