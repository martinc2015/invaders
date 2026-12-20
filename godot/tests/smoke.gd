extends SceneTree
## Run with godot --headless --path godot --script tests/smoke.gd.

const Level = preload("res://level.gd")
const MapLayout = preload("res://map_layout.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)


func _key(code: Key, active: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = active
	Input.parse_input_event(event)
	await process_frame


func _advance(level: Level, frames: int) -> void:
	for index in range(frames):
		level.step(1.0 / 60.0, 0.0, false)


func _hit_fleet_target(wave: Level) -> void:
	var box: Rect2 = wave.fleet[0].rect
	wave.lasers.append(Rect2(box.get_center() - Vector2(3, 0), Vector2(6, 17)))
	wave._advance_lasers(1.0 / 60.0)


func _pressure_wave(frames_between_kills: int, stage: int = 4) -> Level:
	var wave := Level.new()
	wave.reset(stage)
	wave.bomb_delay = 90.0
	wave.raider_arrival = 90.0
	# On each trial the same positions are shot; only the pace changes.
	for index in range(8):
		_hit_fleet_target(wave)
		_advance(wave, frames_between_kills)
	return wave


func _check_adaptive_final_wave() -> void:
	var fast := _pressure_wave(25)
	var steady := _pressure_wave(55)
	var slow := _pressure_wave(105)
	_check(fast.fleet.size() == 24 and steady.fleet.size() == 24 and slow.fleet.size() == 24
		and fast.score == steady.score and steady.score == slow.score,
		"las tres pruebas derriban la misma formación y suman lo mismo")
	_check(fast.final_wave_pressure > steady.final_wave_pressure + 0.15
		and steady.final_wave_pressure > slow.final_wave_pressure + 0.08,
		"la misma cantidad de derribos produce tres ritmos distintos según el tiempo")
	_check(fast.fleet_speed() > steady.fleet_speed() and steady.fleet_speed() > slow.fleet_speed(),
		"la velocidad de la formación crece con el ritmo de derribo")
	var gradual := Level.new()
	gradual.reset(4)
	gradual.bomb_delay = 90.0
	gradual.raider_arrival = 90.0
	for index in range(6):
		_hit_fleet_target(gradual)
		_advance(gradual, 24)
	_check(gradual.final_wave_pressure > 0.15 and gradual.final_wave_pressure < 0.75,
		"la dificultad ya cambia de forma gradual antes de ocho derribos")
	var before := fast.final_wave_pressure
	for touch in [false, true]:
		fast.touch_mode = touch
		slow.touch_mode = touch
		fast.bomb_delay = 1.0
		slow.bomb_delay = 1.0
		fast._fleet_fire(0.2)
		slow._fleet_fire(0.2)
		_check(fast.bomb_delay < slow.bomb_delay,
			"los disparos de la flota se adelantan con el ritmo rápido en ambos controles")
	fast._reset_raider()
	slow._reset_raider()
	fast.raider_arrival = 1.0
	slow.raider_arrival = 1.0
	fast._move_raider(0.2)
	slow._move_raider(0.2)
	_check(fast.raider_arrival < slow.raider_arrival,
		"la nave superior vuelve antes, sin generar dos naves a la vez")
	for wave in [fast, slow]:
		wave.raider = {"rect": Rect2(400, 25, 56, 24)}
		wave.raider_reload = 1.0
		wave._move_raider(0.2)
	_check(fast.raider_reload < slow.raider_reload, "la nave superior también dispara más seguido")
	fast.raider.clear()
	fast.raider_arrival = 90.0
	fast.bomb_delay = 90.0
	fast.phase = Level.Phase.RESPAWNING
	_advance(fast, 60)
	_check(is_equal_approx(fast.final_wave_pressure, before),
		"la animación de reaparición no se cuenta como tiempo de juego")
	fast.phase = Level.Phase.PLAYING
	_advance(fast, 60 * 6)
	_check(is_equal_approx(fast.final_wave_pressure, before) and fast.final_wave_pressure <= 1.0,
		"si para de derribar naves, se conserva la dificultad alcanzada")
	fast.reset(4)
	fast.score = 90000
	fast.raider = {"rect": Rect2(20, 25, 56, 24), "raider": true, "row": 0}
	fast.lasers.append(Rect2(Vector2(40, 35), Vector2(6, 17)))
	fast._advance_lasers(1.0 / 60.0)
	_advance(fast, 90)
	_check(fast.score == 91000 and fast.fleet.size() == 32 and fast.final_wave_pressure == 0.0,
		"reiniciar limpia la presión; ni el puntaje ni derribar la nave bonus la suben")


func _check_adaptive_early_waves() -> void:
	var previous_boost := 0.0
	for stage in range(1, 4):
		var fast := _pressure_wave(25, stage)
		var steady := _pressure_wave(55, stage)
		var slow := _pressure_wave(198, stage)
		_check(fast.score == steady.score and steady.score == slow.score
			and fast.fleet.size() == steady.fleet.size() and steady.fleet.size() == slow.fleet.size(),
			"nivel %d: mismos objetivos e idéntico puntaje" % stage)
		_check(fast.final_wave_pressure > steady.final_wave_pressure and steady.final_wave_pressure > 0.0
			and slow.final_wave_pressure == 0.0,
			"nivel %d: ritmo rápido y moderado suben distinto; el lento queda en base" % stage)
		var boost := fast.fleet_speed() / slow.fleet_speed() - 1.0
		_check(boost > previous_boost and boost < Level.PRESSURE_FLEET_SPEED - 1.0,
			"nivel %d: aumento de velocidad moderado y progresivo" % stage)
		previous_boost = boost
		for wave in [fast, slow]:
			wave.bomb_delay = 1.0
			wave._fleet_fire(0.2)
		_check(fast.bomb_delay < slow.bomb_delay, "nivel %d: la flota dispara más seguido" % stage)
		if stage == 1:
			fast.bomb_delay = 90.0
			fast.raider_arrival = 0.0
			_advance(fast, 1)
			_check(fast.raider.is_empty(), "nivel 1: no aparece la nave especial aun con presión")
		else:
			for wave in [fast, slow]:
				wave.raider.clear()
				wave.raider_arrival = 1.0
				wave._move_raider(0.2)
				wave.raider = {"rect": Rect2(400, 25, 56, 24)}
				wave.raider_reload = 1.0
				wave._move_raider(0.2)
			_check(fast.raider_arrival < slow.raider_arrival and fast.raider_reload < slow.raider_reload,
				"nivel %d: la nave especial vuelve y dispara más seguido" % stage)
		var pressure := fast.final_wave_pressure
		var kill_rate := fast._fleet_kill_rate
		fast.phase = Level.Phase.RESPAWNING
		_advance(fast, 30)
		_check(fast.final_wave_pressure == pressure and fast._fleet_kill_rate == kill_rate,
			"nivel %d: morir y reaparecer no alteran la medición" % stage)
		fast.phase = Level.Phase.PLAYING
		fast.bomb_delay = 90.0
		fast.raider.clear()
		fast.raider_arrival = 90.0
		_advance(fast, 180)
		_check(fast.final_wave_pressure == pressure and fast._fleet_kill_rate < kill_rate,
			"nivel %d: bajar el ritmo no reduce la dificultad" % stage)
		fast.phase = Level.Phase.WON
		_check(fast.next_stage() and fast.stage == stage + 1
			and fast.final_wave_pressure == 0.0 and fast._fleet_kill_rate == 0.0,
			"nivel %d: la siguiente oleada empieza con dificultad base" % stage)
		fast.final_wave_pressure = 1.0
		fast.reset(stage)
		_check(fast.final_wave_pressure == 0.0 and fast._fleet_kill_rate == 0.0,
			"nivel %d: una nueva partida no arrastra dificultad" % stage)


func _check_pressure_sustain() -> void:
	for stage in range(1, 5):
		var wave := Level.new()
		wave.reset(stage)
		wave.bomb_delay = 90.0
		wave.raider_arrival = 90.0
		var speed_gain: Array[float] = []
		var cadence_gain: Array[float] = []
		var phases: Array[float] = []
		for i in range(18):
			_hit_fleet_target(wave)
			_advance(wave, 43)
			if i + 1 in [6, 12, 18]:
				phases.append(wave.final_wave_pressure)
				var base: float = (55.0 + (i + 1) * 3.2) * Level.FLEET_SPEED[stage - 1]
				speed_gain.append(wave.fleet_speed() / base - 1.0)
				wave.bomb_delay = 1.0
				wave._fleet_fire(0.2)
				cadence_gain.append((1.0 - wave.bomb_delay) / 0.2 - 1.0)
				wave.bomb_delay = 90.0
		_check(phases.size() == 3 and phases[0] > 0.20 and phases[1] > phases[0] + 0.10 and phases[2] > phases[1] + 0.06,
			"nivel %d: la racha rápida aumenta la presión más de una vez" % stage)
		_check(speed_gain[0] > 0.08 and speed_gain[2] > 0.19 and speed_gain[2] > speed_gain[1] + 0.01,
			"nivel %d: la velocidad aumenta de forma perceptible y repetida" % stage)
		_check(cadence_gain[0] > 0.06 and cadence_gain[2] > 0.14 and cadence_gain[2] > cadence_gain[1] + 0.01,
			"nivel %d: la frecuencia de disparos sube de forma perceptible y repetida" % stage)
		var earned := wave.final_wave_pressure
		var accrued := wave._sustained_pressure
		_advance(wave, 180)
		_check(wave.final_wave_pressure == earned and wave._sustained_pressure == accrued,
			"nivel %d: esperar sin bajas no suma ni resta dificultad" % stage)
		wave.phase = Level.Phase.WON
		if stage < 4:
			_check(wave.next_stage() and wave._sustained_pressure == 0.0 and wave.final_wave_pressure == 0.0,
				"nivel %d: al avanzar, se reinicia también la presión acumulada" % stage)
		wave.reset(stage)
		_check(wave._sustained_pressure == 0.0 and wave.final_wave_pressure == 0.0,
			"nivel %d: una partida nueva no hereda acumulación" % stage)


func _check_pressure_pause(game: Control) -> void:
	var level: Level = game.level
	game._start(1)
	level.final_wave_pressure = 0.4
	level._fleet_kill_rate = 1.2
	game._toggle_pause()
	game._physics_process(0.5)
	_check(game.view == game.View.PAUSED and level.final_wave_pressure == 0.4 and level._fleet_kill_rate == 1.2,
		"la pausa no consume el tiempo activo ni baja la dificultad")
	game._show(game.View.COVER)


func _check_fifth_wave() -> void:
	var wave := Level.new()
	wave.reset(4)
	var fourth_speed := wave.fleet_speed()
	_check(wave.fleet.size() == 32 and not wave.fleet.any(func(a): return a.diver),
		"el cuarto conserva 32 enemigos sin picadores")
	wave.reset(5)
	_check(wave.fleet_speed() > fourth_speed and wave.fleet_speed() < fourth_speed * 1.08,
		"el quinto empieza un poco más rápido, sin un salto brusco")
	var authors := {}
	for cycle in range(3):
		wave.dive_timer = 0.0
		wave._move_divers(0.0)
		var active := wave.fleet.filter(func(a): return a.get("diving", false))
		if active.size() != 1:
			_check(false, "los picadores salen individualmente")
			return
		var pilot: Dictionary = active[0]
		authors[pilot.column] = true
		var before_shots := wave.bombs.size()
		wave._move_divers(2.0)
		wave._move_divers(1.8)
		_check(not pilot.diving and pilot.rect == pilot.home and wave.bombs.size() == before_shots + 1,
			"cada piloto vuelve a su puesto y dispara una sola vez por vuelta")
	_check(authors.size() == 3, "se turnan las tres naves distintas")
	var fifth: Dictionary = wave.fleet.back()
	var fifth_box: Rect2 = fifth.rect
	wave.lasers.append(Rect2(fifth_box.get_center() - Vector2(3, 0), Vector2(6, 17)))
	wave._advance_lasers(1.0 / 60.0)
	_check(wave.score > 0 and not wave.fleet.has(fifth), "derribar la quinta fila da puntos")
	wave.dive_timer = 0.0
	wave._move_divers(0.0)
	var pilot: Dictionary = wave.fleet.filter(func(a): return a.get("diving", false))[0]
	wave.fleet = [pilot]
	wave.bombs.clear()
	wave.raider_arrival = 90.0
	wave._move_divers(1.0)
	var box: Rect2 = pilot.rect
	var score_before := wave.score
	var rate_before := wave._fleet_kill_rate
	wave.lasers.append(Rect2(box.get_center() - Vector2(3, 0), Vector2(6, 17)))
	wave._advance_lasers(1.0 / 60.0)
	_check(wave.fleet.is_empty() and wave.score > score_before and wave._fleet_kill_rate > rate_before,
		"derribar un picador en vuelo cuenta para el puntaje, la flota y la dificultad")
	_advance(wave, 24)
	_check(wave.phase == Level.Phase.WON, "si el último es un picador, también termina el nivel")


func _start_tractor_test(wave: Level) -> void:
	wave.beam_timer = 0.0
	wave._move_tractor(0.0)


func _check_tractor_wave() -> void:
	var wave := Level.new()
	wave.reset(7)
	_check(wave.fleet.size() == 60 and wave.shields.is_empty(), "séptimo con 60 naves y sin escudo")
	var captors := wave.fleet.filter(func(a): return a.get("tractor", false))
	_check(captors.size() == 2, "hay exactamente dos captores")
	wave.dive_timer = 0.0
	wave._move_divers(0.01)
	_check(wave.fleet.filter(func(a): return a.get("diving", false)).size() == 2, "en el séptimo bajan en parejas escalonadas")
	wave._move_divers(3.8)
	_start_tractor_test(wave)
	var pilot: Dictionary = wave.beam_pilot
	_check(not pilot.is_empty(), "el primer captor inicia la maniobra")
	wave._move_tractor(Level.BEAM_WARNING * 0.75)
	_check(wave.beam_contact == 0.0 and wave.lives == 6, "el aviso no puede capturar")
	wave.ship.position.x = 20.0
	wave._move_tractor(Level.BEAM_WARNING * 0.3 + Level.BEAM_HOLD)
	_check(wave.beam_contact == 0.0 and wave.lives == 6, "salir del cono evita la captura")
	wave._move_tractor(2.0)
	_start_tractor_test(wave)
	_check(wave.beam_pilot != pilot, "los dos captores se turnan")
	wave.immunity = 0.5
	wave._move_tractor(Level.BEAM_WARNING + 0.05)
	wave._move_tractor(Level.BEAM_HOLD + 0.02)
	_check(wave.phase == Level.Phase.PLAYING and wave.lives == 6, "la inmunidad evita una recaptura")
	wave.immunity = 0.0
	var box: Rect2 = wave.beam_pilot.rect
	wave.lasers.append(Rect2(box.get_center() - Vector2(3, 0), Vector2(6, 17)))
	# Isolate targets so the test hits the exact active captain.
	wave.fleet = [wave.beam_pilot, pilot]
	wave._advance_lasers(1.0 / 60.0)
	_check(wave.beam_pilot.is_empty() and wave.fleet.size() == 1 and wave.lives == 6, "derribar el captor apaga el cono")
	_start_tractor_test(wave)
	wave._move_tractor(Level.BEAM_WARNING + 0.04)
	wave._move_tractor(Level.BEAM_HOLD)
	_check(wave.phase == Level.Phase.RESPAWNING and wave.lives == 5 and wave.capture_loss, "la abducción quita exactamente una reserva y activa su animación")
	_advance(wave, 91)
	_check(wave.phase == Level.Phase.PLAYING and wave.lives == 5 and wave.immunity > 0.0 and wave.beam_pilot.is_empty(),
		"después de la abducción reaparece una nave y el rayo queda apagado")
	wave.lives = 0
	wave.immunity = 0.0
	_start_tractor_test(wave)
	wave._move_tractor(Level.BEAM_WARNING + Level.BEAM_HOLD + 0.01)
	_advance(wave, 51)
	_check(wave.phase == Level.Phase.LOST and wave.lives == 0 and wave.defeat.contains("última nave"), "la última abducción provoca Game Over")
	wave.reset(6)
	_check(wave.beam_pilot.is_empty() and not wave.capture_loss and wave.shields.size() > 0, "reiniciar en otro nivel limpia captura y recupera la disposición de ese nivel")


func _check_mobile_descent() -> void:
	var wave := Level.new()
	for mobile in [false, true]:
		wave.touch_mode = mobile
		for stage in range(1, Level.LAST_STAGE + 1):
			wave.reset(stage)
			wave.direction = -1
			wave.fleet[0].rect.position.x = 22.0
			var original: float = wave.fleet[0].rect.position.y
			wave._move_fleet(1.0 / 60.0)
			var expected: int = [19, 19, 17 if mobile else 19, 19, 16, 13 if mobile else 15, 10 if mobile else 13][stage - 1]
			_check(wave.direction == 1 and wave.fleet[0].rect.position.y == original + expected,
				"descenso esperado en nivel %s (%s)" % [stage, "celu" if mobile else "escritorio"])


func _check_capture_input_and_audio(game: Control) -> void:
	game._start(7)
	var wave: Level = game.level
	wave.bomb_delay = 90.0
	_start_tractor_test(wave)
	wave._move_tractor(Level.BEAM_WARNING + 0.04)
	await _key(KEY_RIGHT, true)
	await _key(KEY_SPACE, true)
	_check(game._held("right") and game._held("fire"), "movimiento y disparo sostenidos antes de la captura")
	game.mute.pressed.emit()
	_check(not game.audio.tractor.playing, "silenciar corta el rayo activo")
	game.mute.pressed.emit()
	_check(game.audio.tractor.playing and not game.audio.tractor.stream_paused, "el mismo rayo vuelve a sonar al habilitar el audio")
	game._toggle_pause()
	game.mute.pressed.emit()
	game.mute.pressed.emit()
	_check(not game.audio.tractor.playing, "reactivar sonido en pausa no dispara el efecto")
	game._toggle_pause()
	_check(game.audio.tractor.playing and not game.audio.tractor.stream_paused, "reanudación recupera el rayo que fue silenciado en pausa")
	await _key(KEY_RIGHT, true)
	await _key(KEY_SPACE, true)
	game._hold_mouse("left", true)
	game.held_touch[1] = "right"
	game.mobile_nudge = 1.0
	game.mobile_nudge_time = 0.2
	wave._move_tractor(Level.BEAM_HOLD)
	_check(wave.capture_loss and wave.lives == 5 and game.audio.capture.playing and not game.audio.tractor.playing,
		"abducción pierde una reserva y cambia del rayo al efecto de captura")
	_check(game.held_keys.is_empty() and game.held_touch.is_empty() and game.held_mouse.is_empty()
		and game.mobile_nudge == 0.0 and game.mobile_nudge_time == 0.0, "abducción limpia todos los controles")
	await _key(KEY_RIGHT, false)
	await _key(KEY_SPACE, false)
	_advance(wave, 12)
	game.mute.pressed.emit()
	game.mute.pressed.emit()
	_check(game.audio.capture.playing and not game.audio.tractor.playing, "reactivar audio durante el ascenso solo recupera la captura")
	_advance(wave, 43)
	game.mute.pressed.emit()
	game.mute.pressed.emit()
	_check(not game.audio.capture.playing and not game.audio.tractor.playing, "no reinicia un efecto que ya terminó")
	_advance(wave, 45)
	var x := wave.ship.position.x
	for i in range(15):
		game._physics_process(1.0 / 60.0)
	_check(wave.phase == Level.Phase.PLAYING and wave.ship.position.x == x and wave.lasers.is_empty(),
		"al reaparecer no se mueve ni dispara sin entrada nueva")
	await _key(KEY_RIGHT, true)
	game._physics_process(1.0 / 60.0)
	await _key(KEY_SPACE, true)
	_check(wave.ship.position.x > x and not wave.lasers.is_empty(), "al reaparecer responde a mover y disparar de nuevo")
	await _key(KEY_RIGHT, false)
	await _key(KEY_SPACE, false)
	game._show(game.View.COVER)


func _check_custom_map() -> void:
	var layout := MapLayout.new()
	layout.number = 12
	layout.title = "Mapa de prueba"
	layout.background = 4
	layout.palette = 3
	layout.shield_color = 2
	layout.pieces.assign([
		{"kind": "shield", "x": 170, "y": 373},
		{"kind": "shield", "x": 355, "y": 373},
		{"kind": "shield", "x": 540, "y": 373},
		{"kind": "shield", "x": 720, "y": 373},
		{"kind": "dive5", "x": 210, "y": 102},
		{"kind": "tractor", "x": 490, "y": 107},
		{"kind": "upper", "x": 780, "y": 74},
	])
	var clone := MapLayout.new()
	_check(clone.load_json(layout.to_json()) == "" and clone.to_json() == layout.to_json(),
		"el JSON del editor conserva identificación, colores y piezas")
	var invalid_map = JSON.parse_string(layout.to_json())
	invalid_map.pieces.append({"kind": "shield", "x": 80, "y": 225})
	_check(clone.load_json(JSON.stringify(invalid_map)) != "" and clone.pieces.size() == 7,
		"importar una quinta barrera deja intacto el borrador")
	invalid_map.pieces[-1] = {"kind": "invasor", "x": 210, "y": 102}
	_check(clone.load_json(JSON.stringify(invalid_map)).contains("otra pieza"), "el editor rechaza solapamientos")
	invalid_map.pieces[-1] = {"kind": "invasor", "x": 900, "y": 414}
	_check(clone.load_json(JSON.stringify(invalid_map)).contains("líneas"), "el editor valida las dimensiones completas de la nave")

	var wave := Level.new()
	wave.reset_custom(layout)
	_check(wave.shields.size() == 76 and wave.fleet.size() == 2 and not wave.raider.is_empty()
		and wave.custom_background == 4 and wave.custom_palette == 3 and wave.custom_shield == 2,
		"la prueba coloca las piezas y aplica las preferencias visuales")
	var diver := wave.fleet[0]
	wave.dive_timer = 0.0
	wave._move_divers(1.85)
	_check(diver.diving and diver.shot_done and not wave.bombs.is_empty(), "el picador personalizado inicia la U y dispara")
	wave._move_divers(2.0)
	_check(not diver.diving and diver.rect == diver.home, "el picador personalizado vuelve a su posición")
	wave.beam_timer = 0.0
	wave._move_tractor(0.1)
	var captor_box: Rect2 = wave.beam_pilot.rect
	wave.lasers.append(Rect2(captor_box.get_center(), Vector2(6, 17)))
	wave._advance_lasers(1.0 / 60.0)
	_check(wave.beam_pilot.is_empty() and wave.fleet.size() == 1 and wave.score > 0, "derribar un captor del mapa cancela el rayo")
	layout.pieces.assign([{"kind": "upper", "x": 460, "y": 90}])
	wave.reset_custom(layout)
	wave.step(1.0 / 60.0, 0.0, true)
	_check(wave.phase == Level.Phase.PLAYING and not wave.lasers.is_empty(), "un mapa con solo nave superior se puede jugar")
	var upper_box: Rect2 = wave.raider.rect
	wave.lasers.append(Rect2(upper_box.get_center(), Vector2(6, 17)))
	wave._advance_lasers(1.0 / 60.0)
	_advance(wave, 25)
	_check(wave.phase == Level.Phase.WON and not wave.next_stage(), "la nave superior completa la prueba sin avanzar la campaña")


func _check_map_edit_tools(game: Control) -> void:
	var edit: Control = game.editor
	var stored: MapLayout = edit.map
	var fixture := MapLayout.new()
	fixture.pieces = [{"kind":"upper", "x":120, "y":50}, {"kind":"invasor", "x":340, "y":80}]
	for x in [26, 250, 580, 800]:
		fixture.pieces.append({"kind":"shield", "x":x, "y":365})
	edit.map = fixture
	var scale_factor: Vector2 = edit.board.size / MapLayout.FIELD
	edit._select("select")
	edit.edit_at(Vector2(148, 62) * scale_factor)
	_check(edit.selected_index == 0, "Seleccionar marca una nave colocada")
	edit.edit_at(Vector2(340, 72) * scale_factor)
	_check(fixture.pieces[0].x == 120 and edit.selected_index == 0, "mover sobre otra nave no modifica el mapa")
	edit.edit_at(Vector2(235, 122) * scale_factor)
	_check(fixture.pieces[0] == {"kind":"upper", "x":207.0, "y":110.0}, "se puede mover la nave superior sin saltarse el límite")
	_check(edit.clear_selection() and not edit.clear_selection(), "la selección se puede cancelar")
	edit.edit_at(Vector2(92, 401) * scale_factor)
	edit.edit_at(Vector2(150, 311) * scale_factor)
	_check(fixture.pieces[2].x == 84 and fixture.pieces.size() == 6, "se puede mover una de cuatro barreras sin crear una quinta")
	edit._select("erase")
	edit.edit_at(Vector2(235, 122) * scale_factor)
	_check(fixture.pieces.size() == 5 and fixture.pieces.all(func(piece): return piece.kind != "upper"), "el borrador solo elimina la pieza tocada")
	edit.edit_at(Vector2(235, 122) * scale_factor)
	_check(fixture.pieces.size() == 5, "el borrador no cambia el mapa al tocar espacio vacío")
	edit.map = stored
	edit._select("invasor")


func _check_editor_entry(game: Control) -> void:
	if not game.editor_access:
		_check(not game.editor_menu.visible and game.editor == null, "el menú normal solo muestra Jugar y Niveles")
		return
	game.editor_menu.pressed.emit()
	_check(game.view == game.View.EDITOR and game.editor.visible, "el acceso de autor abre el editor")
	_check_map_edit_tools(game)
	var stored: MapLayout = game.editor.map
	var fixture := MapLayout.new()
	fixture.pieces.assign([{"kind": "invasor", "x": 310, "y": 105}])
	game.editor.map = fixture
	var unlocked: int = game.highest_unlocked
	var seed_before: int = game.level.rng.state
	game.editor.test.pressed.emit()
	_check(game.view == game.View.LIVE and game.level.custom_map, "Probar mapa inicia una partida de autor")
	game.level.phase = Level.Phase.WON
	game._physics_process(1.0 / 60)
	_check(game.view == game.View.RESULT and game.next.text == "Volver al editor", "la victoria de prueba ofrece volver al editor")
	game.next.pressed.emit()
	_check(game.view == game.View.EDITOR and game.editor.map.pieces == fixture.pieces
		and game.highest_unlocked == unlocked and game.level.rng.state == seed_before,
		"volver conserva el borrador, el progreso y el estado aleatorio de campaña")
	game.editor.map = stored
	game._close_editor()


func _check_consecutive_projectile_hits() -> void:
	var wave := Level.new()
	wave.reset(2)
	wave.fleet = [{"rect": Rect2(200, 320, 49, 30), "row": 0, "column": 0}]
	wave.shields = [{"rect": Rect2(213, 353, 19, 18)}]
	wave.raider = {"rect": Rect2(196, 323, 56, 24), "row": 0, "raider": true}
	for i in range(3):
		wave.lasers.append(Rect2(220, 373, 6, 17))
	wave._advance_lasers(0.10)
	_check(wave.shields.is_empty() and wave.fleet.is_empty() and wave.raider.is_empty()
		and wave.lasers.is_empty() and wave.score == 1040,
		"tres disparos en un fotograma alcanzan barrera, invasor y nave superior una vez cada uno")
	wave.reset(2)
	var x := wave.ship.get_center().x
	wave.shields = [{"rect": Rect2(x - 9, 450, 19, 18)}]
	for i in range(2):
		wave.bombs.append(Rect2(x - 4, 437, 8, 15))
	wave._advance_bombs(0.12)
	_check(wave.shields.is_empty() and wave.bombs.is_empty()
		and wave.phase == Level.Phase.RESPAWNING and wave.lives == Level.STARTING_RESERVES - 1,
		"la segunda bomba atraviesa el bloque destruido y resta una reserva")


func _check_frame_smoothing(game: Control) -> void:
	const DT := 1.0 / 60.0
	const FRACTIONS := [0.0, 0.25, 0.5, 0.75, 1.0]
	game._start(7)
	var level: Level = game.level
	var art = game.art
	var alien: Dictionary = level.fleet[1]
	var start: Vector2 = alien.rect.position
	var laser := Rect2(620, 280, 6, 17)
	var bomb := Rect2(650, 270, 8, 15)
	level.lasers.assign([laser])
	level.bombs.assign([bomb])
	art.remember_motion(DT)
	level.step(DT, 1.0, false)
	var end: Vector2 = alien.rect.position
	var visible_motion := true
	for f: float in FRACTIONS:
		art.draw_fraction = f
		var at: Rect2 = art._visual_alien(alien)
		visible_motion = visible_motion and at.position.is_equal_approx(start.lerp(end, f))
	_check(visible_motion and not end.is_equal_approx(start) and alien.rect.position == end,
		"dibujar posiciones intermedias no altera la formación ni sus hitboxes")
	_check(not level.lasers.is_empty() and not level.bombs.is_empty()
		and art.existing_lasers.has(level.lasers[0]) and art.existing_bombs.has(level.bombs[0]),
		"la interpolación reconoce disparos existentes sin anticipar disparos nuevos")
	art.draw_fraction = 0.5
	_check(is_equal_approx(art._visual_age(0.2), 0.2 - DT * 0.5) and art._visual_age(0.0) == 0.0,
		"la explosión avanza por fotograma sin mostrar edades negativas")
	level._begin_ship_loss(false)
	art.remember_motion(DT)
	art.draw_fraction = 0.5
	_check(art._visual_alien(alien).position == end, "la formación no vibra mientras se pierde una nave")
	game._show(game.View.PAUSED)
	_check(art.motion_phase == -1 and art.draw_fraction == 1.0, "pausa y cambio de nivel invalidan la interpolación")
	game._show(game.View.COVER)


func _run() -> void:
	_check_consecutive_projectile_hits()
	_check_custom_map()
	_check_adaptive_final_wave()
	_check_adaptive_early_waves()
	_check_pressure_sustain()
	_check_fifth_wave()
	_check_tractor_wave()
	_check_mobile_descent()
	var game: Control = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	_check_frame_smoothing(game)
	_check_editor_entry(game)
	_check_pressure_pause(game)
	game.audio.beam_start()
	_check(game.audio.tractor.playing, "el efecto sintetizado empieza con el aviso")
	game.audio.sync_beam(false, true)
	_check(game.audio.tractor.stream_paused, "pausar silencia el rayo")
	game.audio.sync_beam(true, false)
	game.audio.beam_stop()
	_check(not game.audio.tractor.playing, "el sonido de rayo se corta al cancelar")
	game.audio.sound_on = false
	game.audio.capture_sound()
	_check(not game.audio.capture.playing, "la captura respeta el botón de sonido")
	game.audio.sound_on = true
	await _check_capture_input_and_audio(game)
	var level: Level = game.level
	_check(game.levels_menu.visible, "Niveles aparece en la portada")
	_check(is_equal_approx(game.levels_menu.position.x, game.play.position.x)
		and game.levels_menu.size.x == game.play.size.x and game.levels_menu.position.y > game.play.get_rect().end.y
		and game.hints.position.y > game.levels_menu.get_rect().end.y and game.footer.position.y > game.hints.get_rect().end.y,
		"Niveles queda centrado bajo Jugar, separado de controles y pie")
	game.play.grab_focus()
	await _key(KEY_DOWN, true)
	await _key(KEY_DOWN, false)
	_check(game.get_viewport().gui_get_focus_owner() == game.levels_menu, "Flecha abajo marca Niveles en portada")
	await _key(KEY_UP, true)
	await _key(KEY_UP, false)
	_check(game.get_viewport().gui_get_focus_owner() == game.play, "Flecha arriba vuelve a marcar Jugar")
	await _key(KEY_DOWN, true)
	await _key(KEY_DOWN, false)
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.LEVELS and not game.level_buttons[0].disabled and game.level_buttons[1].disabled
		and game.level_buttons[2].disabled and game.level_buttons[3].disabled, "solo el nivel 1 está habilitado al inicio")
	var columns_align := true
	for index in game.level_buttons.size():
		var number: Label = game.level_numbers[index]
		var name: Label = game.level_names[index]
		columns_align = columns_align and number.get_global_rect().position.x == game.level_numbers[0].get_global_rect().position.x
		columns_align = columns_align and name.get_global_rect().position.x == game.level_names[0].get_global_rect().position.x
		columns_align = columns_align and number.text == str(index + 1) and name.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
	_check(columns_align, "los siete números y nombres arrancan en dos columnas fijas")
	_check(not game.level_locks[0].visible and game.level_locks[1].visible
		and game.level_names[1].mouse_filter == Control.MOUSE_FILTER_IGNORE, "bloqueado queda a la derecha sin interferir con el botón")
	game._start_selected(2)
	_check(game.view == game.View.LEVELS, "no se puede entrar a un nivel bloqueado")
	await _key(KEY_DOWN, true)
	await _key(KEY_DOWN, false)
	_check(game.get_viewport().gui_get_focus_owner() == game.levels_back, "las flechas saltan niveles bloqueados")
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	_check(game.view == game.View.COVER, "Esc vuelve del selector al menú")
	game.play.grab_focus()
	_check(game.view == game.View.COVER and game.play.visible and game.art.opening, "escena real abre en la portada")
	_check(ProjectSettings.get_setting("display/window/size/mode") == Window.MODE_WINDOWED, "la configuración compartida deja fullscreen web al shell")
	var left_image: Image = game.left.icon.get_image()
	var right_image: Image = game.right.icon.get_image()
	_check(game.left.text.is_empty() and game.right.text.is_empty() and
		left_image.get_pixel(13, 10).a > 0.9 and left_image.get_pixel(18, 10).a < 0.1 and
		right_image.get_pixel(13, 10).a < 0.1 and right_image.get_pixel(18, 10).a > 0.9,
		"flechas hacia cada lado dibujadas sin depender de la fuente")
	_check(game.left.tooltip_text == "Mover a la izquierda" and game.right.tooltip_text == "Mover a la derecha", "descripción accesible de los controles laterales")
	var theme: AudioStreamOggVorbis = game.audio.music.stream
	_check(game.audio.music.playing and theme.loop and theme.get_length() > 130.0,
		"la pista adjunta completa empieza en portada y se repite")
	game.mute.pressed.emit()
	_check(not game.audio.music.playing, "silenciar en portada detiene la música")
	game.mute.pressed.emit()
	_check(game.audio.music.playing, "activar sonido en portada vuelve a reproducir la música")
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.LIVE and not game.play.visible, "Enter va directo de portada a nivel")
	_check(game.score_label.digits == "000000", "el tablero de flipper muestra solo números")
	level.score = 42
	game._update_hud()
	_check(game.score_label.digits == "000042", "el tablero redibuja el puntaje con seis dígitos")
	level.score = 0
	game._update_hud()
	_check(game.audio.music.playing and not game.audio.music.stream_paused, "la música de portada sigue al jugar")
	_check(level.lives == 6 and level.fleet.size() == 28 and level.shields.size() == 57, "primer nivel, seis reservas, 28 naves y tres escudos")
	_check(_shown_reserves(game) == 6 and game.life_icons.all(func(icon): return icon.texture == game.art.ship_texture),
		"se ven seis íconos pequeños de la nave del jugador")
	game._physics_process(1.0 / 60.0)
	_check(level.lasers.is_empty(), "en escritorio el disparo sigue siendo manual")

	for fire_key: Key in [KEY_ENTER, KEY_KP_ENTER, KEY_KP_0, KEY_KP_PERIOD]:
		level.laser_delay = 0.0
		level.lasers.clear()
		await _key(fire_key, true)
		_check(level.lasers.size() == 1 and game._held("fire"), "%s dispara y se puede mantener" % OS.get_keycode_string(fire_key))
		await _key(fire_key, false)
		_check(not game._held("fire"), "soltar %s deja de disparar" % OS.get_keycode_string(fire_key))
	level.laser_delay = 0.0
	level.lasers.clear()

	await _key(KEY_RIGHT, true)
	await _key(KEY_SPACE, true)
	_check(is_equal_approx(level.laser_delay, Level.LASER_INTERVAL), "el disparo manual conserva su cadencia")
	var initial_x := level.ship.position.x
	game._physics_process(1.0 / 60.0)
	_check(level.ship.position.x > initial_x and not level.lasers.is_empty(), "flechas y disparo a través de la escena")
	await _key(KEY_SPACE, false)
	await _key(KEY_RIGHT, false)
	var native_shot := InputEventScreenTouch.new()
	native_shot.position = game.fire.get_global_rect().get_center()
	native_shot.index = 2
	native_shot.pressed = true
	var native_left := InputEventScreenTouch.new()
	native_left.position = game.left.get_global_rect().get_center()
	native_left.index = 3
	native_left.pressed = true
	game._input(native_shot)
	game._input(native_left)
	_check(game._held("fire") and game._held("left"), "dos toques simultáneos en los controles visibles")
	native_shot.pressed = false
	native_left.pressed = false
	game._input(native_shot)
	game._input(native_left)
	_check(not game._held("fire") and not game._held("left"), "soltar ambos toques limpia la entrada")
	await _key(KEY_P, true)
	await _key(KEY_P, false)
	_check(game.view == game.View.PAUSED and game.next.visible, "P abre la pausa")
	_check(game.audio.music.stream_paused, "la música se pausa con el juego")
	_check(not game.result_detail.visible and game.result_title.text == "En pausa",
		"la pantalla de pausa no muestra el texto secundario")
	_check(game.pause_return.visible and game.pause_return.text == "Volver al menú"
		and game.pause_return.position.y > game.next.get_rect().end.y,
		"Volver al menú aparece debajo de Continuar")
	game.next.pressed.emit()
	_check(game.audio.music.playing and not game.audio.music.stream_paused, "continuar reanuda la música")
	_check(game.view == game.View.LIVE and level.lives == 6, "continuar conserva el estado")
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	_check(game.view == game.View.PAUSED and game.audio.music.stream_paused, "Esc pausa la partida")
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	_check(game.view == game.View.LIVE and not game.audio.music.stream_paused, "Esc reanuda la partida")
	game._pause_after_fullscreen_exit([])
	game._pause_after_fullscreen_exit([])
	_check(game.view == game.View.PAUSED, "salir del fullscreen web pausa sin alternar dos veces")
	game.next.pressed.emit()
	var sound_box := game.mute.get_rect() as Rect2
	game.mute.pressed.emit()
	_check(not game.audio.sound_on and game.mute.text == "Sonido: no", "el botón desactiva el sonido")
	_check(game.mute.get_rect() == sound_box and game.mute.size.x >= game.mute.get_combined_minimum_size().x + 10,
		"el recuadro de sonido no se deforma al cambiar a no")
	_check(not game.audio.music.playing, "silenciar detiene la música")
	game.mute.pressed.emit()
	_check(game.audio.sound_on and game.audio.laser.stream.data != game.audio.blast.stream.data, "PCM de disparo y explosión distintos")
	_check(game.audio.music.playing, "activar sonido vuelve a reproducir la música")
	var shot_pcm: PackedByteArray = game.audio.laser.stream.data
	var red_fx := Color("#ff3547")
	_check(shot_pcm.size() > 2000 and game.art.MINT != red_fx, "muestra láser diferenciada y arte de proyectil rojo")

	level.reset()
	level.bomb_delay = 99
	level.ship.position.x = 243 - level.ship.size.x * 0.5
	level.fire()
	_advance(level, 16)
	_check(level.shields.size() == 56 and level.lasers.is_empty() and level.score == 0, "disparo propio quita un segmento al primer impacto")
	_check(not _segment_exists(level, 234, 406) and _segment_exists(level, 234, 388), "impacto propio va de abajo hacia arriba")
	level.fire()
	_advance(level, 16)
	level.fire()
	_advance(level, 16)
	level.fire()
	_advance(level, 14)
	_check(level.shields.size() == 54 and not level.lasers.is_empty() and level.lasers[0].end.y < 370, "un disparo posterior atraviesa la brecha")

	level.reset()
	level.bomb_delay = 99
	level.ship.position.x = 691 - level.ship.size.x * 0.5
	for hit in range(3):
		level.bombs.append(Rect2(691, 340, 8, 15))
		_advance(level, 30)
	_check(level.shields.size() == 54 and level.lives == 6 and level.bombs.is_empty(), "tres bombas se consumen en tres segmentos antes de herir")
	level.bombs.append(Rect2(691, 340, 8, 15))
	_advance(level, 43)
	_check(level.lives == 5, "una bomba atraviesa la brecha y resta una vida")
	game._update_hud()
	_check(_shown_reserves(game) == 5, "se oculta una navecita al gastar una reserva")

	level.reset()
	level.fleet[-1].rect.position.x = 889
	level.fleet[-1].rect.size.x = 49
	var prior_height: float = level.fleet[0].rect.position.y
	level.step(0.05, 0.0, false)
	_check(level.direction == -1 and level.fleet[0].rect.position.y > prior_height, "la flota baja al rebotar")
	level.fleet[0].rect.position.y = Level.DEFENSE
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.RESULT and game.result_title.text == "GAME OVER", "cruzar la defensa muestra Game Over")
	_check(game.audio.music.playing and game.audio.music.stream == theme, "la misma pista sigue en Game Over")
	game.next.pressed.emit()
	_check(game.view == game.View.COVER and game.play.visible and not game.hud.visible, "el botón de Game Over vuelve al menú principal")
	_check(game.audio.music.stream == theme and game.audio.music.playing, "la pista sigue al volver al menú")
	game.play.pressed.emit()
	_check(level.lives == 6 and level.shields.size() == 57 and game.view == game.View.LIVE, "Jugar inicia una partida nueva con seis reservas")

	level.ship.position.x = 352.0
	level.fleet.clear()
	level.fleet.append({"rect": Rect2(level.ship.position.x, 358, 49, 30), "row": 0, "column": 0})
	level.fire()
	_advance(level, 10)
	_check(level.score == 40 and level.fleet.is_empty() and not level.bursts.is_empty(), "último impacto suma puntaje y crea una explosión antes del final")
	_advance(level, 26)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.STAGE_CLEAR and game.result_title.text == "¡Felicitaciones!" and level.stage == 1,
		"el último enemigo del nivel 1 da paso a las felicitaciones")
	level.lives = 2
	level.shields.pop_back()
	game._physics_process(1.0)
	_check(game.view == game.View.STAGE_CLEAR, "la felicitación da tiempo a leer")
	_check(game.audio.music.playing and not game.audio.music.stream_paused and game.audio.music.stream == theme,
		"la pista sigue durante la felicitación")
	game._physics_process(2.0)
	_check(game.view == game.View.LIVE and level.stage == 2 and level.score == 40 and level.lives == 2
		and level.shields.size() == 38 and game.art._in_nebula(), "nivel 2 automático: conserva puntaje y reservas, cambia la paleta y repone escudos")
	_check(game.highest_unlocked == 2, "llegar al nivel 2 lo habilita sin tener que ganarlo")
	_check(game.audio.music.playing and not game.audio.music.stream_paused
		and game.audio.music.stream == theme,
		"el nivel 2 continúa la misma pista sin reemplazar el audio")
	_check(game.art.nebula_textures[0].get_image().get_data() != game.art.invader_texture.get_image().get_data(),
		"la segunda flota tiene nuevos sprites")
	var wave_one := Level.new()
	wave_one.reset()
	var start_one: float = wave_one.fleet[0].rect.position.x
	var start_two: float = level.fleet[0].rect.position.x
	wave_one.step(0.05, 0.0, false)
	level.step(0.05, 0.0, false)
	_check(level.fleet[0].rect.position.x - start_two > wave_one.fleet[0].rect.position.x - start_one,
		"la formación del nivel 2 es más rápida")
	_check(level.raider_arrival > 0.0 and level.raider_arrival <= 8.0 and wave_one.raider.is_empty(),
		"la nave sorpresa no aparece en el primer nivel")
	level.bomb_delay = 99.0
	level.raider_arrival = 0.0
	var old_bomb_count := level.bombs.size()
	for tick in range(165):
		level._move_raider(1.0 / 60.0)
	_check(not level.raider.is_empty() and level.bombs.size() >= old_bomb_count + 2,
		"la nave sorpresa cruza y dispara varias veces de forma independiente")
	var bonus_box: Rect2 = level.raider.rect
	level.lasers.append(Rect2(bonus_box.get_center().x - 3, bonus_box.position.y + 4, 6, 17))
	level._advance_lasers(1.0 / 60.0)
	_check(level.raider.is_empty() and level.score == 1040 and level.fleet.size() == 28,
		"derribar la nave sorpresa suma 1000 sin quitar enemigos a la formación")
	_check(game.audio.coin.playing and game.audio.coin.stream.data != game.audio.blast.stream.data
		and game.audio.coin.stream.get_length() < 0.20, "la nave activa un tintineo de moneda corto y distinto")
	_check(level.bursts.any(func(burst): return burst.raider) and Level.RAIDER_POPUP_TIME > Level.BLAST_TIME,
		"el premio de 1000 queda visible más tiempo que la explosión")
	level.raider_arrival = 0.0
	level._move_raider(1.0 / 60.0)
	level.fleet = [{"rect": Rect2(455, 348, 49, 30), "row": 0, "column": 0}]
	level.laser_delay = 0.0
	level.fire()
	_advance(level, 44)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.STAGE_CLEAR and game.result_detail.text.contains("Pasaste el nivel 2"),
		"el nivel 2 termina sin esperar a la nave opcional y anuncia el nivel 3")
	game.next.pressed.emit()
	_check(game.view == game.View.LIVE and level.stage == 3 and level.score == 1080 and level.lives == 2
		and level.fleet.size() == 32 and level.shields.size() == 38 and game.art._in_crimson(),
		"el tercer nivel es carmesí, tiene 32 enemigos, dos escudos y conserva la partida")
	_check(Level.FLEET_SPEED[2] > Level.FLEET_SPEED[1] and Level.BOMB_CADENCE[2].y < Level.BOMB_CADENCE[1].y,
		"la última flota se mueve y dispara más seguido")
	_check(game.art.RED_SHIELD[1].r > game.art.RED_SHIELD[1].g * 2.0, "los escudos del nivel 3 son rojos")
	_check(game.audio.music.stream == theme and game.audio.music.playing, "el tema continúa también en el tercer nivel")
	level.fleet = [{"rect": Rect2(455, 348, 49, 30), "row": 0, "column": 0}]
	level.laser_delay = 0.0
	level.fire()
	_advance(level, 44)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.STAGE_CLEAR and game.result_detail.text.contains("Núcleo Índigo"),
		"el tercer nivel anuncia Núcleo Índigo")
	var score_at_transition: int = level.score
	game._physics_process(4.0)
	_check(game.view == game.View.LIVE and level.stage == 4 and level.score == score_at_transition and level.lives == 2
		and level.fleet.size() == 32 and game.art._in_indigo(),
		"el nivel 4 empieza automáticamente, cambia de paleta y conserva el puntaje y las reservas")
	_check(Level.FLEET_SPEED[3] > Level.FLEET_SPEED[2] and Level.BOMB_CADENCE[3].y < Level.BOMB_CADENCE[2].y,
		"la flota del nivel 4 se mueve y dispara más seguido que la del nivel 3")
	_check(level.shields.size() == 19 and level.shields.all(func(tile): return tile.rect.position.x >= 325 and tile.rect.end.x <= 458)
		and game.art.PURPLE_SHIELD[1].b > game.art.PURPLE_SHIELD[1].r and game.art.PURPLE_SHIELD[1].r > game.art.PURPLE_SHIELD[1].g,
		"hay una sola barrera violeta, fuera de la línea inicial de disparo")
	level.lasers.append(Rect2(389, 447, 6, 17))
	level._advance_lasers(0.05)
	level.bombs.append(Rect2(389, 343, 8, 15))
	level._advance_bombs(0.1)
	_check(level.shields.size() == 17, "el escudo violeta es destructible desde ambos lados")
	_check(game.audio.music.stream == theme and game.audio.music.playing, "continúa la misma pista en el nivel 4")
	_check(level.raider_arrival >= 3.2 and level.raider_arrival <= 6.0,
		"la nave sorpresa llega más temprano en el nivel 4")
	var return_matches := true
	for i in range(36):
		level._reset_raider()
		return_matches = return_matches and level.raider_arrival >= 6.8 and level.raider_arrival <= 10.9
	_check(return_matches, "los siguientes cruces del nivel 4 ocurren más seguido")
	_check(game.art.raider_texture.get_image().get_pixel(0, 0).a == 0.0
		and game.art.raider_glow.gradient.get_color(1).a == 0.0, "la nave y su halo tienen bordes transparentes")
	level.fleet = [{"rect": Rect2(418, 312, 49, 30), "row": 0, "column": 0}]
	level.shields.clear()
	level.laser_delay = 0.0
	level.fire()
	_advance(level, 52)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.STAGE_CLEAR and level.stage == 4 and game.highest_unlocked == 4,
		"ganar el nivel 4 inicia transición, con el quinto bloqueado hasta entrar")
	game._physics_process(game.STAGE_CLEAR_TIME + 0.1)
	_check(level.fleet.size() == 40 and level.shields.size() == 19 and game.highest_unlocked == 5, "el nivel 5 suma una fila y conserva un escudo")
	_check(level.fleet.filter(func(alien): return alien.diver).size() == 3, "hay tres picadores")
	level.dive_timer = 0.0
	level._move_divers(0.0)
	var diver: Dictionary = level.fleet.filter(func(alien): return alien.get("diving", false))[0]
	var home: Rect2 = diver.home
	level._move_divers(0.95)
	var first_x: float = diver.rect.position.x - home.position.x
	level._move_divers(1.9)
	var second_x: float = diver.rect.position.x - home.position.x
	_check(first_x * second_x < 0 and diver.shot_done, "la picada cruza la formación y dispara")
	level._move_divers(0.95)
	_check(not diver.diving and diver.rect == diver.home, "la nave regresa a su puesto")
	level.fleet = [{"rect": Rect2(418, 312, 49, 30), "row": 0, "column": 0}]
	level.shields.clear()
	level.laser_delay = 0.0
	level.fire()
	_advance(level, 52)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.STAGE_CLEAR and level.stage == 5 and game.highest_unlocked == 5, "el sexto queda bloqueado hasta entrar")
	game._physics_process(game.STAGE_CLEAR_TIME + 0.1)
	_check(level.stage == 6 and level.fleet.size() == 48 and game.highest_unlocked == 6, "el sexto tiene 48 naves y se desbloquea al entrar")
	_check(level.fleet.filter(func(alien): return alien.diver).size() == 5, "el sexto tiene cinco pilotos")
	_check(game.art._in_verdant() and not game.art._in_eclipse(), "el sexto tiene paleta propia")
	level.fleet = [{"rect": Rect2(418, 312, 49, 30), "row": 0, "column": 0}]
	level.shields.clear()
	level.laser_delay = 0.0
	level.fire()
	_advance(level, 52)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.STAGE_CLEAR and level.stage == 6 and game.highest_unlocked == 6,
		"el séptimo queda bloqueado hasta la transición")
	game._physics_process(game.STAGE_CLEAR_TIME + 0.1)
	_check(level.stage == 7 and game.highest_unlocked == 7 and game.art._in_rift(), "entrar al séptimo lo desbloquea")
	level.fleet = [{"rect": Rect2(418, 312, 49, 30), "row": 0, "column": 0}]
	level.laser_delay = 0.0
	level.fire()
	_advance(level, 52)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.CREDITS and level.stage == 7 and game.credits_background.visible
		and game.credits_background.color == Color.BLACK and not game.next.visible,
		"ganar el nivel 7 abre directamente un único texto sobre negro")
	_check(game.credit_lines.size() == 7 and game.credit_lines[0].text == "LA BATALLA HA TERMINADO"
		and game.credit_lines[1].text == "La galaxia está a salvo... por ahora."
		and game.credit_lines[2].text == "Miles de invasores fueron derrotados y, contra todo pronóstico, sobreviviste.",
		"el principio del texto conserva el relato en su orden")
	_check(game.credit_lines[3].text == "Completaste los 7 niveles"
		and game.credit_lines[4].text == ("Puntuación final: %06d" % level.score)
		and game.credit_lines[5].text == "Que la fuerza y los FPS te acompañen."
		and game.credit_lines[6].text.contains("no sos tan manco y ganaste!"),
		"puntaje y despedida forman parte del mismo texto sin agradecimientos")
	_check(game.credit_lines[0].get_theme_font_size("font_size") == 49
		and game.credit_lines[6].get_theme_font_size("font_size") == 39, "los créditos de escritorio conservan el tamaño")
	game._city_from_web(["Córdoba, Argentina"])
	_check(game.credit_lines[6].text.contains("En Córdoba, Argentina no son tan mancos."),
		"la ciudad aparece en la despedida sin alterar el resto del texto")
	game._begin_credits()
	_check(game.credit_lines[6].text == game.DEFAULT_FAREWELL, "una partida nueva no conserva la ubicación anterior")
	var old_y: float = game.credit_lines[0].position.y
	game._physics_process(2.0)
	_check(game.credit_lines[0].position.y < old_y and game.audio.music.stream == theme and game.audio.music.playing,
		"el título también asciende y la música sigue durante los créditos")
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.CREDITS and not game.next.visible, "Enter no vuelve al menú antes de que pasen los créditos")
	game._physics_process(15.0)
	_check(game.credit_lines[6].is_visible_in_tree() and not game.next.visible, "la despedida sube sin mostrar ningún botón")
	game._physics_process(3.0)
	_check(game.view == game.View.COVER and game.play.visible and game.levels_menu.visible
		and not game.credits_background.visible and not game.next.visible,
		"al terminar los créditos vuelve automáticamente al menú sin mostrar OK")
	game.levels_menu.pressed.emit()
	_check(game.level_buttons.all(func(button): return not button.disabled), "al llegar al séptimo, todos los niveles quedan accesibles")
	game.level_buttons[2].pressed.emit()
	_check(game.view == game.View.LIVE and level.stage == 3 and level.score == 0 and level.lives == 6,
		"elegir nivel 3 inicia una partida nueva sin restaurar el puntaje ni las reservas viejas")
	_check(game.highest_unlocked == 7, "jugar un nivel anterior no vuelve a bloquear el séptimo")
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	await _key(KEY_DOWN, true)
	await _key(KEY_DOWN, false)
	_check(game.get_viewport().gui_get_focus_owner() == game.pause_return, "las flechas enfocan Volver al menú")
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.COVER and game.highest_unlocked == 7 and not game.pause_return.visible,
		"Volver al menú desde pausa conserva los niveles desbloqueados")
	game.play.grab_focus()
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.LIVE and level.stage == 1 and level.lives == 6 and level.fleet.size() == 28
		and level.shields.size() == 57 and level.score == 0, "volver a jugar empieza desde cero")
	_check(game.audio.music.stream == theme and game.audio.music.playing, "volver a jugar inicia otra vez la pista adjunta")

	level.bomb_delay = 99
	var shown := [_shown_reserves(game)]
	for hit in range(7):
		if hit > 0:
			for tick in range(177):
				game._physics_process(1.0 / 60.0)
			_check(game.view == game.View.LIVE and level.phase == Level.Phase.PLAYING,
				"reaparece antes del siguiente impacto, incluso cuando quedan cero reservas")
		level.bombs.append(Rect2(level.ship.get_center().x, level.ship.position.y - 12, 8, 15))
		game._physics_process(1.0 / 60.0)
		shown.append(_shown_reserves(game))
	_check(shown == [6, 5, 4, 3, 2, 1, 0, 0], "los iconos bajan de 6 a 0 y nunca se cuenta una reserva negativa")
	_check(level.phase == Level.Phase.RESPAWNING and game.view == game.View.LIVE, "la última nave también explota antes de Game Over")
	for tick in range(40):
		game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.RESULT and level.lives == 0 and level.defeat == "Te quedaste sin vidas."
		and game.result_title.text == "GAME OVER" and game.next.text == "Volver al menú", "recién al séptimo impacto aparece Game Over")
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.COVER and game.play.visible, "Enter en Game Over vuelve al menú sin reiniciar")
	_check_respawn(game)
	_check_mobile(game)
	await _check_all_reserve_icons_fit(game)
	_test_gamepad(game)
	game.free()
	await process_frame
	print("%d comprobaciones; %d fallos" % [checks, failures])
	quit(1 if failures else 0)

