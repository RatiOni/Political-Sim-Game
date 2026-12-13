class_name MapTrains
extends Node2D

## Trains running along Ardenia's rail lines (a living
## map: trains move along the lines). Each train is a locomotive and its
## cars, shuttling end to end along the drawn rail. A line broken by a
## barricade (`closed`) carries none; an undeveloped line still runs, only
## lines through developed regions carry more. Drawn to be seen at the
## map's normal view: each car is
## over two tiles long and a bright colour that neither rail nor ground
## uses, with windows that light up at night.

## Map widths per second.
const SPEED := 0.012
const CARS := 3
## Length of one car and the gap behind it, in tiles.
const CAR_TILES := 2.4
const GAP_TILES := 0.35
## One train per this much line, plus one for a developed line.
const LINE_PER_TRAIN := 0.25
const DEVELOPED := 0.6
const ENGINE := Color8(226, 44, 36)
const WAGON := Color8(40, 92, 210)
const WINDOW := Color8(232, 236, 228)
const OUTLINE := Color8(14, 12, 18)

var tile_px := TileBaker.TILE
var night := 0.0
var _time := 0.0
## False under reduced motion: the trains stand where they are.
var moving := true
## [path in map units, its cumulative lengths, phase 0..1] per train.
var trains: Array = []


func _process(delta: float) -> void:
	if not moving or trains.is_empty() or not is_visible_in_tree():
		return
	_time += delta
	queue_redraw()


## Trains for a line of `length` map widths whose regions average
## `development`.
static func count(length: float, development: float) -> int:
	return 1 + int(length / LINE_PER_TRAIN) + (1 if development >= DEVELOPED else 0)


## Rail lines a barricade cuts (`covered` cell -> "barricade"): route index ->
## true. Undeveloped lines are not closed; they just are not upgraded.
static func closed(geo: MapGeometry, covered: Dictionary) -> Dictionary:
	var out := {}
	for i in geo.routes.size():
		if geo.routes[i]["kind"] != "rail":
			continue
		for cell in TileBaker.line_tiles(geo.routes[i]["points"]):
			if String(covered.get(cell, "")) == "barricade":
				out[i] = true
				break
	return out


## Lay trains on every rail line not in `closed`. `development` maps a map
## point to its region's development (0..1).
func rebuild(geo: MapGeometry, closed_lines: Dictionary, development: Callable) -> void:
	trains.clear()
	for i in geo.routes.size():
		var route: Dictionary = geo.routes[i]
		if route["kind"] != "rail" or closed_lines.has(i):
			continue
		var path: PackedVector2Array = MapLines._off_river(MapLines.smooth(route["points"]), geo, -1.0)[0]
		var lengths := PackedFloat32Array([0.0])
		var dev := 0.0
		for k in range(1, path.size()):
			lengths.append(lengths[k - 1] + path[k - 1].distance_to(path[k]))
			dev += float(development.call(path[k]))
		dev /= maxf(1.0, path.size() - 1)
		var n := count(lengths[lengths.size() - 1], dev)
		for j in n:
			trains.append([path, lengths, (j + 0.5 * (i % 2)) / float(n)])
	queue_redraw()


## Where along its line a train's front is (map widths) and which way it is
## heading (+1 out, -1 back): out and back end to end.
static func front(total: float, phase: float, time: float) -> Vector2:
	var run := fposmod(phase * 2.0 * total + time * SPEED, 2.0 * total)
	return Vector2(run, 1.0) if run <= total else Vector2(2.0 * total - run, -1.0)


static func point_at(path: PackedVector2Array, lengths: PackedFloat32Array, d: float) -> Vector2:
	d = clampf(d, 0.0, lengths[lengths.size() - 1])
	for k in range(1, lengths.size()):
		if d <= lengths[k]:
			var span := maxf(lengths[k] - lengths[k - 1], 0.000001)
			return path[k - 1].lerp(path[k], (d - lengths[k - 1]) / span)
	return path[path.size() - 1]


func _draw() -> void:
	var scale_px := Vector2(TileBaker.GRID * tile_px)
	var car := CAR_TILES / float(TileBaker.GRID.x)
	var gap := GAP_TILES / float(TileBaker.GRID.x)
	var width := maxf(4.0, 0.75 * tile_px)
	var lit := MapPalette.DAY[MapPalette.LIT]
	for train in trains:
		var path: PackedVector2Array = train[0]
		var lengths: PackedFloat32Array = train[1]
		var head := front(lengths[lengths.size() - 1], train[2], _time)
		for k in CARS:
			var d0 := head.x - head.y * k * (car + gap)
			var a := point_at(path, lengths, d0) * scale_px
			var b := point_at(path, lengths, d0 - head.y * car) * scale_px
			draw_line(a, b, OUTLINE, width + 2.0)
			var body := ENGINE if k == 0 else WAGON
			draw_line(a, b, body.darkened(0.35 * night), width)
			# Windows along the car: pale by day, lit by night.
			var window := WINDOW.lerp(lit, night)
			for w in 3:
				draw_circle(a.lerp(b, 0.25 + 0.25 * w), 0.16 * width + 0.5, window)
			if k == 0 and night > 0.3:
				draw_circle(a, 0.35 * width, lit)
