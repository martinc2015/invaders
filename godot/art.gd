extends Node2D
## Original pixel craft, layered starfield and arena rendering.

const Level = preload("res://level.gd")
const INK := Color("#080b1c")
const MINT := Color("#81fbd1")
const CORAL := Color("#ff7996")
const GOLD := Color("#ffd584")
const ALIEN_COLORS := [Color("#ffae83"), Color("#f48ecb"), Color("#bf9bff"), Color("#77c9ff")]
const NEBULA_COLORS := [Color("#ffdf81"), Color("#ff9867"), Color("#e3b9ff"), Color("#97ffdf")]
const CRIMSON_COLORS := [Color("#ffd19b"), Color("#ff9567"), Color("#ff767d"), Color("#ffb0c2")]
const INDIGO_COLORS := [Color("#fff4a8"), Color("#8cffcd"), Color("#7ee8ff"), Color("#c6c9ff")]
const ECLIPSE_COLORS := [Color("#d9dfc7"), Color("#b8cdd4"), Color("#d3b8a8"), Color("#a9c4bb"), Color("#bcc0d2")]
const RIFT_COLORS := [Color("#9ebeff"), Color("#c9a4ff"), Color("#86abff"), Color("#deb0fd"), Color("#9ee0ff"), Color("#b9b2ff")]
const VERDANT_COLORS := [Color("#a7e5d3"), Color("#c6df98"), Color("#96d2ed"), Color("#a8e9a0"), Color("#cedbae"), Color("#83c3b6")]
const VERDANT_SHIELD := [Color("#246049"), Color("#50c455"), Color("#beff96"), Color("#83e65d")]
const WHITE_SHIELD := [Color("#65727c"), Color("#d7e0e4"), Color("#ffffff"), Color("#adbfc8")]
const PURPLE_SHIELD := [Color("#5d3695"), Color("#9c5de6"), Color("#e9c6ff"), Color("#c88aff")]
const RED_SHIELD := [Color("#902f43"), Color("#d84950"), Color("#ffb09d"), Color("#f37d79")]
const RAIDER_COLOR := Color("#fff18f")
const BLUE_SHIELD := [Color("#29758b"), Color("#43a6b2"), Color("#85dfdd"), Color("#67c7c8")]
const GREEN_SHIELD := [Color("#24724c"), Color("#36ad70"), Color("#a4ffd3"), Color("#62d696")]
const PALETTE := {
	"o": Color("#292345"), "w": Color("#f6f4ff"), "s": Color("#a5bce9"),
	"b": Color("#558fd9"), "n": Color("#365181"), "c": Color("#88fff0"),
	"t": Color("#46beb7"), "d": Color("#28656c"), "x": Color("#502553"),
	"g": Color("#ffe0a9"), "p": Color("#d95d8e"),
}

class SpaceLayer extends Node2D:
	var paint: Callable

	func _draw() -> void:
		paint.call(self)


var level: Level
var opening := true
var screen := Vector2(960, 660)
var field_offset := Vector2.ZERO
var field_scale := 1.0
var field_aspect := 1.0
var cover_focus := Vector2(0.49, 0.48)
var cover_scale := 1.0
var elapsed := 0.0
var motion_phase := -1
var motion_step := 0.0
var draw_fraction := 1.0
var previous_ship := Rect2()
var previous_raider := Rect2()
var previous_fleet := PackedVector2Array()
var existing_lasers: Dictionary[Rect2, bool] = {}
var existing_bombs: Dictionary[Rect2, bool] = {}
var blast_ring: ImageTexture
var drifting_stars: Array[ArrayMesh] = []
var drifting_stars_area := Vector2.ZERO
var shield_mesh: ArrayMesh
var shield_mesh_count := -1
var reuse_space := false
var space_layer: SpaceLayer
var mobile_space_buffer: SubViewport
var mobile_space_painter: SpaceLayer
var cached_space_size := Vector2.ZERO
var cached_space_pixels := Vector2i.ZERO
var cached_space_opening := false
var cached_space_stage := -1
var stars: Array[Vector3] = []
var ship_texture: ImageTexture
var invader_texture: ImageTexture
var command_texture: ImageTexture
var star_glow: GradientTexture2D
var nebula: GradientTexture2D
var crimson_sky: GradientTexture2D
var indigo_sky: GradientTexture2D
var eclipse_sky: GradientTexture2D
var rift_sky: GradientTexture2D
var verdant_sky: GradientTexture2D
var nebula_textures: Array[ImageTexture] = []
var raider_texture: ImageTexture
var raider_glow: GradientTexture2D
var sky: GradientTexture2D


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	blast_ring = _make_blast_ring()
	previous_fleet.resize(256)
	var rng := RandomNumberGenerator.new()
	rng.seed = 670031
	for index in range(185):
		stars.append(Vector3(rng.randf(), rng.randf(), float(index % 3)))
	ship_texture = _sprite([
		"..........ow", "..........ow", ".........ows", ".........osc",
		"........owsc", "....o...owsb", "...ow..owsnb", "..ows.owssnb",
		".owssowssntd", "owsbwwwsnbtd", "osnnbbnddtdo", "oonnbbooodoo",
		"....odo...ot", "....ot.....c",
	])
	invader_texture = _sprite([
		"...........o", "...o......ox", "..opoo..ooxg", ".oxggx..xgpg",
		".oxgppoooppp", "oxwggppgpppp", "oxgpggggppcx", "oxppgggppwcx",
		".oxxppppgxox", "..ooxpggpppx", "....ooxxxxpp", "......o..oxo",
	])
	command_texture = _sprite([
		"......o....o", ".....ox...ox", "...ooxg..oxg", "..oxggpooxgg",
		".oxgppgggpgp", "oxggpggggpxp", "opggpggpcwxp", "oxppgggpcwxp",
		".oxxxppggpxp", "...ooxppgpxp", ".....oooxxxo", "......xx.o.o",
	])
	nebula_textures = [
		_sprite([
			"...........o", "........o.ox", ".......oxoxg", ".....ooxxggw",
			"...ooxppgggg", ".ooxppgggppp", "oxgpgppppcxw", "oxppggxxccxg",
			".ooxx..oxxoo", "....o...o...",
		]),
		_sprite([
			"..........oo", "......o..oxp", ".....oxooxgg", "...ooxgggpcw",
			"..oxgppgppcx", "..oxpppxxggp", ".oxggxooxxoo", "oxxoo...oo..",
			"oo..........", "............",
		]),
	]
	raider_glow = _glow(Color("#fff18f", 0.42), Color("#fff18f", 0.0), Vector2(0.5, 0.5))
	raider_texture = _sprite([
		"..........oooo", ".......oooxggg", ".....ooxppgwww", "...ooxpggggccc",
		".ooxgggggggggg", "oxppggpgpgpgpg", "ooxxxxxggggggg", "....ooxxxxxxxx",
		".......o.c..c.", ".........c..c.",
	])
	rift_sky = _glow(Color("#38326d"), Color("#090d28"), Vector2(0.23, 0.45))
	verdant_sky = _glow(Color("#174b59"), Color("#071523"), Vector2(0.78, 0.43))
	eclipse_sky = _glow(Color("#18343d"), Color("#080e15"), Vector2(0.78, 0.43))
	indigo_sky = _glow(Color("#263f74"), Color("#0d152e"), Vector2(0.78, 0.43))
	crimson_sky = _glow(Color("#783444"), Color("#1a0b1d"), Vector2(0.78, 0.43))
	nebula = _glow(Color("#63416f"), Color("#170d26"), Vector2(0.78, 0.43))
	sky = _glow(Color("#243160"), INK, Vector2(0.75, 0.38))
	star_glow = _glow(Color(0.38, 0.78, 0.98, 0.78), Color(0.10, 0.39, 0.95, 0.0), Vector2(0.5, 0.5))


