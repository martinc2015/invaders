extends Control

const Level = preload("res://level.gd")
const MapEditor = preload("res://map_editor.gd")
const Art = preload("res://art.gd")
const Audio = preload("res://audio.gd")
const WHITE := Color("#f5f4ff")
const MUTED := Color("#c0c9e6")
const MINT := Color("#8ff8d3")
const GOLD := Color("#ffdb95")
const PAD_THRESHOLD := 0.42
const PAD_RELEASE_THRESHOLD := 0.30
const MOBILE_TAP_TIME := 0.10
const MOBILE_LASER_INTERVAL := 0.30
const STAGE_CLEAR_TIME := 2.8
const CREDITS_TIME := 19.0
const DEFAULT_FAREWELL := "¡Felicitaciones,\nno sos tan manco y ganaste!"
const CREDIT_STOPS := [0.0, 100.0, 208.0, 344.0, 395.0, 515.0, 642.0]
const PHONE_CREDIT_STOPS := [0.0, 145.0, 300.0, 475.0, 565.0, 705.0, 875.0]
const PHONE_CREDIT_HEIGHTS := [140.0, 104.0, 160.0, 76.0, 76.0, 104.0, 180.0]
const CREDIT_FONT_SIZES := [49, 34, 33, 30, 34, 34, 39]

class ScoreDisplay:
	extends Control
	const SHAPES := [
		[14, 17, 17, 17, 17, 17, 14], [4, 12, 4, 4, 4, 4, 14],
		[14, 17, 1, 2, 4, 8, 31], [30, 1, 1, 14, 1, 1, 30],
		[2, 6, 10, 18, 31, 2, 2], [31, 16, 16, 30, 1, 1, 30],
		[14, 16, 16, 30, 17, 17, 14], [31, 1, 2, 4, 8, 8, 8],
		[14, 17, 17, 14, 17, 17, 14], [14, 17, 17, 15, 1, 1, 14],
	]
	var digits := "000000"

	func _ready() -> void:
		custom_minimum_size = Vector2(174, 37)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		accessibility_description = "Puntaje: 0"
		resized.connect(queue_redraw)

	func set_points(points: int) -> void:
		var next_digits := "%06d" % points
		if next_digits != digits:
			digits = next_digits
			accessibility_description = "Puntaje: %d" % points
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#190f13"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("#59351e"), false, 1.0)
		var pitch := minf(4.45, (size.x - 15.0) / (digits.length() * 6.0 - 2.0))
		var origin := (size - Vector2((digits.length() * 6.0 - 2.0) * pitch, 6.0 * pitch)) * 0.5
		for index in range(digits.length()):
			var pattern: Array = SHAPES[digits.unicode_at(index) - 48]
			for row in range(7):
				for column in range(5):
					var at := origin + Vector2(index * 6 + column, row) * pitch
					var lit := (int(pattern[row]) & (1 << (4 - column))) != 0
					draw_circle(at, pitch * 0.37, Color("#ffc45a") if lit else Color("#47291b"), true, -1.0, true)


enum View { COVER, LIVE, PAUSED, RESULT, STAGE_CLEAR, CREDITS, LEVELS, EDITOR, SCORE_CHECK }
var view := View.COVER
var stage_clear_delay := 0.0
var ending_elapsed := 0.0
var highest_unlocked := 1
var level := Level.new()
var art := Art.new()
var audio := Audio.new()
var held_keys := {}
var held_touch := {}
var mobile_web := false
var mobile_nudge := 0.0
var mobile_nudge_time := 0.0
var held_mouse := {}
var touch_buttons := {}
var pad_device := -1
var pad_buttons := {}
var pad_axis_x := 0
var pad_axis_y := 0
var pad_move := 0
var pad_left := false
var pad_right := false
var pad_fire := false

var title: Label
var subtitle: Label
var hints: Label
var footer: Label
var hud: HBoxContainer
var score_label: ScoreDisplay
var life_icons: Array[TextureRect] = []
var mobile_hint: Label
var play: Button
var levels_menu: Button
var editor_menu: Button
var editor: MapEditor
var editor_access := false
var saved_campaign_rng: int
var level_buttons: Array[Button] = []
var level_numbers: Array[Label] = []
var level_names: Array[Label] = []
var level_locks: Array[Label] = []
var levels_back: Button
var mute: Button
var pause: Button
var pause_return: Button
var left: Button
var right: Button
var fire: Button
var panel: Panel
var result_title: Label
var result_detail: Label
var next: Button
var credits_background: ColorRect
var credit_lines: Array[Label] = []
var phone_credits_area := Rect2()
var web: JavaScriptObject
var play_callback: JavaScriptObject
var levels_callback: JavaScriptObject
var editor_callback: JavaScriptObject
var fullscreen_exit_callback: JavaScriptObject
var credits_place_callback: JavaScriptObject
var score_complete_callback: JavaScriptObject


