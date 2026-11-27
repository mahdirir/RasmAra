import rasmara.shader
import os

fn test_shader_cache() {
	tmp := os.temp_dir() + '/rasm_test_shader.txt'
	os.write_file(tmp, 'mut x: f32 = 1.0;') or { panic(err) }
	mut sc := shader.new_shader_cache(tmp) or { panic(err) }
	assert sc.wgsl_source() == 'var x: f32 = 1.0;'
	assert sc.check() == false  // unchanged
	// modify + recheck
	os.write_file(tmp, 'mut y: f32 = 2.0;') or { panic(err) }
	// bump mtime
	os.utime(tmp, 0, os.file_last_mod_unix(tmp) + 1000) or {}
	assert sc.check() == true
	assert sc.wgsl_source() == 'var y: f32 = 2.0;'
}