func _check_all_reserve_icons_fit(game: Control) -> void:
	for profile in [[false, Vector2(960, 660)], [true, Vector2(960, 1820)], [true, Vector2(1450, 660)]]:
		game.mobile_web = profile[0]
		game.size = profile[1]
		game._start()
		await process_frame
		var icons_fit := _shown_reserves(game) == 6
		var previous_right: float = game.score_label.get_global_rect().end.x
		for icon in game.life_icons:
			var box: Rect2 = icon.get_global_rect()
			icons_fit = icons_fit and box.size.x > 0 and box.position.x >= previous_right
			previous_right = box.end.x
		_check(icons_fit and previous_right <= game.pause.get_global_rect().position.x,
			"seis iconos sin solaparse con el marcador ni con la pausa en %s" % profile[1])


func _shown_reserves(game: Control) -> int:
	return game.life_icons.filter(func(icon): return icon.visible).size()

func _check_respawn(game: Control) -> void:
	game._start()
	var dt := 1.0 / 60.0
	var level: Level = game.level
	level.score = 170
	level.fleet.pop_back()
	level.shields.pop_front()
	level.ship.position.x = 230
	var old_pos := level.ship.get_center()
	level.bomb_delay = 99.0
	level.bombs.append(Rect2(600, 440, 8, 15))
	level.bombs.append(Rect2(old_pos.x - 4, level.ship.position.y - 12, 8, 15))
	level.fire()
	game._physics_process(dt)
	var fleet_snapshot: Array = level.fleet.duplicate(true)
	var shield_snapshot: Array = level.shields.duplicate(true)
	_check(level.phase == Level.Phase.RESPAWNING and level.death_center == old_pos and level.lives == 5
		and level.bombs.is_empty() and level.lasers.is_empty(), "la nave explota donde recibió el impacto y se limpia la pantalla de proyectiles")
	for tick in range(30):
		level.step(dt, 1, true)
	game._physics_process(dt)
	_check(_shown_reserves(game) == 5 and not game.panel.visible, "la explosión ocurre sin cartel y queda una navecita menos")
	_check(level.phase == Level.Phase.RESPAWNING and level.ship.get_center() == old_pos and level.lasers.is_empty(),
		"no se mueve ni dispara durante la espera aunque tenga pulsados los controles")
	_check(level.fleet == fleet_snapshot and level.shields == shield_snapshot and level.score == 170,
		"durante la espera se conservan la flota, los escudos y el puntaje")
	game._toggle_pause()
	var elapsed: float = level.death_elapsed
	game._physics_process(1.0)
	_check(level.death_elapsed == elapsed, "pausar congela también la reaparición")
	game._toggle_pause()
	for tick in range(80):
		if level.phase == Level.Phase.PLAYING:
			break
		game._physics_process(dt)
	_check(level.phase == Level.Phase.PLAYING and level.ship.position == Level.SHIP_START and level.immunity > 0.0
		and level.lives == 5, "la nave reaparece protegida en el centro con cinco reservas")
	_check(level.fleet == fleet_snapshot and level.shields == shield_snapshot and level.score == 170,
		"la reaparición no reinicia la misma partida")
	for tick in range(12):
		level.step(dt, -1, true)
	_check(level.ship.position.x < Level.SHIP_START.x and not level.lasers.is_empty(), "la nave recupera movimiento y disparo")