func _ready() -> void:
	Input.joy_connection_changed.connect(_pad_connection_changed)
	if OS.has_feature("pc") and DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_FULLSCREEN
	add_child(art)
	add_child(audio)
	art.level = level
	level.player_fired.connect(audio.shot)
	level.alien_destroyed.connect(audio.explosion)
	level.raider_destroyed.connect(audio.bonus_coin)
	level.player_hit.connect(_on_player_hit)
	level.beam_opened.connect(audio.beam_start)
	level.beam_closed.connect(audio.beam_stop)
	level.ship_captured.connect(_on_ship_captured)

	title = _label("ÓRBITA CERO", 105, WHITE)
	var title_font := FontVariation.new()
	title_font.base_font = ThemeDB.fallback_font
	title_font.variation_embolden = 1.25
	title.add_theme_font_override("font", title_font)
	title.add_theme_color_override("font_shadow_color", Color("#152041"))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 5)
	subtitle = _label("Derribá la flota. Defendé la órbita.", 30, MINT)
	hints = _label("Flechas o A/D  ·  Disparo: Espacio, Enter, 0 o . numérico  ·  Esc: pausa", 19, MUTED)
	footer = _label("Versión local", 18, MUTED)
	hud = HBoxContainer.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_theme_constant_override("separation", 6)
	add_child(hud)
	score_label = ScoreDisplay.new()
	hud.add_child(score_label)
	for i in range(Level.STARTING_RESERVES):
		var icon := TextureRect.new()
		icon.texture = art.ship_texture
		icon.custom_minimum_size = Vector2(30, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hud.add_child(icon)
		life_icons.append(icon)
	mobile_hint = _label("Tocá los lados para moverte · Disparo automático", 18, MUTED)
	mobile_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mobile_hint.visible = false

	play = _button("JUGAR", 42, true)
	play.pressed.connect(_start)
	levels_menu = _button("NIVELES", 35)
	levels_menu.pressed.connect(_open_levels)
	editor_menu = _button("Edición de mapa", 32)
	editor_menu.pressed.connect(_open_editor)
	mute = _button("Sonido: sí", 23)
	mute.pressed.connect(_toggle_audio)
	pause = _button("Pausa", 23)
	pause.pressed.connect(_toggle_pause)
	left = _move_button(true, "Mover a la izquierda")
	right = _move_button(false, "Mover a la derecha")
	fire = _button("DISPARAR", 28, true)
	touch_buttons = { "left": left, "right": right, "fire": fire }
	for action in touch_buttons:
		var button: Button = touch_buttons[action]
		button.focus_mode = Control.FOCUS_NONE
		button.button_down.connect(_hold_mouse.bind(action, true))
		button.button_up.connect(_hold_mouse.bind(action, false))

	panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(Color("#141a35"), Color("#687bb8"), 16, 2))
	add_child(panel)
	result_title = _label("", 64, WHITE)
	result_detail = _label("", 26, MUTED)
	next = _button("Continuar", 28, true)
	next.pressed.connect(_continue_or_restart)
	pause_return = _button("Volver al menú", 28)
	pause_return.pressed.connect(_return_from_pause)
	for stage in range(1, Level.LAST_STAGE + 1):
		var stage_button := _button("", 26)
		stage_button.add_theme_color_override("font_disabled_color", Color("#959cc2"))
		stage_button.add_theme_stylebox_override("disabled", _style(Color("#25293e"), Color("#424963"), 8, 1))
		stage_button.pressed.connect(_start_selected.bind(stage))
		level_buttons.append(stage_button)
		var number := _label(str(stage), 26, MINT)
		var name := _label(String(Level.STAGE_NAMES[stage - 1]).to_upper(), 26, WHITE)
		var locked := _label("BLOQUEADO", 19, MUTED)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		locked.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for column in [number, name, locked]:
			column.reparent(stage_button, false)
		level_numbers.append(number)
		level_names.append(name)
		level_locks.append(locked)
	levels_back = _button("Volver", 25)
	levels_back.pressed.connect(_close_levels)

	credits_background = ColorRect.new()
	credits_background.color = Color.BLACK
	credits_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits_background.clip_contents = true
	credits_background.z_index = 1
	add_child(credits_background)
	var credit_copy := [
		"LA BATALLA HA TERMINADO",
		"La galaxia está a salvo... por ahora.",
		"Miles de invasores fueron derrotados y, contra todo pronóstico, sobreviviste.",
		"Completaste los %d niveles" % Level.LAST_STAGE,
		"",
		"Que la fuerza y los FPS te acompañen.",
		DEFAULT_FAREWELL,
	]
	for index in credit_copy.size():
		var line := _label(credit_copy[index], CREDIT_FONT_SIZES[index], GOLD)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.reparent(credits_background, false)
		credit_lines.append(line)


	_register_web()
	editor_access = OS.get_cmdline_user_args().has("--editor-map")
	if web != null and web.invadersEditorEnabled != null:
		editor_access = bool(web.invadersEditorEnabled())
	if editor_access:
		if web != null:
			editor_callback = JavaScriptBridge.create_callback(_open_editor_from_web)
			web.invadersEditor = editor_callback
		editor = MapEditor.new()
		add_child(editor)
		editor.hide()
		editor.setup(art, web)
		editor.back_requested.connect(_close_editor)
		editor.play_requested.connect(_test_custom_map)
	_read_unlocked()
	if mobile_web:
		art.enable_mobile_rendering()
		hints.text = "Tocá los lados para moverte · Disparo automático"
	footer.text = _build_text()
	footer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.clip_text = true
	resized.connect(_layout)
	level.reset()
	_show(View.COVER)
	if web == null:
		play.grab_focus()


func _label(text_value: String, font_size: int, color: Color) -> Label:
	var item := Label.new()
	item.text = text_value
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_color_override("font_color", color)
	item.add_theme_font_size_override("font_size", font_size)
	add_child(item)
	return item


func _style(fill: Color, edge: Color, radius: int, border: int) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.border_color = edge
	skin.set_border_width_all(border)
	skin.set_corner_radius_all(radius)
	return skin


func _button(text_value: String, font_size: int, accent := false) -> Button:
	var item := Button.new()
	item.text = text_value
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_stylebox_override("normal", _style(MINT if accent else Color("#192743"), Color("#65d6bc") if accent else Color("#6679a6"), 8, 2))
	item.add_theme_stylebox_override("hover", _style(Color("#baffeb") if accent else Color("#304a6b"), MINT, 8, 2))
	item.add_theme_stylebox_override("pressed", _style(Color("#ffdd9b"), GOLD, 8, 2))
	item.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, Color("#fff6da"), 8, 3))
	item.add_theme_color_override("font_color", Color("#092b2c") if accent else WHITE)
	item.add_theme_color_override("font_hover_color", Color("#092b2c") if accent else WHITE)
	item.add_theme_color_override("font_pressed_color", Color("#19233a"))
	item.add_theme_color_override("font_focus_color", Color("#092b2c") if accent else WHITE)
	add_child(item)
	return item


func _move_button(to_left: bool, description: String) -> Button:
	var item := _button("", 1)
	# Draw the arrow rather than relying on a glyph in the web font.
	var mirror := ' transform="translate(32 0) scale(-1 1)"' if not to_left else ""
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><path%s fill="#ffffff" d="M4 16 L16 4 V12 H28 V20 H16 V28 Z"/></svg>' % mirror
	var image := Image.new()
	image.load_svg_from_string(svg)
	item.icon = ImageTexture.create_from_image(image)
	item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_theme_color_override("icon_normal_color", WHITE)
	item.add_theme_color_override("icon_hover_color", WHITE)
	item.add_theme_color_override("icon_pressed_color", Color("#19233a"))
	item.tooltip_text = description
	item.accessibility_description = description
	return item


func _place(item: Control, box: Rect2) -> void:
	item.position = box.position
	item.size = box.size


