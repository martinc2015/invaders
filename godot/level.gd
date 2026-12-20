extends RefCounted
## The level runs independently of rendering, input devices, and audio.

signal player_fired
signal alien_destroyed
signal raider_destroyed
signal player_hit
signal beam_opened
signal beam_closed
signal ship_captured

const Map = preload("res://map_layout.gd")
const FIELD := Vector2(960, 520)
const DEFENSE := 450.0
const FLEET_SIZE := 28
const LAST_STAGE := 7
const STAGE_NAMES := ["Órbita Cero", "Nebulosa Violeta", "Cinturón Carmesí", "Núcleo Índigo", "Órbita Errante", "Mundo Esmeralda", "Umbral Violeta"]
const FLEET_SPEED := [1.0, 1.18, 1.33, 1.43, 1.49, 1.52, 1.54]
const FIRST_BOMB_DELAY := [1.2, 1.0, 0.88, 0.82, 0.80, 0.72, 0.78]
const BOMB_CADENCE := [Vector2(1.0, 1.27), Vector2(0.80, 1.04), Vector2(0.72, 0.92), Vector2(0.67, 0.87), Vector2(0.67, 0.87), Vector2(0.60, 0.78), Vector2(0.66, 0.86)]
const BEAM_WARNING := 0.86
const BEAM_WINDOW := 1.45
const BEAM_HOLD := 0.34
const BEAM_HALF_WIDTH := 53.0
const CAPTURE_TRAVEL := 0.79
const DIVE_SHOT_LINE := 388.0
const LASER_SPEED := 655.0
const BOMB_SPEED := 220.0
const BLAST_TIME := 0.32
# Estimate recent fleet kills per active second. A single kill adds only a
# small amount. Sustained fast kills can raise the pressure more than once.
const PRESSURE_MEMORY := 4.0
const PRESSURE_LOW_RATE := 0.45
const PRESSURE_HIGH_RATE := 1.40
const PRESSURE_FLEET_SPEED := 1.40
const MOBILE_PRESSURE_FLEET_SPEED := 1.21
const PRESSURE_BOMB_INTERVAL := 0.73
const MOBILE_PRESSURE_BOMB_INTERVAL := 0.81
const PRESSURE_RAIDER_INTERVAL := 0.85
const PRESSURE_RAIDER_GAP := 0.68
## Full pressure in the finale, with a gentler ramp in the opening waves.
const EARLY_PRESSURE_SCALE := [0.62, 0.74, 0.87, 1.0, 1.0, 1.0, 1.0]
const PRESSURE_SUSTAIN_GAIN := 0.055
const RAIDER_AWARD := 1000
const RAIDER_POPUP_TIME := 0.90
const SHIP_SIZE := Vector2(52, 29)
const LASER_INTERVAL := 0.185
const PLAYER_BLAST_TIME := 0.55
const RESPAWN_TIME := 1.45
const RESPAWN_IMMUNITY := 1.35
const STARTING_RESERVES := 6
const MOBILE_BOMB_INTERVAL_SCALE := 1.16
const MOBILE_LEVEL_ONE_CENTER := 370.0
const SHIP_START := Vector2((FIELD.x - SHIP_SIZE.x) * 0.5, 472)
const SHIELD_PATTERN := ["..###..", ".#####.", "#######", "##...##"]

enum Phase { PLAYING, RESPAWNING, WON, LOST }
var phase := Phase.PLAYING
var stage := 1
var touch_mode := false
var custom_map := false
var custom_fleet_size := 0
var custom_background := 7
var custom_palette := 7
var custom_shield := 0
var raider: Dictionary = {}
var raider_arrival := 0.0
var raider_reload := 0.0
var raider_direction := 1.0
var raider_clock := 0.0
var score := 0
var lives := STARTING_RESERVES  # Spare ships; does not count the one in play.
var defeat := ""
var ship := Rect2()
var fleet: Array[Dictionary] = []
var shields: Array[Dictionary] = []
var lasers: Array[Rect2] = []
var bombs: Array[Rect2] = []
var bursts: Array[Dictionary] = []
var direction := 1
var immunity := 0.0
var laser_delay := 0.0
var bomb_delay := 0.0
var death_center := Vector2.ZERO
var death_elapsed := 0.0
var final_hit := false
var rng := RandomNumberGenerator.new()
var final_wave_pressure := 0.0
var _fleet_kill_rate := 0.0
var _sustained_pressure := 0.0
var dive_timer := 2.5
var dive_cursor := 0
var beam_pilot: Dictionary = {}
var beam_timer := 4.0
var beam_age := 0.0
var beam_contact := 0.0
var beam_goal := Vector2.ZERO
var beam_cursor := 0
var capture_loss := false
var capture_target := Vector2.ZERO