func _sprite(rows: Array[String]) -> ImageTexture:
	var half_width := rows[0].length()
	var image := Image.create(half_width * 2 - 1, rows.size(), false, Image.FORMAT_RGBA8)
	for y in range(rows.size()):
		for x in range(half_width):
			var pixel: String = rows[y][x]
			if pixel == ".":
				continue
			var color: Color = PALETTE[pixel]
			image.set_pixel(x, y, color)
			image.set_pixel(half_width * 2 - 2 - x, y, color)
	return ImageTexture.create_from_image(image)


func _glow(center: Color, edge: Color, origin: Vector2) -> GradientTexture2D:
	var palette := Gradient.new()
	palette.set_color(0, center)
	palette.set_color(1, edge)
	var texture := GradientTexture2D.new()
	texture.gradient = palette
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = origin
	texture.fill_to = Vector2(0, 1) if origin.x > 0.6 else Vector2(1, 0.5)
	return texture


func enable_mobile_rendering() -> void:
	reuse_space = true
	# Keep the existing mobile backdrop at the canvas resolution, but flatten
	# it once so WebGL does not blend all the static layers on every frame.
	mobile_space_buffer = SubViewport.new()
	mobile_space_buffer.world_2d = World2D.new()
	mobile_space_buffer.disable_3d = true
	mobile_space_buffer.gui_disable_input = true
	mobile_space_buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mobile_space_buffer)
	mobile_space_painter = SpaceLayer.new()
	mobile_space_painter.texture_filter = TEXTURE_FILTER_NEAREST
	mobile_space_painter.paint = _draw_mobile_space
	mobile_space_buffer.add_child(mobile_space_painter)
	space_layer = SpaceLayer.new()
	space_layer.show_behind_parent = true
	space_layer.paint = _draw_cached_space
	add_child(space_layer)


func _make_blast_ring() -> ImageTexture:
	# A reusable antialiased mask instead of generating arc geometry for
	# every active explosion on every redraw.
	const SIZE := 96
	const RADIUS := 44.0
	var pixels := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in range(SIZE):
		for x in range(SIZE):
			var offset := Vector2(x + 0.5, y + 0.5) - Vector2.ONE * SIZE * 0.5
			var coverage := 1.0 - smoothstep(1.15, 2.0, absf(offset.length() - RADIUS))
			pixels.set_pixel(x, y, Color(1.0, 1.0, 1.0, coverage))
	return ImageTexture.create_from_image(pixels)


func _draw_blast_ring(center: Vector2, radius: float, tint: Color) -> void:
	var extent := Vector2.ONE * (radius * 96.0 / 44.0)
	draw_texture_rect(blast_ring, Rect2(center - extent * 0.5, extent), false, tint)


func reset_motion() -> void:
	shield_mesh_count = -1
	motion_phase = -1
	draw_fraction = 1.0