func _layout() -> void:
	if play == null or size.x <= 0.0 or size.y <= 0.0:
		return
	art.screen = size
	if view == View.EDITOR:
		_place(editor, Rect2(Vector2.ZERO, size))
		editor.arrange(_phone_safe_rect() if mobile_web else Rect2(Vector2.ZERO, size), mobile_web and size.y > size.x)
		editor.sync_file_buttons(size)
		if web != null and web.invadersFullscreenInset != null:
			web.invadersFullscreenInset(false)
		_sync_web_play()
		return
	if editor != null:
		editor.sync_file_buttons(size)
	if mobile_web:
		_layout_phone()
		_sync_web_play()
		return
	art.field_aspect = 1.0
	art.cover_focus = Vector2(0.49, 0.48)
	art.cover_scale = 1.0
	var center := size.x * 0.5
	var width := minf(980, size.x - 48)
	var y := size.y
	_place(title, Rect2(center - width * 0.5, y * 0.075, width, minf(132, y * 0.19)))
	_place(subtitle, Rect2(center - width * 0.5, y * 0.25, width, 48))
	var compact := size.x / maxf(y, 1.0) > 1.6
	var play_height := 66.0 if compact else 74.0
	var levels_height := 54.0 if compact else 62.0
	var editor_height := 49.0 if compact else 56.0
	var menu_height := play_height + levels_height + (editor_height + 20.0 if editor_access else 12.0)
	var hint_height := 34.0
	var footer_y := y - (28.0 if compact else 42.0)
	var last_hint_y := footer_y - hint_height - 9.0 - _score_menu_reserve(46.0)
	var menu_y := minf(y * 0.70, last_hint_y - menu_height - 10.0)
	_place(play, Rect2(center - 150.0, menu_y, 300.0, play_height))
	_place(levels_menu, Rect2(center - 150.0, menu_y + play_height + (10.0 if editor_access else 12.0), 300.0, levels_height))
	_place(editor_menu, Rect2(center - 150.0, levels_menu.get_rect().end.y + 10.0, 300.0, editor_height))
	var hint_y := clampf(y * 0.85, menu_y + menu_height + 10.0, last_hint_y)
	_place(hints, Rect2(center - width * 0.5, hint_y, width, hint_height))
	_place(footer, Rect2(17, footer_y, size.x - 34, 26 if compact else 34))

	var reserve_y := 146.0 if compact else 186.0
	var scale := minf((size.x - 18) / Level.FIELD.x, (y - reserve_y) / Level.FIELD.y)
	var field_size := Level.FIELD * scale
	var top := maxf(56, (y - field_size.y - 42) * 0.5) if compact else maxf(78, (y - field_size.y - 37) * 0.5)
	var x := center - field_size.x * 0.5
	art.field_offset = Vector2(x, top)
	art.field_scale = scale
	var compact_bar := 45.0 if compact else 62.0
	var menu := view == View.COVER or view == View.LEVELS
	var bar := maxf(14, y * 0.025) if menu else top - compact_bar
	var hud_height := 42.0 if compact else 54.0
	var button_height := 38.0 if compact else 49.0
	var mute_width := 132.0 if compact else 152.0
	var pause_width := 88.0 if compact else 105.0
	var mute_x := (size.x - mute_width - 24.0) if menu else (x + field_size.x - mute_width - 14.0)
	var hud_x := x
	if web != null and web.invadersFullscreenInset != null:
		var inset = web.invadersFullscreenInset(view != View.CREDITS)
		if hud.visible and bar < size.y * float(inset.bottom) + 4.0:
			hud_x = maxf(x, size.x * float(inset.right) + 12.0)
	_place(hud, Rect2(hud_x, bar, field_size.x - (150 if compact else 185) - (hud_x - x), hud_height))
	_place(mobile_hint, Rect2(x, top + field_size.y + 5, field_size.x, 26))
	_place(mute, Rect2(mute_x, bar, mute_width, button_height))
	_place(pause, Rect2(mute_x - pause_width - 12.0, bar, pause_width, button_height))

	var touch_height := 43.0 if compact else 53.0
	var touch_margin := 72.0 if compact else 96.0
	var touch_gap := 9.0 if compact else 13.0
	var touch_y := minf(y - touch_margin, top + field_size.y + touch_gap)
	var move_width := 108.0 if compact else 130.0
	var move_spacing := 120.0 if compact else 145.0
	var fire_width := 158.0 if compact else 193.0
	left.add_theme_constant_override("icon_max_width", 26 if compact else 31)
	right.add_theme_constant_override("icon_max_width", 26 if compact else 31)
	_place(left, Rect2(x, touch_y, move_width, touch_height))
	_place(right, Rect2(x + move_spacing, touch_y, move_width, touch_height))
	_place(fire, Rect2(art.field_offset.x + field_size.x - fire_width, touch_y, fire_width, touch_height))
	if not compact and y > size.x * 1.12:
		touch_y = minf(y - 176, top + field_size.y + 26)
		_place(left, Rect2(x, touch_y, 157, 110))
		_place(right, Rect2(x + 177, touch_y, 157, 110))
		_place(fire, Rect2(art.field_offset.x + field_size.x - 235, touch_y, 235, 110))
	var middle := top + field_size.y * 0.5
	_place(panel, Rect2(center - 335, middle - 124, 670, 248))
	_place(result_title, Rect2(center - 330, middle - 102, 660, 76))
	_place(result_detail, Rect2(center - 324, middle - 20, 648, 48))
	_place(next, Rect2(center - 150, middle + 48, 300, 61))
	if view == View.PAUSED:
		_place(next, Rect2(center - 150, middle - 20, 300, 56))
		_place(pause_return, Rect2(center - 150, middle + 48, 300, 56))
	_place(credits_background, Rect2(Vector2.ZERO, size))
	if view == View.CREDITS:
		_layout_credits()
	elif view == View.LEVELS:
		var selector_top := y * 0.5 - 272.0
		_place(panel, Rect2(center - 360, selector_top, 720, 544))
		_place(result_title, Rect2(center - 335, selector_top + 10, 670, 64))
		_place(result_detail, Rect2(center - 335, selector_top + 70, 670, 33))
		for index in level_buttons.size():
			_place(level_buttons[index], Rect2(center - 280, selector_top + 109 + index * 47, 560, 41))
			_place(level_numbers[index], Rect2(20, 0, 44, 43))
			_place(level_names[index], Rect2(78, 0, 304, 43))
			_place(level_locks[index], Rect2(400, 0, 138, 43))
		_place(levels_back, Rect2(center - 100, selector_top + 455, 200, 50))
	_sync_web_play()


func _phone_safe_rect() -> Rect2:
	var left_pad := 14.0
	var top_pad := 10.0
	var right_pad := 14.0
	var bottom_pad := 10.0
	if web != null and web.invadersSafeViewport != null:
		var inset = web.invadersSafeViewport()
		left_pad = maxf(left_pad, size.x * float(inset.left) + 8.0)
		top_pad = maxf(top_pad, size.y * float(inset.top) + 6.0)
		right_pad = maxf(right_pad, size.x * float(inset.right) + 8.0)
		bottom_pad = maxf(bottom_pad, size.y * float(inset.bottom) + 6.0)
	return Rect2(left_pad, top_pad, size.x - left_pad - right_pad, size.y - top_pad - bottom_pad)


