extends Control

const Map = preload("res://map_layout.gd")
const Level = preload("res://level.gd")
const FIELD := Map.FIELD
const EDIT_TOOLS := {"erase": "Borrador", "select": "Seleccionar"}
const SELECTION_COLOR := Color("#ffd777")
const ERASE_COLOR := Color("#ff8396")

signal back_requested
signal play_requested

class Board extends Control:
	var editor: Control

	func _draw() -> void:
		editor.paint_board(self)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			editor.hover_at = event.position
			queue_redraw()
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			editor.edit_at(event.position)
			accept_event()

var map := Map.new()
var art: Node2D
var browser: JavaScriptObject
var board: Board
var heading: Label
var status: Label
var back: Button
var test: Button
var import_button: Button
var export_button: Button
var number_field: SpinBox
var name_field: LineEdit
var background_field: OptionButton
var palette_field: OptionButton
var shield_field: OptionButton
var import_callback: JavaScriptObject
var export_callback: JavaScriptObject
var file_dialog: FileDialog
var loading_fields := false
var tools: Array[Button] = []
var active_kind := "invasor"
var selected_index := -1
var hover_at := Vector2(-1, -1)


func setup(renderer: Node2D, web: JavaScriptObject) -> void:
	art = renderer
	browser = web
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = Color("#0b1022")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heading = Label.new()
	heading.text = "Edición de mapa"
	heading.add_theme_font_size_override("font_size", 38)
	add_child(heading)
	back = _make_button("Volver")
	back.pressed.connect(func(): back_requested.emit())
	test = _make_button("Probar mapa")
	test.pressed.connect(func(): play_requested.emit())
	import_button = _make_button("Importar")
	import_button.accessibility_description = "Importar JSON"
	import_button.pressed.connect(_import_map)
	export_button = _make_button("Exportar")
	export_button.accessibility_description = "Exportar JSON"
	export_button.pressed.connect(_export_map)
	number_field = SpinBox.new()
	number_field.min_value = 8
	number_field.max_value = 9999
	number_field.prefix = "Nivel"
	add_child(number_field)
	number_field.value_changed.connect(func(value: float):
		map.number = int(value)
		_update_metadata()
	)
	name_field = LineEdit.new()
	name_field.max_length = 60
	name_field.placeholder_text = "Nombre del nivel"
	add_child(name_field)
	name_field.text_changed.connect(func(value: String):
		map.title = value
		_update_metadata()
	)
	background_field = _make_options("Fondo", Map.THEME_NAMES)
	background_field.item_selected.connect(func(index: int):
		map.background = index + 1
		_update_metadata()
	)
	palette_field = _make_options("Paleta", Map.THEME_NAMES)
	palette_field.item_selected.connect(func(index: int):
		map.palette = index + 1
		_update_metadata()
	)
	shield_field = _make_options("Barrera", Map.SHIELD_NAMES)
	shield_field.item_selected.connect(func(index: int):
		map.shield_color = index
		_update_metadata()
	)
	if browser != null:
		import_callback = JavaScriptBridge.create_callback(_map_from_web)
		browser.invadersMapReceive = import_callback
		export_callback = JavaScriptBridge.create_callback(_map_export_from_web)
		browser.invadersMapExportRequested = export_callback
	else:
		file_dialog = FileDialog.new()
		file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		file_dialog.filters = ["*.json"]
		file_dialog.file_selected.connect(_file_selected)
		add_child(file_dialog)
	status = Label.new()
	status.clip_text = true
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(status)
	var group := ButtonGroup.new()
	for value in Map.LABELS.keys() + EDIT_TOOLS.keys():
		var kind: String = value
		var label: String = EDIT_TOOLS[kind] if EDIT_TOOLS.has(kind) else Map.LABELS[kind]
		var button := _make_button(label)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = kind == active_kind
		if kind == "select":
			button.tooltip_text = "Elegí una pieza colocada y después tocá su nueva posición."
			button.add_theme_color_override("font_color", SELECTION_COLOR)
		elif kind == "erase":
			button.tooltip_text = "Tocá una pieza del tablero para borrarla."
			button.add_theme_color_override("font_color", ERASE_COLOR)
		else:
			button.icon = art.map_icon(kind)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.add_theme_constant_override("icon_max_width", 54)
		button.pressed.connect(_select.bind(kind))
		tools.append(button)
	board = Board.new()
	board.editor = self
	board.mouse_exited.connect(func():
		hover_at = Vector2(-1, -1)
		board.queue_redraw()
	)
	add_child(board)
	var stored := ""
	if browser != null and browser.invadersReadMap != null:
		stored = str(browser.invadersReadMap())
	elif FileAccess.file_exists("user://custom-map.json"):
		stored = FileAccess.get_file_as_string("user://custom-map.json")
	if not stored.is_empty():
		map.load_json(stored)
	_refresh_fields()
	_update("Elegí una pieza y tocá el tablero para colocarla.")


