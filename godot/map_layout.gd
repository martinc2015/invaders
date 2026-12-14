extends RefCounted

const FIELD := Vector2(960, 520)
const MAX_SHIELDS := 4
const MAX_ENEMIES := 60
const LABELS := {
	"invasor": "Invasor", "comando": "Comando", "nebula_a": "Nebulosa A",
	"nebula_b": "Nebulosa B", "dive5": "Picador U", "dive6": "U rápida",
	"dive7": "Doble U", "upper": "Superior", "tractor": "Captor",
	"shield": "Barrera",
}
const SHIELD_SIZE := Vector2(133, 72)
const SHIELD_BOTTOM := 466.0
const THEME_NAMES := ["Órbita", "Nebulosa", "Carmesí", "Índigo", "Errante", "Esmeralda", "Violeta"]
const SHIELD_NAMES := ["Blanco", "Azul", "Verde", "Rojo", "Violeta", "Esmeralda"]
const FORMAT_VERSION := 1

var pieces: Array[Dictionary] = []
var number := 8
var title := ""
var background := 7
var palette := 7
var shield_color := 0


static func piece_size(kind: String) -> Vector2:
	match kind:
		"shield": return SHIELD_SIZE
		"upper": return Vector2(56, 24)
		_: return Vector2(49, 30)


static func piece_rect(piece: Dictionary) -> Rect2:
	return Rect2(Vector2(float(piece.x), float(piece.y)), piece_size(piece.kind))


func placement_error(piece: Dictionary, ignore_index := -1) -> String:
	var kind: String = piece.kind
	var box := piece_rect(piece)
	var area := Rect2(34, 10, FIELD.x - 68, 420)
	if kind == "shield":
		area = Rect2(0, 0, FIELD.x, SHIELD_BOTTOM)
	if not area.encloses(box):
		return "La pieza debe quedar dentro de las líneas de colocación."
	var shields := 0
	var enemies := 0
	for i in pieces.size():
		if i == ignore_index:
			continue
		var other := pieces[i]
		if other.kind == "shield":
			shields += 1
		else:
			enemies += 1
		if other.kind == "upper" and kind == "upper":
			return "Podés colocar una nave superior por mapa."
		if piece_rect(other).intersects(box):
			return "Hay otra pieza en ese lugar."
	if kind == "shield" and shields >= MAX_SHIELDS:
		return "Podés colocar hasta cuatro barreras."
	if kind != "shield" and enemies >= MAX_ENEMIES:
		return "Podés colocar hasta 60 naves."
	return ""


func to_json(indent := "") -> String:
	return JSON.stringify({"version": FORMAT_VERSION, "number": number, "name": title,
		"background": background, "palette": palette, "shield_color": shield_color, "pieces": pieces}, indent)


func _is_integer_in(value: Variant, low: int, high: int) -> bool:
	return (value is float or value is int) and value >= low and value <= high and value == int(value)


func load_json(source: String) -> String:
	var parser := JSON.new()
	if source.is_empty() or source.length() > 128000 or parser.parse(source) != OK:
		return "El archivo no contiene un mapa JSON válido."
	var data: Variant = parser.data
	if not data is Dictionary or data.get("version") != FORMAT_VERSION:
		return "La versión del archivo de mapa no es compatible."
	if not _is_integer_in(data.get("number"), 8, 9999):
		return "El número de nivel debe estar entre 8 y 9999."
	var map_name: Variant = data.get("name")
	if not map_name is String or map_name.length() > 60 or "\n" in map_name or "\r" in map_name:
		return "El nombre debe tener hasta 60 caracteres y una sola línea."
	for option in ["background", "palette"]:
		if not _is_integer_in(data.get(option), 1, THEME_NAMES.size()):
			return "El fondo o la paleta del mapa no existe."
	if not _is_integer_in(data.get("shield_color"), 0, SHIELD_NAMES.size() - 1):
		return "El color de barreras no existe."
	var incoming: Variant = data.get("pieces")
	if not incoming is Array or incoming.size() > MAX_ENEMIES + MAX_SHIELDS:
		return "La lista de piezas del mapa no es válida."
	var checked: Array[Dictionary] = []
	var original := pieces
	pieces = checked
	for item in incoming:
		var error := _import_piece(item)
		if not error.is_empty():
			pieces = original
			return error
	number = int(data.number)
	title = map_name
	background = int(data.background)
	palette = int(data.palette)
	shield_color = int(data.shield_color)
	return ""


func _import_piece(item: Variant) -> String:
	if not item is Dictionary:
		return "El archivo contiene una pieza inválida."
	var kind: Variant = item.get("kind")
	var x: Variant = item.get("x")
	var y: Variant = item.get("y")
	if not kind is String or not LABELS.has(kind):
		return "El archivo contiene un tipo de pieza desconocido."
	if not _is_integer_in(x, 0, int(FIELD.x)) or not _is_integer_in(y, 0, int(FIELD.y)):
		return "Las coordenadas de la pieza deben ser enteras y estar dentro del tablero."
	var piece := {"kind": kind, "x": int(x), "y": int(y)}
	var error := placement_error(piece)
	if error.is_empty():
		pieces.append(piece)
	return error


func has_enemies() -> bool:
	return pieces.any(func(piece): return piece.kind != "shield")