func _layout_phone() -> void:
	var area := _phone_safe_rect()
	var portrait := size.y > size.x
	var center := area.get_center()
	var menu := view == View.COVER or view == View.LEVELS
	var badge_right := 0.0
	if web != null and web.invadersFullscreenInset != null:
		var badge = web.invadersFullscreenInset(view != View.CREDITS)
		badge_right = size.x * float(badge.right)
	var header := 112.0 if portrait else 70.0
	var footer_h := 45.0 if portrait else 28.0
	var hint_h := 55.0 if portrait else 0.0
	var field_w := area.size.x
	var field_h := minf(area.size.y - header - footer_h - hint_h, field_w * (0.93 if portrait else 0.54))
	if not portrait:
		field_w = minf(field_w, field_h * 2.13)
	var field_y := area.position.y + header + maxf(0.0, (area.size.y - header - footer_h - hint_h - field_h) * 0.45)
	var field := Rect2(center.x - field_w * 0.5, field_y, field_w, field_h)
	art.field_offset = field.position
	art.field_scale = field.size.x / Level.FIELD.x
	# Project the entire arena together so enemies, bullets and hitboxes stay aligned.
	art.field_aspect = field.size.y / (Level.FIELD.y * art.field_scale)

	var bar_y := area.position.y if menu else field.position.y - header
	var button_h := 98.0 if portrait else 62.0
	var mute_w := 200.0 if portrait else 152.0
	var pause_w := 156.0 if portrait else 107.0
	var bar_right := area.end.x if menu else field.end.x
	var mute_x := bar_right - mute_w
	var pause_x := mute_x - 12.0 - pause_w
	var hud_x := field.position.x
	if not portrait or menu:
		hud_x = maxf(hud_x, badge_right + 12.0)
	score_label.custom_minimum_size = Vector2(184, 46) if portrait else Vector2(174, 39)
	for icon in life_icons:
		icon.custom_minimum_size = Vector2(38, 23) if portrait else Vector2(31, 18)
	mute.add_theme_font_size_override("font_size", 30 if portrait else 23)
	pause.add_theme_font_size_override("font_size", 30 if portrait else 23)
	mobile_hint.add_theme_font_size_override("font_size", 27)
	_place(hud, Rect2(hud_x, bar_y, maxf(310.0, pause_x - hud_x - 10.0), button_h))
	_place(mute, Rect2(mute_x, bar_y, mute_w, button_h))
	_place(pause, Rect2(pause_x, bar_y, pause_w, button_h))
	mobile_hint.visible = view == View.LIVE and portrait
	_place(mobile_hint, Rect2(field.position.x, field.end.y + 4.0, field.size.x, maxf(32.0, hint_h - 5.0)))
	_place(footer, Rect2(area.position.x, area.end.y - footer_h, area.size.x, footer_h))

	if view == View.COVER:
		_layout_phone_cover(area, portrait)
	elif view == View.LEVELS:
		_layout_phone_levels(area, portrait)
	elif view == View.CREDITS:
		phone_credits_area = area
		_place(credits_background, Rect2(Vector2.ZERO, size))
		_layout_credits()
	else:
		_layout_phone_overlay(field, portrait)


func _layout_phone_cover(area: Rect2, portrait: bool) -> void:
	var center := area.get_center().x if portrait else area.position.x + area.size.x * 0.72
	var width := area.size.x if portrait else area.size.x * 0.52
	var title_y := area.position.y + area.size.y * 0.14
	var preferred_menu_y := area.position.y + area.size.y * (0.65 if portrait else 0.46)
	var button_w := minf(500.0 if portrait else 430.0, width * 0.88)
	var button_h := (108.0 if portrait else 65.0) if editor_access else (120.0 if portrait else 75.0)
	var menu_reserve := 3.0 * button_h + 91.0 if editor_access else 2.0 * button_h + 86.0
	var menu_y := minf(preferred_menu_y, footer.position.y - menu_reserve - _score_menu_reserve(74.0 if portrait else 48.0))
	var title_px := 100 if portrait else mini(80, roundi(width * 0.14))
	var sub_px := 32 if portrait else mini(29, roundi(width * 0.052))
	title.add_theme_font_size_override("font_size", title_px)
	subtitle.add_theme_font_size_override("font_size", sub_px)
	hints.add_theme_font_size_override("font_size", 22 if portrait else 16)
	play.add_theme_font_size_override("font_size", 48 if portrait else 38)
	levels_menu.add_theme_font_size_override("font_size", 43 if portrait else 32)
	editor_menu.add_theme_font_size_override("font_size", 41 if portrait else 30)
	art.cover_focus = (area.position + area.size * (Vector2(0.50, 0.43) if portrait else Vector2(0.26, 0.46))) / size
	art.cover_scale = 0.93 if portrait else 0.88
	_place(title, Rect2(center - width * 0.5, title_y, width, 126.0 if portrait else 98.0))
	_place(subtitle, Rect2(center - width * 0.5, title_y + (126.0 if portrait else 96.0), width, 54.0))
	_place(play, Rect2(center - button_w * 0.5, menu_y, button_w, button_h))
	_place(levels_menu, Rect2(center - button_w * 0.5, menu_y + button_h + 13.0, button_w, button_h))
	_place(editor_menu, Rect2(center - button_w * 0.5, menu_y + 2.0 * (button_h + 13.0), button_w, button_h))
	_place(hints, Rect2(center - width * 0.5, menu_y + (button_h * 3.0 + 32.0 if editor_access else button_h * 2.0 + 24.0), width, 46.0))


func _layout_phone_levels(area: Rect2, portrait: bool) -> void:
	var center := area.get_center().x
	var panel_w := minf(820.0, area.size.x - 16.0)
	var row_w := panel_w - 76.0
	var row_h := minf(88.0 if portrait else 54.0, (area.size.y - 223.0) / float(level_buttons.size() + 1))
	var panel_h := 170.0 + float(level_buttons.size() - 1) * 7.0 + row_h * float(level_buttons.size() + 1)
	var y := area.get_center().y - panel_h * 0.5
	var left := center - row_w * 0.5
	_place(panel, Rect2(center - panel_w * 0.5, y, panel_w, panel_h))
	_place(result_title, Rect2(left, y + 7.0, row_w, 66.0))
	_place(result_detail, Rect2(left, y + 74.0, row_w, 46.0))
	for index in level_buttons.size():
		_place(level_buttons[index], Rect2(left, y + 125.0 + index * (row_h + 7.0), row_w, row_h))
		_place(level_numbers[index], Rect2(12.0, 0, 44.0, row_h))
		_place(level_names[index], Rect2(64.0, 0, row_w - 230.0, row_h))
		_place(level_locks[index], Rect2(row_w - 154.0, 0, 139.0, row_h))
	_place(levels_back, Rect2(center - 133.0, y + 125.0 + float(level_buttons.size()) * (row_h + 7.0) + 12.0, 266.0, row_h))