func _make_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.clip_text = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(button)
	return button


func _make_options(prefix: String, names: Array) -> OptionButton:
	var option := OptionButton.new()
	option.fit_to_longest_item = false
	option.clip_text = true
	for item in names:
		option.add_item("%s · %s" % [prefix, item])
	add_child(option)
	return option


func _refresh_fields() -> void:
	loading_fields = true
	number_field.set_value_no_signal(map.number)
	name_field.text = map.title
	background_field.select(map.background - 1)
	palette_field.select(map.palette - 1)
	shield_field.select(map.shield_color)
	loading_fields = false


func _update_metadata() -> void:
	if not loading_fields:
		_save("Personalización actualizada.")


func _import_map() -> void:
	if browser == null:
		file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		file_dialog.popup_centered_ratio(0.75)


func _export_map() -> void:
	var file_name := "orbita-cero-nivel-%d.json" % map.number
	if browser != null:
		browser.invadersExportMap(map.to_json("\t"), file_name)
	else:
		file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		file_dialog.current_file = file_name
		file_dialog.popup_centered_ratio(0.75)


func _map_export_from_web(_arguments: Array) -> void:
	if visible:
		_export_map()


func sync_file_buttons(viewport_size: Vector2) -> void:
	if browser == null or browser.invadersSetMapFileBounds == null or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	for is_import in [true, false]:
		var button := import_button if is_import else export_button
		var bounds := button.get_global_rect()
		browser.invadersSetMapFileBounds(is_import, visible, bounds.position.x / viewport_size.x,
			bounds.position.y / viewport_size.y, bounds.size.x / viewport_size.x, bounds.size.y / viewport_size.y)


func _map_from_web(arguments: Array) -> void:
	if visible and not arguments.is_empty():
		_apply_import(str(arguments[0]))


func _file_selected(path: String) -> void:
	if file_dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		var file := FileAccess.open(path, FileAccess.READ)
		_apply_import(file.get_as_text() if file != null and file.get_length() <= 128000 else "")
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_string(map.to_json("\t"))
		_update("Mapa exportado." if file != null and file.get_error() == OK else "No se pudo escribir el archivo.")


func _apply_import(source: String) -> void:
	var error := map.load_json(source)
	if not error.is_empty():
		_update(error)
		return
	selected_index = -1
	_refresh_fields()
	_save("Mapa importado.")