func reset(start_stage: int = 1) -> void:
	custom_map = false
	stage = clampi(start_stage, 1, LAST_STAGE)
	score = 0
	lives = STARTING_RESERVES
	_load_wave()


func reset_custom(layout: Map) -> void:
	reset(LAST_STAGE)
	custom_map = true
	custom_background = layout.background
	custom_palette = layout.palette
	custom_shield = layout.shield_color
	fleet.clear()
	shields.clear()
	for piece in layout.pieces:
		var box := Map.piece_rect(piece)
		var kind: String = piece.kind
		if kind == "shield":
			for row in SHIELD_PATTERN.size():
				for column in 7:
					if SHIELD_PATTERN[row][column] == "#":
						shields.append({"rect": Rect2(box.position + Vector2(column * 19, row * 18), Vector2(19, 18))})
		elif kind == "upper":
			raider = {"rect": box, "raider": true, "row": 0, "patrol_y": box.position.y}
			raider_direction = 1.0
			raider_reload = 0.62
		else:
			var style := int(kind.right(1)) if kind.begins_with("dive") else 0
			fleet.append({"rect": box, "row": 0, "column": floori(box.get_center().x / 60.0),
				"diver": style != 0, "dive_style": style, "tractor": kind == "tractor", "model": kind})
	custom_fleet_size = fleet.size()


func _has_targets() -> bool:
	return not fleet.is_empty() or (custom_map and not raider.is_empty())


func next_stage() -> bool:
	if custom_map or phase != Phase.WON or stage >= LAST_STAGE:
		return false
	stage += 1
	_load_wave()
	return true


func _load_wave() -> void:
	phase = Phase.PLAYING
	final_wave_pressure = 0.0
	_fleet_kill_rate = 0.0
	_sustained_pressure = 0.0
	dive_timer = 2.5
	dive_cursor = 0
	beam_pilot = {}
	beam_timer = 4.0
	beam_age = 0.0
	beam_contact = 0.0
	beam_cursor = 0
	capture_loss = false
	raider.clear()
	raider_arrival = _next_raider_delay(true) if stage > 1 else 0.0
	raider_reload = 0.0
	raider_clock = 0.0
	defeat = ""
	ship = Rect2(_ship_start(), SHIP_SIZE)
	fleet.clear()
	shields.clear()
	lasers.clear()
	bombs.clear()
	bursts.clear()
	direction = 1
	immunity = 0.0
	laser_delay = 0.0
	bomb_delay = FIRST_BOMB_DELAY[stage - 1] * _bomb_interval_scale()
	death_center = Vector2.ZERO
	death_elapsed = 0.0
	final_hit = false
	for row in range(_fleet_rows()):
		for column in range(_fleet_columns()):
			var base: Vector2
			match stage:
				2:
					base = Vector2(119 + column * 107 + (22 if row % 2 else 0), 61 + row * 50)
				3:
					base = Vector2(106 + column * 94 + (13 if row % 2 else 0), 62 + row * 49)
				7:
					var wing := absf(float(column) - 4.5)
					base = Vector2(96 + column * 77 + (12 if row % 2 else 0), 32 + row * 34 + (4.5 - wing) * 9.0)
				4, 5, 6:
					base = Vector2(105 + column * 94 + (18 if row % 2 == 0 else 0), 35 + row * 35 if stage == 6 else (45 + row * 41 if stage == 5 else 61 + row * 49))
				_:
					base = Vector2(143 + column * 101, 48 + row * 54)
			var diver := row == 0 and ((stage == 5 and column in [1, 3, 5]) or (stage == 6 and column in [0, 2, 3, 5, 7]))
			diver = diver or (stage == 7 and row in [0, 1] and column in [0, 2, 4, 5, 7, 9])
			var alien := {"rect": Rect2(base, Vector2(49, 30)), "row": row, "column": column, "diver": diver}
			if stage == 7 and row == 0 and column in [3, 6]:
				alien.tractor = true
			fleet.append(alien)
	var shield_origins := [196, 631]
	if stage == 1:
		shield_origins = [196, 414, 631]
	elif stage == 7:
		shield_origins = []
	elif stage >= 4:
		shield_origins = [325]
	for left in shield_origins:
		for row in range(SHIELD_PATTERN.size()):
			for column in range(7):
				if SHIELD_PATTERN[row][column] == "#":
					shields.append({"rect": Rect2(left + column * 19, 370 + row * 18, 19, 18)})


