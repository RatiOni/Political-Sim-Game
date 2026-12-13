@tool
class_name SeatStrip
extends Control

## The National Assembly as seats, not as a sentence. One pixel block per
## seat, laid out in rows and coloured by party, with a gold majority mark.
## A glance should answer "can the government carry a vote" before any
## number is read.

const SEAT := 7
const GAP := 2
const ROW_GAP := 3
const VERDICT_GAP := 6
const BIG_CHAMBER := 150       # above this, seats draw at the small size
const SMALL_SEAT := 4
const SMALL_GAP := 1
## U5: a light line in the gap where one party's seats end and the next's
## begin, so the blocks part in greyscale too; the legend below is in the
## same order.
const DIVIDER := Color("#f2efe6")
## The party leader's face beside
## each legend row, only in a tall window; at 1280x720 the 17-character name
## budget needs the room. 20 px, the portrait's own size, drawn 1:1.
const FACE := 20
const FACE_GAP := 4
static var _face_cache := {}  # "id|colour" -> ImageTexture
var show_faces := false:
	set(value):
		show_faces = value
		queue_redraw()

var _rows: Array = []          # [{color, seats, name, in_coalition, id, why}]
var _total := 0
var _coalition := 0
var _font: Font
var _font_size := 13


func _ready() -> void:
	_font = get_theme_font("font", "Label")
	_font_size = get_theme_font_size("font_size", "Label")


## `factions` are snapshot rows: name, seats, color (web hex), in_coalition.
func set_factions(factions: Array) -> void:
	_rows.clear()
	_total = 0
	_coalition = 0
	var sorted := factions.duplicate()
	# Government first, then by size: the chamber reads left to right as
	# "who governs, and by how much".
	sorted.sort_custom(func(a, b):
		var ca := bool(a.get("in_coalition", false))
		var cb := bool(b.get("in_coalition", false))
		if ca != cb:
			return ca
		return int(a.get("seats", 0)) > int(b.get("seats", 0)))
	var hexes: Array = []
	for faction in sorted:
		hexes.append(String(faction.get("color", "")))
	var colors := UiPalette.party_colors(hexes)
	for i in sorted.size():
		var faction: Dictionary = sorted[i]
		var seats := int(faction.get("seats", 0))
		if seats <= 0:
			continue
		var in_coalition := bool(faction.get("in_coalition", false))
		_rows.append({
			"color": colors[i],
			"seats": seats,
			"name": String(faction.get("name", "—")),
			"short_name": String(faction.get("short_name", faction.get("name", "—"))),
			"in_coalition": in_coalition,
			"id": String(faction.get("id", "")),
			"why": faction.get("why", {}),
		})
		_total += seats
		if in_coalition:
			_coalition += seats
	_update_height()
	_sync_row_stops()
	queue_redraw()


func _update_height() -> void:
	var per_row := _seats_per_row()
	var seat_rows := 0 if per_row <= 0 else int(ceil(float(_total) / per_row))
	# The verdict line is a line like the legend's: it was left out, so at
	# 720 the strip came up one line short and the verdict was cut.
	var chamber_h := seat_rows * _pitch() + VERDICT_GAP
	var legend_h := (_rows.size() + 1) * (_font_size + 7)
	custom_minimum_size.y = chamber_h + legend_h


## A big chamber (343 seats from 12 to 19 Nov, 177 since) at the 100-seat size ran 3.4x taller and pushed the verdict
## off a 720 screen; a big chamber draws smaller seats in the same space.
func _seat() -> int:
	return SMALL_SEAT if _total > BIG_CHAMBER else SEAT


func _pitch() -> int:
	return _seat() + (SMALL_GAP if _total > BIG_CHAMBER else GAP)


func _seats_per_row() -> int:
	return maxi(1, int(size.x) / _pitch())


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_height()
		_sync_row_stops()
		queue_redraw()