func arrange(area: Rect2, portrait_phone: bool) -> void:
	var width := minf(area.size.x - 24.0, 1150.0)
	var left := area.get_center().x - width * 0.5
	var top := area.position.y + 9.0
	var button_h := 94.0 if portrait_phone else 47.0
	var gap := 8.0
	var columns := 3 if portrait_phone else 6
	var rows := ceili(float(tools.size()) / columns)
	var font_size := 27 if portrait_phone else 19
	var nav_w := (width - 3.0 * gap) / 4.0 if portrait_phone else 147.0
	heading.position = Vector2(left, top + 3.0)
	heading.add_theme_font_size_override("font_size", 43 if portrait_phone else 34)
	var nav_y := top + (61.0 if portrait_phone else 0.0)
	var nav_buttons := [back, import_button, export_button, test]
	var nav_left := left + width - nav_w * nav_buttons.size() - gap * (nav_buttons.size() - 1)
	for index in nav_buttons.size():
		var button: Button = nav_buttons[index]
		button.add_theme_font_size_override("font_size", font_size)
		button.position = Vector2(nav_left + index * (nav_w + gap), nav_y)
		button.size = Vector2(nav_w, button_h)
	var settings_y := nav_y + button_h + gap
	var settings := [number_field, name_field, background_field, palette_field, shield_field]
	var settings_columns := 3 if portrait_phone else settings.size()
	var settings_width := (width - gap * (settings_columns - 1)) / settings_columns
	for index in settings.size():
		var item: Control = settings[index]
		item.add_theme_font_size_override("font_size", font_size - 1)
		item.position = Vector2(left + (index % settings_columns) * (settings_width + gap),
			settings_y + floorf(float(index) / settings_columns) * (button_h + gap))
		item.size = Vector2(settings_width, button_h)
	number_field.get_line_edit().add_theme_font_size_override("font_size", font_size)
	var palette_y := settings_y + ceili(float(settings.size()) / settings_columns) * (button_h + gap)
	var cell_w := (width - (columns - 1) * gap) / columns
	for index in tools.size():
		var button := tools[index]
		button.add_theme_font_size_override("font_size", font_size)
		button.position = Vector2(left + (index % columns) * (cell_w + gap),
			palette_y + floorf(float(index) / columns) * (button_h + gap))
		button.size = Vector2(cell_w, button_h)
	status.add_theme_font_size_override("font_size", 26 if portrait_phone else 20)
	status.position = Vector2(left, palette_y + rows * (button_h + gap))
	status.size = Vector2(width, 52.0 if portrait_phone else 34.0)
	var board_y := status.position.y + status.size.y + 9.0
	var scale := minf(width / FIELD.x, maxf(1.0, area.end.y - board_y - 10.0) / FIELD.y)
	board.size = FIELD * scale
	board.position = Vector2(area.get_center().x - board.size.x * 0.5, board_y)
	hover_at = Vector2(-1, -1)
	board.queue_redraw()


func _select(kind: String) -> void:
	active_kind = kind
	selected_index = -1
	match kind:
		"erase":
			_update("Borrador: tocá una nave o barrera para eliminarla.")
		"select":
			_update("Seleccioná una nave o barrera que ya esté en el tablero.")
		_:
			_update("Colocá %s en el tablero." % Map.LABELS[kind].to_lower())


func clear_selection() -> bool:
	if selected_index < 0:
		return false
	selected_index = -1
	_update("Selección cancelada.")
	return true


func _candidate(at: Vector2, kind: String) -> Dictionary:
	var center := at * FIELD / board.size
	var position := (center - Map.piece_size(kind) * 0.5).round()
	return {"kind": kind, "x": position.x, "y": position.y}


func _piece_at(at: Vector2) -> int:
	var spot := at * FIELD / board.size
	for index in range(map.pieces.size() - 1, -1, -1):
		if Map.piece_rect(map.pieces[index]).has_point(spot):
			return index
	return -1


func edit_at(at: Vector2) -> void:
	if active_kind == "erase":
		var hit := _piece_at(at)
		if hit >= 0:
			map.pieces.remove_at(hit)
			_save("Pieza borrada.")
		else:
			_update("Tocá el interior de una pieza para borrarla.")
		return
	if active_kind == "select":
		var hit := _piece_at(at)
		if hit >= 0:
			if hit == selected_index:
				clear_selection()
			else:
				selected_index = hit
				_update("%s: tocá su nueva ubicación." % Map.LABELS[map.pieces[hit].kind])
		elif selected_index >= 0:
			var moved := _candidate(at, map.pieces[selected_index].kind)
			var error := map.placement_error(moved, selected_index)
			if error.is_empty():
				map.pieces[selected_index] = moved
				_save("Pieza movida.")
			else:
				_update(error)
		else:
			_update("Primero seleccioná una pieza colocada.")
		return
	var piece := _candidate(at, active_kind)
	var error := map.placement_error(piece)
	if not error.is_empty():
		_update(error)
		return
	map.pieces.append(piece)
	_save("Pieza colocada.")


