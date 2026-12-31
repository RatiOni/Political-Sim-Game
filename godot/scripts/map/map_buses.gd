extends Node2D

## The campaign buses on the Ardenia map: the player's, with the road ahead and
## a numbered flag at each stop, and the rival's. Each follows game days and
## glides from one day's place to the next; under reduced motion it jumps.
## A child of the map's canvas, in its units (tiles * tile_px).

const Roads = preload("res://scripts/map/bus_roads.gd")

## The bus from the side, facing right: O outline, P party colour, W window,
## S stripe, L headlight, K wheel, F roof pennant.
const BODY: Array[String] = [
	"........FFF.....",
	"........F.......",
	".OOOOOOOOOOOOOO.",
	"OPPPPPPPPPPPPPPO",
	"OPWWPWWPWWPWWWPO",
	"OPWWPWWPWWPWWWPO",
	"OSSSSSSSSSSSSSLO",
	"OPPPPPPPPPPPPPPO",
	".OKKOOOOOOOOKKO.",
	"..KK........KK..",
]
const DIGITS := {
	1: [".#.", "##.", ".#.", ".#.", "###"], 2: ["###", "..#", "###", "#..", "###"],
	3: ["###", "..#", ".##", "..#", "###"], 4: ["#.#", "#.#", "###", "..#", "..#"],
}
const INK := Color8(14, 12, 18)
const PALE := Color8(232, 236, 228)
const STRIPE := Color8(246, 222, 150)
const GOLD := Color8(232, 176, 60)
## Dash and gap of the road ahead, in tiles.
const DASH := 1.2
const GAP := 0.9
const BURST_SECONDS := 1.4

var map: ArdeniaMap
## False under reduced motion: buses jump, nothing bursts.
var moving := true
var tile_px := 0
var night := -1.0
## Each {path (tiles), lengths, shown, target, speed, colour, left}; empty
## until there is one to draw. Tests read them.
var player := {}
var rival := {}
## {at (tiles), number, done} per planned stop of the player.
var flags: Array = []
var _burst_at := Vector2.ZERO
var _burst := -1.0
var _changed_at := 0


## `data` is snapshot.stage.campaign_bus.
func show_data(data: Dictionary, own: Color, other: Color) -> void:
	moving = not Overlay.reduced_motion(self)
	var day := int(data.day_index)
	var now := Time.get_ticks_msec()
	# A day's move lasts about as long as the last one did, so it reads as
	# driving at every clock speed.
	var glide := clampf(float(now - _changed_at) / 1000.0, 0.15, 1.0)
	_changed_at = now
	player = _bus(player, data.stops, day, own, glide)
	rival = _bus(rival, data.rival.get("stops", []), day, other, glide) if not data.get("rival", {}).is_empty() else {}
	flags = []
	for i in (data.stops as Array).size():
		var stop: Dictionary = data.stops[i]
		flags.append({"at": Roads.city(String(stop.region_id)), "number": i + 1, "done": bool(stop.arrived)})
	queue_redraw()


func celebrate(region_id: String) -> void:
	if not moving:
		return
	_burst_at = Roads.city(region_id)
	_burst = 0.0


## The drive from the capital through each stop, the distance along it at each
## point, and the distance at which each leg ends (ends[0] = 0).
static func route(stops: Array) -> Dictionary:
	var path := PackedVector2Array([Roads.city(Roads.capital())])
	var lengths := PackedFloat32Array([0.0])
	var ends := PackedFloat32Array([0.0])
	var from := Roads.capital()
	for stop in stops:
		for p in Roads.path(from, String(stop.region_id)):
			var step := path[path.size() - 1].distance_to(p)
			if step > 0.001:
				lengths.append(lengths[lengths.size() - 1] + step)
				path.append(p)
		ends.append(lengths[lengths.size() - 1])
		from = String(stop.region_id)
	return {"path": path, "lengths": lengths, "ends": ends}


## How far along its route a bus is on `day`.
static func distance_at(stops: Array, ends: PackedFloat32Array, day: int) -> float:
	for i in stops.size():
		var depart := int(stops[i].depart)
		var arrive := int(stops[i].arrive)
		if day < arrive:
			return lerpf(ends[i], ends[i + 1], clampf(float(day - depart) / float(arrive - depart), 0.0, 1.0))
	return ends[ends.size() - 1]


func _bus(old: Dictionary, stops: Array, day: int, colour: Color, glide: float) -> Dictionary:
	var drive := route(stops)
	var target := distance_at(stops, drive.ends, day)
	var shown := target if old.is_empty() or not moving else float(old.shown)
	return {"path": drive.path, "lengths": drive.lengths, "shown": shown, "target": target,
		"speed": absf(target - shown) / glide, "colour": colour, "left": bool(old.get("left", false))}