func _layout_phone_overlay(field: Rect2, portrait: bool) -> void:
	var mid := field.get_center()
	var panel_w := minf(790.0, field.size.x - 18.0)
	var panel_h := 360.0 if portrait else 275.0
	var top := mid.y - panel_h * 0.5
	var button_h := 92.0 if portrait else 65.0
	_place(panel, Rect2(mid.x - panel_w * 0.5, top, panel_w, panel_h))
	_place(result_title, Rect2(mid.x - panel_w * 0.5 + 12.0, top + 7.0, panel_w - 24.0, 82.0))
	_place(result_detail, Rect2(mid.x - panel_w * 0.5 + 12.0, top + 91.0, panel_w - 24.0, 52.0))
	var button_w := 380.0 if portrait else 320.0
	var button_y := top + (116.0 if view == View.PAUSED else panel_h - button_h - 25.0)
	_place(next, Rect2(mid.x - button_w * 0.5, button_y, button_w, button_h))
	_place(pause_return, Rect2(mid.x - button_w * 0.5, button_y + button_h + 12.0, button_w, button_h))


func _show(next_view: View) -> void:
	if view == View.CREDITS and next_view != View.CREDITS and web != null and web.invadersCancelCityLookup != null:
		web.invadersCancelCityLookup()
	view = next_view
	art.reset_motion()
	_sync_music()
	_clear_input()
	var cover := view == View.COVER
	var selector := view == View.LEVELS
	var overlay := view == View.PAUSED or view == View.RESULT or view == View.STAGE_CLEAR
	var credits := view == View.CREDITS
	var editing := view == View.EDITOR
	if editor != null:
		editor.visible = editing
	art.visible = not editing
	art.opening = cover or selector
	title.visible = cover
	subtitle.visible = cover
	play.visible = cover
	levels_menu.visible = cover
	editor_menu.visible = cover and editor_access
	hints.visible = cover
	hud.visible = not (cover or selector or credits)
	mobile_hint.visible = view == View.LIVE and mobile_web
	pause.visible = view == View.LIVE
	pause_return.visible = view == View.PAUSED
	pause_return.text = "Volver al editor" if level.custom_map else "Volver al menú"
	left.visible = view == View.LIVE and not mobile_web
	right.visible = view == View.LIVE and not mobile_web
	fire.visible = view == View.LIVE and not mobile_web
	panel.visible = overlay or selector
	credits_background.visible = credits
	mute.visible = not credits
	result_title.visible = overlay or selector
	result_detail.visible = (overlay and view != View.PAUSED) or selector
	for stage_button in level_buttons:
		stage_button.visible = selector
	levels_back.visible = selector
	next.visible = overlay
	_update_hud()
	_layout()
	if overlay:
		next.grab_focus()
	elif selector:
		level_buttons[highest_unlocked - 1].grab_focus()
	elif view == View.LIVE:
		get_viewport().gui_release_focus()


func _start(stage: int = 1) -> void:
	level.touch_mode = mobile_web
	level.reset(stage)
	_show(View.LIVE)


func _open_editor() -> void:
	if editor_access and view == View.COVER:
		_show(View.EDITOR)
		editor.back.grab_focus()


func _close_editor() -> void:
	if view == View.EDITOR:
		if web != null and web.invadersLeaveEditor != null:
			web.invadersLeaveEditor()
			return
		_show(View.COVER)
		editor_menu.grab_focus()


func _test_custom_map() -> void:
	if view != View.EDITOR or not editor.map.has_enemies():
		return
	saved_campaign_rng = level.rng.state
	level.touch_mode = mobile_web
	level.reset_custom(editor.map)
	_show(View.LIVE)


func _return_to_editor() -> void:
	level.rng.state = saved_campaign_rng
	level.custom_map = false
	_show(View.EDITOR)
	editor.test.grab_focus()


func _read_unlocked() -> void:
	if web != null and web.invadersReadProgress != null:
		var stored := int(web.invadersReadProgress(Level.LAST_STAGE))
		highest_unlocked = maxi(highest_unlocked, clampi(stored, 1, Level.LAST_STAGE))


func _save_reached_stage() -> void:
	_read_unlocked()
	if level.stage <= highest_unlocked:
		return
	highest_unlocked = level.stage
	if web != null and web.invadersSaveProgress != null:
		web.invadersSaveProgress(highest_unlocked, Level.LAST_STAGE)


func _open_levels() -> void:
	if view != View.COVER:
		return
	_read_unlocked()
	for index in level_buttons.size():
		var stage_button := level_buttons[index]
		stage_button.disabled = index >= highest_unlocked
		var disabled_color := Color("#959cc2")
		level_numbers[index].add_theme_color_override("font_color", disabled_color if stage_button.disabled else MINT)
		level_names[index].add_theme_color_override("font_color", disabled_color if stage_button.disabled else WHITE)
		level_locks[index].visible = stage_button.disabled
		stage_button.accessibility_description = "Nivel %d: %s%s" % [index + 1, Level.STAGE_NAMES[index], ", bloqueado" if stage_button.disabled else ""]
		stage_button.tooltip_text = "Llegá a este nivel para desbloquearlo." if stage_button.disabled else "Empezar una partida en este nivel."
	result_title.text = "NIVELES"
	result_title.add_theme_font_size_override("font_size", 52)
	result_detail.text = "Elegí un nivel que ya hayas alcanzado."
	_show(View.LEVELS)


func _close_levels() -> void:
	_show(View.COVER)
	levels_menu.grab_focus()


func _start_selected(stage: int) -> void:
	if view != View.LEVELS or stage < 1 or stage > highest_unlocked:
		return
	if web != null and web.invadersTryFullscreen != null:
		web.invadersTryFullscreen()
	_start(stage)


func _move_level_focus(direction: int) -> void:
	var options: Array[Button] = level_buttons.slice(0, highest_unlocked)
	options.append(levels_back)
	var current := options.find(get_viewport().gui_get_focus_owner())
	options[posmod(current + direction, options.size())].grab_focus()


func _update_hud() -> void:
	score_label.set_points(level.score)
	for i in life_icons.size():
		life_icons[i].visible = i < level.lives
	hud.accessibility_description = "Naves de reserva: %d" % level.lives


func _sync_music() -> void:
	audio.sync_music(view in [View.COVER, View.LIVE, View.STAGE_CLEAR, View.RESULT, View.CREDITS, View.LEVELS, View.SCORE_CHECK],
		view == View.PAUSED, mobile_web)
	audio.sync_beam(view == View.LIVE, view == View.PAUSED)
	if audio.sound_on and view == View.LIVE:
		if level.phase == Level.Phase.PLAYING and not level.beam_pilot.is_empty() and not audio.tractor.playing:
			audio.beam_start(level.beam_age)
		elif level.phase == Level.Phase.RESPAWNING and level.capture_loss and not audio.capture.playing:
			audio.capture_sound(level.death_elapsed)


func _toggle_audio() -> void:
	audio.sound_on = not audio.sound_on
	mute.text = "Sonido: sí" if audio.sound_on else "Sonido: no"
	if not audio.sound_on:
		audio.laser.stop()
		audio.blast.stop()
		audio.coin.stop()
	_sync_music()
	if view == View.LIVE:
		mute.release_focus()


