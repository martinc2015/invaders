extends Node

var sound_on := true
var laser: AudioStreamPlayer
var blast: AudioStreamPlayer
var music: AudioStreamPlayer
var nebula_theme: AudioStreamWAV
const STAGE_ONE_THEME = preload("res://stage-one.ogg")

const MUSIC_RATE := 16000
const MUSIC_BEAT := 0.53
# Am(add9), Fmaj7, Cmaj7 and Em7: an original eight-bar orbit.
const MUSIC_CHORDS := [
	[45, 60, 64, 71], [41, 60, 64, 69], [48, 59, 64, 67], [40, 59, 62, 67],
]
const MUSIC_PATTERN := [1, 2, 3, 2, 1, 3, 2, 3, 1, 3, 2, 1, 2, 3, 2, 1]


func _ready() -> void:
	laser = _player(_sample(false), -8.0)
	blast = _player(_sample(true), -5.0)
	nebula_theme = _music_loop()
	music = _player(STAGE_ONE_THEME, -10.0)
	music.max_polyphony = 1


func sync_music(live: bool, paused: bool, stage: int) -> void:
	if not sound_on or not (live or paused):
		music.stop()
		music.stream_paused = false
	elif live:
		var theme: AudioStream = STAGE_ONE_THEME if stage == 1 else nebula_theme
		if music.stream != theme:
			music.stop()
			music.stream = theme
		music.volume_db = -10.0 if stage == 1 else -15.0
		music.stream_paused = false
		if not music.playing:
			music.play()
	elif music.playing:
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


func _pitch(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


func _music_loop() -> AudioStreamWAV:
	const STEP_FRAMES := int(MUSIC_RATE * MUSIC_BEAT * 0.5)
	const CHORD_FRAMES := STEP_FRAMES * 16
	const COUNT := CHORD_FRAMES * 4
	var pcm := PackedByteArray()
	pcm.resize(COUNT * 2)
	var frequencies := PackedFloat32Array()
	for chord in MUSIC_CHORDS:
		for note in chord:
			frequencies.append(_pitch(note))
	for frame in range(COUNT):
		@warning_ignore("integer_division")
		var chord_offset := (frame / CHORD_FRAMES) * 4
		var chord_frame := frame % CHORD_FRAMES
		var local := float(chord_frame) / MUSIC_RATE
		var t := float(frame) / MUSIC_RATE
		var swelling := minf(1.0, minf(local, float(CHORD_FRAMES - chord_frame) / MUSIC_RATE) * 7.0)
		var bass := sin(TAU * frequencies[chord_offset] * local)
		var pad := 0.15 * bass
		for voice in range(1, 4):
			var phase := TAU * frequencies[chord_offset + voice] * local
			pad += 0.08 * sin(phase + 0.3 * sin(phase * 2.0 + t * 1.7 + voice))
		var pulse := 0.0
		for echo in range(2):
			# Wrap one eighth-note of echo through the seam of the loop.
			var delayed := posmod(frame - echo * STEP_FRAMES, COUNT)
			@warning_ignore("integer_division")
			var step := (delayed % CHORD_FRAMES) / STEP_FRAMES
			@warning_ignore("integer_division")
			var note: int = (delayed / CHORD_FRAMES) * 4 + MUSIC_PATTERN[step]
			var age := float(delayed % STEP_FRAMES) / MUSIC_RATE
			var envelope := minf(1.0, age * 130.0) * pow(1.0 - age / (float(STEP_FRAMES) / MUSIC_RATE), 2.0)
			var wave := TAU * frequencies[note] * 2.0 * age
			pulse += (sin(wave) + 0.19 * sin(wave * 2.01)) * envelope * (0.19 if echo == 0 else 0.06)
		pcm.encode_s16(frame * 2, int((pad * swelling + pulse) * 32767.0))
	var loop := AudioStreamWAV.new()
	loop.format = AudioStreamWAV.FORMAT_16_BITS
	loop.mix_rate = MUSIC_RATE
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = COUNT
	loop.data = pcm
	return loop
