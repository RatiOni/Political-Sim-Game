class_name RegionExtras
extends RefCounted

## The town's everyday life, drawn per frame on top of `RegionLife`: buses
## and trams that stop at their stops, cyclists, a lamplighter at dusk and a
## sweeper at dawn, washing in the wind, pigeons on the roofs, windows that
## light up as people come home and go dark as they sleep, ferries with
## wakes, a fisherman, and the small rewards for looking closely: a cat on a
## sill, a smoker's ember on a balcony, a couple under a lamp, a satellite,
## a plane, a shooting star, a telescope on a roof, a busker, a man feeding
## pigeons, a night-shift worker at the works gate. `RegionLocals` holds the
## things only one region has.
##
## Everything is a pure function of (scene, time, hour): stable per region
## (rolls are seeded from the region id), no per-frame state, and cheap — a
## few hundred rects at most.

const PIGEON := Color(0.42, 0.42, 0.46)
const BUS := Color(0.86, 0.72, 0.32)
const TRAM := Color(0.66, 0.20, 0.16)
const PALE := Color(0.88, 0.86, 0.78)


static func draw(l: RegionLife, s: RegionScene, t: float) -> void:
	_sky(l, s, t)
	_pigeons(l, s, t)
	_homecoming(l, s, t)
	_cat(l, s, t)
	_smoker(l, s, t)
	_telescope(l, s, t)
	_washing(l, s, t)
	_distant_train(l, s, t)
	_steam(l, s, t)
	_transit(l, s, t)
	_cyclists(l, s, t)
	_lamplighter(l, s, t)
	_sweeper(l, s, t)
	_busker(l, s, t)
	_feeder(l, s, t)
	_couple(l, s, t)
	_night_shift(l, s, t)
	_water(l, s, t)
	RegionLocals.draw(l, s, t)
	_snowfall(l, s, t)


# --- shared helpers --------------------------------------------------------

static func between(hour: float, from: float, to: float) -> bool:
	if from <= to:
		return hour >= from and hour < to
	return hour >= from or hour < to


## Lamps come on behind the lamplighter at dusk and go off at dawn.
static func lamp_on(l: RegionLife, s: RegionScene, x: float) -> bool:
	var h := l.hour
	if between(h, 19.6, 6.4):
		return true
	if between(h, 17.4, 19.6):
		return x < (h - 17.4) / 2.2 * s.cols
	return false


## A standing or walking figure, ten scene pixels tall, feet on `foot`.
static func figure(l: RegionLife, x: float, foot: float, coat: Color, step: int = 0) -> void:
	var y := foot - 10.0
	l._blk(x, y, 2, 2, RegionLife.SKIN.darkened(0.3))
	l._blk(x - 0.5, y + 2, 3, 4, coat)
	var legs := Color(0.1, 0.1, 0.12)
	l._blk(x - float(step % 2), y + 6, 1, 4, legs)
	l._blk(x + 1.0 + float(step % 2), y + 6, 1, 4, legs)


static func ember(l: RegionLife, x: float, y: float, k: float) -> void:
	l._blk(x, y, 1, 1, Color(1.0, 0.45 + 0.35 * k, 0.15, 0.55 + 0.45 * k))
	if k > 0.7:
		l.canvas.draw_rect(Rect2(l.origin + Vector2(roundf(x) - 1, roundf(y) - 1) * l.px, Vector2(3, 3) * l.px), Color(1.0, 0.5, 0.2, 0.18), true)


## How far a lane has moved by `t`, and whether it is standing. A lane with buses
## or a tram in it goes from stop to stop and waits behind them; a lane without
## rolls on.
static func along(s: RegionScene, lane: int, t: float) -> Array:
	var stops := not s.bus_slots.is_empty() if lane == 0 else s.trams_run()
	if not stops:
		return [t * 22.0 + s.roll(355 + lane) * 160.0, false]
	var travel := RegionScene.STOPS_APART / (20.0 if lane == 0 else 14.0)
	var cycle := travel + (4.0 if lane == 0 else 5.0)
	var u := t + s.roll(350 + lane) * cycle
	var e := minf(fposmod(u, cycle) / travel, 1.0)
	return [(floorf(u / cycle) + e * e * (3.0 - 2.0 * e)) * RegionScene.STOPS_APART, e >= 1.0]