func remember_motion(delta: float) -> void:
	# Read-only visual snapshot. Collisions and all timing use Level unchanged.
	motion_phase = level.phase
	motion_step = delta
	if motion_phase != Level.Phase.PLAYING:
		return
	previous_ship = level.ship
	previous_raider = level.raider.get("rect", Rect2())
	if not level.custom_map:
		for alien in level.fleet:
			previous_fleet[int(alien.row) * 32 + int(alien.column)] = alien.rect.position
	existing_lasers.clear()
	for shot in level.lasers:
		existing_lasers[Rect2(shot.position + Vector2(0.0, -Level.LASER_SPEED * delta), shot.size)] = true
	existing_bombs.clear()
	for shot in level.bombs:
		existing_bombs[Rect2(shot.position + Vector2(0.0, Level.BOMB_SPEED * delta), shot.size)] = true


func _visual_alien(alien: Dictionary) -> Rect2:
	var box: Rect2 = alien.rect
	if motion_phase == Level.Phase.PLAYING and draw_fraction < 1.0 and not level.custom_map:
		var key := int(alien.row) * 32 + int(alien.column)
		box.position = previous_fleet[key].lerp(box.position, draw_fraction)
	return box


func _visual_age(age: float) -> float:
	return maxf(0.0, age - motion_step * (1.0 - draw_fraction))


func _process(delta: float) -> void:
	elapsed += delta
	if reuse_space:
		var stage := 0 if opening or level == null else level.stage
		if stage != 0 and level.custom_map:
			stage = level.custom_background
		var pixels := DisplayServer.window_get_size().max(Vector2i(2, 2))
		if (screen != cached_space_size or pixels != cached_space_pixels
				or opening != cached_space_opening or stage != cached_space_stage):
			cached_space_size = screen
			cached_space_pixels = pixels
			cached_space_opening = opening
			cached_space_stage = stage
			mobile_space_buffer.size = pixels
			mobile_space_buffer.canvas_transform = Transform2D(0.0, Vector2(pixels) / screen, 0.0, Vector2.ZERO)
			mobile_space_painter.queue_redraw()
			mobile_space_buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
			space_layer.queue_redraw()
	queue_redraw()


func _in_nebula() -> bool:
	return not opening and level != null and level.stage == 2


func _in_crimson() -> bool:
	return not opening and level != null and level.stage == 3


func _in_indigo() -> bool:
	return not opening and level != null and level.stage == 4


func _in_eclipse() -> bool:
	return not opening and level != null and level.stage == 5


func _draw() -> void:
	draw_fraction = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0) if (
		level != null and motion_phase == level.phase) else 1.0
	if not reuse_space:
		_draw_space(self, elapsed)
	if opening:
		_draw_cover()
		return
	if level == null:
		return
	draw_set_transform(field_offset, 0, Vector2(1.0, field_aspect) * field_scale)
	_draw_arena()
	draw_set_transform(Vector2.ZERO)


func _in_rift() -> bool:
	return not opening and level != null and level.stage == 7


func _in_verdant() -> bool:
	return not opening and level != null and level.stage == 6


func _draw_cached_space(target: Node2D) -> void:
	target.draw_texture_rect(mobile_space_buffer.get_texture(), Rect2(Vector2.ZERO, screen), false)


func _draw_mobile_space(target: Node2D) -> void:
	_draw_space(target, 0.0)


func _draw_space(target: CanvasItem, time: float) -> void:
	var theme := 1 if opening or level == null else level.stage
	if not opening and level != null and level.custom_map:
		theme = level.custom_background
	_draw_themed_space(target, screen, time, theme, opening)


func draw_map_space(target: CanvasItem, area: Vector2, theme: int) -> void:
	_draw_themed_space(target, area, 0.0, theme, false)


func _draw_themed_space(target: CanvasItem, area: Vector2, time: float, theme: int, cover: bool) -> void:
	var backdrop := sky
	if theme == 7:
		backdrop = rift_sky
	elif theme == 6:
		backdrop = verdant_sky
	elif theme == 5:
		backdrop = eclipse_sky
	elif theme == 4:
		backdrop = indigo_sky
	elif theme == 3:
		backdrop = crimson_sky
	elif theme == 2:
		backdrop = nebula
	target.draw_texture_rect(backdrop, Rect2(Vector2.ZERO, area), false)
	if time == 0.0:
		_draw_stars(target, area, time)
	else:
		_draw_drifting_stars(target, area, time)
	_draw_planet(target, area, time, theme, cover)


func _build_drifting_stars(area: Vector2) -> void:
	drifting_stars_area = area
	drifting_stars.clear()
	for tier in range(3):
		var depth := float(tier + 1)
		var vertices := PackedVector3Array()
		var colors := PackedColorArray()
		for star in stars:
			if int(star.z) != tier:
				continue
			var center := Vector2(star.x, star.y) * area
			var tint := Color(0.62, 0.71, 1.0, 0.16 + depth * 0.17)
			var radius := depth * 0.52
			for edge in range(10):
				var a := center + Vector2.from_angle(TAU * edge / 10.0) * radius
				var b := center + Vector2.from_angle(TAU * (edge + 1) / 10.0) * radius
				for point: Vector2 in [center, a, b]:
					vertices.append(Vector3(point.x, point.y, 0.0))
					colors.append(tint)
			if tier == 2:
				for offset: Vector2 in [Vector2(-3, -0.5), Vector2(3, -0.5), Vector2(3, 0.5),
						Vector2(-3, -0.5), Vector2(3, 0.5), Vector2(-3, 0.5)]:
					vertices.append(Vector3(center.x + offset.x, center.y + offset.y, 0.0))
					colors.append(Color(0.55, 0.75, 1, 0.38))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		drifting_stars.append(mesh)


