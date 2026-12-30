# SPDX-License-Identifier: MIT
extends Node
## Autoload "Sfx": sintesis efek suara prosedural dan pool AudioStreamPlayer.
## Tidak butuh file audio apa pun; semua nada dibuat saat runtime.

const POOL_SIZE := 10
const MIX_RATE := 22050

var muted := false

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0


func _ready() -> void:
	_streams = {
		"hit": _synth([520.0, 1040.0], 0.09, "square", 0.32),
		"wall": _synth([300.0], 0.07, "tri", 0.30),
		"serve": _synth([440.0, 660.0], 0.14, "tri", 0.30),
		"click": _synth([720.0], 0.045, "square", 0.20),
		"score_good": _synth([660.0, 880.0, 1320.0], 0.36, "tri", 0.40),
		"score_bad": _synth([220.0, 165.0], 0.36, "sine", 0.42),
		"win": _synth([523.0, 659.0, 784.0, 1047.0], 0.8, "sine", 0.50),
		"lose": _synth([330.0, 262.0, 196.0], 0.9, "sine", 0.45),
	}
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func play(sound: StringName, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if muted:
		return
	var stream: AudioStreamWAV = _streams.get(sound)
	if stream == null:
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.play()


func toggle_mute() -> bool:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	return muted


func _synth(freqs: Array, duration: float, shape: String, volume: float) -> AudioStreamWAV:
	var sample_count := int(MIX_RATE * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var t := float(i) / float(MIX_RATE)
		var envelope := pow(1.0 - float(i) / float(sample_count), 1.8)
		var attack := minf(1.0, t / 0.004)
		var sample := 0.0
		for freq in freqs:
			var phase := fmod(t * float(freq), 1.0)
			match shape:
				"sine":
					sample += sin(TAU * t * float(freq))
				"square":
					sample += (1.0 if phase < 0.5 else -1.0) * 0.6
				"tri":
					sample += 4.0 * absf(phase - 0.5) - 1.0
		sample = sample / float(freqs.size()) * envelope * attack * volume
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	stream.data = data
	return stream