## The left edge of the vehicle in `slot` of a lane: the far lane runs right,
## the near one left, and slot 0 halts with its nose at a stop.
static func lane_x(s: RegionScene, lane: int, t: float, slot: int) -> float:
	var d := float(along(s, lane, t)[0]) + slot * RegionScene.SLOT
	return fposmod(74.0 + d if lane == 0 else 116.0 - d, s.road_loop()) - 80.0


# --- sky -------------------------------------------------------------------

static func _sky(l: RegionLife, s: RegionScene, t: float) -> void:
	if l.night < 0.55 or s.trouble > 0.6:
		return
	var a := (l.night - 0.55) / 0.45
	# A satellite: a steady pale point crossing slowly, every 70 s.
	var sat := fposmod(t + s.roll(5) * 70.0, 70.0)
	if sat < 26.0:
		var k := sat / 26.0
		l._aloft(s, lerpf(s.cols * 0.2, s.cols * 0.75, k), lerpf(s.horizon * 0.10, s.horizon * 0.40, k), Color(0.85, 0.88, 0.95, 0.75 * a))
	# A night flight: red and green wingtips, a white strobe.
	var fl := fposmod(t + s.roll(6) * 110.0, 110.0)
	if fl < 34.0:
		var px := lerpf(s.cols + 10.0, -10.0, fl / 34.0)
		var py := s.horizon * 0.28 + sin(fl * 0.05) * 2.0
		if fposmod(t, 1.2) < 0.6:
			l._aloft(s, px, py, Color(1, 0.25, 0.2, a))
			l._aloft(s, px + 3, py, Color(0.3, 1, 0.4, a))
		if fposmod(t, 1.7) < 0.12:
			l._aloft(s, px + 1, py - 1, Color(1, 1, 1, a))
	# A shooting star, once every four minutes or so.
	var sh := fposmod(t + s.roll(7) * 240.0, 240.0)
	if sh < 0.7:
		var k := sh / 0.7
		var head := Vector2(s.cols * (0.2 + s.roll(8) * 0.6), s.horizon * 0.1) + Vector2(-34, 16) * k
		for i in 7:
			l._aloft(s, head.x + i * 2.0, head.y - i, Color(1, 1, 0.9, (1.0 - i / 7.0) * (1.0 - k * 0.6) * a))