func _draw_drifting_stars(target: CanvasItem, area: Vector2, time: float) -> void:
	if drifting_stars.is_empty() or area != drifting_stars_area:
		_build_drifting_stars(area)
	# Three different speeds, and one wrap copy on each axis. Move existing
	# star geometry instead of tessellating 185 circles on every redraw.
	for tier in range(3):
		var depth := float(tier + 1)
		var shift := Vector2(fposmod(time * depth * depth * 2.4, area.x),
			fposmod(time * depth * 1.6, area.y))
		for offset: Vector2 in [Vector2.ZERO, Vector2(area.x, 0.0), Vector2(0.0, area.y), area]:
			target.draw_mesh(drifting_stars[tier], null, Transform2D(0.0, shift - offset))


func _draw_stars(target: CanvasItem, area: Vector2, time: float) -> void:
	for star in stars:
		var depth := star.z + 1.0
		var x := fposmod(star.x * area.x + time * depth * depth * 2.4, area.x)
		var y := fposmod(star.y * area.y + time * depth * 1.6, area.y)
		var tint := Color(0.62, 0.71, 1.0, 0.16 + depth * 0.17)
		target.draw_circle(Vector2(x, y), depth * 0.52, tint)
		if depth == 3.0:
			target.draw_line(Vector2(x - 3, y), Vector2(x + 3, y), Color(0.55, 0.75, 1, 0.38), 1)


func _draw_planet(target: CanvasItem, area: Vector2, time: float, theme: int, cover: bool) -> void:
	var radius := minf(area.x, area.y) * (0.34 if cover else 0.26)
	var center := area * (Vector2(0.77, 0.49) if cover else Vector2(0.86, 0.32))
	center += Vector2(sin(time * 0.24) * 13.0, 0.0)
	var ring := Vector2(radius * 1.53, radius * 0.36)
	if theme == 7:
		center = screen * Vector2(0.18, 0.29)
		target.draw_circle(center, radius, Color("#211d49"), true, -1.0, true)
		target.draw_circle(center + Vector2(radius * 0.20, radius * 0.04), radius * 0.80, Color("#141b3c"), true, -1.0, true)
		target.draw_arc(center, radius, 1.15, 4.28, 48, Color("#a695ff"), radius * 0.02, true)
		for index in range(3):
			var streak := PackedVector2Array()
			for j in range(25):
				var t := float(j) / 24.0
				streak.append(Vector2(area.x * (0.42 + 0.58 * t), area.y * (0.08 + 0.19 * t + 0.07 * sin(t * TAU + index * 0.3)) + 13.0 * index))
			target.draw_polyline(streak, Color(0.36, 0.46, 0.95, 0.28 - 0.06 * index), 3.0, true)
		return
	if theme == 6:
		target.draw_circle(center, radius, Color("#214e63"), true, -1.0, true)
		target.draw_circle(center + Vector2(-radius * 0.1, radius * 0.06), radius * 0.88, Color("#173b50"), true, -1.0, true)
		for patch in [Vector3(-0.45, -0.25, 0.20), Vector3(0.2, 0.1, 0.25), Vector3(-0.28, 0.45, 0.15)]:
			target.draw_circle(center + Vector2(patch.x, patch.y) * radius, patch.z * radius, Color("#3e8667"), true, -1.0, true)
		target.draw_arc(center, radius, -2.5, 0.4, 68, Color("#79c6b2"), radius * 0.018, true)
		return
	if theme == 5:
		target.draw_circle(center, radius * 1.04, Color("#31535b"), true, -1.0, true)
		target.draw_circle(center, radius, Color("#18262c"), true, -1.0, true)
		target.draw_circle(center + Vector2(-radius * 0.08, radius * 0.04), radius * 0.96, Color("#0b1119"), true, -1.0, true)
		target.draw_arc(center, radius, -1.38, 0.85, 68, Color("#8ab7bc"), radius * 0.018, true)
		return
	if theme == 4:
		_draw_ring(target, center, ring, PI, TAU, Color("#7299ca"))
		target.draw_circle(center, radius, Color("#263f6e"), true, -1.0, true)
		target.draw_circle(center + Vector2(-radius * 0.16, radius * 0.08), radius * 0.83, Color("#172343"), true, -1.0, true)
		target.draw_arc(center, radius, -2.58, 0.21, 68, Color("#96d8ff"), radius * 0.025, true)
		_draw_ring(target, center, ring, 0, PI, Color("#a8b4f8"))
		return
	if theme == 3:
		_draw_ring(target, center, ring, PI, TAU, Color("#c96172"))
		target.draw_circle(center, radius, Color("#703240"), true, -1.0, true)
		target.draw_circle(center + Vector2(-radius * 0.15, radius * 0.10), radius * 0.83, Color("#411e35"), true, -1.0, true)
		target.draw_arc(center, radius, -2.58, 0.21, 68, Color("#ffaa88"), radius * 0.025, true)
		_draw_ring(target, center, ring, 0, PI, Color("#f9838f"))
		return
	if theme == 2:
		_draw_ring(target, center, ring, PI, TAU, Color("#b379c6"))
		target.draw_circle(center, radius, Color("#56305d"), true, -1.0, true)
		target.draw_circle(center + Vector2(-radius * 0.16, radius * 0.08), radius * 0.83, Color("#321b48"), true, -1.0, true)
		target.draw_arc(center, radius, -2.58, 0.21, 68, Color("#f4aafb"), radius * 0.025, true)
		_draw_ring(target, center, ring, 0, PI, Color("#db9fe4"))
		return
	_draw_ring(target, center, ring, PI, TAU, Color("#596da2"))
	target.draw_texture_rect(star_glow, Rect2(center - Vector2.ONE * radius * 1.42, Vector2.ONE * radius * 2.84), false, Color(1, 1, 1, 0.41))
	target.draw_circle(center, radius, Color("#182845"), true, -1.0, true)
	target.draw_circle(center + Vector2(-radius * 0.08, radius * 0.06), radius * 0.89, Color("#141e3a"), true, -1.0, true)
	target.draw_circle(center + Vector2(-radius * 0.20, radius * 0.10), radius * 0.73, Color("#10192f"), true, -1.0, true)
	target.draw_arc(center, radius, -2.59, 0.37, 68, Color("#6089bc"), radius * 0.018, true)
	target.draw_arc(center, radius - 5.0, -2.3, -0.15, 56, Color("#8cb4d4"), 1.5, true)
	_draw_ring(target, center, ring, 0, PI, Color("#758fbd"))