func _toggle_pause() -> void:
	if view == View.PAUSED:
		_show(View.LIVE)
	elif view == View.LIVE:
		result_title.text = "En pausa"
		result_detail.text = ""
		next.text = "Continuar"
		_show(View.PAUSED)


func _return_from_pause() -> void:
	if view != View.PAUSED:
		return
	if level.custom_map:
		_return_to_editor()
		return
	_show(View.COVER)
	if web == null:
		play.grab_focus()


func _continue_or_restart() -> void:
	if view == View.STAGE_CLEAR:
		if level.next_stage():
			_save_reached_stage()
			result_title.add_theme_font_size_override("font_size", 64)
			_show(View.LIVE)
	elif view == View.PAUSED:
		_show(View.LIVE)
	elif view == View.RESULT:
		if level.custom_map:
			_return_to_editor()
			return
		_show(View.COVER)
		if web == null:
			play.grab_focus()


func _result() -> void:
	var won := level.phase == Level.Phase.WON
	if level.custom_map:
		result_title.add_theme_font_size_override("font_size", 54)
		result_title.text = "¡Mapa superado!" if won else "Fin de la prueba"
		result_detail.text = "Puntaje: %d" % level.score if won else "%s   Puntaje: %d" % [level.defeat, level.score]
		next.text = "Volver al editor"
		_show(View.RESULT)
		return
	if won and level.stage < Level.LAST_STAGE:
		stage_clear_delay = STAGE_CLEAR_TIME
		result_title.add_theme_font_size_override("font_size", 54)
		result_title.text = "¡Felicitaciones!"
		result_detail.text = "Pasaste el nivel %d. Ahora: %s." % [level.stage, Level.STAGE_NAMES[level.stage]]
		next.text = "Ir al nivel %d" % (level.stage + 1)
		_show(View.STAGE_CLEAR)
		return
	if _online_score() and level.score > 0 and level.score <= 999990:
		_show(View.SCORE_CHECK)
		web.invadersCheckScore(level.score)
		return
	_finish_campaign(won)


func _online_score() -> bool:
	return web != null and not editor_access and web.invadersCheckScore != null


func _score_menu_reserve(fallback: float) -> float:
	if not _online_score():
		return 0.0
	if web.invadersScoreMenuReserve != null:
		return size.y * clampf(float(web.invadersScoreMenuReserve()), 0.0, 0.35)
	return fallback


func _score_completed(arguments: Array) -> void:
	if view != View.SCORE_CHECK:
		return
	if not arguments.is_empty() and bool(arguments[0]):
		_show(View.COVER)
		return
	_finish_campaign(level.phase == Level.Phase.WON)


func _finish_campaign(won: bool) -> void:
	if won:
		_begin_credits()
		return
	result_title.add_theme_font_size_override("font_size", 64)
	result_title.text = "GAME OVER"
	result_detail.text = "%s   Puntaje: %d" % [level.defeat, level.score]
	next.text = "Volver al menú"
	_show(View.RESULT)


func _credits_font(base: int) -> int:
	return roundi(base * 1.25) if mobile_web else base


func _begin_credits() -> void:
	ending_elapsed = 0.0
	for index in credit_lines.size():
		credit_lines[index].add_theme_font_size_override("font_size", _credits_font(CREDIT_FONT_SIZES[index]))
	credit_lines[4].text = "Puntuación final: %06d" % level.score
	_set_credits_place("")
	_show(View.CREDITS)
	if web != null and web.invadersLookupCity != null:
		web.invadersLookupCity()


func _set_credits_place(place: String) -> void:
	var line := credit_lines[-1]
	line.text = DEFAULT_FAREWELL if place.is_empty() else "¡Felicitaciones!\nEn %s no son tan mancos. ¡Ganaste!" % place
	line.add_theme_font_size_override("font_size", _credits_font(CREDIT_FONT_SIZES[-1] if place.is_empty() else 31))


func _city_from_web(arguments: Array) -> void:
	if view == View.CREDITS and ending_elapsed < 13.0 and arguments.size() == 1:
		var place := str(arguments[0]).strip_edges()
		if not place.is_empty() and place.length() <= 57:
			_set_credits_place(place)


func _layout_credits() -> void:
	var progress := clampf(ending_elapsed / CREDITS_TIME, 0.0, 1.0)
	var stops := PHONE_CREDIT_STOPS if mobile_web else CREDIT_STOPS
	var offset := progress * (size.y * 0.80 + float(stops[-1]))
	var center := phone_credits_area.get_center().x if mobile_web else size.x * 0.5
	var line_width := minf(1060.0, phone_credits_area.size.x * 0.89) if mobile_web else 810.0
	for i in range(credit_lines.size()):
		var line := credit_lines[i]
		var y: float = size.y * 0.89 + stops[i] - offset
		var height: float = PHONE_CREDIT_HEIGHTS[i] if mobile_web else 108.0
		var depth := clampf(y / size.y, 0.0, 1.0)
		var scale_factor := lerpf(0.53, 1.07, depth)
		var bleed := height * 0.67 if mobile_web else 72.0
		line.visible = y > -bleed and y < size.y + bleed
		line.modulate.a = smoothstep(12.0, 120.0, y) * (1.0 - smoothstep(0.96, 1.0, progress))
		_place(line, Rect2(center - line_width * 0.5, y - height * 0.5, line_width, height))
		line.pivot_offset = line.size * 0.5
		line.scale = Vector2(scale_factor * lerpf(0.85, 1.05, depth), scale_factor)

func _hold_mouse(action: String, active: bool) -> void:
	if active and view == View.LIVE and level.phase == Level.Phase.PLAYING:
		held_mouse[action] = true
		if action == "fire":
			level.fire()
	else:
		held_mouse.erase(action)


func _clear_input(keep_mobile_direction := false) -> void:
	held_keys.clear()
	if keep_mobile_direction and mobile_web:
		# A real finger can stay down through the respawn animation.
		for index in held_touch.keys():
			if held_touch[index] != "left" and held_touch[index] != "right":
				held_touch.erase(index)
	else:
		held_touch.clear()
	held_mouse.clear()
	pad_move = 0
	pad_left = false
	pad_right = false
	pad_fire = false
	mobile_nudge = 0.0
	mobile_nudge_time = 0.0


func _on_player_hit() -> void:
	_clear_input(true)
	audio.explosion()


func _on_ship_captured() -> void:
	_clear_input(true)
	audio.capture_sound()


func _held(action: String) -> bool:
	match action:
		"left":
			if pad_left or pad_move < 0: return true
		"right":
			if pad_right or pad_move > 0: return true
		"fire":
			if pad_fire: return true
	return held_keys.values().has(action) or held_touch.values().has(action) or held_mouse.has(action)


