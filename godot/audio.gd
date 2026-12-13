extends Node

var sound_on := true
var laser: AudioStreamPlayer
var blast: AudioStreamPlayer
var coin: AudioStreamPlayer
var tractor: AudioStreamPlayer
var capture: AudioStreamPlayer
var music: AudioStreamPlayer
const MUSIC_DB := -10.0
const MOBILE_MUSIC_DB := -0.1993080 # 30% more amplitude than the previous -2.478175 dB.
const GAME_THEME = preload("res://stage-one.ogg")


func _ready() -> void:
	laser = _player(_sample(false), -8.0)
	blast = _player(_sample(true), -5.0)
	coin = _player(_coin_sample(), -10.0)
	tractor = _player(_beam_sample(false), -8.0)
	capture = _player(_beam_sample(true), -5.0)
	tractor.max_polyphony = 1
	capture.max_polyphony = 1
	music = _player(GAME_THEME, MUSIC_DB)
	music.max_polyphony = 1


func sync_music(active: bool, paused: bool, mobile: bool) -> void:
	music.volume_db = MOBILE_MUSIC_DB if mobile else MUSIC_DB
	if not sound_on or not (active or paused):
		music.stop()
		music.stream_paused = false
	elif active:
		if music.stream_paused:
			music.stream_paused = false
		if not music.playing:
			music.play()
	elif music.playing and not music.stream_paused:
		music.stream_paused = true


func shot() -> void:
	if sound_on:
		laser.play()


func explosion() -> void:
	if sound_on:
		blast.play()


func bonus_coin() -> void:
	if sound_on:
		coin.play()


func beam_start(from_position: float = 0.0) -> void:
	if sound_on and from_position < tractor.stream.get_length():
		tractor.play(from_position)


func beam_stop() -> void:
	tractor.stop()


func capture_sound(from_position: float = 0.0) -> void:
	if sound_on and from_position < capture.stream.get_length():
		capture.play(from_position)


func sync_beam(active: bool, paused: bool) -> void:
	for effect in [tractor, capture]:
		if not sound_on or not (active or paused):
			effect.stop()
			effect.stream_paused = false
		else:
			effect.stream_paused = paused


func _beam_sample(pull: bool) -> AudioStreamWAV:
	const RATE := 22050
	var seconds := 0.79 if pull else 2.31
	var frames := roundi(seconds * RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var phase := 0.0
	for i in range(frames):
		var t := float(i) / RATE
		var wobble := sin(TAU * (5.7 if pull else 4.4) * t)
		var pitch := lerpf(775.0, 460.0, t / seconds) + wobble * 145.0 if pull else 1100.0 + wobble * 265.0 + sin(TAU * 1.35 * t) * 87.0
		phase += TAU * pitch / RATE
		var gate := 0.67 + 0.33 * pow(0.5 + 0.5 * sin(TAU * (9.6 if pull else 7.3) * t), 2.0)
		var env := minf(1.0, t * 34.0) * minf(1.0, (seconds - t) * 11.0)
		var wave := sin(phase) * 0.67 + sin(phase * 2.0) * 0.19 + sin(phase * 3.0) * 0.11
		pcm.encode_s16(i * 2, int(wave * gate * env * 19000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream


func _coin_sample() -> AudioStreamWAV:
	const RATE := 22050
	const NOTE_FRAMES := [1103, 2205]
	const PITCHES := [987.77, 1318.51]
	var pcm := PackedByteArray()
	pcm.resize((NOTE_FRAMES[0] + NOTE_FRAMES[1]) * 2)
	var offset := 0
	for index in range(2):
		var count: int = NOTE_FRAMES[index]
		var pitch: float = PITCHES[index]
		for frame in range(count):
			var phase := TAU * pitch * frame / RATE
			var env := minf(1.0, frame / 44.0) * pow(1.0 - float(frame) / count, 1.55)
			var wave := sin(phase) * 0.72 + sin(phase * 2.0) * 0.22 + sin(phase * 3.0) * 0.06
			pcm.encode_s16((offset + frame) * 2, int(wave * env * 23000.0))
		offset += count
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = RATE
	sample.data = pcm
	return sample


func _player(sample: AudioStream, gain: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = sample
	player.volume_db = gain
	player.max_polyphony = 4
	add_child(player)
	return player


func _sample(explosion: bool) -> AudioStreamWAV:
	const RATE := 22050
	var length := 0.235 if explosion else 0.10
	var count := int(length * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 211
	var phase := 0.0
	var softened_noise := 0.0
	for frame in range(count):
		var progress := float(frame) / count
		var frequency := lerpf(170, 47, progress) if explosion else lerpf(1320, 290, progress)
		phase += frequency / RATE
		var tone := sin(phase * TAU)
		if explosion:
			softened_noise = lerpf(softened_noise, rng.randf_range(-1, 1), 0.43)
			tone = tone * 0.36 + softened_noise * 0.64
		else:
			var bite := sin(phase * TAU * 2.04 + progress * 2.6)
			tone = tone * 0.64 + bite * 0.36
		var attack := minf(1.0, float(frame) / 40.0)
		var envelope := attack * pow(1.0 - progress, 2.5) * 0.65
		pcm.encode_s16(frame * 2, int(tone * envelope * 32767.0))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = RATE
	sample.data = pcm
	return sample
