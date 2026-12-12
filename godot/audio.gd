extends Node

var sound_on := true
var laser: AudioStreamPlayer
var blast: AudioStreamPlayer
var music: AudioStreamPlayer
const GAME_THEME = preload("res://stage-one.ogg")


func _ready() -> void:
	laser = _player(_sample(false), -8.0)
	blast = _player(_sample(true), -5.0)
	music = _player(GAME_THEME, -10.0)
	music.max_polyphony = 1


func sync_music(active: bool, paused: bool) -> void:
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