func _check_phone_layout(game: Control) -> void:
	var initial_size := game.size
	var initial_points: int = game.level.score
	var initial_stage: int = game.level.stage
	var initial_reserves: int = game.level.lives
	var initial_ship: Rect2 = game.level.ship
	for viewport in [Vector2(960, 1820), Vector2(1450, 660), Vector2(960, 1680)]:
		game.size = viewport
		game._layout()
		var field := Rect2(game.art.field_offset,
			Level.FIELD * Vector2(game.art.field_scale, game.art.field_scale * game.art.field_aspect))
		var viewport_rect := Rect2(Vector2.ZERO, viewport)
		_check(viewport_rect.encloses(field) and not game.pause.get_rect().intersects(field)
			and not game.mute.get_rect().intersects(field) and not game.footer.get_rect().intersects(field),
			"arena, pausa, sonido y pie quedan separados al girar %s" % viewport)
		if viewport.y > viewport.x:
			_check(field.size.y >= field.size.x * 0.90 and field.size.x > viewport.x * 0.95
				and game.mobile_hint.visible, "el campo vertical aprovecha el ancho y gana altura")
		else:
			_check(field.size.y > viewport.y * 0.80 and field.size.x > viewport.x * 0.77
				and not game.mobile_hint.visible, "el campo horizontal aprovecha la altura sin desperdiciar ancho")
	_check(game.level.score == initial_points and game.level.stage == initial_stage
		and game.level.lives == initial_reserves and game.level.ship == initial_ship,
		"el cambio de orientación no reinicia ni altera la partida")
	game.size = initial_size
	game._layout()