func _reset_gamepad() -> void:
	pad_device = -1
	pad_buttons.clear()
	pad_axis_x = 0
	pad_axis_y = 0
	pad_move = 0
	pad_left = false
	pad_right = false
	pad_fire = false


func _pad_connection_changed(device: int, connected: bool) -> void:
	if not connected and device == pad_device:
		_reset_gamepad()


func _pad_direction(value: float, previous: int) -> int:
	var limit := PAD_RELEASE_THRESHOLD if previous != 0 and signf(value) == float(previous) else PAD_THRESHOLD
	return int(signf(value)) if absf(value) >= limit else 0


func _pad_navigate(direction: int) -> void:
	match view:
		View.COVER:
			var options: Array[Button] = [play, levels_menu, mute]
			if editor_access:
				options.insert(2, editor_menu)
			var current := options.find(get_viewport().gui_get_focus_owner())
			if current < 0:
				options[0 if direction < 0 else 1].grab_focus()
			else:
				options[posmod(current + direction, options.size())].grab_focus()
		View.LEVELS:
			_move_level_focus(direction)
		View.PAUSED:
			(next if get_viewport().gui_get_focus_owner() == pause_return else pause_return).grab_focus()
		View.SCORE_CHECK:
			if _online_score() and web.invadersScoreInput != null:
				web.invadersScoreInput("down" if direction > 0 else "up")


func _pad_confirm() -> void:
	var focused := get_viewport().gui_get_focus_owner() as Button
	match view:
		View.COVER:
			if focused == levels_menu:
				_open_levels()
			elif focused == mute:
				_toggle_audio()
			elif focused == editor_menu:
				_open_editor()
			elif web != null and web.invadersStartFromInput != null:
				web.invadersStartFromInput()
			else:
				_start()
		View.LEVELS:
			if focused != null and not focused.disabled:
				focused.pressed.emit()
		View.PAUSED:
			if focused == pause_return:
				_return_from_pause()
			else:
				_continue_or_restart()
		View.RESULT, View.STAGE_CLEAR:
			_continue_or_restart()
		View.SCORE_CHECK:
			if _online_score() and web.invadersScoreInput != null:
				web.invadersScoreInput("confirm")
		View.LIVE:
			if level.phase == Level.Phase.PLAYING:
				pad_fire = true
				level.fire(MOBILE_LASER_INTERVAL if mobile_web else Level.LASER_INTERVAL)


func _pad_back() -> void:
	match view:
		View.LEVELS:
			_close_levels()
		View.EDITOR:
			if not editor.clear_selection():
				_close_editor()
		View.LIVE, View.PAUSED:
			_toggle_pause()
		View.RESULT:
			_continue_or_restart()
		View.SCORE_CHECK:
			if _online_score() and web.invadersScoreInput != null:
				web.invadersScoreInput("back")


func _handle_gamepad(event: InputEvent) -> void:
	if pad_device != -1 and event.device != pad_device:
		return
	if event is InputEventJoypadMotion:
		if event.axis != JOY_AXIS_LEFT_X and event.axis != JOY_AXIS_LEFT_Y:
			return
		var previous := pad_axis_x if event.axis == JOY_AXIS_LEFT_X else pad_axis_y
		var direction := _pad_direction(event.axis_value, previous)
		if direction == previous:
			return
		pad_device = event.device
		if event.axis == JOY_AXIS_LEFT_X:
			pad_axis_x = direction
			pad_move = direction if view == View.LIVE and level.phase == Level.Phase.PLAYING else 0
		else:
			pad_axis_y = direction
			if direction != 0:
				_pad_navigate(direction)
		return
	if not event is InputEventJoypadButton:
		return
	var button: int = event.button_index
	if button not in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return
	if not event.pressed:
		pad_buttons.erase(button)
		if button == JOY_BUTTON_A: pad_fire = false
		if button == JOY_BUTTON_DPAD_LEFT: pad_left = false
		if button == JOY_BUTTON_DPAD_RIGHT: pad_right = false
		return
	if pad_buttons.has(button):
		return
	pad_device = event.device
	pad_buttons[button] = true
	match button:
		JOY_BUTTON_A:
			_pad_confirm()
		JOY_BUTTON_B:
			_pad_back()
		JOY_BUTTON_START:
			if view == View.LIVE or view == View.PAUSED:
				_toggle_pause()
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			_pad_navigate(-1 if button == JOY_BUTTON_DPAD_UP else 1)
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			if view == View.LIVE and level.phase == Level.Phase.PLAYING:
				pad_left = button == JOY_BUTTON_DPAD_LEFT or pad_left
				pad_right = button == JOY_BUTTON_DPAD_RIGHT or pad_right


