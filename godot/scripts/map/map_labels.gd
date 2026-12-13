class_name MapLabels
extends Node2D

## Every word on the map, laid out so nothing overprints anything else. Each
## redraw places, in turn: place markers, the capital and city names, region
## names, status badges, then (zoomed in) town names. Every label
## tries a few slots around its anchor and takes the first free one; a name
## that cannot fit shrinks, and a city or town label that still cannot fit is
## left out rather than drawn over something that matters more.

const REGION_FONT := "res://assets/pixel/kenney_pixel.ttf"
const CITY_FONT := "res://assets/pixel/kenney_mini.ttf"
const CITY_SIZE := 8
const MARKER := 3
const CITY_GAP := 3
const PIXEL_FONT_MIN := 16
const OUTLINE: Array[Vector2] = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
const BADGE_GAP := 4.0
## Breathing room kept around every placed label.
const PAD := 2.0
## Name positions to try, in line heights from the centroid, nearest first.
const NAME_OFFSETS: Array[Vector2] = [
	Vector2(0, 0), Vector2(0, -0.8), Vector2(0, 0.8), Vector2(-1.5, 0), Vector2(1.5, 0),
	Vector2(-1.5, -0.8), Vector2(1.5, -0.8), Vector2(-1.5, 0.8), Vector2(1.5, 0.8),
	Vector2(0, -1.6), Vector2(0, 1.6), Vector2(-3, 0), Vector2(3, 0), Vector2(0, -2.4), Vector2(0, 2.4),
]

var region_points: Dictionary = {}
## Neighbouring countries: id -> point normalised to the map (may be off it).
var nations: Dictionary = {}
var cities: Array[Dictionary] = []
## Smaller canon towns: a dot always, a name only when zoomed in.
var towns: Array[Dictionary] = []
var to_physical: Callable
var region_size := 8
## Region id -> [[word, colour], ...], drawn next to the region's name.
var status: Dictionary = {}:
	set(value):
		status = value
		_sync_blink()
		queue_redraw()
var blink_on := true
var _blink := Timer.new()
var city_scale := 1
## Zoomed in: town names are shown.
var detail := false
## The visible panel in this node's (physical) space; labels stay inside it.
var bounds := Rect2()
## Areas no label may cover (the map's buttons).
var blocked: Array[Rect2] = []
## Physical point -> region id, so names and badges stay in their region.
var region_of: Callable
## Screen pixels per mile, for the distance bar (0: none).
var px_per_mile := 0.0
static var _fonts: Dictionary = {}
## The terminal face, like the rest of the desk; the pixel fonts above stay
## loadable through `crisp` for anything still drawn in tiles.
var _region_font: Font = mono()
var _city_font: Font = mono()
## Monospace stops being readable below these sizes, whatever the zoom.
const REGION_MIN := 16
const CITY_MIN := 13
const TOWN_SIZE := 12

var _taken: Array[Rect2] = []
## Spots region names and their badges want, which city names avoid if they can.
var _wanted: Array[Rect2] = []
## City names placed but not yet drawn: [text, baseline, size, colour, rect,
## capital]. A region name or badge that still collides takes the place of a
## non-capital one (`_yield_cities`); the rest are drawn after them.
var _pending: Array = []
## Labels the last redraw had to place over something (0 when the layout is
## clean); dropped city and town names are counted in `dropped` instead.
var collisions := 0
var dropped := 0


static func mono() -> Font:
	if not _fonts.has("mono"):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Consolas", "Lucida Console", "Courier New", "Monospace"])
		_fonts["mono"] = font
	return _fonts["mono"]


static func crisp(path: String) -> FontFile:
	if _fonts.has(path):
		return _fonts[path]
	var font := (load(path) as FontFile).duplicate() as FontFile
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.generate_mipmaps = false
	font.oversampling = 1.0
	_fonts[path] = font
	return font


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_blink.wait_time = 0.5  # 1 Hz: half a second on, half off
	_blink.timeout.connect(_on_blink)
	add_child(_blink)
	_sync_blink()


func _on_blink() -> void:
	blink_on = not blink_on
	queue_redraw()


## Only a critical tag blinks, and only while one is on the map; with
## reduced motion it stays lit. No critical tag, no timer, no redraws.
func _sync_blink() -> void:
	var critical := false
	for id in status:
		for tag in status[id]:
			if tag.size() > 2 and bool(tag[2]):
				critical = true
	var calm := Overlay.reduced_motion(self) if is_inside_tree() else false
	if critical and not calm:
		if _blink.is_stopped() and _blink.is_inside_tree():
			_blink.start()
	else:
		_blink.stop()
		blink_on = true