func _check_overlapping_mobile_touches(game: Control) -> void:
	const DT := 1.0 / 60.0
	for direction in [-1, 1]:
		for release_first in [false, true]:
			game._start()
			var first := InputEventScreenTouch.new()
			first.index = 1
			first.position = Vector2(game.size.x * (0.2 if direction < 0 else 0.8), game.size.y * 0.55)
			first.pressed = true
			var second := InputEventScreenTouch.new()
			second.index = 2
			second.position = Vector2(game.size.x - first.position.x, first.position.y)
			second.pressed = true
			game._input(first)
			game._input(second)
			var start_x: float = game.level.ship.position.x
			game._physics_process(DT)
			_check(is_equal_approx(start_x, game.level.ship.position.x), "dos direcciones opuestas se neutralizan")
			var released: InputEventScreenTouch = first if release_first else second
			var remaining: InputEventScreenTouch = second if release_first else first
			released.pressed = false
			game._input(released)
			game._physics_process(DT)
			_check((game.level.ship.position.x - start_x) * direction * (-1 if release_first else 1) > 0.0,
				"al soltar un dedo, el otro recupera el control")
			remaining.pressed = false
			game._input(remaining)
			var stopped_x: float = game.level.ship.position.x
			for tick in 10:
				game._physics_process(DT)
			_check(is_equal_approx(stopped_x, game.level.ship.position.x), "soltar ambos dedos no deja movimiento pendiente")