func _ship_start() -> Vector2:
	if touch_mode and stage == 1:
		# Keep the automatic laser clear of the three opening shields.
		return Vector2(MOBILE_LEVEL_ONE_CENTER - SHIP_SIZE.x * 0.5, SHIP_START.y)
	return SHIP_START


func _bomb_interval_scale() -> float:
	return MOBILE_BOMB_INTERVAL_SCALE if touch_mode else 1.0


func _fleet_rows() -> int:
	return 6 if stage >= 6 else (5 if stage == 5 else 4)


func _fleet_columns() -> int:
	return 10 if stage == 7 else (8 if stage >= 3 else 7)


func fleet_speed() -> float:
	var initial_size := custom_fleet_size if custom_map else _fleet_rows() * _fleet_columns()
	var loss_gain := 3.2 * 32.0 / maxi(32, initial_size) if custom_map else (3.2 * 32.0 / initial_size if stage >= 5 else 3.2)
	var baseline: float = (55.0 + (initial_size - fleet.size()) * loss_gain) * FLEET_SPEED[stage - 1]
	var speed_limit := MOBILE_PRESSURE_FLEET_SPEED if touch_mode else PRESSURE_FLEET_SPEED
	return baseline * lerpf(1.0, speed_limit, final_wave_pressure * EARLY_PRESSURE_SCALE[stage - 1])


func fire(interval := LASER_INTERVAL) -> void:
	if phase != Phase.PLAYING or laser_delay > 0.0 or not _has_targets():
		return
	lasers.append(Rect2(ship.get_center().x - 3, ship.position.y - 17, 6, 17))
	laser_delay = interval
	player_fired.emit()


func step(delta: float, move: float, firing: bool, fire_interval := LASER_INTERVAL) -> void:
	if phase == Phase.RESPAWNING:
		_advance_respawn(delta)
		return
	if phase != Phase.PLAYING:
		return
	for index in range(bursts.size() - 1, -1, -1):
		bursts[index].age += delta
		var duration := RAIDER_POPUP_TIME if bool(bursts[index].raider) else BLAST_TIME
		if bursts[index].age >= duration:
			bursts.remove_at(index)
	if not _has_targets():
		if not bursts.any(func(burst): return float(burst.age) < BLAST_TIME):
			phase = Phase.WON
		return

	_fleet_kill_rate *= exp(-delta / PRESSURE_MEMORY)
	ship.position.x = clampf(ship.position.x + move * 445.0 * delta, 20, FIELD.x - SHIP_SIZE.x - 20)
	immunity = maxf(0, immunity - delta)
	laser_delay -= delta
	if firing:
		fire(fire_interval)

	_move_fleet(delta)
	if stage >= 5:
		_move_divers(delta)
	if stage > 1:
		_move_raider(delta)
	_advance_lasers(delta)
	if stage == 7 and not fleet.is_empty():
		_move_tractor(delta)
		if phase != Phase.PLAYING:
			return
	if not _has_targets():
		lasers.clear()
		bombs.clear()
		raider.clear()
		return
	for alien in fleet:
		if not alien.get("diving", false) and alien.rect.end.y >= DEFENSE:
			_lose("La flota cruzó la línea de defensa.")
			return

	_fleet_fire(delta)
	_advance_bombs(delta)


