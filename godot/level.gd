extends RefCounted
## The level runs independently of rendering, input devices, and audio.

signal player_fired
signal alien_destroyed
signal player_hit

const FIELD := Vector2(960, 520)
const DEFENSE := 450.0
const FLEET_SIZE := 28
const BLAST_TIME := 0.32
const SHIP_SIZE := Vector2(52, 29)
const LASER_INTERVAL := 0.185
const PLAYER_BLAST_TIME := 0.55
const RESPAWN_TIME := 1.45
const RESPAWN_IMMUNITY := 1.35
const STARTING_RESERVES := 3
const SHIP_START := Vector2((FIELD.x - SHIP_SIZE.x) * 0.5, 472)
const SHIELD_PATTERN := ["..###..", ".#####.", "#######", "##...##"]

enum Phase { PLAYING, RESPAWNING, WON, LOST }
var phase := Phase.PLAYING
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


func reset() -> void:
	phase = Phase.PLAYING
	score = 0
	lives = STARTING_RESERVES
	defeat = ""
	ship = Rect2(SHIP_START, SHIP_SIZE)
	fleet.clear()
	shields.clear()
	lasers.clear()
	bombs.clear()
	bursts.clear()
	direction = 1
	immunity = 0.0
	laser_delay = 0.0
	bomb_delay = 1.2
	death_center = Vector2.ZERO
	death_elapsed = 0.0
	final_hit = false
	for row in range(4):
		for column in range(7):
			fleet.append({
				"rect": Rect2(143 + column * 101, 48 + row * 54, 49, 30),
				"row": row,
				"column": column,
			})
	for left in [196, 631]:
		for row in range(SHIELD_PATTERN.size()):
			for column in range(7):
				if SHIELD_PATTERN[row][column] == "#":
					shields.append({"rect": Rect2(left + column * 19, 370 + row * 18, 19, 18)})


func fire(interval := LASER_INTERVAL) -> void:
	if phase != Phase.PLAYING or laser_delay > 0.0 or fleet.is_empty():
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
		if bursts[index].age >= BLAST_TIME:
			bursts.remove_at(index)
	if fleet.is_empty():
		if bursts.is_empty():
			phase = Phase.WON
		return

	ship.position.x = clampf(ship.position.x + move * 445.0 * delta, 20, FIELD.x - SHIP_SIZE.x - 20)
	immunity = maxf(0, immunity - delta)
	laser_delay -= delta
	if firing:
		fire(fire_interval)

	_move_fleet(delta)
	_advance_lasers(delta)
	if fleet.is_empty():
		lasers.clear()
		bombs.clear()
		return
	for alien in fleet:
		if alien.rect.end.y >= DEFENSE:
			_lose("La flota cruzó la línea de defensa.")
			return

	_fleet_fire(delta)
	_advance_bombs(delta)


func _move_fleet(delta: float) -> void:
	var stride := direction * (55.0 + (FLEET_SIZE - fleet.size()) * 3.2) * delta
	var bounce := false
	for alien in fleet:
		if alien.rect.position.x + stride < 22 or alien.rect.end.x + stride > FIELD.x - 22:
			bounce = true
			break
	if bounce:
		direction *= -1
	var shift := Vector2(0, 19) if bounce else Vector2(stride, 0)
	for alien in fleet:
		alien.rect.position += shift


func _fleet_fire(delta: float) -> void:
	bomb_delay -= delta
	if bomb_delay > 0.0:
		return
	var front := {}
	for alien in fleet:
		front[alien.column] = alien.rect
	var shooters := front.values()
	var source: Rect2 = shooters[rng.randi_range(0, shooters.size() - 1)]
	bombs.append(Rect2(source.get_center().x - 4, source.end.y, 8, 15))
	bomb_delay = rng.randf_range(1.0, 1.27)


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
	var travel := -655.0 * delta
	for index in range(lasers.size() - 1, -1, -1):
		var shot := lasers[index]
		var targets := shields.duplicate()
		targets.append_array(fleet)
		var hit := _first_impact(shot, travel, targets)
		shot.position.y += travel
		if hit.is_empty():
			if shot.end.y < 0:
				lasers.remove_at(index)
			else:
				lasers[index] = shot
			continue
		lasers.remove_at(index)
		if not hit.has("row"):
			shields.erase(hit)
			continue
		fleet.erase(hit)
		score += (4 - int(hit.row)) * 10
		bursts.append({"pos": hit.rect.get_center(), "age": 0.0, "row": hit.row})
		alien_destroyed.emit()


func _advance_bombs(delta: float) -> void:
	var travel := 220.0 * delta
	for index in range(bombs.size() - 1, -1, -1):
		var shot := bombs[index]
		var targets := shields.duplicate()
		if immunity <= 0.0:
			targets.append({"rect": ship, "player": true})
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
			shields.erase(hit)
			continue
		final_hit = lives == 0
		if not final_hit:
			lives -= 1
		death_center = ship.get_center()
		death_elapsed = 0.0
		phase = Phase.RESPAWNING
		bombs.clear()
		lasers.clear()
		player_hit.emit()
		return


func _advance_respawn(delta: float) -> void:
	# Only the destruction animation advances. The wave, shields and score stay put.
	death_elapsed += delta
	if final_hit:
		if death_elapsed >= PLAYER_BLAST_TIME:
			_lose("Te quedaste sin vidas.")
		return
	if death_elapsed >= RESPAWN_TIME:
		ship.position = SHIP_START
		immunity = RESPAWN_IMMUNITY
		laser_delay = 0.15
		bomb_delay = maxf(bomb_delay, 0.45)
		phase = Phase.PLAYING


func _lose(reason: String) -> void:
	defeat = reason
	phase = Phase.LOST