func _draw_ring(target: CanvasItem, center: Vector2, ring: Vector2, start: float, stop: float, color: Color) -> void:
	for offset in [0.0, 6.0, 11.0]:
		var points := PackedVector2Array()
		for index in range(49):
			var angle := lerpf(start, stop, float(index) / 48)
			var point := Vector2(cos(angle) * (ring.x + offset), sin(angle) * (ring.y + offset * 0.32))
			points.append(center + point.rotated(-0.23))
		target.draw_polyline(points, Color(color, 0.68 - offset * 0.032), 1.6, true)


func _draw_cover() -> void:
	var unit := minf(screen.x, screen.y) * cover_scale
	var center := screen * cover_focus
	var bob := sin(elapsed * 2.1) * unit * 0.012
	for index in range(4):
		var side := -1.0 if index < 2 else 1.0
		var rank := index % 2
		var pos := center + Vector2(side * unit * (0.34 + rank * 0.09), unit * (-0.15 + rank * 0.15))
		pos += Vector2(sin(elapsed * 1.4 + index) * 15, cos(elapsed * 2.0 + index * 1.8) * 9)
		var tint: Color = ALIEN_COLORS[index]
		var sprite_size := Vector2(1.0, 0.52) * unit * (0.16 - rank * 0.033)
		_draw_craft(invader_texture, pos, sprite_size, tint, side * 0.13, 0.68)
	var span := unit * 0.31
	var hero := center + Vector2(0, bob)
	draw_set_transform(hero, -0.09)
	var exhaust := Vector2(0, span * 0.29)
	for index in range(3):
		var width := span * (0.20 - 0.05 * index)
		var trail := Vector2(0, span * (0.4 + 0.10 * index) + sin(elapsed * 14) * 5)
		draw_colored_polygon(PackedVector2Array([exhaust - Vector2(width, 0), exhaust + trail, exhaust + Vector2(width, 0)]),
			[Color(0.31, 0.27, 0.90, 0.36), Color(0.36, 0.64, 0.98, 0.51), Color(0.55, 0.98, 0.91, 0.66)][index])
	draw_set_transform(Vector2.ZERO)
	_draw_craft(ship_texture, hero, Vector2(span, span * 0.59), Color.WHITE, -0.09, 0.68)


func _draw_craft(texture: ImageTexture, center: Vector2, extent: Vector2, tint: Color, turn: float, aura: float) -> void:
	draw_set_transform(center, turn)
	draw_texture_rect(star_glow, Rect2(-extent, extent * 2.0), false, Color(tint, aura))
	draw_texture_rect(texture, Rect2(-extent * 0.5, extent), false, tint)
	draw_set_transform(Vector2.ZERO)


func map_texture(kind: String) -> ImageTexture:
	match kind:
		"nebula_a": return nebula_textures[0]
		"nebula_b": return nebula_textures[1]
		"comando", "tractor", "dive5", "dive6", "dive7": return command_texture
		"upper": return raider_texture
		_: return invader_texture


func map_shield(index: int) -> Array:
	return [WHITE_SHIELD, BLUE_SHIELD, GREEN_SHIELD, RED_SHIELD, PURPLE_SHIELD, VERDANT_SHIELD][index]


func _map_palette(theme: int) -> Array:
	return [ALIEN_COLORS, NEBULA_COLORS, CRIMSON_COLORS, INDIGO_COLORS, ECLIPSE_COLORS, VERDANT_COLORS, RIFT_COLORS][theme - 1]


func map_tint(kind: String, theme := 0) -> Color:
	if theme != 0 and kind not in ["tractor", "upper"]:
		var colors := _map_palette(theme)
		var index := ["comando", "nebula_a", "nebula_b", "invasor", "dive5", "dive6", "dive7"].find(kind)
		return colors[posmod(index, colors.size())]
	match kind:
		"tractor": return Color("#79cfff")
		"comando": return ALIEN_COLORS[0]
		"nebula_a": return NEBULA_COLORS[2]
		"nebula_b": return NEBULA_COLORS[3]
		"dive5": return ECLIPSE_COLORS[2]
		"dive6": return VERDANT_COLORS[1]
		"dive7": return RIFT_COLORS[1]
		"upper": return Color.WHITE
		_: return ALIEN_COLORS[3]


