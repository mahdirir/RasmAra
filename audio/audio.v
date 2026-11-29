// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.audio provides a streaming audio device on top of sokol.audio.
//
// The backend is global in sokol, so at most one device may be open. Use
// open() when the failure to acquire a backend must be handled explicitly;
// new_audio_device() keeps the original convenience signature and records the
// same failure in AudioDevice.last_error.
module audio

import sokol.audio as saudio

// default_sample_rate matches sokol's 44.1 kHz default.
pub const default_sample_rate = 44100
// default_channels selects stereo.
pub const default_channels = 2
// default_buffer_frames is the backend buffer size in frames.
pub const default_buffer_frames = 2048
// default_packet_frames is the push-model packet size in frames.
pub const default_packet_frames = 128
// default_num_packets is the size of the push ring buffer.
pub const default_num_packets = 64
// max_channels bounds the backend channel count.
pub const max_channels = 8
// max_buffer_frames bounds the backend buffer allocation.
pub const max_buffer_frames = 1048576

// AudioConfig is the set of values passed to the sokol audio backend.
// Zero values are not used by sokol itself, so they are rejected here instead
// of silently falling back to a different backend format.
pub struct AudioConfig {
pub mut:
	sample_rate   int = default_sample_rate
	channels      int = default_channels
	buffer_frames int = default_buffer_frames
	packet_frames int = default_packet_frames
	num_packets   int = default_num_packets
}

// default_config returns the sokol audio defaults (44.1 kHz stereo).
pub fn default_config() AudioConfig {
	return AudioConfig{}
}

// validate rejects configurations the backend cannot honour, before any C
// call is made, so callers get a precise message instead of a sokol assertion.
pub fn (c AudioConfig) validate() ! {
	if c.sample_rate <= 0 {
		return error('audio: sample_rate must be positive, got ${c.sample_rate}')
	}
	if c.channels < 1 || c.channels > max_channels {
		return error('audio: channels must be between 1 and ${max_channels}, got ${c.channels}')
	}
	if c.buffer_frames <= 0 || c.buffer_frames > max_buffer_frames {
		return error('audio: buffer_frames must be between 1 and ${max_buffer_frames}, got ${c.buffer_frames}')
	}
	if c.packet_frames <= 0 || c.packet_frames > c.buffer_frames {
		return error('audio: packet_frames must be between 1 and buffer_frames (${c.buffer_frames}), got ${c.packet_frames}')
	}
	if c.num_packets <= 0 {
		return error('audio: num_packets must be positive, got ${c.num_packets}')
	}
}

// frames_to_samples returns the number of interleaved samples in num_frames.
pub fn (c AudioConfig) frames_to_samples(num_frames int) int {
	return num_frames * c.channels
}

// AudioDevice tracks one open sokol audio backend and its effective format.
pub struct AudioDevice {
pub mut:
	sample_rate   int = default_sample_rate
	channels      int = default_channels
	buffer_frames int = default_buffer_frames
	initialized   bool
	config        AudioConfig = AudioConfig{}
	last_error    string
}

// open validates config and opens the sokol audio backend. It fails when the
// config is invalid, when another device is already open, or when sokol cannot
// acquire an audio endpoint (for example on a headless machine).
pub fn open(config AudioConfig) !AudioDevice {
	config.validate() or { return error('audio: invalid config: ${err}') }
	if saudio.is_valid() {
		return error('audio: a device is already open; call shutdown before opening another')
	}
	// setup() takes sokol's params struct, so the fields can be named without
	// naming (or querying) its C type. query() asserts before setup() has run.
	saudio.setup(
		sample_rate:   config.sample_rate
		num_channels:  config.channels
		buffer_frames: config.buffer_frames
		packet_frames: config.packet_frames
		num_packets:   config.num_packets
	)
	if !saudio.is_valid() {
		return error('audio: sokol could not initialise an audio backend at ${config.sample_rate} Hz / ${config.channels} channels')
	}
	return AudioDevice{
		sample_rate:   saudio.sample_rate()
		channels:      saudio.channels()
		buffer_frames: saudio.buffer_frames()
		initialized:   true
		config:        config
	}
}

// new_audio_device is the convenience constructor kept for existing callers.
// Failures are returned in AudioDevice.last_error and leave initialized false;
// call open() to handle the same failures as errors.
pub fn new_audio_device(sample_rate int, channels int) AudioDevice {
	config := AudioConfig{
		sample_rate: sample_rate
		channels:    channels
	}
	return open(config) or {
		return AudioDevice{
			sample_rate:   config.sample_rate
			channels:      config.channels
			buffer_frames: config.buffer_frames
			initialized:   false
			config:        config
			last_error:    err.msg()
		}
	}
}

// push submits interleaved f32 frames to the backend and returns the number of
// frames it accepted. Argument errors are detected before touching the backend
// so they are reproducible without an audio device.
pub fn (d &AudioDevice) push(frames []f32, num_frames int) !int {
	if num_frames <= 0 {
		return error('audio: num_frames must be positive, got ${num_frames}')
	}
	if d.channels <= 0 {
		return error('audio: channels must be positive, got ${d.channels}')
	}
	needed := num_frames * d.channels
	if frames.len < needed {
		return error('audio: buffer too small: ${frames.len} samples for ${num_frames} frames x ${d.channels} channels (need ${needed})')
	}
	if !d.initialized {
		return error('audio: device is not open')
	}
	if !saudio.is_valid() {
		return error('audio: backend is no longer valid')
	}
	return saudio.push(frames.data, num_frames)
}

// get_sample_rate returns the rate negotiated at open time. It is a stored
// value, so it is safe to read even when no backend was acquired.
pub fn (d &AudioDevice) get_sample_rate() int {
	return d.sample_rate
}

// suspended reports whether an active backend is suspended. A closed device
// is reported as not suspended rather than querying a stale global backend.
pub fn (d &AudioDevice) suspended() bool {
	if !d.initialized || !saudio.is_valid() {
		return false
	}
	return saudio.suspended()
}

// is_open reports whether this device still has a live backend.
pub fn (d &AudioDevice) is_open() bool {
	return d.initialized && saudio.is_valid()
}

// shutdown releases the global backend if one is live. It is intentionally
// idempotent so cleanup callbacks can call it after an earlier close().
pub fn (d &AudioDevice) shutdown() {
	if saudio.is_valid() {
		saudio.shutdown()
	}
}

// close releases the backend and clears this device's state. Unlike shutdown,
// it fails when the device was never opened, which catches double-close bugs.
pub fn (mut d AudioDevice) close() ! {
	if !d.initialized || !saudio.is_valid() {
		return error('audio: device is not open')
	}
	saudio.shutdown()
	d.initialized = false
	d.last_error = ''
}