func _draw() -> void:
	if not to_physical.is_valid():
		return
	_taken = blocked.duplicate()
	if px_per_mile > 0.0:
		var bar_at := bounds.position + Vector2(16, bounds.size.y - 14)
		ScaleBar.draw(self, bar_at, px_per_mile)
		_taken.append(ScaleBar.rect(bar_at, px_per_mile))
	collisions = 0
	dropped = 0
	var city_size := maxi(CITY_MIN, CITY_SIZE * city_scale)
	var marks: Array = []
	for city in cities:
		var marker := float(MARKER * city_scale + (4 if city["capital"] else 2))
		var colour := MapPalette.DAY[MapPalette.GOLD if city["capital"] else MapPalette.WALL]
		marks.append([city, _marker(city["point"], marker, colour)])
	var town_marks: Array = []
	for town in towns:
		town_marks.append([town, _marker(town["point"], float(1 + city_scale) + 1.0, MapPalette.DAY[MapPalette.ROCK_LIGHT])])
	# Cities first: their names are short and pinned to a dot, while region
	# names and badges can move around them. A city name still steers clear
	# of where each region's name and badges want to sit (`_wanted`), so it
	# does not take that spot when another of its slots is free (at 1280
	# "Duvins" overprinted "D A R E V" and pushed Vetrenka's badge away).
	_wanted.clear()
	for id in region_points:
		_wanted.append(_wanted_rect(String(id), to_physical.call(region_points[id])))
	marks.sort_custom(func(a: Array, b: Array) -> bool: return bool(a[0]["capital"]) and not bool(b[0]["capital"]))
	for mark in marks:
		var city: Dictionary = mark[0]
		var capital := bool(city["capital"])
		var colour := MapPalette.DAY[MapPalette.GOLD if capital else MapPalette.SNOW]
		_place_beside(String(city["name"]), mark[1], city_size + (2 if capital else 0), colour, capital, true)
	for id in nations:
		_place_nation(String(id), to_physical.call(nations[id]))
	var names := {}
	for id in region_points:
		var placed: Variant = _place_region(String(id), to_physical.call(region_points[id]))
		if placed != null:
			names[id] = placed
	for id in names:
		_place_badges(status.get(id, []), names[id], String(id))
	for city in _pending:
		_outlined(_city_font, city[1], city[0], city[2], city[3])
	_pending.clear()
	if detail:
		for mark in town_marks:
			_place_beside(String(mark[0]["name"]), mark[1], TOWN_SIZE, MapPalette.DAY[MapPalette.ROCK_LIGHT], false)


## The name a region carries on the map. Most are their id; the two-word
## regions keep a compact map form of their working names (Lower Kesla,
## Southern Mining Basin).
const MAP_NAMES := {"lower_kesla": "LOWER KESLA", "mining_basin": "MINING BASIN"}


static func map_name(id: String) -> String:
	return String(MAP_NAMES.get(id, id.to_upper()))


## Where region `id`'s name would sit at full size on its centroid, with a
## badge row under it when the region has badges.
func _wanted_rect(id: String, at: Vector2) -> Rect2:
	var size := maxi(REGION_MIN, region_size)
	var text := " ".join(map_name(id).split(""))
	var width := _region_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (at + Vector2(-width / 2.0, _region_font.get_ascent(size) / 2.0)).round()
	var rect := _text_rect(_region_font, baseline, text, size).grow(PAD)
	if not (status.get(id, []) as Array).is_empty():
		rect = rect.merge(Rect2(rect.position.x, rect.end.y, rect.size.x, _city_font.get_height(CITY_MIN) + 6.0))
	return rect


## Overlap of `rect` with the spots region names and badges want.
func _wanted_overlap(rect: Rect2) -> float:
	var score := 0.0
	for other in _wanted:
		score += rect.intersection(other).get_area()
	return score


## Draw a square place marker and reserve its footprint.
func _marker(point: Vector2, side: float, colour: Color) -> Rect2:
	var dot: Vector2 = (to_physical.call(point) as Vector2).round()
	var corner := (dot - Vector2(side, side) / 2.0).round()
	var rect := Rect2(corner, Vector2(side, side))
	draw_rect(rect.grow(1), MapPalette.DAY[MapPalette.INK])
	draw_rect(rect, colour)
	_taken.append(rect.grow(1))
	return rect


func _text_rect(font: Font, baseline: Vector2, text: String, size: int) -> Rect2:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return Rect2(baseline.x - 1, baseline.y - font.get_ascent(size) - 1, width + 2, font.get_ascent(size) + font.get_descent(size) + 2)


## How badly a rect collides: overlap with placed labels plus area off-panel.
func _clash(rect: Rect2, off_panel := true) -> float:
	var score := 0.0
	for other in _taken:
		var cut := rect.intersection(other)
		score += cut.get_area()
	if off_panel and bounds.has_area():
		score += rect.get_area() - rect.intersection(bounds).get_area()
	return score