func map_icon(kind: String) -> ImageTexture:
	if kind == "erase":
		return null
	if kind == "shield":
		var shield := Image.create(7, 4, false, Image.FORMAT_RGBA8)
		for row in Level.SHIELD_PATTERN.size():
			for column in 7:
				if Level.SHIELD_PATTERN[row][column] == "#":
					shield.set_pixel(column, row, Color("#dce8ef"))
		shield.resize(35, 20, Image.INTERPOLATE_NEAREST)
		return ImageTexture.create_from_image(shield)
	var icon := map_texture(kind).get_image()
	var tint := map_tint(kind)
	for y in icon.get_height():
		for x in icon.get_width():
			icon.set_pixel(x, y, icon.get_pixel(x, y) * tint)
	return ImageTexture.create_from_image(icon)


func _mesh_quad(points: PackedVector3Array, colors: PackedColorArray, a: Vector2,
		b: Vector2, c: Vector2, d: Vector2, tint: Color) -> void:
	for point: Vector2 in [a, b, c, a, c, d]:
		points.append(Vector3(point.x, point.y, 0.0))
		colors.append(tint)


func _mesh_rect(points: PackedVector3Array, colors: PackedColorArray, box: Rect2, tint: Color) -> void:
	_mesh_quad(points, colors, box.position, Vector2(box.end.x, box.position.y),
		box.end, Vector2(box.position.x, box.end.y), tint)


func _draw_mobile_shields(palette: Array) -> void:
	if level.shields.size() != shield_mesh_count:
		shield_mesh_count = level.shields.size()
		shield_mesh = null
		if shield_mesh_count > 0:
			var points := PackedVector3Array()
			var colors := PackedColorArray()
			for segment in level.shields:
				var tile: Rect2 = segment.rect
				_mesh_rect(points, colors, tile, palette[0])
				_mesh_rect(points, colors, tile.grow(-1), palette[1])
				_mesh_rect(points, colors, Rect2(tile.position + Vector2(2, 2), Vector2(tile.size.x - 4, 3)), palette[2])
				var a := tile.position + Vector2(2, 6)
				var b := tile.end - Vector2(2, 2)
				var side := (b - a).normalized().orthogonal() * 0.5
				_mesh_quad(points, colors, a + side, b + side, b - side, a - side, palette[3])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_COLOR] = colors
			shield_mesh = ArrayMesh.new()
			shield_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if shield_mesh != null:
		draw_mesh(shield_mesh, null)


