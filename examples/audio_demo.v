module main

import rasmara.audio

fn main() {
	d := audio.new_audio_device(44100, 2)
	println(d.sample_rate)
	println(d.channels)
	d.shutdown()
}
