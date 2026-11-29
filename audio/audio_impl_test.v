// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Tests here exercise configuration, validation and error paths only; they
// never call saudio.setup(), so they run on machines without an audio device.
module audio

fn push_error(d &AudioDevice, frames []f32, num_frames int) string {
	d.push(frames, num_frames) or { return err.msg() }
	return ''
}

fn config_error(c AudioConfig) string {
	c.validate() or { return err.msg() }
	return ''
}

fn test_audio_default_config() {
	c := default_config()
	assert c.sample_rate == 44100
	assert c.channels == 2
	assert c.buffer_frames == 2048
	assert c.packet_frames == 128
	assert c.num_packets == 64
}

fn test_audio_valid_config() {
	c := AudioConfig{
		sample_rate:   48000
		channels:      2
		buffer_frames: 1024
		packet_frames: 256
		num_packets:   32
	}
	c.validate() or { assert false, err.msg() }
	assert c.frames_to_samples(10) == 20
}

fn test_audio_config_validation_errors() {
	mut c := default_config()
	c.sample_rate = 0
	assert config_error(c).contains('sample_rate')

	c = default_config()
	c.channels = 0
	assert config_error(c).contains('channels')
	c.channels = max_channels + 1
	assert config_error(c).contains('channels')

	c = default_config()
	c.buffer_frames = 0
	assert config_error(c).contains('buffer_frames')
	c.buffer_frames = max_buffer_frames + 1
	assert config_error(c).contains('buffer_frames')

	c = default_config()
	c.packet_frames = 0
	assert config_error(c).contains('packet_frames')
	c.packet_frames = c.buffer_frames + 1
	assert config_error(c).contains('packet_frames')

	c = default_config()
	c.num_packets = 0
	assert config_error(c).contains('num_packets')
}

fn test_audio_push_argument_errors_without_device() {
	mut d := AudioDevice{
		initialized: false
		channels:    2
		config:      default_config()
	}
	assert push_error(d, []f32{}, 0).contains('num_frames')
	assert push_error(d, []f32{}, -1).contains('num_frames')
	assert push_error(d, []f32{len: 2, init: 0.0}, 2).contains('buffer too small')

	mut no_channels := AudioDevice{ channels: 0 }
	assert push_error(no_channels, []f32{len: 1, init: 0.0}, 1).contains('channels')

	// Valid arguments reach the "device is not open" check before any C call.
	assert push_error(d, []f32{len: 4, init: 0.0}, 2).contains('not open')
}

fn test_audio_close_and_queries_without_device() {
	mut d := AudioDevice{}
	assert !d.is_open()
	assert !d.suspended()
	assert d.get_sample_rate() == default_sample_rate
	mut msg := ''
	d.close() or { msg = err.msg() }
	assert msg.contains('not open')
}