func _check_mobile_touch_respawn(game: Control) -> void:
	const DT := 1.0 / 60.0
	for scenario in ["mantener", "deslizar", "soltar", "cancelar", "nuevo"]:
		game._start(7)
		var wave: Level = game.level
		wave.bomb_delay = 90.0
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.position = Vector2(game.size.x * 0.8, game.size.y * 0.55)
		touch.pressed = true
		if scenario != "nuevo":
			game._input(touch)
		# Exercise the same signal and respawn path as a hit or an abduction.
		wave._begin_ship_loss(scenario == "deslizar")
		var before: float = wave.ship.position.x
		for frame in 12:
			game._physics_process(DT)
		_check(is_equal_approx(wave.ship.position.x, before) and wave.lasers.is_empty(),
			"durante la animación de respawn no se mueve ni dispara: " + scenario)
		var direction := 1.0
		match scenario:
			"deslizar":
				var drag := InputEventScreenDrag.new()
				drag.index = touch.index
				drag.position = Vector2(game.size.x * 0.2, touch.position.y)
				game._input(drag)
				direction = -1.0
			"soltar", "cancelar":
				touch.pressed = false
				touch.canceled = scenario == "cancelar"
				game._input(touch)
				direction = 0.0
			"nuevo":
				game._input(touch)
		for frame in 90:
			if wave.phase != Level.Phase.RESPAWNING:
				break
			game._physics_process(DT)
		var x := wave.ship.position.x
		game._physics_process(DT)
		var change := wave.ship.position.x - x
		_check(wave.phase == Level.Phase.PLAYING and (change * direction > 0.0 if direction != 0.0 else is_zero_approx(change)),
			"respawn móvil respeta el estado real del dedo: " + scenario)
	game._toggle_pause()
	_check(game.held_touch.is_empty(), "pausa limpia el toque conservado por el respawn")
	game._start()


