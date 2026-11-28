import rasmara

fn test_version() {
	assert rasmara.version == '0.0.26'
}

fn test_backend_name() {
	assert rasmara.backend_name() == 'sokol'
}