func _move_fleet(delta: float) -> void:
	var stride := direction * fleet_speed() * delta
	var bounce := false
	for alien in fleet:
		var box: Rect2 = alien.get("home", alien.rect) if alien.get("diving", false) else alien.rect
		if box.position.x + stride < 22 or box.end.x + stride > FIELD.x - 22:
			bounce = true
			break
	if bounce:
		direction *= -1
	var descent := 19
	match stage:
		3:
			descent = 17 if touch_mode else 19
		5:
			descent = 16
		6:
			descent = 13 if touch_mode else 15
		7:
			descent = 10 if touch_mode else 13
	var shift := Vector2(0, descent) if bounce else Vector2(stride, 0)
	for alien in fleet:
		if alien.get("diving", false):
			alien.home.position += shift
		else:
			alien.rect.position += shift


func _move_divers(delta: float) -> void:
	dive_timer -= delta
	if dive_timer <= 0.0 and not fleet.any(func(alien): return alien.get("diving", false) and not alien.get("tractor", false)):
		var candidates := fleet.filter(func(alien): return alien.get("diver", false))
		var paired := stage == 7 and not candidates.is_empty()
		if paired and custom_map:
			var candidate: Dictionary = candidates[dive_cursor % candidates.size()]
			paired = candidate.dive_style == 7
			if paired:
				candidates = candidates.filter(func(alien): return alien.dive_style == 7)
		if paired:
			var first_cursor := dive_cursor
			for i in range(mini(2, candidates.size())):
				var selected: Dictionary = candidates[dive_cursor % candidates.size()]
				dive_cursor += 1
				selected.diving = true
				selected.home = selected.rect
				selected.dive_age = -0.21 * i
				selected.shot_done = false
				selected.dive_side = -1.0 if dive_cursor % 2 == 0 else 1.0
			if custom_map:
				dive_cursor = first_cursor + 1
			dive_timer = 4.6
		elif not candidates.is_empty():
			var chosen: Dictionary = candidates[dive_cursor % candidates.size()]
			dive_cursor += 1
			chosen.diving = true
			chosen.home = chosen.rect
			chosen.dive_age = 0.0
			chosen.shot_done = false
			chosen.dive_side = -1.0 if dive_cursor % 2 == 0 else 1.0
			dive_timer = 2.0
	for alien in fleet:
		if not alien.get("diving", false) or alien.get("tractor", false):
			continue
		alien.dive_age += delta
		var style: int = alien.get("dive_style", stage)
		var duration := 3.45 if style == 7 else (3.35 if style == 6 else 3.8)
		var t: float = clampf(alien.dive_age / duration, 0.0, 1.0)
		var home: Rect2 = alien.home
		var bend: float = sin(t * TAU) * alien.dive_side * 135.0
		if style == 7:
			bend = (sin(t * TAU) * 118.0 + sin(t * TAU * 2.0) * 43.0) * float(alien.dive_side)
		alien.rect.position = Vector2(clampf(home.position.x + bend, 22.0, FIELD.x - home.size.x - 22.0), home.position.y + sin(t * PI) * maxf(0.0, minf(215.0, 340.0 - home.position.y)))
		if t >= 0.48 and not alien.shot_done:
			# Keep a minimum reaction window when the formation has descended.
			if alien.rect.end.y <= DIVE_SHOT_LINE:
				bombs.append(Rect2(alien.rect.get_center().x - 4, alien.rect.end.y, 8, 15))
			alien.shot_done = true
		if t >= 1.0:
			alien.rect = home
			alien.diving = false


func _move_tractor(delta: float) -> void:
	if phase != Phase.PLAYING:
		return
	if beam_pilot.is_empty():
		beam_timer -= delta
		if beam_timer > 0.0:
			return
		var captors := fleet.filter(func(a): return a.get("tractor", false))
		if captors.is_empty():
			return
		beam_pilot = captors[beam_cursor % captors.size()]
		beam_cursor += 1
		beam_pilot.home = beam_pilot.rect
		beam_pilot.beam_from = beam_pilot.rect.position
		beam_pilot.diving = true
		beam_goal = Vector2(clampf(ship.get_center().x, 82.0, FIELD.x - 82.0), 236.0)
		beam_age = 0.0
		beam_contact = 0.0
		beam_opened.emit()
		return
	beam_age += delta
	var box: Rect2 = beam_pilot.rect
	var goal := beam_goal - Vector2(box.size.x * 0.5, 0.0)
	var start: Vector2 = beam_pilot.beam_from
	var ingress := smoothstep(0.0, 0.54, beam_age)
	box.position = start.lerp(goal, ingress)
	beam_pilot.rect = box
	if beam_age >= BEAM_WARNING + BEAM_WINDOW:
		_close_tractor(true)
		return
	if beam_age < BEAM_WARNING or immunity > 0.0:
		beam_contact = 0.0
		return
	if absf(ship.get_center().x - beam_goal.x) < BEAM_HALF_WIDTH:
		beam_contact += minf(delta, beam_age - BEAM_WARNING)
		if beam_contact >= BEAM_HOLD:
			capture_target = box.get_center()
			beam_closed.emit()
			_begin_ship_loss(true)
	else:
		beam_contact = 0.0