func _check_mobile(game: Control) -> void:
	var desktop_music: float = game.audio.music.volume_db
	var effect_levels := Vector3(game.audio.laser.volume_db, game.audio.blast.volume_db, game.audio.coin.volume_db)
	game.mobile_web = true
	game._start()
	_check_phone_layout(game)
	_check_overlapping_mobile_touches(game)
	_check_mobile_touch_respawn(game)
	game._begin_credits()
	_check(game.credit_lines[0].get_theme_font_size("font_size") == 61
		and game.credit_lines[6].get_theme_font_size("font_size") == 49, "los créditos en celular crecen 25%")
	game._city_from_web(["Córdoba, Argentina"])
	_check(game.credit_lines[6].get_theme_font_size("font_size") == 39
		and game.credit_lines[6].text.contains("Córdoba, Argentina"), "el saludo con ubicación también crece en celular")
	game._start()
	_check(not game.art.reuse_space, "el escritorio mantiene las estrellas animadas")
	game.art.enable_mobile_rendering()
	game.art._process(0.0)
	_check(game.art.space_layer.show_behind_parent and game.art.cached_space_stage == 1,
		"el celular reutiliza la capa de espacio detrás de la arena")
	var cached_area: Vector2 = game.art.cached_space_size
	game.size += Vector2(120, 0)
	game._layout()
	game.art._process(0.0)
	_check(game.art.cached_space_size != cached_area and game.art.cached_space_size == game.size,
		"la capa de espacio se vuelve a preparar al cambiar el tamaño")
	game.size -= Vector2(120, 0)
	game._layout()
	var mobile_gain: float = db_to_linear(game.audio.music.volume_db) / db_to_linear(-2.478175)
	_check(is_equal_approx(desktop_music, -10.0) and is_equal_approx(mobile_gain, 1.30),
		"la música sube otro 30% sobre el volumen móvil anterior y escritorio queda igual")
	_check(Vector3(game.audio.laser.volume_db, game.audio.blast.volume_db, game.audio.coin.volume_db) == effect_levels,
		"los efectos mantienen el mismo volumen en celular")
	var dt := 1.0 / 60.0
	game._physics_process(dt)
	_check(not game.level.lasers.is_empty() and not game.left.visible and not game.right.visible and not game.fire.visible,
		"en móvil dispara sin tocar y se ocultan los botones redundantes")
	_check(is_equal_approx(game.level.laser_delay, 0.30), "el intervalo móvil queda entre la cadencia anterior y la de escritorio")
	var level: Level = game.level
	_check(level.touch_mode and level.ship.get_center().x == Level.MOBILE_LEVEL_ONE_CENTER
		and level.bomb_delay > Level.FIRST_BOMB_DELAY[0], "el celular empieza en el hueco y recibe un poco menos de presión")
	# Disable enemy shots only in this fixture to isolate damage from the player's autofire.
	level.bomb_delay = 99.0
	for tick in range(60):
		game._physics_process(dt)
	_check(level.shields.size() == 57, "el disparo móvil en reposo no agujerea el escudo central")
	level.bombs.append(Rect2(level.ship.get_center().x - 4, level.ship.position.y - 12, 8, 15))
	game._physics_process(dt)
	for tick in range(90):
		game._physics_process(dt)
	_check(level.phase == Level.Phase.PLAYING and level.ship.get_center().x == Level.MOBILE_LEVEL_ONE_CENTER,
		"el reinicio tras una muerte vuelve al carril sin escudo")
	game._start()
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	touch.position = game.pause.get_global_rect().get_center()
	touch.pressed = true
	game._input(touch)
	_check(game.held_touch.is_empty(), "tocar un botón de la interfaz no mueve la nave")
	touch.position = game.art.field_offset + Vector2(12, 96)
	var start_x: float = game.level.ship.position.x
	game._input(touch)
	touch.pressed = false
	game._input(touch)
	game._physics_process(dt)
	_check(game.level.ship.position.x < start_x and game.held_touch.is_empty(), "un toque corto a la izquierda también mueve")
	for tick in 10:
		game._physics_process(dt)
	var left_x: float = game.level.ship.position.x
	touch.position.x = game.size.x - 20
	touch.pressed = true
	game._input(touch)
	for tick in 12:
		game._physics_process(dt)
	_check(game.level.ship.position.x > left_x + 50.0, "mantener a la derecha mueve hacia la derecha")
	touch.pressed = false
	game._input(touch)
	var stopped: float = game.level.ship.position.x
	game._physics_process(dt)
	_check(is_equal_approx(game.level.ship.position.x, stopped), "soltar después de mantener detiene la nave")
	game._show(game.View.PAUSED)
	var cooldown: float = game.level.laser_delay
	var shots: int = game.level.lasers.size()
	for tick in 30:
		game._physics_process(dt)
	_check(is_equal_approx(game.level.laser_delay, cooldown) and game.level.lasers.size() == shots, "en pausa el disparo automático no avanza")