func _physics_process(delta: float) -> void:
	if view == View.CREDITS:
		ending_elapsed += delta
		if ending_elapsed >= CREDITS_TIME:
			_show(View.COVER)
			if web == null:
				play.grab_focus()
		else:
			_layout_credits()
		return
	if view == View.STAGE_CLEAR:
		stage_clear_delay -= delta
		if stage_clear_delay <= 0.0:
			_continue_or_restart()
		return
	if view != View.LIVE:
		return
	var move := float(int(_held("right")) - int(_held("left")))
	if mobile_web and move == 0.0 and held_touch.is_empty() and mobile_nudge_time > 0.0:
		move = mobile_nudge
	mobile_nudge_time = maxf(0.0, mobile_nudge_time - delta)
	art.remember_motion(delta)
	level.step(delta, move, _held("fire") or mobile_web, MOBILE_LASER_INTERVAL if mobile_web else Level.LASER_INTERVAL)
	_update_hud()
	if level.phase == Level.Phase.LOST or level.phase == Level.Phase.WON:
		_result()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_input()
		_reset_gamepad()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_handle_gamepad(event)
		# Don't let the same gamepad event also activate Godot's focused UI button.
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag and view == View.LIVE and mobile_web and held_touch.has(event.index):
		var side := _mobile_direction(event.position.x)
		held_touch[event.index] = side
		mobile_nudge = 1.0 if side == "right" else -1.0
		get_viewport().set_input_as_handled()
	if not event is InputEventKey:
		return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if view == View.EDITOR and event.pressed and key == KEY_ESCAPE and not event.echo:
		if not editor.clear_selection():
			_close_editor()
		get_viewport().set_input_as_handled()
		return
	if view == View.COVER and event.pressed and (key == KEY_UP or key == KEY_DOWN):
		var options := [play, levels_menu, editor_menu] if editor_access else [play, levels_menu]
		var current := options.find(get_viewport().gui_get_focus_owner())
		var target := clampi(current + (1 if key == KEY_DOWN else -1), 0, options.size() - 1)
		options[target].grab_focus()
		get_viewport().set_input_as_handled()
		return
	if view == View.LEVELS and event.pressed and not event.echo:
		if key == KEY_ESCAPE:
			_close_levels()
		elif key == KEY_UP or key == KEY_DOWN:
			_move_level_focus(1 if key == KEY_DOWN else -1)
		elif key == KEY_ENTER or key == KEY_KP_ENTER:
			var focused := get_viewport().gui_get_focus_owner() as Button
			if focused != null and not focused.disabled:
				focused.pressed.emit()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if view == View.PAUSED and event.pressed and not event.echo:
		if key == KEY_UP or key == KEY_DOWN:
			var focus := get_viewport().gui_get_focus_owner()
			(next if focus == pause_return else pause_return).grab_focus()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_ENTER or key == KEY_KP_ENTER:
			if get_viewport().gui_get_focus_owner() == pause_return:
				_return_from_pause()
			else:
				_continue_or_restart()
			get_viewport().set_input_as_handled()
			return
	if (key == KEY_P or key == KEY_ESCAPE) and event.pressed and not event.echo and (view == View.LIVE or view == View.PAUSED):
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if OS.has_feature("pc") and event.pressed and not event.echo:
		if key == KEY_F11 or (key == KEY_ESCAPE and get_window().mode == Window.MODE_FULLSCREEN):
			get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			get_viewport().set_input_as_handled()
			return
	if view == View.COVER and (key == KEY_ENTER or key == KEY_KP_ENTER) and event.pressed and not event.echo:
		if get_viewport().gui_get_focus_owner() == levels_menu:
			_open_levels()
		elif get_viewport().gui_get_focus_owner() == editor_menu:
			_open_editor()
		elif web != null and web.invadersStartFromInput != null:
			web.invadersStartFromInput()
		else:
			_start()
		get_viewport().set_input_as_handled()
		return
	if (view == View.RESULT or view == View.STAGE_CLEAR) and (key == KEY_ENTER or key == KEY_KP_ENTER) and event.pressed and not event.echo:
		_continue_or_restart()
		get_viewport().set_input_as_handled()
		return
	if view != View.LIVE or level.phase != Level.Phase.PLAYING:
		return
	var action: String = {
		KEY_LEFT: "left", KEY_A: "left", KEY_RIGHT: "right", KEY_D: "right",
		KEY_SPACE: "fire", KEY_ENTER: "fire", KEY_KP_ENTER: "fire",
		KEY_KP_0: "fire", KEY_KP_PERIOD: "fire",
	}.get(key, "")
	if action.is_empty():
		return
	if event.pressed:
		held_keys[key] = action
		if not event.echo and action == "fire":
			level.fire()
	else:
		held_keys.erase(key)
	get_viewport().set_input_as_handled()


func _touch(event: InputEventScreenTouch) -> void:
	if held_touch.has(event.index) and (not event.pressed or event.canceled):
		held_touch.erase(event.index)
		if event.canceled:
			mobile_nudge_time = 0.0
		get_viewport().set_input_as_handled()
	elif view == View.LIVE and event.pressed and not event.canceled:
		if level.phase == Level.Phase.PLAYING:
			for action in touch_buttons:
				var button: Button = touch_buttons[action]
				if button.visible and button.get_global_rect().has_point(event.position):
					held_touch[event.index] = action
					if action == "fire":
						level.fire()
					get_viewport().set_input_as_handled()
					return
		if mobile_web and (level.phase == Level.Phase.PLAYING or level.phase == Level.Phase.RESPAWNING):
			if (pause.visible and pause.get_global_rect().has_point(event.position)) or (mute.visible and mute.get_global_rect().has_point(event.position)):
				return
			var side := _mobile_direction(event.position.x)
			# A tap during respawn never queues a nudge; only still-held touches resume.
			mobile_nudge_time = MOBILE_TAP_TIME if level.phase == Level.Phase.PLAYING and held_touch.is_empty() else 0.0
			held_touch[event.index] = side
			mobile_nudge = 1.0 if side == "right" else -1.0
			get_viewport().set_input_as_handled()


func _mobile_direction(x: float) -> String:
	return "right" if x >= size.x * 0.5 else "left"


func _register_web() -> void:
	if not OS.has_feature("web"):
		return
	web = JavaScriptBridge.get_interface("window")
	play_callback = JavaScriptBridge.create_callback(_play_from_web)
	web.invadersPlay = play_callback
	levels_callback = JavaScriptBridge.create_callback(_open_levels_from_web)
	web.invadersLevels = levels_callback
	fullscreen_exit_callback = JavaScriptBridge.create_callback(_pause_after_fullscreen_exit)
	web.invadersFullscreenExit = fullscreen_exit_callback
	credits_place_callback = JavaScriptBridge.create_callback(_city_from_web)
	web.invadersCreditsPlace = credits_place_callback
	score_complete_callback = JavaScriptBridge.create_callback(_score_completed)
	web.invadersScoreComplete = score_complete_callback
	if web.invadersIsMobileTouch != null:
		mobile_web = bool(web.invadersIsMobileTouch())


func _pause_after_fullscreen_exit(_arguments: Array) -> void:
	# Browsers consume Escape when leaving fullscreen; pause on that exit too.
	if view == View.LIVE:
		_toggle_pause()


func _play_from_web(_arguments: Array) -> void:
	if view == View.COVER:
		_start()


func _open_levels_from_web(_arguments: Array) -> void:
	_open_levels()


func _open_editor_from_web(_arguments: Array) -> void:
	_open_editor()


func _sync_web_play() -> void:
	if web == null or web.invadersSetPlayBounds == null:
		return
	var box := play.get_global_rect()
	web.invadersSetPlayBounds(view == View.COVER, box.position.x / size.x, box.position.y / size.y,
		box.size.x / size.x, box.size.y / size.y)
	if web.invadersSetLevelsBounds != null:
		var bounds := levels_menu.get_global_rect()
		web.invadersSetLevelsBounds(view == View.COVER, bounds.position.x / size.x, bounds.position.y / size.y,
			bounds.size.x / size.x, bounds.size.y / size.y)
	if _online_score() and web.invadersSetScoreMenu != null:
		var hint := hints.get_global_rect()
		web.invadersSetScoreMenu(view == View.COVER, box.get_center().x / size.x, hint.end.y / size.y)


func _build_text() -> String:
	if web == null:
		return "Versión local"
	var version: Variant = web.invadersBuildVersion
	var published: Variant = web.invadersPublishedText
	var login: Variant = web.invadersCommitLogin
	var parts := PackedStringArray(["Versión " + str(version) if version != null and str(version) != "" else "Versión local"])
	if published != null and str(published) != "":
		var location := "" if str(published).contains("Córdoba") else " · Córdoba AR"
		parts.append("Publicado " + str(published) + location)
	if login != null and str(login) != "":
		parts.append("GitHub: " + str(login))
	return " · ".join(parts)