func _close_tractor(restore: bool) -> void:
	if beam_pilot.is_empty():
		return
	if restore:
		beam_pilot.rect = beam_pilot.home
		beam_pilot.diving = false
	beam_pilot = {}
	beam_timer = 5.15
	beam_contact = 0.0
	beam_closed.emit()


func _fleet_fire(delta: float) -> void:
	var interval_limit := MOBILE_PRESSURE_BOMB_INTERVAL if touch_mode else PRESSURE_BOMB_INTERVAL
	bomb_delay -= delta / lerpf(1.0, interval_limit, final_wave_pressure * EARLY_PRESSURE_SCALE[stage - 1])
	if bomb_delay > 0.0:
		return
	var front := {}
	for alien in fleet:
		if not alien.get("diving", false):
			if not custom_map or not front.has(alien.column) or front[alien.column].end.y < alien.rect.end.y:
				front[alien.column] = alien.rect
	if front.is_empty():
		bomb_delay = 0.5
		return
	var shooters := front.values()
	var source: Rect2 = shooters[rng.randi_range(0, shooters.size() - 1)]
	bombs.append(Rect2(source.get_center().x - 4, source.end.y, 8, 15))
	var cadence: Vector2 = BOMB_CADENCE[stage - 1]
	bomb_delay = rng.randf_range(cadence.x, cadence.y) * _bomb_interval_scale()


func _move_raider(delta: float) -> void:
	if raider.is_empty():
		if custom_map:
			return
		raider_arrival -= delta / lerpf(1.0, PRESSURE_RAIDER_GAP, final_wave_pressure * EARLY_PRESSURE_SCALE[stage - 1])
		if raider_arrival > 0.0:
			return
		raider_direction = 1.0 if rng.randf() < 0.5 else -1.0
		raider_clock = 0.0
		raider_reload = 0.62
		raider = {"rect": Rect2(-60 if raider_direction > 0.0 else FIELD.x, 21, 56, 24), "raider": true, "row": 0}
	var box: Rect2 = raider.rect
	raider_clock += delta
	box.position.x += raider_direction * 235.0 * delta
	box.position.y = float(raider.get("patrol_y", 21.0)) + sin(raider_clock * 3.0) * 7.0
	raider.rect = box
	if box.end.x < -4.0 or box.position.x > FIELD.x + 4.0:
		if custom_map:
			box.position.x = -box.size.x if raider_direction > 0.0 else FIELD.x
			raider.rect = box
		elif raider_clock > 1.0:
			_reset_raider()
		return
	raider_reload -= delta / lerpf(1.0, PRESSURE_RAIDER_INTERVAL, final_wave_pressure * EARLY_PRESSURE_SCALE[stage - 1])
	if raider_reload <= 0.0 and box.get_center().x > 45.0 and box.get_center().x < FIELD.x - 45.0:
		bombs.append(Rect2(box.get_center().x - 4, box.end.y, 8, 15))
		raider_reload = rng.randf_range(1.25, 1.55) * _bomb_interval_scale()


func _reset_raider() -> void:
	raider.clear()
	raider_arrival = _next_raider_delay(false)


func _next_raider_delay(initial: bool) -> float:
	if stage >= 4:
		return rng.randf_range(3.2, 6.0) if initial else rng.randf_range(6.8, 10.9)
	return rng.randf_range(4.0, 8.0) if initial else rng.randf_range(9.0, 15.0)


