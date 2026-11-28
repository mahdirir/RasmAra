// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.audio provides audio playback on top of sokol.audio (streaming).
// File loading (wav/ogg) is a TODO; this module exposes the streaming device.
module audio

import sokol.audio as saudio

pub struct AudioDevice {
pub mut:
	sample_rate   int = 44100
	channels      int = 2
	buffer_frames int = 1024
	initialized   bool
}

// new_audio_device creates an audio device at the requested sample rate.
pub fn new_audio_device(sample_rate int, channels int) AudioDevice {
	saudio.setup(
		sample_rate:  sample_rate
		num_channels: channels
	)
	mut d := AudioDevice{
		sample_rate:   saudio.sample_rate()
		channels:      saudio.channels()
		buffer_frames: saudio.buffer_frames()
		initialized:   saudio.is_valid()
	}
	return d
}

// push sends frames to the audio device. Returns number accepted.
pub fn (d &AudioDevice) push(frames []f32, num_frames int) int {
	return saudio.push(frames.data, num_frames)
}

// get_sample_rate returns the device sample rate.
pub fn (d &AudioDevice) get_sample_rate() int {
	return saudio.sample_rate()
}

// suspended reports whether the device is suspended.
pub fn (d &AudioDevice) suspended() bool {
	return saudio.suspended()
}

// shutdown releases the audio device.
pub fn (d &AudioDevice) shutdown() {
	saudio.shutdown()
}