func _process(delta: float) -> void:
	if map == null or not is_visible_in_tree():
		return
	var redraw := tile_px != map.tile_px or not is_equal_approx(night, map.trains.night)
	tile_px = map.tile_px
	night = map.trains.night
	for bus: Dictionary in [player, rival]:
		if bus.is_empty() or bus.shown == bus.target:
			continue
		var was := MapTrains.point_at(bus.path, bus.lengths, bus.shown)
		bus.shown = move_toward(bus.shown, bus.target, bus.speed * delta)
		var heading := MapTrains.point_at(bus.path, bus.lengths, bus.shown).x - was.x
		if absf(heading) > 0.01:
			bus.left = heading < 0.0
		redraw = true
	if _burst >= 0.0:
		_burst += delta
		if _burst > BURST_SECONDS:
			_burst = -1.0
		redraw = true
	if redraw:
		queue_redraw()


func _draw() -> void:
	if tile_px == 0 or player.is_empty():
		return
	# One sprite pixel: the bus is four tiles long at every zoom.
	var s := tile_px / 4.0
	_draw_road_ahead(s)
	for flag: Dictionary in flags:
		_draw_flag(flag, s)
	# The rival drives a lane below, so the two never hide each other.
	if not rival.is_empty():
		_draw_bus(rival, Vector2(0, 4.0 * s), s)
	_draw_bus(player, Vector2(0, -1.0 * s), s)
	if _burst >= 0.0:
		_draw_burst(s)


func _draw_road_ahead(s: float) -> void:
	var total: float = player.lengths[player.lengths.size() - 1]
	var at: float = player.shown
	while at < total - 0.01:
		var a := MapTrains.point_at(player.path, player.lengths, at) * tile_px
		var b := MapTrains.point_at(player.path, player.lengths, minf(at + DASH, total)) * tile_px
		draw_line(a, b, INK, 2.5 * s)
		draw_line(a, b, player.colour, 1.2 * s)
		at += DASH + GAP


func _draw_bus(bus: Dictionary, offset: Vector2, s: float) -> void:
	var at := MapTrains.point_at(bus.path, bus.lengths, bus.shown) * tile_px + offset
	var origin := at - Vector2(8.0, 9.0) * s
	var body: Color = (bus.colour as Color).darkened(0.35 * night)
	var lit := MapPalette.DAY[MapPalette.LIT]
	var colours := {"O": INK, "P": body, "W": PALE.lerp(lit, night), "S": STRIPE.darkened(0.3 * night),
		"L": lit, "K": INK, "F": GOLD}
	for y in BODY.size():
		var row := BODY[y]
		for x in row.length():
			var key := row[row.length() - 1 - x] if bus.left else row[x]
			if key != ".":
				draw_rect(Rect2(origin + Vector2(x, y) * s, Vector2(s, s)), colours[key])
	if bus.shown != bus.target:
		# Exhaust behind a moving bus.
		var behind := Vector2(9.0 if bus.left else -9.0, -2.0) * s
		for i in 3:
			var puff := at + behind + Vector2((3.0 if bus.left else -3.0) * i, -1.0 * i) * s
			draw_rect(Rect2(puff, Vector2(s, s) * (1.0 + 0.5 * i)), Color(PALE, 0.8 - 0.25 * i))


func _draw_flag(flag: Dictionary, s: float) -> void:
	var foot: Vector2 = (flag.at as Vector2) * tile_px
	var top := foot - Vector2(0, 17.0) * s
	draw_rect(Rect2(top, Vector2(s, 17.0 * s)), INK)
	var cloth := Rect2(top - Vector2(7.0, 0.0) * s, Vector2(7.0, 7.0) * s)
	draw_rect(cloth.grow(s), INK)
	draw_rect(cloth, GOLD if flag.done else player.colour)
	var digit: Array = DIGITS[int(flag.number)]
	for y in digit.size():
		for x in 3:
			if digit[y][x] == "#":
				draw_rect(Rect2(cloth.position + Vector2(2 + x, 1 + y) * s, Vector2(s, s)), INK)


## A little cheer at the stop: sparks flying out from the city.
func _draw_burst(s: float) -> void:
	var out := (3.0 + 14.0 * _burst / BURST_SECONDS) * s
	var fade := 1.0 - _burst / BURST_SECONDS
	var centre := _burst_at * tile_px - Vector2(0, 6.0) * s
	for i in 10:
		var p := centre + Vector2.from_angle(TAU * i / 10.0) * out * (1.0 if i % 2 == 0 else 0.65)
		var colour := Color(GOLD if i % 2 == 0 else PALE, fade)
		draw_rect(Rect2(p - Vector2(s, 0), Vector2(3.0 * s, s)), colour)
		draw_rect(Rect2(p - Vector2(0, s), Vector2(s, 3.0 * s)), colour)
