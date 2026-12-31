extends Control

## The chamber filling in left to right and one row a party, easing toward
## each running count.

const ROWS := 6
const INNER := 0.46  # the front bench, as a share of the arc's radius
const ROW_H := 34.0
const NAME_PX := 18
const FIGURE_PX := 24
const EASE := 9.0

var _parties: Array = []  # left to right: {"id", "name", "colour", "mine"}
var _places: Array[Vector2] = []  # seats on a unit half circle, leftmost first
var _target := {}  # id -> seats
var _share := {}  # id -> vote share
var _shown := {}  # id -> seats on screen
var _slot := {}  # id -> row on screen
var _changes := {}
var _needed := ""  # the seats a majority takes, in words


func _init(parties: Array, total: int, needed := "") -> void:
	_parties = parties
	_needed = needed
	_places = _arc(total)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	for i in parties.size():
		var id: String = parties[i]["id"]
		_target[id] = 0
		_share[id] = 0.0
		_shown[id] = 0.0
		_slot[id] = float(i)


func show_count(seats: Dictionary, share: Dictionary) -> void:
	_target = seats.duplicate()
	_share = share.duplicate()
	set_process(true)


func show_changes(changes: Dictionary) -> void:
	_changes = changes.duplicate()
	queue_redraw()


## Straight to the latest count, without the easing.
func snap() -> void:
	_process(1000.0)


func _process(delta: float) -> void:
	var step := 1.0 - exp(-EASE * delta)
	var order := _order()
	var moving := false
	for i in order.size():
		var id: String = order[i]
		var seats := float(_target.get(id, 0))
		_shown[id] = lerpf(_shown[id], seats, step)
		_slot[id] = lerpf(_slot[id], float(i), step)
		if absf(_shown[id] - seats) > 0.05 or absf(_slot[id] - i) > 0.01:
			moving = true
		else:
			_shown[id] = seats
			_slot[id] = float(i)
	set_process(moving)
	queue_redraw()


## Most seats first, ties as the parties sit: the order of the rows.
func _order() -> Array:
	var sitting: Array = _parties.map(func(p: Dictionary) -> String: return p["id"])
	var ids := sitting.duplicate()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var left := [_target.get(a, 0), _share.get(a, 0.0)]
		var right := [_target.get(b, 0), _share.get(b, 0.0)]
		return sitting.find(a) < sitting.find(b) if left == right else left > right)
	return ids


func _draw() -> void:
	var rows_height := _parties.size() * ROW_H
	var radius := minf(size.x * 0.5 - 16.0, size.y - rows_height - 48.0)
	if radius <= 0.0:
		return
	var centre := Vector2(size.x * 0.5, radius + 30.0)
	_draw_chamber(centre, radius)
	var font := get_theme_font("font", "Label")
	for party: Dictionary in _parties:
		var id: String = party["id"]
		var y := centre.y + 20.0 + float(_slot[id]) * ROW_H
		var ink := UiPalette.GOLD if party["mine"] else UiPalette.TEXT
		if party["mine"]:
			draw_rect(Rect2(2, y, size.x - 4, ROW_H - 4), UiPalette.GOLD, false, 2.0)
		draw_rect(Rect2(12, y + 7, 16, 16), party["colour"])
		draw_string(font, Vector2(38, y + 22), party["name"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 230, NAME_PX, ink)
		_right(font, "%d%%" % roundi(100.0 * float(_share.get(id, 0.0))), size.x - 150, y + 22, NAME_PX, UiPalette.TEXT_DIM)
		_right(font, str(roundi(_shown[id])), size.x - 76, y + 23, FIGURE_PX, ink)
		if _changes.has(id):
			var change := int(_changes[id])
			var tone := UiPalette.GOOD if change > 0 else (UiPalette.BAD if change < 0 else UiPalette.TEXT_DIM)
			_right(font, "%+d" % change if change != 0 else "0", size.x - 12, y + 22, NAME_PX, tone)


func _right(font: Font, text: String, edge: float, baseline: float, px: int, colour: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(edge - width, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


## The seats in their parties' colours, empty until counted, and what a
## majority takes written inside the arc.
func _draw_chamber(centre: Vector2, radius: float) -> void:
	var ends: Array = []
	var sum := 0.0
	for party: Dictionary in _parties:
		sum += float(_shown[party["id"]])
		ends.append(roundi(sum))
	var side := clampf(radius * (1.0 - INNER) / ROWS * 0.66, 5.0, 17.0)
	var party_at := 0
	for i in _places.size():
		while party_at < ends.size() and i >= ends[party_at]:
			party_at += 1
		var colour: Color = _parties[party_at]["colour"] if party_at < ends.size() else UiPalette.TRACK
		draw_rect(Rect2((centre + _places[i] * radius - Vector2.ONE * side * 0.5).floor(), Vector2.ONE * side), colour)
	var font := get_theme_font("font", "Label")
	var width := font.get_string_size(_needed, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX).x
	draw_string(font, Vector2(centre.x - width * 0.5, centre.y - 4.0), _needed, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX, UiPalette.TEXT_DIM)


static func _arc(total: int) -> Array[Vector2]:
	var radii: Array[float] = []
	var reach := 0.0
	for r in ROWS:
		radii.append(lerpf(INNER, 1.0, r / float(ROWS - 1)))
		reach += radii[r]
	var seats: Array = []  # [angle, radius]
	var left := total
	for r in ROWS:
		var n := left if r == ROWS - 1 else mini(left, roundi(total * radii[r] / reach))
		left -= n
		for k in n:
			seats.append([PI * (1.0 - (k + 0.5) / n), radii[r]])
	seats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array[Vector2] = []
	for seat: Array in seats:
		out.append(Vector2(cos(seat[0]), -sin(seat[0])) * float(seat[1]))
	return out