func _draw_arena() -> void:
	var violet := _in_nebula()
	var crimson := _in_crimson()
	var indigo := _in_indigo()
	var eclipse := _in_eclipse()
	var verdant := _in_verdant()
	var rift := _in_rift()
	var alien_colors := ALIEN_COLORS
	var zone_edge := Color("#53668f")
	if rift:
		alien_colors = RIFT_COLORS
		zone_edge = Color("#827bde")
	elif verdant:
		alien_colors = VERDANT_COLORS
		zone_edge = Color("#65ac8f")
	elif eclipse:
		alien_colors = ECLIPSE_COLORS
		zone_edge = Color("#5b7c83")
	elif indigo:
		alien_colors = INDIGO_COLORS
		zone_edge = Color("#899fe0")
	elif crimson:
		alien_colors = CRIMSON_COLORS
		zone_edge = Color("#d77e87")
	elif violet:
		alien_colors = NEBULA_COLORS
		zone_edge = Color("#a680b6")
	var zone := Rect2(Vector2.ZERO, Level.FIELD)
	draw_rect(zone, Color(0.023, 0.035, 0.095, 0.67))
	draw_rect(zone, zone_edge, false, 1.5)
	var defense := Level.DEFENSE
	draw_rect(Rect2(0, defense, Level.FIELD.x, Level.FIELD.y - defense), Color(0.09, 0.15, 0.28, 0.5))
	for x in range(16, int(Level.FIELD.x), 30):
		draw_line(Vector2(x, defense), Vector2(x + 12, defense), Color("#55759d"), 2)
	for corner in [Vector2.ZERO, Vector2(Level.FIELD.x, 0), Vector2(0, Level.FIELD.y), Level.FIELD]:
		var inward := Vector2(1 if corner.x == 0 else -1, 1 if corner.y == 0 else -1)
		draw_line(corner, corner + Vector2(inward.x * 21, 0), MINT, 3)
		draw_line(corner, corner + Vector2(0, inward.y * 21), MINT, 3)
	if rift:
		_draw_tractor()
	for alien in level.fleet:
		var box := _visual_alien(alien)
		var tint: Color = alien_colors[int(alien.row) % alien_colors.size()]
		if alien.get("diving", false):
			tint = tint.lerp(Color("#fff3a1"), 0.32 + 0.25 * sin(elapsed * 14.0))
		var sprite: ImageTexture = nebula_textures[int(alien.row) % 2] if violet else (command_texture if int(alien.row) < 2 else invader_texture)
		if alien.has("model"):
			sprite = map_texture(alien.model)
			tint = map_tint(alien.model, level.custom_palette)
			if alien.get("diving", false):
				tint = tint.lerp(Color("#fff3a1"), 0.32 + 0.25 * sin(elapsed * 14.0))
		if alien.get("tractor", false):
			tint = Color("#79cfff")
			draw_texture_rect(star_glow, box.grow(9.0), false, Color("#719cf080"))
		draw_texture_rect(sprite, box, false, tint)
		if alien.get("tractor", false):
			draw_rect(Rect2(box.get_center() - Vector2(3, 2), Vector2(6, 4)), Color("#a4ffff"))
		var glint := 0.45 + sin(elapsed * 8 + float(alien.column)) * 0.22
		draw_rect(Rect2(box.get_center() + Vector2(-3, 5), Vector2(6, 2)), Color(tint, glint))
	if not level.raider.is_empty():
		var box: Rect2 = level.raider.rect
		if motion_phase == Level.Phase.PLAYING and draw_fraction < 1.0 and previous_raider.has_area():
			box.position = previous_raider.position.lerp(box.position, draw_fraction)
		draw_texture_rect(raider_glow, box.grow_individual(12.0, 8.0, 12.0, 8.0), false)
		draw_texture_rect(raider_texture, box, false)
	var shield_colors := VERDANT_SHIELD if verdant else (WHITE_SHIELD if (eclipse or level.custom_map) else (PURPLE_SHIELD if indigo else BLUE_SHIELD))
	if crimson:
		shield_colors = RED_SHIELD
	elif violet:
		shield_colors = GREEN_SHIELD
	if level.custom_map:
		shield_colors = map_shield(level.custom_shield)
	if reuse_space:
		_draw_mobile_shields(shield_colors)
	else:
		for segment in level.shields:
			var tile: Rect2 = segment.rect
			draw_rect(tile, shield_colors[0])
			draw_rect(tile.grow(-1), shield_colors[1])
			draw_rect(Rect2(tile.position + Vector2(2, 2), Vector2(tile.size.x - 4, 3)), shield_colors[2])
			draw_line(tile.position + Vector2(2, 6), tile.end - Vector2(2, 2), shield_colors[3], 1)
	for shot in level.lasers:
		var box: Rect2 = shot
		if draw_fraction < 1.0 and existing_lasers.has(shot):
			box.position.y += Level.LASER_SPEED * motion_step * (1.0 - draw_fraction)
		_draw_player_laser(box)
	for shot in level.bombs:
		var box: Rect2 = shot
		if draw_fraction < 1.0 and existing_bombs.has(shot):
			box.position.y -= Level.BOMB_SPEED * motion_step * (1.0 - draw_fraction)
		_draw_laser(box, Color("#ffd279") if crimson else (Color("#ffb66b") if violet else CORAL))
	if level.phase == Level.Phase.RESPAWNING:
		if level.capture_loss:
			_draw_captured_ship()
		else:
			_draw_player_blast(level.death_center, _visual_age(level.death_elapsed))
	elif not level.final_hit and (level.immunity <= 0.0 or fmod(level.immunity * 13, 2) < 1):
		var ship_box := level.ship
		if draw_fraction < 1.0:
			ship_box.position = previous_ship.position.lerp(ship_box.position, draw_fraction)
		var tail := Rect2(ship_box.get_center() + Vector2(-18, 6), Vector2(36, 28))
		draw_texture_rect(star_glow, tail, false, Color(0.64, 0.9, 1.0, 0.92))
		draw_texture_rect(ship_texture, ship_box, false)
	for burst in level.bursts:
		_draw_burst(burst)

func _draw_player_blast(center: Vector2, seconds: float) -> void:
	var progress := clampf(seconds / Level.PLAYER_BLAST_TIME, 0.0, 1.0)
	if progress >= 1.0:
		return
	var fade := 1.0 - progress
	var radius := 10.0 + 43.0 * progress
	_draw_blast_ring(center, radius, Color(GOLD, fade * 0.9))
	_draw_blast_ring(center, radius * 0.62, Color("#ff7948", fade))
	if progress < 0.32:
		var core := Color("#fff5ce", fade * (1.0 - smoothstep(0.17, 0.32, progress)))
		draw_rect(Rect2(center - Vector2(13, 3), Vector2(26, 6)), core)
		draw_rect(Rect2(center - Vector2(3, 13), Vector2(6, 26)), core)
	for i in range(16):
		var angle := float(i) * TAU / 16.0 + 0.21
		var fragment := center + Vector2.from_angle(angle) * (7.0 + radius * (0.55 + 0.23 * float(i % 4)))
		fragment.y += progress * progress * 17.0
		var px := 4.0 if i % 3 == 0 else 3.0
		draw_rect(Rect2(fragment, Vector2(px, px)), Color(Color("#90dafd") if i % 3 == 0 else GOLD, fade))


func _draw_player_laser(shot: Rect2) -> void:
	draw_rect(shot.grow(5), Color("#ff202c", 0.17))
	draw_rect(shot.grow(2), Color("#ff243b", 0.52))
	draw_rect(shot, Color("#ff3547"))
	draw_rect(Rect2(shot.position + Vector2(1.5, 1), Vector2(maxf(1, shot.size.x - 3), maxf(1, shot.size.y - 2))), Color("#fff4dc"))


func _draw_laser(shot: Rect2, tint: Color) -> void:
	draw_rect(shot.grow(3), Color(tint, 0.20))
	draw_rect(shot, tint)
	draw_rect(shot.grow(-2), Color("#fff6e9"))


