class_name FlagView
extends Control

## A country's flag drawn as a grid of coloured characters from
## `catalogs/flags.json`, read through ContentRepository (review S12). Each row is a string of legend keys; a key maps to
## [glyph, "#hex"]. Solid cells ("█") are filled rects so no font gap shows;
## any other glyph is an emblem, printed over the field colour beside it.

const SOLID := "█"

static var _flags: Dictionary = {}

var country_id := "":
	set(value):
		country_id = value
		queue_redraw()
## Width of one character cell in px; height is twice that, like a text cell.
var cell := 6.0:
	set(value):
		cell = value
		update_minimum_size()
		queue_redraw()


static func all() -> Dictionary:
	if _flags.is_empty():
		var parsed: Variant = ContentRepository.load_all().get("catalogs", {}).get("flags", {})
		if parsed is Dictionary and not (parsed as Dictionary).is_empty():
			_flags = parsed
		else:
			push_error("FlagView: no flags in the content (catalogs/flags.json)")
	return _flags


static func has_flag(id: String) -> bool:
	return all().has(id)


## A small texture of the flag for item icons: one block per cell (two tall),
## emblems as a block of their own colour. Cached per id and size.
static var _textures: Dictionary = {}

static func texture(id: String, px: int = 1) -> Texture2D:
	var key := "%s@%d" % [id, px]
	if _textures.has(key):
		return _textures[key]
	var f: Dictionary = all().get(id, {})
	var rows: Array = f.get("rows", [])
	if rows.is_empty():
		return null
	var img := Image.create(rows[0].length() * px, rows.size() * px * 2, false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var entry: Array = f.legend.get(row[x], [SOLID, "#000000"])
			img.fill_rect(Rect2i(x * px, y * px * 2, px, px * 2), Color(entry[1]))
	_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


func _get_minimum_size() -> Vector2:
	var f: Dictionary = all().get(country_id, {})
	var rows: Array = f.get("rows", [])
	if rows.is_empty():
		return Vector2.ZERO
	return Vector2(rows[0].length() * cell, rows.size() * cell * 2.0)


func _draw() -> void:
	var f: Dictionary = all().get(country_id, {})
	if f.is_empty():
		return
	var font := get_theme_font("font", "Label")
	# Emblems stand about three cells tall so they read at a glance; they are
	# drawn after the field so a neighbour's tile never cuts them.
	var size_px := int(cell * 3.6)
	var gutter := 1.0 if cell >= 4.0 else 0.0
	var rows: Array = f.rows
	var emblems: Array = []
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var entry: Array = f.legend.get(row[x], [SOLID, "#000000"])
			var r := Rect2(Vector2(x * cell, y * cell * 2.0), Vector2(cell, cell * 2.0))
			var tone := Color(entry[1]) if entry[0] == SOLID else _field_beside(f, row, x)
			draw_rect(Rect2(r.position, r.size - Vector2(gutter, gutter)), tone, true)
			if entry[0] != SOLID:
				emblems.append([r, entry])
	for item in emblems:
		var r: Rect2 = item[0]
		var glyph: String = item[1][0]
		var s := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
		var baseline := r.get_center() + Vector2(-s.x * 0.5, font.get_ascent(size_px) * 0.5 - font.get_descent(size_px) * 0.3)
		draw_string(font, baseline, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(item[1][1]))


## Colour of the nearest solid cell in the same row, so an emblem sits on its field.
static func _field_beside(f: Dictionary, row: String, x: int) -> Color:
	for d in range(1, row.length()):
		for i in [x - d, x + d]:
			if i >= 0 and i < row.length():
				var e: Array = f.legend.get(row[i], [])
				if not e.is_empty() and e[0] == SOLID:
					return Color(e[1])
	return Color.BLACK