func _gamepad_button(game, code: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 1
	event.button_index = code
	event.pressed = pressed
	game._input(event)


func _gamepad_tap(game, code: JoyButton) -> void:
	_gamepad_button(game, code, true)
	_gamepad_button(game, code, false)


func _gamepad_axis(game, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 1
	event.axis = axis
	event.axis_value = value
	game._input(event)


func _test_gamepad(game) -> void:
	const DT := 1.0 / 60.0
	game.mobile_web = false
	game._show(game.View.COVER)
	game.play.grab_focus()
	_gamepad_tap(game, JOY_BUTTON_DPAD_DOWN)
	_check(game.get_viewport().gui_get_focus_owner() == game.levels_menu, "cruceta navega a Niveles")
	_gamepad_button(game, JOY_BUTTON_A, true)
	_check(game.view == game.View.LEVELS, "A abre el selector de niveles")
	_gamepad_button(game, JOY_BUTTON_A, true)
	_check(game.view == game.View.LEVELS, "mantener A no confirma dos pantallas seguidas")
	_gamepad_button(game, JOY_BUTTON_A, false)
	_gamepad_tap(game, JOY_BUTTON_B)
	_check(game.view == game.View.COVER, "B vuelve del selector a la portada")
	_gamepad_axis(game, JOY_AXIS_LEFT_Y, -0.83)
	_check(game.get_viewport().gui_get_focus_owner() == game.play, "stick vertical elige Jugar")
	_gamepad_axis(game, JOY_AXIS_LEFT_Y, 0.0)
	_gamepad_tap(game, JOY_BUTTON_A)
	_check(game.view == game.View.LIVE and game.level.lasers.is_empty(), "A inicia sin disparo accidental")
	var center: float = game.level.ship.position.x
	_gamepad_axis(game, JOY_AXIS_LEFT_X, 0.25)
	game._physics_process(DT)
	_check(is_equal_approx(game.level.ship.position.x, center), "zona muerta evita la deriva del stick")
	_gamepad_tap(game, JOY_BUTTON_A)
	_check(game.level.lasers.size() == 1, "A dispara el láser")
	_gamepad_axis(game, JOY_AXIS_LEFT_X, 0.85)
	for tick in range(10):
		game._physics_process(DT)
	_check(game.level.ship.position.x > center + 40.0, "stick horizontal mueve la nave")
	_gamepad_axis(game, JOY_AXIS_LEFT_X, 0.0)
	_gamepad_button(game, JOY_BUTTON_DPAD_LEFT, true)
	var right_x: float = game.level.ship.position.x
	for tick in range(9):
		game._physics_process(DT)
	_check(game.level.ship.position.x < right_x - 30.0, "cruceta mueve la nave en sentido opuesto")
	_gamepad_button(game, JOY_BUTTON_DPAD_LEFT, false)
	_gamepad_tap(game, JOY_BUTTON_START)
	_check(game.view == game.View.PAUSED, "Start pausa la partida")
	_gamepad_tap(game, JOY_BUTTON_START)
	_check(game.view == game.View.LIVE, "Start reanuda la partida")
	_gamepad_button(game, JOY_BUTTON_DPAD_RIGHT, true)
	_gamepad_button(game, JOY_BUTTON_A, true)
	game._pad_connection_changed(1, false)
	_check(not game._held("right") and not game._held("fire"), "desconectar limpia movimiento y disparo")
	_gamepad_axis(game, JOY_AXIS_LEFT_X, -0.85)
	game._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not game._held("left") and game.pad_device == -1, "perder foco limpia el mando")
	_gamepad_tap(game, JOY_BUTTON_START)
	_gamepad_tap(game, JOY_BUTTON_DPAD_DOWN)
	_gamepad_tap(game, JOY_BUTTON_A)
	_check(game.view == game.View.COVER, "desde Pausa se puede volver al menú con mando")


func _segment_exists(level: Level, x: float, y: float) -> bool:
	for segment in level.shields:
		if segment.rect.position == Vector2(x, y):
			return true
	return false