func _first_impact(shot: Rect2, travel: float, targets: Array[Dictionary]) -> Dictionary:
	var path := shot.merge(Rect2(shot.position + Vector2(0, travel), shot.size))
	var nearest := {}
	var gap := INF
	for target in targets:
		var box: Rect2 = target.rect
		if path.intersects(box):
			var distance := box.position.y - shot.end.y if travel > 0 else shot.position.y - box.end.y
			distance = maxf(0, distance)
			if distance < gap:
				gap = distance
				nearest = target
	return nearest


func _advance_lasers(delta: float) -> void:
	if lasers.is_empty():
		return
	var travel := -LASER_SPEED * delta
	# Build in the same order as before (shields, fleet, raider) so ties are stable.
	var targets := shields.duplicate()
	targets.append_array(fleet)
	if not raider.is_empty():
		targets.append(raider)
	for index in range(lasers.size() - 1, -1, -1):
		var shot := lasers[index]
		var hit := _first_impact(shot, travel, targets)
		shot.position.y += travel
		if hit.is_empty():
			if shot.end.y < 0:
				lasers.remove_at(index)
			else:
				lasers[index] = shot
			continue
		lasers.remove_at(index)
		targets.erase(hit)
		if not hit.has("row"):
			shields.erase(hit)
			continue
		var burst := {"pos": hit.rect.get_center(), "age": 0.0, "row": hit.row, "raider": hit.has("raider")}
		if hit.has("model"):
			burst.model = hit.model
		bursts.append(burst)
		if hit.has("raider"):
			score += RAIDER_AWARD
			_reset_raider()
			raider_destroyed.emit()
		else:
			if not beam_pilot.is_empty() and hit == beam_pilot:
				_close_tractor(false)
			fleet.erase(hit)
			_record_fleet_kill()
			score += maxi(1, 4 - int(hit.row)) * 10
			alien_destroyed.emit()


func _record_fleet_kill() -> void:
	_fleet_kill_rate += 1.0 / PRESSURE_MEMORY
	var target := smoothstep(PRESSURE_LOW_RATE, PRESSURE_HIGH_RATE, _fleet_kill_rate)
	_sustained_pressure = minf(1.0, _sustained_pressure + target * PRESSURE_SUSTAIN_GAIN)
	# Preserve the highest pressure reached even if the player slows down.
	final_wave_pressure = maxf(final_wave_pressure, target * 0.55 + _sustained_pressure * 0.45)


func _advance_bombs(delta: float) -> void:
	if bombs.is_empty():
		return
	var travel := BOMB_SPEED * delta
	var targets := shields.duplicate()
	if immunity <= 0.0:
		targets.append({"rect": ship, "player": true})
	for index in range(bombs.size() - 1, -1, -1):
		var shot := bombs[index]
		var hit := _first_impact(shot, travel, targets)
		shot.position.y += travel
		if hit.is_empty():
			if shot.position.y > FIELD.y:
				bombs.remove_at(index)
			else:
				bombs[index] = shot
			continue
		bombs.remove_at(index)
		if not hit.has("player"):
			targets.erase(hit)
			shields.erase(hit)
			continue
		_begin_ship_loss(false)
		return


func _begin_ship_loss(captured: bool) -> void:
	if not captured:
		_close_tractor(true)
	capture_loss = captured
	final_hit = lives == 0
	if not final_hit:
		lives -= 1
	death_center = ship.get_center()
	death_elapsed = 0.0
	phase = Phase.RESPAWNING
	bombs.clear()
	lasers.clear()
	if captured:
		ship_captured.emit()
	else:
		player_hit.emit()


func _advance_respawn(delta: float) -> void:
	# Only the destruction animation advances. The wave, shields and score stay put.
	death_elapsed += delta
	if capture_loss and death_elapsed >= CAPTURE_TRAVEL:
		_close_tractor(true)
	if final_hit:
		if death_elapsed >= (CAPTURE_TRAVEL if capture_loss else PLAYER_BLAST_TIME):
			_lose("Capturaron tu última nave." if capture_loss else "Te quedaste sin vidas.")
		return
	if death_elapsed >= RESPAWN_TIME:
		capture_loss = false
		ship.position = _ship_start()
		immunity = RESPAWN_IMMUNITY
		laser_delay = 0.15
		bomb_delay = maxf(bomb_delay, 0.45)
		phase = Phase.PLAYING


func _lose(reason: String) -> void:
	_close_tractor(true)
	defeat = reason
	phase = Phase.LOST
