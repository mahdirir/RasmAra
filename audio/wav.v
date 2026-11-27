// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// rasmara.audio WAV loading (PCM). Pure V.
module audio

import os
import encoding.binary

// WavData holds decoded PCM samples.
pub struct WavData {
pub:
	sample_rate     int
	num_channels    int
	bits_per_sample int
	samples_f32     []f32
}

// load_wav parses a PCM WAV file into f32 samples in [-1,1].
pub fn load_wav(path string) !WavData {
	data := os.read_bytes(path) or { return error('audio: cannot read wav: ${err}') }
	if data.len < 44 {
		return error('audio: wav too short')
	}
	if data[0].ascii_str() + data[1].ascii_str() + data[2].ascii_str() + data[3].ascii_str() != 'RIFF' {
		return error('audio: not a RIFF/WAVE file')
	}
	if data[8].ascii_str() + data[9].ascii_str() + data[10].ascii_str() + data[11].ascii_str() != 'WAVE' {
		return error('audio: not a WAVE file')
	}
	// find fmt + data chunks
	mut num_channels := 1
	mut sample_rate := 44100
	mut bits_per_sample := 16
	mut audio_format := 1
	mut pcm_data := []u8{}
	mut off := 12
	for off + 8 <= data.len {
		chunk_id := data[off].ascii_str() + data[off + 1].ascii_str() + data[off + 2].ascii_str() + data[off + 3].ascii_str()
		chunk_size := int(binary.little_endian_u32_at(data, off + 4))
		chunk_start := off + 8
		if chunk_start + chunk_size > data.len {
			break
		}
		if chunk_id == 'fmt ' {
			audio_format = int(binary.little_endian_u16_at(data, chunk_start))
			num_channels = int(binary.little_endian_u16_at(data, chunk_start + 2))
			sample_rate = int(binary.little_endian_u32_at(data, chunk_start + 4))
			bits_per_sample = int(binary.little_endian_u16_at(data, chunk_start + 14))
		} else if chunk_id == 'data' {
			pcm_data = data[chunk_start..chunk_start + chunk_size].clone()
		}
		off = chunk_start + chunk_size
	}
	if audio_format != 1 {
		return error('audio: only PCM wav supported')
	}
	if pcm_data.len == 0 {
		return error('audio: no data chunk')
	}
	mut samples := []f32{}
	match bits_per_sample {
		8 {
			for b in pcm_data {
				samples << (f32(b) - 128.0) / 128.0
			}
		}
		16 {
			mut i := 0
			for i + 1 < pcm_data.len {
				s := binary.little_endian_u16_at(pcm_data, i)
				// u16 -> i16
				sval := i16(s)
				samples << f32(sval) / 32768.0
				i += 2
			}
		}
		24 {
			mut i := 0
			for i + 2 < pcm_data.len {
				mut s24 := int(pcm_data[i]) | (int(pcm_data[i + 1]) << 8) | (int(pcm_data[i + 2]) << 16)
				if s24 & 0x800000 != 0 {
					s24 = s24 | int(0xff000000)
				}
				samples << f32(s24) / 8388608.0
				i += 3
			}
		}
		32 {
			mut i := 0
			for i + 3 < pcm_data.len {
				s := binary.little_endian_u32_at(pcm_data, i)
				samples << f32(int(s)) / 2147483648.0
				i += 4
			}
		}
		else {
			return error('audio: unsupported bits_per_sample ${bits_per_sample}')
		}
	}
	return WavData{
		sample_rate:     sample_rate
		num_channels:    num_channels
		bits_per_sample: bits_per_sample
		samples_f32:     samples
	}
}
