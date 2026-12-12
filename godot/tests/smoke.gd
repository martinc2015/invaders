extends SceneTree
## Run with godot --headless --path godot --script tests/smoke.gd.

const Level = preload("res://level.gd")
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


func _run() -> void:
	var game: Control = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var level: Level = game.level
	_check(game.view == game.View.COVER and game.play.visible and game.art.opening, "escena real abre en la portada")
	_check(ProjectSettings.get_setting("display/window/size/mode") == Window.MODE_WINDOWED, "la configuración compartida deja fullscreen web al shell")
	_check(game.left.text == "←" and game.right.text == "→", "controles laterales con flechas visibles")
	_check(game.left.tooltip_text == "Mover a la izquierda" and game.right.tooltip_text == "Mover a la derecha", "descripción accesible de los controles laterales")
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	_check(game.view == game.View.LIVE and not game.play.visible, "Enter va directo de portada a nivel")
	_check(level.lives == 3 and level.fleet.size() == 28 and level.shields.size() == 38, "nivel único, tres vidas, 28 naves y dos escudos")

	await _key(KEY_RIGHT, true)
	await _key(KEY_SPACE, true)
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
	game.next.pressed.emit()
	_check(game.view == game.View.LIVE and level.lives == 3, "continuar conserva el estado")
	game.mute.pressed.emit()
	_check(not game.audio.sound_on and game.mute.text == "Sonido: no", "mute de los dos efectos")
	game.mute.pressed.emit()
	_check(game.audio.sound_on and game.audio.laser.stream.data != game.audio.blast.stream.data, "PCM de disparo y explosión distintos")
	var shot_pcm: PackedByteArray = game.audio.laser.stream.data
	var red_fx := Color("#ff3547")
	_check(shot_pcm.size() > 2000 and game.art.MINT != red_fx, "muestra láser diferenciada y arte de proyectil rojo")

	level.reset()
	level.bomb_delay = 99
	level.ship.position.x = 243 - level.ship.size.x * 0.5
	level.fire()
	_advance(level, 16)
	_check(level.shields.size() == 37 and level.lasers.is_empty() and level.score == 0, "disparo propio quita un segmento al primer impacto")
	_check(not _segment_exists(level, 234, 406) and _segment_exists(level, 234, 388), "impacto propio va de abajo hacia arriba")
	level.fire()
	_advance(level, 16)
	level.fire()
	_advance(level, 16)
	level.fire()
	_advance(level, 14)
	_check(level.shields.size() == 35 and not level.lasers.is_empty() and level.lasers[0].end.y < 370, "un disparo posterior atraviesa la brecha")

	level.reset()
	level.bomb_delay = 99
	level.ship.position.x = 691 - level.ship.size.x * 0.5
	for hit in range(3):
		level.bombs.append(Rect2(691, 340, 8, 15))
		_advance(level, 30)
	_check(level.shields.size() == 35 and level.lives == 3 and level.bombs.is_empty(), "tres bombas se consumen en tres segmentos antes de herir")
	level.bombs.append(Rect2(691, 340, 8, 15))
	_advance(level, 43)
	_check(level.lives == 2, "una bomba atraviesa la brecha y resta una vida")

	level.reset()
	level.fleet[-1].rect.position.x = 889
	level.fleet[-1].rect.size.x = 49
	var prior_height: float = level.fleet[0].rect.position.y
	level.step(0.05, 0.0, false)
	_check(level.direction == -1 and level.fleet[0].rect.position.y > prior_height, "la flota baja al rebotar")
	level.fleet[0].rect.position.y = Level.DEFENSE
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.RESULT and game.result_title.text == "Fin de partida", "cruzar la defensa muestra derrota")
	game.next.pressed.emit()
	_check(level.lives == 3 and level.shields.size() == 38, "el botón reinicia tras perder")

	level.fleet.clear()
	level.fleet.append({"rect": Rect2(level.ship.position.x, 358, 49, 30), "row": 0, "column": 0})
	level.fire()
	_advance(level, 10)
	_check(level.score == 40 and level.fleet.is_empty() and not level.bursts.is_empty(), "último impacto suma puntaje y crea una explosión antes del final")
	_advance(level, 26)
	game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.RESULT and game.result_title.text == "¡Victoria!" and level.fleet.is_empty(), "una victoria termina el único nivel")
	game.next.pressed.emit()
	_check(game.view == game.View.LIVE and level.lives == 3 and level.fleet.size() == 28 and level.shields.size() == 38 and level.score == 0, "reiniciar desde la victoria restaura el nivel completo")

	level.bomb_delay = 99
	for life in range(3):
		level.immunity = 0
		level.bombs.append(Rect2(level.ship.get_center().x, level.ship.position.y - 12, 8, 15))
		game._physics_process(1.0 / 60.0)
	_check(game.view == game.View.RESULT and level.lives == 0 and level.defeat == "Te quedaste sin vidas.", "tres impactos sin cobertura también causan derrota")
	game.free()
	await process_frame
	print("%d comprobaciones; %d fallos" % [checks, failures])
	quit(1 if failures else 0)


func _segment_exists(level: Level, x: float, y: float) -> bool:
	for segment in level.shields:
		if segment.rect.position == Vector2(x, y):
			return true
	return false
