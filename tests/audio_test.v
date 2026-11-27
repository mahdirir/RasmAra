import rasmara.audio

fn test_audio_device_create() {
	d := audio.new_audio_device(44100, 2)
	// Device may be invalid in headless CI; just ensure no crash.
	_ = d.sample_rate
	d.shutdown()
}