func _save(message: String) -> void:
	var data := map.to_json()
	var saved := false
	if browser != null and browser.invadersSaveMap != null:
		saved = bool(browser.invadersSaveMap(data))
	else:
		var file := FileAccess.open("user://custom-map.json", FileAccess.WRITE)
		if file != null:
			file.store_string(data)
			saved = file.get_error() == OK
	_update(message + (" Mapa guardado." if saved else " El guardado local no está disponible."))


func _update(message: String) -> void:
	status.text = message
	test.disabled = not map.has_enemies()
	board.queue_redraw()


func paint_board(canvas: Control) -> void:
	if canvas.size.x <= 0.0 or canvas.size.y <= 0.0:
		return
	canvas.draw_set_transform(Vector2.ZERO, 0.0, canvas.size / FIELD)
	art.draw_map_space(canvas, FIELD, map.background)
	for x in range(0, int(FIELD.x), 40):
		canvas.draw_line(Vector2(x, 0), Vector2(x, FIELD.y), Color("#24344f"))
	for y in range(0, int(FIELD.y), 40):
		canvas.draw_line(Vector2(0, y), Vector2(FIELD.x, y), Color("#24344f"))
	canvas.draw_rect(Rect2(34, 10, FIELD.x - 68, 420), Color("#577395"), false, 2)
	# The solid guide limits shields; the dashed one matches the arena.
	canvas.draw_line(Vector2(0, Map.SHIELD_BOTTOM), Vector2(FIELD.x, Map.SHIELD_BOTTOM), Color("#8397b6"), 2)
	for x in range(16, int(FIELD.x) - 12, 30):
		canvas.draw_line(Vector2(x, Level.DEFENSE), Vector2(x + 12, Level.DEFENSE), Color("#55759d"), 2)
	canvas.draw_texture_rect(art.ship_texture, Rect2(Level.SHIP_START, Level.SHIP_SIZE), false)
	for piece in map.pieces:
		_draw_piece(canvas, piece, 1.0)
	if selected_index >= 0:
		canvas.draw_rect(Map.piece_rect(map.pieces[selected_index]).grow(3), SELECTION_COLOR, false, 3)
	if hover_at.x >= 0:
		var hit := _piece_at(hover_at)
		if active_kind == "erase" and hit >= 0:
			canvas.draw_rect(Map.piece_rect(map.pieces[hit]).grow(3), ERASE_COLOR, false, 3)
		elif active_kind != "erase" and (active_kind != "select" or (selected_index >= 0 and hit < 0)):
			var moving := active_kind == "select"
			var kind: String = map.pieces[selected_index].kind if moving else active_kind
			var preview := _candidate(hover_at, kind)
			_draw_piece(canvas, preview, 0.55)
			var highlight := Color("#8ff8d3") if map.placement_error(preview, selected_index if moving else -1).is_empty() else ERASE_COLOR
			canvas.draw_rect(Map.piece_rect(preview), highlight, false, 2)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_piece(canvas: Control, piece: Dictionary, opacity: float) -> void:
	var box := Map.piece_rect(piece)
	if piece.kind == "shield":
		for row in Level.SHIELD_PATTERN.size():
			for column in 7:
				if Level.SHIELD_PATTERN[row][column] == "#":
					canvas.draw_rect(Rect2(box.position + Vector2(column * 19, row * 18), Vector2(18, 17)), Color(art.map_shield(map.shield_color)[1], opacity))
	else:
		var tint: Color = art.map_tint(piece.kind, map.palette)
		tint.a = opacity
		canvas.draw_texture_rect(art.map_texture(piece.kind), box, false, tint)