static func _snowfall(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.season() != "winter":
		return
	for i in 70:
		var x := fposmod(s.roll(i, 300) * s.cols + sin(t * 0.8 + i) * 4.0 + t * 3.0, s.cols)
		var y := fposmod(s.roll(i, 301) * s.h + t * (6.0 + s.roll(i, 302) * 6.0), s.h)
		l._blk(x, y, 1, 1, Color(0.9, 0.92, 0.96, 0.7))


# --- rooftops and windows --------------------------------------------------

## Pigeons along the rooftops; now and then one takes off, circles, returns.
static func _pigeons(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.front_top.is_empty():
		return
	for i in 10:
		var x := int(s.roll(i, 310) * (s.cols - 4))
		var y := float(s.front_top[x])
		if y > s.ground - 12:
			continue
		var cyc := fposmod(t + s.roll(i, 311) * 40.0, 40.0)
		if cyc < 3.5:
			var k := cyc / 3.5
			var fx := x + sin(k * TAU) * 14.0
			var fy := y - 2 - sin(k * PI) * 16.0
			var flap := 1.0 if fposmod(t * 10.0, 2.0) < 1.0 else 0.0
			l._blk(fx - 1, fy - flap, 1, 1, PIGEON)
			l._blk(fx, fy, 1, 1, PIGEON.darkened(0.2))
			l._blk(fx + 1, fy - flap, 1, 1, PIGEON)
		else:
			var peck := 1.0 if sin(t * 3.0 + i * 2.0) > 0.85 else 0.0
			l._blk(x, y - 2, 2, 1, PIGEON)
			l._blk(x + (2.0 if i % 2 else -1.0), y - 3 + peck, 1, 1, PIGEON.darkened(0.25))


## Windows light up in the evening as people come home and go dark again as
## the town goes to bed; a quarter are night owls. Lights out are drawn as
## dark glass over the baked lit pane.
static func _homecoming(l: RegionLife, s: RegionScene, t: float) -> void:
	if l.night < 0.25:
		return
	var dark := Color(0.05, 0.06, 0.08, minf(1.0, (l.night - 0.25) * 2.5))
	for i in s.lit_windows.size():
		var w := s.lit_windows[i]
		if gone_to_bed(l, s, w):
			l._blk(w.x - 2, w.y - 3, 4, 6, dark)


## Whether nobody is up behind a window at this hour; a quarter never sleep.
static func gone_to_bed(l: RegionLife, s: RegionScene, w: Vector2i) -> bool:
	var r := s.roll(w.x, w.y, 5)
	return r >= 0.25 and not between(l.hour, 17.0 + r * 4.0, fposmod(22.0 + s.roll(w.x, w.y, 6) * 5.0, 24.0))


## A cat on a lit window sill: sits, washes, lies down, goes in, comes back.
static func _cat(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.lit_windows.is_empty() or s.trouble > 0.7:
		return
	var w := s.lit_windows[int(s.roll(320) * s.lit_windows.size())]
	var cyc := fposmod(t, 44.0)
	if cyc > 30.0 and cyc < 36.0:
		return   # gone inside
	var ink := Color(0.04, 0.04, 0.05)
	var sill := float(w.y + 3)
	var lying := cyc >= 36.0
	if lying:
		l._blk(w.x - 2, sill - 1, 4, 1, ink)
		l._blk(w.x + 2, sill - 2, 1, 1, ink)
	else:
		l._blk(w.x - 1, sill - 3, 2, 3, ink)
		l._blk(w.x, sill - 5, 2, 2, ink)
		l._blk(w.x, sill - 6, 1, 1, ink)
		l._blk(w.x + 1, sill - 6, 1, 1, ink)
		var flick := 1.0 if sin(t * 2.5) > 0.6 else 0.0
		l._blk(w.x - 2, sill - flick, 1, 2, ink)
	if l.night > 0.5 and fposmod(t, 9.0) < 0.15:
		l._blk(w.x + 1, sill - 4, 1, 1, Color(0.6, 1.0, 0.4))   # eyes catch the light


## A smoker on a balcony late at night; the ember brightens with each drag.
static func _smoker(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.balconies.is_empty() or l.night < 0.5 or not between(l.hour, 20.5, 2.5):
		return
	var b := s.balconies[int(s.roll(330) * s.balconies.size())]
	var ink := Color(0.06, 0.06, 0.07)
	l._blk(b.x, b.y - 7, 2, 2, ink)
	l._blk(b.x - 0.5, b.y - 5, 3, 5, ink)
	var drag := fposmod(t, 7.0)
	var raised := drag < 1.4
	var hx := b.x + 2.0
	var hy := b.y - (6.0 if raised else 4.0)
	ember(l, hx, hy, 1.0 if raised else 0.35)
	if drag > 1.4 and drag < 3.4:
		var k := (drag - 1.4) / 2.0
		l.canvas.draw_circle(l.origin + Vector2(hx + 1 + k * 3.0, hy - 2 - k * 8.0) * l.px, (1.0 + k * 2.0) * l.px, Color(0.7, 0.7, 0.72, 0.25 * (1.0 - k)))


## Somebody at the rooftop telescope on a clear night, stooping to look.
static func _telescope(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.telescope.x < 0 or l.night < 0.6 or s.trouble > 0.5:
		return
	var stoop := 1.0 if fposmod(t, 12.0) < 7.0 else 0.0
	var x := s.telescope.x - 4.0
	var foot := float(s.telescope.y + 2)
	var ink := Color(0.07, 0.07, 0.09)
	l._blk(x + stoop, foot - 9 + stoop, 2, 2, ink)
	l._blk(x, foot - 7 + stoop, 3, 4 - stoop, ink)
	l._blk(x, foot - 3, 1, 3, ink)
	l._blk(x + 2, foot - 3, 1, 3, ink)


static func _washing(l: RegionLife, s: RegionScene, t: float) -> void:
	var tones := [Color(0.80, 0.78, 0.70), Color(0.55, 0.62, 0.72), Color(0.70, 0.40, 0.32), Color(0.85, 0.82, 0.55)]
	for line in s.washing:
		var x := float(line["x"])
		var y := float(line["y"])
		var w := float(line["w"])
		l._blk(x, y, w, 1, Color(0.30, 0.30, 0.30))
		for i in 4:
			var wind := sin(t * 2.2 + i * 1.3 + x) * 0.8
			var cx := x + 1.0 + i * (w / 4.0)
			var tall := 3.0 if i % 2 else 4.0
			l._blk(cx, y + 1, 2, tall - 1, tones[(i + int(x)) % tones.size()])
			l._blk(cx + wind, y + tall, 2, 1, (tones[(i + int(x)) % tones.size()] as Color).darkened(0.15))


# --- the street ------------------------------------------------------------

## Open country the map runs a railway through (`ardenia_world.json` routes).
const RAIL_COUNTRY := ["sela", "lower_kesla", "zavost", "mining_basin"]


## Whether a railway runs along the far horizon (`RegionTown.open_country` lays it).
static func has_line(s: RegionScene) -> bool:
	return s.id in RAIL_COUNTRY or (s.legacies.has("depot") and s.water_top < 0 and s.river_top < 0)


## A goods or passenger train along the far horizon, every minute and a
## quarter, where the map has a line: the regions on the two main lines, and
## any region once a rail spur is finished there. Clipped behind the street.
static func _distant_train(l: RegionLife, s: RegionScene, t: float) -> void:
	if not has_line(s):
		return
	var cyc := fposmod(t + s.roll(340) * 75.0, 75.0)
	if cyc > 40.0:
		return
	var x := lerpf(-90.0, s.cols + 10.0, cyc / 40.0)
	var y := float(s.horizon) - 1.0
	var body := Color(0.10, 0.10, 0.12)
	l._far_off(s, x + 72, y - 5, 12, 4, body)
	for wheel: float in [73.0, 76.0, 80.0, 82.0]:
		l._far_off(s, x + wheel, y - 1, 1, 1, body)
	l._far_off(s, x + 80, y - 7, 2, 2, body)
	for car in 6:
		l._far_off(s, x + car * 12.0, y - 4, 11, 3, body.lightened(0.05))
		for wheel: float in [1.0, 3.0, 7.0, 9.0]:
			l._far_off(s, x + car * 12.0 + wheel, y - 1, 1, 1, body)
		if l.night > 0.4 and car % 2 == 0:
			for k in 3:
				l._far_off(s, x + car * 12.0 + 2 + k * 3, y - 3, 1, 1, Color(1, 0.8, 0.45, 0.8))
	var stack := clampi(int(x) + 81, 0, s.cols - 1)
	if x + 81.0 < 0.0 or x + 81.0 >= s.cols or not s.near_land.is_empty() and s.near_land[stack] == 1:   # row 0 of the band: something tall stands there
		return
	for i in 5:
		var age := fposmod(t * 0.5 + i / 5.0, 1.0)
		l.canvas.draw_circle(l.origin + Vector2(x + 81 - age * 22.0, y - 8 - age * 10.0) * l.px, (1.0 + age * 3.0) * l.px, Color(0.6, 0.6, 0.62, 0.25 * (1.0 - age)))


## Steam lifting from the drains on cold nights.
static func _steam(l: RegionLife, s: RegionScene, t: float) -> void:
	if not s.paved or (l.night < 0.5 and s.season() != "winter"):
		return
	for mx in range(30, s.cols, 220):
		for i in 4:
			var age := fposmod(t * 0.25 + i / 4.0 + mx * 0.01, 1.0)
			var p := Vector2(mx + 2 + sin(age * 5.0 + i) * 2.0, s.road_top + 2 - age * 14.0)
			l.canvas.draw_circle(l.origin + p * l.px, (1.0 + age * 3.0) * l.px, Color(0.75, 0.75, 0.78, 0.16 * (1.0 - age)))


## Buses work the far lane and trams the near rails, each stopping at the
## stops: travel, dwell, travel. Waiting passengers board while it stands.
static func _transit(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.stops.is_empty() or s.trouble > RegionScene.BARRICADE:
		return
	var at_stop := bool(along(s, 0, t)[1])
	for slot in s.bus_slots:
		var x := lane_x(s, 0, t, slot)
		var y := float(s.road_top + 3)
		l._blk(x, y - 6, 34, 10, BUS)
		l._blk(x, y + 2, 34, 2, BUS.darkened(0.35))
		for wx in range(2, 31, 4):
			var lit := RegionLife.CABIN_LIT if l.night > 0.4 else Color(0.20, 0.26, 0.30)
			l._blk(x + wx, y - 5, 3, 3, lit)
		l._blk(x + 33, y - 1, 1, 2, Color(1.0, 0.92, 0.7))
		for wx in [x + 4.0, x + 26.0]:
			l._blk(wx, y + 3, 3, 3, Color(0.04, 0.04, 0.05))
		if at_stop:
			l._blk(x + 30, y - 4, 2, 7, Color(0.12, 0.12, 0.14))   # the door open
	for sx in s.stops:
		var waiting := 1 + int(s.roll(sx, 351) * 3.0)
		var board := fposmod(t * 0.1 + s.roll(sx, 352), 1.0)
		for k in waiting:
			if board > 0.85 and k > 0:
				continue
			figure(l, sx - 4.0 - k * 4.0, float(s.ground + 3), RegionLife.COATS[(sx + k) % RegionLife.COATS.size()])
	if s.trams_run():
		var x := lane_x(s, 1, t, 0)
		var y := float(s.road_top + 3 + int(s.road_h * 0.45))
		for car in 2:
			var cx := x + car * 31.0
			l._blk(cx, y - 7, 30, 9, TRAM)
			l._blk(cx, y - 7, 30, 2, PALE)
			for wx in range(2, 27, 5):
				l._blk(cx + wx, y - 4, 3, 3, RegionLife.CABIN_LIT if l.night > 0.4 else Color(0.20, 0.26, 0.30))
			l._blk(cx + 3, y + 2, 3, 2, Color(0.04, 0.04, 0.05))
			l._blk(cx + 24, y + 2, 3, 2, Color(0.04, 0.04, 0.05))
		var pole := x + 20.0
		for k in 8:
			l._blk(pole + k * 0.6, lerpf(y - 8.0, float(s.ground - 30), k / 8.0), 1, 1, RegionBake.IRON.lightened(0.4))
		if fposmod(t, 3.1) < 0.08 and l.night > 0.3:
			l._blk(pole + 5, s.ground - 30, 2, 1, Color(0.7, 0.85, 1.0))   # a spark on the wire


## Cyclists keep to the near kerb, pedalling, a lamp on at night.
static func _cyclists(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.trouble > 0.6:
		return
	var count := 2 + int(s.population * 2.0) - (1 if l.night > 0.6 else 0)
	for i in count:
		var dir := 1.0 if i % 2 else -1.0
		var sp := (9.0 + s.roll(i, 360) * 5.0) * dir
		var x := fposmod(s.roll(i, 361) * s.cols + t * sp, s.cols + 20.0) - 10.0
		var y := float(s.front - 2)
		var ink := Color(0.10, 0.10, 0.12)
		l._blk(x, y - 1, 2, 2, ink)
		l._blk(x + 5, y - 1, 2, 2, ink)
		l._blk(x + 1, y - 3, 5, 1, RegionLife.COATS[i % RegionLife.COATS.size()].darkened(0.1))
		l._blk(x + 3, y - 8, 2, 5, RegionLife.COATS[(i + 2) % RegionLife.COATS.size()])
		l._blk(x + 3 + (1.0 if dir > 0 else 0.0), y - 10, 2, 2, RegionLife.SKIN.darkened(0.3))
		var pedal := int(absf(t * sp) / 1.5) % 2
		l._blk(x + 3 + pedal, y - 3, 1, 2, ink)
		if l.night > 0.5:
			l._blk(x + (7.0 if dir > 0 else -1.0), y - 2, 1, 1, Color(1, 0.95, 0.7))


## At dusk the lamplighter walks the street with his pole and the lamps come
## on behind him (`lamp_on`); at dawn a sweeper works the pavement.
static func _lamplighter(l: RegionLife, s: RegionScene, t: float) -> void:
	if not between(l.hour, 17.4, 19.6):
		return
	var x := (l.hour - 17.4) / 2.2 * s.cols
	var foot := float(s.ground + 3)
	figure(l, x - 2, foot, Color(0.20, 0.22, 0.26), int(t * 4.0))
	for k in 12:
		l._blk(x + k * 0.25, foot - 8 - k * 1.4, 1, 1, Color(0.35, 0.30, 0.22))
	l._blk(x + 3, foot - 25, 1, 1, Color(1, 0.8, 0.4))


static func _sweeper(l: RegionLife, s: RegionScene, t: float) -> void:
	if not between(l.hour, 5.5, 9.0):
		return
	var x := fposmod(s.roll(370) * s.cols + t * 2.0, s.cols)
	var foot := float(s.ground + 4)
	figure(l, x, foot, Color(0.85, 0.45, 0.12), int(t * 2.0))   # orange tabard
	var swish := sin(t * 3.0) * 2.0
	l._blk(x - 2 + swish, foot - 1, 3, 1, Color(0.45, 0.35, 0.20))
	l._blk(x, foot - 6, 1, 5, Color(0.40, 0.32, 0.20))
	if sin(t * 3.0) > 0.7:
		l._blk(x - 4 + swish, foot - 2, 1, 1, Color(0.5, 0.48, 0.42, 0.7))


## A busker by a lamp in the daytime: an accordion that breathes, a hat on
## the pavement, and once in a while a coin.
static func _busker(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.lamps.is_empty() or s.trouble > 0.5 or not between(l.hour, 9.5, 21.0):
		return
	var x := float(s.lamps[int(s.roll(380) * s.lamps.size())]) + 7.0
	var foot := float(s.ground + 3)
	figure(l, x, foot, Color(0.30, 0.18, 0.26))
	var squeeze := 1.0 + floorf(1.5 + 1.5 * sin(t * 2.4))
	l._blk(x - squeeze, foot - 7, 3 + squeeze * 2.0, 3, Color(0.55, 0.15, 0.12))
	l._blk(x - 2 - squeeze, foot - 6, 1, 1, PALE)
	l._blk(x + 5, foot - 1, 3, 1, Color(0.08, 0.08, 0.09))
	if fposmod(t, 17.0) < 0.6:
		l._blk(x + 6, foot - 2 - fposmod(t, 17.0) * 3.0, 1, 1, RegionBake.GOLD)


## A lone figure on a bench throwing crumbs, pigeons pecking at his feet.
static func _feeder(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.lamps.size() < 3 or not between(l.hour, 8.0, 16.5):
		return
	var x := float(s.lamps[int(s.roll(390) * (s.lamps.size() - 1)) + 1]) - 10.0
	var foot := float(s.road_top - 2)
	var coat := Color(0.25, 0.26, 0.24)
	l._blk(x, foot - 8, 2, 2, RegionLife.SKIN.darkened(0.35))
	l._blk(x - 0.5, foot - 6, 3, 4, coat)
	l._blk(x + 2, foot - 3, 2, 1, coat.darkened(0.3))
	var throw := fposmod(t, 5.0)
	if throw < 0.5:
		l._blk(x + 3, foot - 7, 1, 1, RegionLife.SKIN.darkened(0.35))
		l._blk(x + 4 + throw * 10.0, foot - 5 + throw * 6.0, 1, 1, PALE)
	for i in 5:
		var px := x + 5.0 + i * 3.0 + sin(t * 0.7 + i) * 1.5
		var peck := 1.0 if sin(t * 4.0 + i * 1.7) > 0.5 else 0.0
		l._blk(px, foot, 2, 1, PIGEON)
		l._blk(px + (2.0 if i % 2 else -1.0), foot - 1 + peck, 1, 1, PIGEON.darkened(0.25))


## Two people under a lamp late on a quiet evening, who lean in to kiss.
static func _couple(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.lamps.size() < 2 or s.trouble > 0.4 or l.night < 0.6:
		return
	var cyc := fposmod(t + s.roll(400) * 90.0, 90.0)
	if cyc > 40.0:
		return
	var x := float(s.lamps[int(s.roll(401) * s.lamps.size())]) + 2.0
	var foot := float(s.ground + 3)
	var lean := 1.0 if (cyc > 12.0 and cyc < 18.0) or (cyc > 28.0 and cyc < 31.0) else 0.0
	figure(l, x - 2 + lean * 0.5, foot, Color(0.18, 0.20, 0.28))
	figure(l, x + 2 - lean * 0.5, foot, Color(0.50, 0.20, 0.22))
	if lean > 0.0:
		l._blk(x, foot - 10, 1, 1, RegionLife.SKIN.darkened(0.3))


## The man on the night shift at the works gate, cigarette glowing.
static func _night_shift(l: RegionLife, s: RegionScene, t: float) -> void:
	if l.night < 0.5 or not s.works_running:
		return
	var gate := -1.0
	if s.landmark in ["works", "headframe"]:
		gate = s.landmark_x - 74.0
	else:
		for b in s.buildings:
			if int(b["kind"]) == RegionScene.Build.PLANT:
				gate = float(b["x"]) - 14.0
	if gate < 0.0:
		return
	var foot := float(s.ground + 1)
	figure(l, gate, foot, Color(0.22, 0.24, 0.30))
	var drag := fposmod(t + 2.0, 8.0) < 1.2
	ember(l, gate + 2, foot - (8.0 if drag else 6.0), 1.0 if drag else 0.3)
	l._blk(gate - 1, foot - 11, 4, 1, Color(0.85, 0.55, 0.12))   # hard hat


# --- water -----------------------------------------------------------------

## A ferry crossing with lit cabins and a wake, wakes behind the small boats,
## and a fisherman on the quay whose float dips once in a while.
static func _water(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.water_top < 0:
		return
	var depth := float(s.h - s.water_top)
	var cyc := fposmod(t + s.roll(410) * 60.0, 60.0)
	if cyc < 45.0 and not s.river_taken and s.land in [RegionScene.Land.BASIN, RegionScene.Land.TRADE]:   # the river at the capital, and the port
		var x := lerpf(-50.0, s.cols + 10.0, cyc / 45.0)
		# In the port it keeps outside the boats tied up along the quay.
		var y := s.water_top + (maxf(depth * 0.62, depth - 8.0) if s.land == RegionScene.Land.TRADE else depth * 0.62)
		l._blk(x, y, 40, 4, Color(0.80, 0.78, 0.72))
		l._blk(x + 2, y + 4, 36, 1, Color(0.40, 0.12, 0.10))
		l._blk(x + 8, y - 4, 24, 4, Color(0.70, 0.68, 0.62))
		l._blk(x + 22, y - 9, 4, 5, Color(0.70, 0.20, 0.15))
		for wx in range(10, 30, 4):
			l._blk(x + wx, y - 3, 2, 2, Color(1, 0.85, 0.5, 0.9) if l.night > 0.4 else Color(0.2, 0.25, 0.3))
		for k in 10:
			var a := 0.35 * (1.0 - k / 10.0)
			l._blk(x - 2 - k * 3.0, y + 4 - k * 0.3, 2, 1, Color(0.8, 0.85, 0.9, a))
			l._blk(x - 2 - k * 3.0, y + 5 + k * 0.4, 2, 1, Color(0.8, 0.85, 0.9, a))
		if cyc < 2.0:
			l.canvas.draw_circle(l.origin + Vector2(x + 24, y - 11 - cyc * 4.0) * l.px, (1.0 + cyc) * l.px, Color(0.9, 0.9, 0.9, 0.4))   # the horn
	for i in s.boats.size():
		var at := RegionLife.boat_at(s, i, t)
		var stern := at.x - 2.0 if at.y > 0.0 else at.x + float(s.boats[i]["w"]) + 1.0
		for k in 6:
			l._blk(stern - k * 2.0 * at.y, s.water_top + depth * 0.45 + 3, 1, 1, Color(0.8, 0.85, 0.9, 0.25 * (1.0 - k / 6.0)))
	# The fisherman.
	var fx := s.cols * (0.62 + s.roll(420) * 0.2)
	var quay := float(s.water_top)
	var ink := Color(0.12, 0.12, 0.14)
	l._blk(fx, quay - 7, 2, 2, RegionLife.SKIN.darkened(0.35))
	l._blk(fx - 0.5, quay - 5, 3, 4, Color(0.25, 0.30, 0.22))
	l._blk(fx + 2, quay - 1, 2, 2, ink)
	var bite := fposmod(t + s.roll(421) * 50.0, 50.0) < 2.5
	var tip := Vector2(fx + 12, quay - 13 + (3.0 if bite else 0.0))
	for k in 10:
		l._blk(lerpf(fx + 2, tip.x, k / 10.0), lerpf(quay - 5, tip.y, k / 10.0), 1, 1, Color(0.35, 0.28, 0.18))
	var float_y := quay + 6 + (2.0 if bite else floorf(sin(t * 1.3)))
	for k in 6:
		l._blk(tip.x + k * 0.2, lerpf(tip.y, float_y, k / 6.0), 1, 1, Color(0.6, 0.6, 0.6, 0.4))
	l._blk(tip.x + 1, float_y, 1, 1, Color(0.95, 0.3, 0.2))
	if bite and fposmod(t + s.roll(421) * 50.0, 50.0) > 1.6:
		l._blk(tip.x + 2, float_y - 3, 2, 1, Color(0.8, 0.85, 0.9))   # a fish flashes