## The region's name, letter-spaced, centred on its area centroid where it
## fits, else nudged, else a size or two smaller. A spot that
## spills out of the region costs as much as one that collides.
func _place_region(id: String, at: Vector2) -> Variant:
	var size := maxi(REGION_MIN, region_size)
	var spaced := " ".join(map_name(id).split(""))
	# Every region name is letter-spaced, so they all read in one style;
	# a name that does not fit steps down in size, never out of the style.
	var variants := [[spaced, size], [spaced, size - 2], [spaced, maxi(size - 4, REGION_MIN - 4)]]
	var line := _region_font.get_height(size)
	var best: Array = []
	var best_score := INF
	var tries: Array = []
	# Full size near the centroid first, then smaller sizes anywhere nearby.
	for offset in NAME_OFFSETS.slice(0, 5):
		tries.append([variants[0], offset])
	for variant in variants.slice(1):
		for offset in NAME_OFFSETS:
			tries.append([variant, offset])
	for attempt in tries:
		var variant: Array = attempt[0]
		var offset: Vector2 = attempt[1]
		var text: String = variant[0]
		var font_size: int = variant[1]
		var width := _region_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := (at + Vector2(-width / 2.0 + offset.x * line, _region_font.get_ascent(font_size) / 2.0 + offset.y * line)).round()
		var rect := _text_rect(_region_font, baseline, text, font_size)
		var score := _clash(rect.grow(PAD)) + _spill(rect, id)
		if score < best_score:
			best_score = score
			best = [baseline, text, font_size, rect]
		if best_score == 0.0:
			break
	if bounds.has_area() and not bounds.has_point(at) and _clash((best[3] as Rect2), false) > 0.0:
		# Panned so the region's heart is off screen and its name would
		# land on another label: leave it to the region that is in view.
		return null
	_yield_cities(best[3] as Rect2)
	collisions += 1 if _clash((best[3] as Rect2), false) > 0.0 else 0
	_outlined(_region_font, best[0], best[1], best[2], UiPalette.TEXT)
	_taken.append((best[3] as Rect2).grow(PAD))
	return best[3]


## A neighbour's name, wide-spaced and muted, held inside the panel so a
## country whose heart is off screen is still named at the edge it lies past.
func _place_nation(id: String, at: Vector2) -> void:
	var size := maxi(REGION_MIN, region_size + 4)
	var text := "  ".join(map_name(id).split(""))
	var width := _region_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (at + Vector2(-width / 2.0, _region_font.get_ascent(size) / 2.0)).round()
	var rect := _text_rect(_region_font, baseline, text, size)
	if bounds.has_area():
		var room := bounds.grow(-12.0)
		var shift := Vector2(
			clampf(rect.position.x, room.position.x, room.end.x - rect.size.x) - rect.position.x,
			clampf(rect.position.y, room.position.y, room.end.y - rect.size.y) - rect.position.y)
		baseline += shift
		rect.position += shift
		# A neighbour pulled in from beyond the panel never sits on Ardenia
		# (zoomed on Selvara, MARISCA used to land on Orvena).
		if shift != Vector2.ZERO and region_of.is_valid() and String(region_of.call(rect.get_center())) != "":
			return
	# A name under the zoom buttons slides left clear of them (Krasova's
	# wedge of the frame sits in that corner).
	for b in blocked:
		if rect.intersects(b) and b.position.x - rect.size.x - PAD >= bounds.position.x:
			var slide := Vector2(b.position.x - PAD - rect.end.x, 0.0)
			baseline += slide
			rect.position += slide
	if _clash(rect, false) > 0.0:
		return
	var colour := MapPalette.DAY[MapPalette.ROCK_LIGHT]
	_outlined(_region_font, baseline, text, size, Color(colour, 0.85))
	_taken.append(rect.grow(PAD))


## Area of `rect` judged to lie outside region `id` (five sample points).
func _spill(rect: Rect2, id: String) -> float:
	if not region_of.is_valid():
		return 0.0
	var inset := rect.grow(-2.0)
	var outside := 0
	for p in [inset.position, inset.end, Vector2(inset.position.x, inset.end.y), Vector2(inset.end.x, inset.position.y), inset.get_center()]:
		outside += 0 if String(region_of.call(p)) == id else 1
	return rect.get_area() * outside / 5.0


