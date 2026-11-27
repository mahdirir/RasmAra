import rasmara.audio

fn test_load_wav() {
	w := audio.load_wav('C:/Users/MR/Projects/rasmara/testdata/test.wav') or {
		panic('load_wav failed: ${err}')
	}
	assert w.sample_rate == 44100
	assert w.num_channels == 1
	assert w.bits_per_sample == 16
	assert w.samples_f32.len == 100
}