func _draw_burst(burst: Dictionary) -> void:
	var age := _visual_age(burst.age)
	var pos: Vector2 = burst.pos
	if age < Level.BLAST_TIME:
		_draw_burst_particles(burst, pos, 1.0 - age / Level.BLAST_TIME)
	if burst.raider and level.phase != Level.Phase.WON:
		_draw_raider_award(pos, age / Level.RAIDER_POPUP_TIME)


func _draw_tractor() -> void:
	if level.beam_pilot.is_empty():
		return
	var box := _visual_alien(level.beam_pilot)
	var end_y := Level.SHIP_START.y + 24.0
	var base := Vector2(level.beam_goal.x, end_y)
	var tip := Vector2(box.get_center().x, box.end.y - 2.0)
	var width := Level.BEAM_HALF_WIDTH
	if level.beam_age < Level.BEAM_WARNING and not level.capture_loss:
		draw_line(base - Vector2(width, 0.0), base + Vector2(width, 0.0), Color("#79adff"), 2.5)
		draw_line(tip, base, Color(0.45, 0.71, 1.0, 0.38), 1.3)
		return
	var fade := 1.0 - smoothstep(0.61, Level.CAPTURE_TRAVEL, level.death_elapsed) if level.capture_loss else 1.0
	if fade <= 0.0:
		return
	draw_colored_polygon(PackedVector2Array([tip - Vector2(5, 0), tip + Vector2(5, 0),
		base + Vector2(width, 0), base - Vector2(width, 0)]), Color(0.19, 0.39, 0.95, 0.19 * fade))
	var phase := fposmod(_visual_age(level.beam_age + level.death_elapsed) * 9.0, 1.0)
	for i in range(22):
		var t := (i + phase) / 22.0
		var center := tip.lerp(base, t)
		var w := lerpf(5.0, width, t)
		var tint := Color("#63e3ff") if i % 3 == 0 else Color("#4664ff")
		tint.a = fade * (0.67 if i % 3 == 0 else 0.52)
		draw_polyline(PackedVector2Array([center - Vector2(w, 4), center + Vector2(-w * .70, 0),
			center + Vector2(w * .70, 0), center + Vector2(w, -4)]), tint, 2.3, true)


func _draw_captured_ship() -> void:
	var t := clampf(_visual_age(level.death_elapsed) / Level.CAPTURE_TRAVEL, 0.0, 1.0)
	if t >= 1.0:
		return
	var center := level.death_center.lerp(level.capture_target, smoothstep(0.0, 1.0, t))
	var radius := level.ship.size * lerpf(1.0, 0.38, t)
	var points := PackedVector2Array()
	for i in range(4):
		var sign_x := 1.0 if i in [1, 2] else -1.0
		var sign_y := 1.0 if i >= 2 else -1.0
		points.append(center + (Vector2(sign_x, sign_y) * radius * 0.5).rotated(TAU * t * 1.8))
	draw_polygon(points, PackedColorArray([Color(0.86, 0.95, 1.0, 1.0 - smoothstep(0.72, 1.0, t))]),
		PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]), ship_texture)
	if t > 0.65:
		draw_circle(level.capture_target, (1.0 - t) * 38.0, Color(0.50, 0.78, 1.0, 0.45 * (1.0 - t)), false, 2.0, true)


func _draw_raider_award(pos: Vector2, progress: float) -> void:
	var font := ThemeDB.fallback_font
	const FONT_SIZE := 26
	var label := "+%d" % Level.RAIDER_AWARD
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
	var left := clampf(pos.x - width * 0.5, 4.0, Level.FIELD.x - width - 4.0)
	var baseline := Vector2(roundf(left), roundf(maxf(24.0, pos.y - 12.0 - progress * 15.0)))
	var opacity := 1.0 - smoothstep(0.60, 1.0, progress)
	draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, 4, Color(Color("#27162d"), opacity))
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, Color(GOLD, opacity))


func _draw_burst_particles(burst: Dictionary, pos: Vector2, fade: float) -> void:
	var palette := VERDANT_COLORS if _in_verdant() else (ECLIPSE_COLORS if _in_eclipse() else (CRIMSON_COLORS if _in_crimson() else (NEBULA_COLORS if _in_nebula() else ALIEN_COLORS)))
	if level.custom_map:
		palette = _map_palette(level.custom_palette)
	var tint: Color = RAIDER_COLOR if burst.get("raider", false) else palette[int(burst.row) % palette.size()]
	if burst.has("model"):
		tint = map_tint(burst.model, level.custom_palette)
	var travel := (1.0 - fade) * 47.0
	for index in range(12):
		var angle := float(index) * TAU / 12.0 + float(burst.row) * 0.37
		var pixel := pos + Vector2.from_angle(angle) * (7.0 + travel * (0.66 + float(index % 4) * 0.14))
		var size := 3 + index % 4
		draw_rect(Rect2(pixel, Vector2.ONE * size), Color(tint, fade))
	_draw_blast_ring(pos, 7 + travel * 0.72, Color(tint, fade * 0.74))
	if fade > 0.63:
		var flash := Color("#fff5c9", smoothstep(0.63, 0.90, fade))
		draw_rect(Rect2(pos - Vector2(10, 3), Vector2(20, 6)), flash)
		draw_rect(Rect2(pos - Vector2(3, 10), Vector2(6, 20)), flash)