## The status badges sit as one row beside the name, else under or over it,
## kept inside the region where they can be; when no row fits anywhere they
## stack into a column instead.
func _place_badges(tags: Array, name: Rect2, id: String) -> void:
	if tags.is_empty():
		return
	var size := CITY_MIN
	var h := _city_font.get_height(size) + 2.0
	var widths: Array[float] = []
	for tag in tags:
		widths.append(_city_font.get_string_size(String(tag[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 8.0)
	var best := Vector2.ZERO
	var best_score := INF
	var best_column := false
	for column in [false, true]:
		var extent := _badge_extent(widths, h, column)
		for slot in _badge_slots(name, extent):
			var rect := Rect2(slot, extent)
			var score := _clash(rect.grow(PAD)) + _spill(rect, id) * 0.25
			if score < best_score:
				best_score = score
				best = slot
				best_column = column
			if score == 0.0:
				break
		if best_score == 0.0 or tags.size() == 1:
			break
	var placed := Rect2(best, _badge_extent(widths, h, best_column))
	_yield_cities(placed)
	collisions += 1 if _clash(placed, false) > 0.0 else 0
	_taken.append(placed.grow(PAD))
	var at := best
	for i in tags.size():
		var colour: Color = tags[i][1]
		var box := Rect2(at.round(), Vector2(widths[i], h))
		var critical: bool = tags[i].size() > 2 and bool(tags[i][2])
		var filled: bool = (critical and blink_on) or (tags[i].size() > 3 and bool(tags[i][3]))
		draw_rect(box.grow(1), MapPalette.DAY[MapPalette.INK])
		if filled:
			draw_rect(box, colour)
		draw_rect(box, colour, false, 1.0)
		var ink: Color = MapPalette.DAY[MapPalette.INK] if filled else colour
		draw_string(_city_font, (box.position + Vector2(4, 1 + _city_font.get_ascent(size))).round(), String(tags[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
		at += Vector2(0, h + 3.0) if best_column else Vector2(widths[i] + BADGE_GAP, 0)


func _badge_extent(widths: Array[float], h: float, column: bool) -> Vector2:
	if column:
		return Vector2(widths.max(), widths.size() * (h + 3.0) - 3.0)
	var total := -BADGE_GAP
	for w in widths:
		total += w + BADGE_GAP
	return Vector2(total, h)


func _badge_slots(name: Rect2, extent: Vector2) -> Array[Vector2]:
	var centre := name.get_center().x - extent.x / 2.0
	var middle := name.get_center().y - extent.y / 2.0
	var slots: Array[Vector2] = [
		Vector2(centre, name.end.y + 2.0),
		Vector2(name.end.x + 6.0, middle),
		Vector2(name.position.x - extent.x - 6.0, middle),
		Vector2(centre, name.position.y - extent.y - 2.0),
	]
	for row in [name.end.y + 2.0, name.position.y - extent.y - 2.0, name.end.y + extent.y + 6.0]:
		for shift in [-0.5, 0.5, -1.0, 1.0]:
			slots.append(Vector2(centre + shift * extent.x, row))
	return slots


## A place name beside its marker: right, left, above or below. When no slot
## is free the name is dropped, unless `force` (the capital).
func _place_beside(text: String, dot: Rect2, size: int, colour: Color, force: bool, defer := false) -> void:
	var width := _city_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var ascent := _city_font.get_ascent(size)
	var mid := dot.get_center().y + ascent / 2.0 - 1.0
	var gap := CITY_GAP * city_scale + 1.0
	var slots := [
		Vector2(dot.end.x + gap, mid),
		Vector2(dot.position.x - gap - width, mid),
		Vector2(dot.get_center().x - width / 2.0, dot.position.y - 3.0),
		Vector2(dot.get_center().x - width / 2.0, dot.end.y + ascent + 2.0),
	]
	var best := Vector2.INF
	var best_score := INF
	var best_soft := INF
	for slot in slots:
		var rect := _text_rect(_city_font, slot.round(), text, size).grow(1)
		var score := _clash(rect)
		var soft := _wanted_overlap(rect)
		if score < best_score or (score == best_score and soft < best_soft):
			best_score = score
			best_soft = soft
			best = slot.round()
		if score == 0.0 and soft == 0.0:
			break
	if best_score > 0.0 and not force:
		dropped += 1
		return
	collisions += 1 if _clash(_text_rect(_city_font, best, text, size), false) > 0.0 else 0
	var rect := _text_rect(_city_font, best, text, size).grow(1)
	_taken.append(rect)
	if defer:
		_pending.append([text, best, size, colour, rect, force])
	else:
		_outlined(_city_font, best, text, size, colour)


## A region name or badge row about to be drawn over pending city names:
## the non-capital ones it covers are left out instead, since the region's
## name has nowhere else to go and a city name is the lesser loss.
func _yield_cities(rect: Rect2) -> void:
	for city in _pending.duplicate():
		if not bool(city[5]) and rect.intersects((city[4] as Rect2).grow(-1)):
			_pending.erase(city)
			_taken.erase(city[4])
			dropped += 1


func _outlined(font: Font, at: Vector2, text: String, font_size: int, colour: Color) -> void:
	for d in OUTLINE:
		draw_string(font, at + d, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, MapPalette.DAY[MapPalette.INK])
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