func _draw() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	if _total <= 0:
		draw_string(_font, Vector2(0, _font_size), "AWAITING ASSEMBLY FIGURES.",
			HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, UiPalette.TEXT_FAINT)
		return

	var per_row := _seats_per_row()
	var majority := _total / 2 + 1
	var index := 0

	# The chamber. Seats run in party order so each party is one solid block.
	# Government seats are filled, opposition seats are hollow — a tint or a
	# gold cap would vanish on the gold party, and the governing bloc has to
	# be countable whatever colours the content authors chose.
	for row in _rows:
		for _i in int(row["seats"]):
			var rx := index % per_row
			var ry := index / per_row
			var at := Vector2(rx * _pitch(), ry * _pitch())
			var rect := Rect2(at, Vector2(_seat(), _seat()))
			if bool(row["in_coalition"]):
				draw_rect(rect, row["color"], true)
			else:
				draw_rect(rect, UiPalette.WINDOW, true)
				draw_rect(rect, row["color"], false, 1.0)
			index += 1

	for cut: Rect2 in dividers():
		draw_rect(cut, DIVIDER, true)

	var seat_rows := int(ceil(float(_total) / per_row))
	var chamber_bottom := seat_rows * _pitch()

	# Majority mark: a gold tick under the seat that carries the chamber.
	var mx := (majority - 1) % per_row
	var my := (majority - 1) / per_row
	if my < seat_rows:
		draw_rect(Rect2(mx * _pitch(), my * _pitch() + _seat(), _seat(), 2), UiPalette.GOLD, true)

	var y := chamber_bottom + VERDICT_GAP + _font_size
	var carried := _coalition >= majority
	draw_string(_font, Vector2(0, y), _fit(verdict_text(_coalition, _total).to_upper(), size.x), HORIZONTAL_ALIGNMENT_LEFT, -1,
		_font_size, UiPalette.GOOD if carried else UiPalette.BAD)
	y += _font_size + 7

	# Legend: swatch, party, seats — swatch filled or hollow to match the
	# chamber, so the legend teaches the chamber's notation.
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var swatch := Rect2(Vector2(0, y - _font_size + 3), Vector2(SEAT, SEAT))
		if bool(row["in_coalition"]):
			draw_rect(swatch, row["color"], true)
		else:
			draw_rect(swatch, row["color"], false, 1.0)
		var name_col: Color = UiPalette.TEXT if bool(row["in_coalition"]) else UiPalette.TEXT_DIM
		var seats_text := str(int(row["seats"]))
		var seats_w := _font.get_string_size(seats_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
		var name_w := name_width(seats_text)
		var face := face_texture(i)
		if face != null:
			draw_texture_rect(face, face_rect(i), false)
		# The full name where it fits, else the party's short name (review 18 Nov, U3).
		draw_string(_font, Vector2(name_x(), y), _fit(shown_name(row, name_w), name_w),
			HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, name_col)
		draw_string(_font, Vector2(size.x - seats_w, y), seats_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, name_col)
		y += _font_size + 7


## One rect per boundary between parties, in the gap before the first seat of
## each party after the first (or after the last seat of the row above when a
## party starts a row).
func dividers() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _total <= 0:
		return out
	var per_row := _seats_per_row()
	var gap := float(_pitch() - _seat())
	var start := 0
	for i in _rows.size():
		if i > 0:
			var rx := start % per_row
			var ry := start / per_row
			if rx == 0:
				rx = per_row
				ry -= 1
			out.append(Rect2(rx * _pitch() - gap, ry * _pitch(), gap, _seat()))
		start += int(_rows[i]["seats"])
	return out


## Where a legend row's name starts: after the swatch, and the face when shown.
func name_x() -> float:
	return float(SEAT + 6) + (float(FACE + FACE_GAP) if show_faces else 0.0)


## The room a legend row's name has beside `seats_text`.
func name_width(seats_text: String) -> float:
	var font: Font = _font if _font != null else ThemeDB.fallback_font
	return size.x - name_x() - font.get_string_size(seats_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x - 6


## The face beside party `index`'s row, or an empty rect when faces are off.
func face_rect(index: int) -> Rect2:
	if not show_faces:
		return Rect2()
	var row := row_rect(index)
	return Rect2(Vector2(SEAT + 6, row.position.y + floorf((row.size.y - FACE) * 0.5)), Vector2(FACE, FACE))


## The party leader's face, the same one the Politics card draws for the
## party (seed "party:<id>"), in the party's colour; null when faces are off.
func face_texture(index: int) -> Texture2D:
	if not show_faces or index < 0 or index >= _rows.size():
		return null
	var row: Dictionary = _rows[index]
	var id := "party:%s" % String(row.get("id", ""))
	var key := "%s|%s" % [id, (row["color"] as Color).to_html()]
	if not _face_cache.has(key):
		_face_cache[key] = ImageTexture.create_from_image(PortraitGen.generate(id, row["color"], "", ""))
	return _face_cache[key]


## The legend row of party `index`, in the strip's own coordinates.
func row_rect(index: int) -> Rect2:
	var line := float(_font_size + 7)
	return Rect2(0.0, verdict_bottom() + index * line, size.x, line)


## L1: a party row whose snapshot row carries its reasons (`why`) gets a
## focus stop over it. Pointing at the row shows why the party's loyalty
## stands where it does; a click or Enter pins the list. Nothing is drawn
## or sized differently; a row without reasons gets no stop.
func _sync_row_stops() -> void:
	var wanted := {}
	for i in _rows.size():
		var loyalty := CauseList.reasons(_rows[i])
		if loyalty.is_empty():
			continue
		var stop_name := "PartyRow_%s" % String(_rows[i]["id"])
		wanted[stop_name] = true
		var stop := get_node_or_null(NodePath(stop_name)) as Control
		if stop == null:
			stop = Control.new()
			stop.name = stop_name
			# Pass, not stop: the wheel still scrolls the panel over the party list.
			stop.mouse_filter = Control.MOUSE_FILTER_PASS
			# A row below the panel's fold scrolls into view when Tab reaches it.
			stop.focus_entered.connect(_show_row.bind(stop))
			add_child(stop)
		var rect := row_rect(i)
		stop.position = rect.position
		stop.size = rect.size
		CauseList.attach(stop, "Loyalty", loyalty, CauseList.row_words())
	for child in get_children():
		if String(child.name).begins_with("PartyRow_") and not wanted.has(String(child.name)):
			remove_child(child)
			child.queue_free()


func _show_row(stop: Control) -> void:
	var scroll := get_parent()
	while scroll != null and not (scroll is ScrollContainer):
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(stop)


## Where the verdict line's text ends, in the strip's own coordinates.
func verdict_bottom() -> float:
	var per_row := _seats_per_row()
	return int(ceil(float(_total) / per_row)) * _pitch() + VERDICT_GAP + _font_size + 4.0


## "99 of 177, 89 needed" (20 characters; the 343-seat "192 of 343, 172 needed", 22, is the most 720 holds): the government's seats and what a majority takes.
static func verdict_text(coalition: int, total: int) -> String:
	return "%d of %d, %d needed" % [coalition, total, total / 2 + 1]


## Trim to an ellipsis on a whole character. `draw_string`'s own width clip
## cuts mid-glyph, which looked like a rendering fault ("National Conservativ").
func _fit(text: String, width: float) -> String:
	if _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x <= width:
		return text
	var out := text
	while out.length() > 1:
		out = out.substr(0, out.length() - 1)
		if _font.get_string_size(out + ".", HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x <= width:
			return out.strip_edges() + "."
	return out


## The name a legend row shows at `width`: the full name, or the short one when
## the full name would be trimmed.
func shown_name(row: Dictionary, width: float) -> String:
	var full := String(row["name"]).to_upper()
	if _font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x <= width:
		return full
	return String(row.get("short_name", row["name"])).to_upper()
