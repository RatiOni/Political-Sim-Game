class_name RegionTown
extends RegionKit

## A town painted in its own daylight: the order the picture is built in, how the
## street is laid out, and the parts every town shares (plaster houses, shops,
## flats, the state's hall, path, road, water, rails, open country). What makes a
## place that place is in its own file, `region_<id>.gd`, which overrides:
##
##   bands      where the horizon, the road and the foreground sit
##   layout     where the landmark, the hall and the houses stand
##   country    everything between the sky and the back of the street
##   backdrop   trees close behind the houses
##   landmark   the thing the town is known by
##   front      the near edge of the picture: water, crops, rails, scrub
##
## The same code paints day and night (`RegionPaint.ink`), so a lamp or a lit
## window is the only thing a town may lay on one pass and not on the other.

var walls: Array[Color] = [Color(0.94, 0.92, 0.86), Color(0.94, 0.92, 0.86), Color(0.93, 0.79, 0.52), Color(0.70, 0.82, 0.86), Color(0.86, 0.66, 0.56)]
var trims: Array[Color] = [Color(0.16, 0.42, 0.64), Color(0.18, 0.46, 0.38), Color(0.58, 0.24, 0.17), Color(0.20, 0.36, 0.56)]
var roofs: Array[Color] = [Color(0.62, 0.27, 0.20), Color(0.57, 0.59, 0.60), Color(0.70, 0.36, 0.22), Color(0.36, 0.48, 0.42)]
var hall_wall := Color(0.91, 0.70, 0.38)
var hall_roof := Color(0.40, 0.52, 0.46)
var path_tone := Color(0.80, 0.71, 0.54)
var tar_tone := Color(0.47, 0.46, 0.48)
var earth_tone := Color(0.55, 0.41, 0.27)
var turf_tone := Color(0.45, 0.59, 0.25)
var haze := Color(0.72, 0.81, 0.80)
var crops_of := {}
## How wide a plot is, in columns at the street.
var plot_w := 150.0
## The widest thing `lot` puts on the street, with room to spare beside it.
var widest := 46
## Paving and kerbs instead of a trodden path with grass along it.
var city := false
var _vx := 0
var _beyond: Image
var _plain := []
var _plain_key := []
## A plot left unsown: weeds over last year's stubble.
const FALLOW := [Color(0.60, 0.56, 0.36), Color(0.50, 0.50, 0.30)]
## The sky and the country, which only the season, the smoke, the panel and how far
## the town has grown change.
static var _plains := {}


# --- what a town overrides -------------------------------------------------------

func bands() -> void:
	pass


func layout() -> void:
	pass


## Painted once and kept (`_plains`), so nothing here may be told to the scene.
func country() -> void:
	pass


func backdrop() -> void:
	pass


func landmark() -> void:
	pass


func trees() -> void:
	_lindens()


func front() -> void:
	pass


## One house for the street: `near` is close to the hall, `r` its roll.
func lot(_k: int, _r: float, _near: bool) -> Dictionary:
	return {"w": 30, "h": 17, "kind": RegionScene.Build.COTTAGE, "storeys": 1}


func gap(k: int, near: bool) -> int:
	return 4 if near else int(16.0 + 10.0 * s.roll(k, 743))   # fixed: houses do not move as a town grows


# --- laying it out ------------------------------------------------------------------

## Fills the street from the left. `clear` is kept open for the landmark; the hall
## stands at `hall` while the state's reach holds, with `core` the busy stretch
## round it.
func street(start: int, hall: int, core: float, clear: Array[Vector2i], hall_w: int = 58) -> void:
	var has_hall := true
	var x := start
	var k := 0
	var plots := 0
	while x < s.cols - 34:
		k += 1
		if has_hall and x + widest > hall and x < hall + hall_w:
			var at := maxi(x, hall)
			put(at, {"w": hall_w, "h": 38, "kind": RegionScene.Build.CIVIC, "storeys": 2, "tint": 0})
			if s.reach > RegionScene.HALL_OPEN or s.held:
				s.flag_at = Vector2i(at + hall_w / 2, s.ground - 38 - 28)
			x = at + hall_w + 6
			has_hall = false
			continue
		var jumped := false
		for zone in clear:
			if x + widest > zone.x and x < zone.y:
				x = zone.y + 4
				jumped = true
		if jumped:
			continue
		if x + widest > s.cols:
			break
		if plots < RegionLegacy.plots(s.cols) and k % RegionLegacy.EVERY == RegionLegacy.FIRST:
			put(x, RegionLegacy.plot(s, plots))
			plots += 1
			x += RegionLegacy.W + 6
			continue
		var near := absf(x + 16.0 - hall - hall_w * 0.5) < core + hall_w * 0.5
		var b := lot(k, s.roll(k, 740), near)
		b["tint"] = int(s.roll(k, 741) * walls.size())
		put(x, b)
		if b["kind"] == RegionScene.Build.COTTAGE:
			s.chimneys.append({"x": x + int(b["w"]) - 8, "y": s.ground - int(b["h"]) - 15, "kind": "house"})
		x += int(b["w"]) + gap(k, near)
	# A town with more finished programmes than empty plots pulls a house down for the next.
	var wanted := mini(s.legacies.size() + (1 if s.site != "" else 0), RegionLegacy.plots(s.cols))
	while plots < wanted and _give_way(plots, clear):
		plots += 1


## Puts plot `slot` where the house furthest from the other plots stands. False if
## no house has the room.
func _give_way(slot: int, clear: Array[Vector2i]) -> bool:
	var best := -1
	var far := -1
	for i in s.buildings.size():
		var b := s.buildings[i]
		var x := int(b["x"])
		var end := int(s.buildings[i + 1]["x"]) if i + 1 < s.buildings.size() else s.cols
		if int(b["kind"]) in [RegionScene.Build.CIVIC, RegionScene.Build.LOT, RegionScene.Build.CHURCH, RegionScene.Build.BARN] or end - x < RegionLegacy.W + 2:
			continue
		if clear.any(func(zone: Vector2i) -> bool: return x + RegionLegacy.W > zone.x and x < zone.y):
			continue
		var apart := s.cols
		for other in s.buildings:
			if int(other["kind"]) == RegionScene.Build.LOT:
				apart = mini(apart, absi(int(other["x"]) - x))
		if apart > far:
			far = apart
			best = i
	if best < 0:
		return false
	var gone := s.buildings[best]
	var from := int(gone["x"])
	var plot := RegionLegacy.plot(s, slot)
	plot["x"] = from + maxi(0, (int(gone["w"]) - RegionLegacy.W) / 2)
	plot["flat"] = false
	s.buildings[best] = plot
	s.chimneys.assign(s.chimneys.filter(func(c: Dictionary) -> bool: return int(c["x"]) < from or int(c["x"]) > from + int(gone["w"])))
	return true


func put(x: int, b: Dictionary) -> void:
	b["x"] = x
	b["flat"] = b["kind"] in [RegionScene.Build.BLOCK, RegionScene.Build.SHOP]
	s.buildings.append(b)


# --- painting it ---------------------------------------------------------------------

## The night picture, and the day one left in `scene.day`. `keep` is
## `RegionBake.bake`'s; the day's own pair goes in its "day".
static func bake(scene: RegionScene, keep: Variant = null) -> Image:
	scene.day = Image.create_empty(scene.cols, scene.h, false, Image.FORMAT_RGBA8)
	if keep is Dictionary:
		keep["day"] = {}
	var dark := Image.create_empty(scene.cols, scene.h, false, Image.FORMAT_RGBA8)
	var day := RegionBake.painter(scene.day, scene, false)
	var late := RegionBake.painter(dark, scene, true)
	# The open country is most of the work and reads the scene without telling it
	# anything, so the night's is painted on another thread beside the day's.
	var beside := WorkerThreadPool.add_task(late.open_country)
	day.open_country()
	WorkerThreadPool.wait_for_task_completion(beside)
	day.paint(keep["day"] if keep is Dictionary else null)
	late.paint(keep)
	# A star behind a tower is not seen.
	scene.stars.assign(scene.stars.filter(func(at: Vector3) -> bool: return scene.day.get_pixel(int(at.x), int(at.y)).a == 0.0))
	return dark


## The sky and the land behind the town: [the bare sky, both, the land before
## anything nearer than the railway]. Kept for the next time the same season,
## smoke and growth come round (`paint` puts it in `_plains`).
func open_country() -> void:
	_vx = int(s.cols * 0.40)
	_plain_key = [s.id, s.cols, s.h, night, season, snappedf(s.trouble, 0.02), s.trouble >= RegionScene.PROTEST, snappedf(s.population * s.development, 0.05), snappedf(s.wear, 0.1), s.works_running, snappedf(s.moon_phase(), 0.02) if night else 0.0, s.sky_from, RegionExtras.has_line(s)]
	_plain = _plains.get(_plain_key, [])
	if not _plain.is_empty():
		return
	sky()
	var clear := img.duplicate() as Image
	if RegionExtras.has_line(s):
		box(0, s.horizon - 1, s.cols, 1, Color(0.46, 0.40, 0.36).lerp(haze, 0.25))
	_beyond = img.duplicate()
	country()
	_plain = [clear, img.duplicate(), _beyond]


func paint(keep: Variant = null) -> void:
	if _plain.is_empty():
		open_country()
	if not _plains.has(_plain_key):
		if _plains.size() >= 6:
			_plains.clear()
		_plains[_plain_key] = _plain
	var open := (_plain[0] as Image).get_data()
	img.copy_from(_plain[1])
	var behind := img.get_data()
	backdrop()
	var bare := img.get_data()
	landmark()
	RegionUpkeep.weather(self, bare)
	if keep is Dictionary:
		keep["behind"] = img.duplicate()
	for b in s.buildings:
		_yard(b)
	for b in s.buildings:
		_house(b)
		RegionUpkeep.house(self, b)
	if keep is Dictionary:
		keep["houses"] = img.duplicate()
	_verge()
	trees()
	_road()
	_stops()
	_tramline()
	if s.crane_at >= 0:
		RegionBake._scaffold(img, s)
	if s.trouble > RegionScene.BARRICADE:
		RegionBake._barricades(img, s)
	var over := Rect2i(0, s.ground, s.cols, s.front - s.ground)
	var bare_road := img.get_region(over)
	front()
	var fore := _differs(img.get_region(over), bare_road)
	if night:
		s.fore_night = fore
	else:
		s.fore_day = fore
	if night:
		var rows := Rect2i(0, s.horizon - RegionScene.FAR_ROWS, s.cols, RegionScene.FAR_ROWS)
		var near := _differs((_plain[1] as Image).get_region(rows), (_plain[2] as Image).get_region(rows)).get_data()
		s.near_land.resize(s.cols * RegionScene.FAR_ROWS)
		for i in s.near_land.size():
			s.near_land[i] = 1 if near[i * 4 + 3] > 0 else 0
		RegionDetails.washing(s)
		s.front_top = RegionBake._front_top(img, behind, s)
		s.sky_mask = RegionBake._sky_mask(img, open, s)
	else:
		_open_sky(open)


## `now` with every pixel it shares with `was` cleared.
static func _differs(now: Image, was: Image) -> Image:
	var a := now.get_data().to_int32_array()
	var b := was.get_data().to_int32_array()
	for i in a.size():
		if a[i] == b[i]:
			a[i] = 0
	return Image.create_from_data(now.get_width(), now.get_height(), false, Image.FORMAT_RGBA8, a.to_byte_array())


## Something painted onto the finished night picture, on the river or this side
## of the road (a bridge, a ship, a tank): what it changed from the road down is
## laid back over the traffic with the rest of the near edge.
static func stand_near(scene: RegionScene, before: Image, after: Image) -> void:
	if scene.fore_night == null:
		return
	var rows := Rect2i(0, scene.ground, scene.cols, scene.h - scene.ground)
	var near := _differs(after.get_region(rows), before.get_region(rows))
	near.fill_rect(Rect2i(0, 0, scene.cols, scene.road_top - scene.ground), Color(0, 0, 0, 0))
	var whole := Image.create_empty(rows.size.x, rows.size.y, false, Image.FORMAT_RGBA8)
	whole.blit_rect(scene.fore_night, Rect2i(Vector2i.ZERO, scene.fore_night.get_size()), Vector2i.ZERO)
	whole.blend_rect(near, Rect2i(Vector2i.ZERO, near.get_size()), Vector2i.ZERO)
	scene.fore_night = whole
	scene.fore_day = whole
	scene.fore_tex = []


## Called by a town's `country` when the hills beyond the railway are painted:
## what comes after stands in front of a passing train.
func far_done() -> void:
	_beyond = img.duplicate()


## Cuts the day picture's untouched sky out, so the clouds can drift behind it.
func _open_sky(open: PackedByteArray) -> void:
	var done := img.get_data().to_int32_array()
	var was := open.to_int32_array()
	for i in s.horizon * s.cols:
		if done[i] == was[i]:
			done[i] = 0
	img.set_data(s.cols, s.h, false, Image.FORMAT_RGBA8, done.to_byte_array())


func _house(b: Dictionary) -> void:
	match int(b["kind"]):
		RegionScene.Build.CIVIC: _culture(b)
		RegionScene.Build.SHOP: _shop(b)
		RegionScene.Build.BLOCK: _block(b)
		RegionScene.Build.BARN: _shed(b)
		RegionScene.Build.WAREHOUSE: _warehouse(b)
		RegionScene.Build.CHURCH: _church(b)
		RegionScene.Build.LOT: RegionLegacy.paint(self, b)
		_:
			if int(b["storeys"]) > 2:
				_tenement(b)
			else:
				_farmhouse(b)


# --- the street's buildings ---------------------------------------------------------------

## Takes back the windows told to the life layer between two columns, where
## something is about to be built in front of them.
func uncover(x0: int, x1: int) -> void:
	for told: Array[Vector2i] in [s.lit_windows, s.tv_windows, s.balconies]:
		told.assign(told.filter(func(at: Vector2i) -> bool: return at.x < x0 or at.x > x1))


## The ground a farmhouse stands on: a fence, a bed of flowers, a tree in front
## of its flank, a woodpile.
func _yard(b: Dictionary) -> void:
	if int(b["kind"]) != RegionScene.Build.COTTAGE:
		return
	var g := s.ground
	var x := int(b["x"]) + int(b["w"])
	var trim: Color = trims[int(s.roll(int(b["x"]), 780) * trims.size())]
	var room := int(s.roll(int(b["x"]), 781) * 6.0) + 11
	shade(x, g - 3, 7, 3, Color(0.14, 0.22, 0.12), 0.45)
	tree(x + room / 2 + 2, g - 2, 5 + int(s.roll(x, 782) * 3.0), 6, BLOSSOM if season == "spring" else leaves(), x % 3)
	for fx in range(x + 1, x + room + 4, 2):
		box(fx, g - 6, 1, 6, trim.lightened(0.22))
	box(x + 1, g - 5, room + 3, 1, trim.lightened(0.05))
	box(x + 1, g - 2, room + 3, 1, trim.darkened(0.12))
	if season in ["summer", "autumn"]:
		for i in 4:
			var hx := x + 2 + int(s.roll(x, i, 783) * room)
			var hollyhock: Color = [Color(0.89, 0.36, 0.45), Color(0.97, 0.93, 0.90), Color(0.99, 0.80, 0.12)][i % 3]
			box(hx, g - 9, 1, 5, Color(0.30, 0.50, 0.22))
			dot(hx, g - 9, hollyhock)
			dot(hx + 1, g - 7, hollyhock)


## Paint keeps to what the town can afford: bright where it is doing well, grey
## and flaking where it is not.
func _wall(tint: int) -> Color:
	return walls[tint].lerp(Color(0.66, 0.62, 0.55), clampf(0.55 - s.development, 0.0, 0.5) * 1.3)


## A plastered wall: lit, turning to shade at its right end, darker under the
## eave, on a painted plinth.
func _plaster(x: int, w: int, high: int, wall: Color, plinth: Color) -> void:
	var g := s.ground
	box(x, g - high, w, high, wall)
	box(x + w - 4, g - high, 4, high, wall.darkened(0.13))
	box(x + w - 1, g - high, 1, high, wall.darkened(0.30))
	shade(x, g - high, w, 2, Color(0.30, 0.34, 0.48), 0.42)
	box(x, g - 3, w, 3, plinth)
	for i in int(w * 0.5 * (1.0 - s.development)):       # plaster gone to brick
		var px := x + 1 + int(s.roll(x, i, 785) * (w - 5))
		box(px, g - 5 - int(s.roll(x, i, 786) * (high - 9)), 2, 1, Color(0.70, 0.45, 0.34))


func _farmhouse(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var trim: Color = trims[int(s.roll(x, 780) * trims.size())]
	var tone: Color = roofs[int(s.roll(x, 787) * roofs.size())]
	var wall := _wall(int(b["tint"]))
	var tall := int(b["storeys"]) > 1
	_plaster(x, w, high, wall, trim.darkened(0.1))
	var stack := x + w - 10
	box(stack, g - high - 15, 5, 9, Color(0.68, 0.40, 0.30))
	box(stack + 3, g - high - 15, 2, 9, Color(0.50, 0.28, 0.22))
	box(stack - 1, g - high - 16, 7, 1, Color(0.80, 0.76, 0.70))
	match String(b.get("roof", "hip")):
		"hip": roof(x, g - high, w, 11, 9, tone)
		"gable": gable(x, g - high, w, w / 2 + 2, wall, tone)
		"flat":
			box(x - 1, g - high - 3, w + 2, 3, wall.lightened(0.12))
			box(x - 1, g - high - 1, w + 2, 1, wall.darkened(0.30))
			if season == "winter":
				box(x - 1, g - high - 4, w + 2, 1, SNOW)
	var door := x + (w / 2 - 2 if tall or int(b["tint"]) % 2 == 0 else 5)
	for st in int(b["storeys"]):
		for wx in range(x + 4, x + w - 7, 10):
			if st == 0 and wx + 6 > door - 2 and wx < door + 8:
				continue
			var wy := g - 13 - st * 12
			box(wx - 3, wy - 1, 2, 7, trim)
			box(wx + 5, wy - 1, 2, 7, trim.darkened(0.12))
			pane(wx, wy, wx * 31 + st)
	box(door, g - 12, 6, 12, trim.darkened(0.25))
	box(door + 1, g - 11, 4, 5, trim.lightened(0.18))
	dot(door + 4, g - 5, RegionBake.GOLD)
	box(door - 1, g - 14, 8, 2, tone.lightened(0.1))         # a porch roof
	box(door - 1, g - 1, 8, 1, Color(0.74, 0.72, 0.68))


func _shop(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var wall := _wall((int(b["tint"]) + 2) % walls.size())
	_plaster(x, w, high, wall, Color(0.52, 0.46, 0.42))
	box(x - 1, g - high - 3, w + 2, 3, wall.lightened(0.25))
	box(x - 1, g - high - 1, w + 2, 1, wall.darkened(0.3))
	if season == "winter":
		box(x - 1, g - high - 4, w + 2, 2, SNOW)
	var open := s.roll(x, 3) > s.unemployment * 1.8
	var front := Color(0.24, 0.36, 0.44) if open else Color(0.52, 0.50, 0.48)
	box(x + 3, g - 11, w - 7, 8, FRAME)
	box(x + 4, g - 10, w - 9, 6, front)
	if open:
		box(x + 4, g - 10, w - 9, 1, GLASS_SKY)
		for gx in range(x + 5, x + w - 7, 3):
			box(gx, g - 7, 2, 3, walls[int(s.roll(gx) * 5.0)].lerp(trims[gx % 4], 0.45))
		glow(x + 4, g - 10, w - 9, 3, RegionBake.LIT.darkened(0.1))
	else:
		for k in 3:
			box(x + 4, g - 9 + k * 2, w - 9, 1, Color(0.42, 0.40, 0.39))
	var dx := x + w / 2 - 2
	box(dx, g - 11, 5, 11, Color(0.42, 0.28, 0.20))
	box(dx + 1, g - 10, 3, 5, GLASS_SKY if open else front)
	var stripe: Color = [Color(0.82, 0.27, 0.20), Color(0.18, 0.48, 0.38), Color(0.20, 0.42, 0.66)][int(b["tint"]) % 3]
	for i in range(0, w, 4):
		box(x + i, g - 15, 2, 4, stripe)
		box(x + i + 2, g - 15, 2, 4, FRAME)
		dot(x + i, g - 11, stripe.darkened(0.2))
	box(x + 5, g - high - 7, w - 11, 5, stripe.darkened(0.35))
	for i in range(x + 7, x + w - 8, 2):
		if s.roll(i, 4) < 0.75:
			box(i, g - high - 6, 1, 3 if s.roll(i, 5) < 0.5 else 2, FRAME)


## Panel flats, every balcony closed in by its owner differently.
func _block(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var wall := Color(0.83, 0.80, 0.74).lerp(Color(0.62, 0.60, 0.57), 1.0 - s.development)
	_plaster(x, w, high, wall, Color(0.50, 0.50, 0.50))
	for sx in range(x + 10, x + w - 2, 10):
		box(sx, g - high, 1, high - 3, wall.darkened(0.16))
	for st in int(b["storeys"]):
		var wy := g - 13 - st * 12
		box(x, wy + 9, w, 1, wall.darkened(0.16))
		for i in (w - 2) / 10:
			var wx := x + 3 + i * 10
			pane(wx, wy, wx * 31 + st)
			if i % 2 == 1:
				var cover: Color = [Color(0.36, 0.56, 0.68), Color(0.80, 0.62, 0.36), Color(0.50, 0.62, 0.48), Color(0.84, 0.82, 0.78)][int(s.roll(wx, st, 790) * 4.0)]
				box(wx - 2, wy + 4, 8, 5, cover)
				box(wx - 2, wy + 4, 8, 1, cover.lightened(0.35))
				box(wx + 5, wy + 4, 1, 5, cover.darkened(0.25))
	box(x - 1, g - high - 2, w + 2, 3, wall.darkened(0.25))
	box(x - 1, g - high - 2, w + 2, 1, SNOW if season == "winter" else wall.lightened(0.3))
	for ax in [x + 7, x + 27]:
		box(ax, g - high - 12, 1, 10, STEEL)
		box(ax - 3, g - high - 11, 7, 1, STEEL)
		box(ax - 2, g - high - 8, 5, 1, STEEL)
	if night:
		s.balconies.append(Vector2i(x + 14, g - 26))


## A tenement of three floors or more: a shop or a plain rusticated foot, tall
## windows under stone lintels, a cornice, a steep roof with dormers.
func _tenement(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var wall := _wall(int(b["tint"]))
	var stone := Color(0.96, 0.93, 0.86).lerp(wall, 0.12)
	var trim: Color = trims[int(s.roll(x, 780) * trims.size())]
	var tone: Color = roofs[int(b.get("roof", int(s.roll(x, 787) * roofs.size())))]
	_plaster(x, w, high, wall, Color(0.58, 0.54, 0.50))
	box(x, g - 15, w, 12, wall.lerp(stone, 0.55))
	box(x - 1, g - 16, w + 2, 1, stone)
	box(x, g - 15, w, 1, wall.darkened(0.30))
	for qy in range(g - high + 4, g - 17, 4):              # quoins
		box(x, qy, 2 + (qy / 4) % 2, 2, stone)
		box(x + w - 3, qy, 3, 2, stone.darkened(0.18))
	var panes := (w - 6) / 9
	var inset := (w - panes * 9 + 4) / 2
	var door := x + inset + 9 * (panes / 2)
	var shop := bool(b.get("shop", false))
	for st in range(1, int(b["storeys"])):
		for k in panes:
			var wx := x + inset + k * 9
			var wy := g - 14 - st * 12
			pane(wx, wy, wx * 31 + st)
			box(wx - 2, wy - 2, 8, 1, stone.lightened(0.2))
			if st == 2 and k % 3 == 1:                       # a balcony on the piano nobile
				box(wx - 3, wy + 6, 10, 1, stone.darkened(0.12))
				for bx in range(wx - 3, wx + 7, 2):
					box(bx, wy + 3, 1, 3, Color(0.20, 0.22, 0.24))
				if night and k == 1:
					s.balconies.append(Vector2i(wx + 1, wy + 7))
	if shop:
		var open := s.roll(x, 3) > s.unemployment * 1.8
		var stripe: Color = [Color(0.76, 0.26, 0.20), Color(0.18, 0.44, 0.36), Color(0.20, 0.36, 0.58)][int(b["tint"]) % 3]
		for side: Vector2i in [Vector2i(x + 3, door - 3), Vector2i(door + 9, x + w - 4)]:
			var wide := side.y - side.x
			if wide < 6:
				continue
			box(side.x, g - 11, wide, 9, trim)
			box(side.x + 1, g - 10, wide - 2, 7, GLASS if open else Color(0.52, 0.50, 0.48))
			if open:
				box(side.x + 1, g - 10, wide - 2, 1, GLASS_SKY)
				glow(side.x + 1, g - 10, wide - 2, 7, RegionBake.LIT.darkened(0.1))
				for gx in range(side.x + 2, side.y - 3, 3):
					box(gx, g - 5, 2, 2, trims[gx % trims.size()].lightened(0.2))
				for i in range(0, wide, 4):
					box(side.x + i, g - 14, 2, 3, stripe)
					box(side.x + i + 2, g - 14, 2, 3, FRAME)
			else:
				for k in 3:
					box(side.x + 1, g - 9 + k * 2, wide - 2, 1, Color(0.40, 0.38, 0.37))
	else:
		for k in panes:
			var wx := x + inset + k * 9
			if absi(wx - door) > 4:
				pane(wx, g - 11, wx * 31)
	box(door - 1, g - 13, 8, 13, stone)
	box(door, g - 12, 6, 12, trim.darkened(0.2))
	box(door + 3, g - 12, 1, 12, trim.darkened(0.45))
	glow(door, g - 12, 6, 2, RegionBake.LIT.darkened(0.2))
	box(x - 2, g - high - 1, w + 4, 2, stone)
	box(x - 1, g - high + 1, w + 2, 1, wall.darkened(0.38))
	roof(x, g - high - 1, w, 9, 5, tone, 3)
	for dx in range(x + 9, x + w - 10, 14):
		box(dx - 1, g - high - 9, 6, 7, stone)
		box(dx, g - high - 7, 4, 4, GLASS)
		if s.roll(dx, 791) < 0.3:
			glow(dx, g - high - 7, 4, 4, RegionBake.LIT.darkened(0.25))
		box(dx - 2, g - high - 10, 8, 1, tone.darkened(0.2) if season != "winter" else SNOW)
	for cx in [x + 5, x + w - 9]:
		box(cx, g - high - 15, 5, 8, Color(0.64, 0.38, 0.29))
		box(cx + 3, g - high - 15, 2, 8, Color(0.48, 0.27, 0.21))
		box(cx - 1, g - high - 16, 7, 1, Color(0.78, 0.72, 0.64) if season != "winter" else SNOW)


## A brick warehouse, gable to the street, its loading doors open while there is work.
func _warehouse(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var brick := Color(0.71, 0.40, 0.29).lerp(Color(0.60, 0.48, 0.42), clampf(0.55 - s.development, 0.0, 0.5))
	_plaster(x, w, high, brick, Color(0.48, 0.33, 0.28))
	for y in range(g - high + 2, g - 3, 3):
		shade(x, y, w - 1, 1, Color(0.46, 0.27, 0.22), 0.35)
	gable(x, g - high, w, 12, brick, Color(0.52, 0.55, 0.57))
	var mid := x + w / 2
	box(mid - 3, g - high - 4, 7, 6, FRAME.darkened(0.1))
	box(mid - 2, g - high - 3, 5, 4, GLASS)
	box(mid - 9, g - 16, 18, 16, Color(0.40, 0.27, 0.20))
	if s.works_running:
		box(mid - 7, g - 14, 14, 14, Color(0.15, 0.14, 0.15))
		glow(mid - 7, g - 14, 14, 9, RegionBake.LIT.darkened(0.42))
		for k in 3:
			box(mid - 6 + k * 4, g - 4 - (k % 2) * 4, 4, 4, Color(0.78, 0.62, 0.40).darkened(0.08 * k))
	else:
		box(mid - 1, g - 14, 1, 14, Color(0.24, 0.16, 0.12))
	for wx in [x + 5, x + w - 10]:
		pane(wx, g - high + 5, wx * 31)
	box(mid - 11, g - 18, 22, 1, FRAME.darkened(0.2))


## A white church, its tower in the middle of the front. The life layer swings the
## bell in the belfry's dark opening, 23 rows above the nave's eave.
func _church(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var white := Color(0.96, 0.94, 0.88)
	var tone: Color = roofs[0]
	_plaster(x, w, high, white, Color(0.72, 0.68, 0.62))
	roof(x, g - high, w, 9, 6, tone, 3)
	for wx in [x + 3, x + w - 7]:
		hall_window(wx, g - high + 5, 3, 9, s.trouble < 0.7)
	var cx := x + w / 2
	var top := g - high - 30
	box(cx - 6, top, 12, g - top, white)
	box(cx + 3, top, 3, g - top, white.darkened(0.17))
	for y in [top, g - high - 14]:
		box(cx - 7, y, 14, 2, white.lightened(0.4))
		box(cx - 7, y + 2, 14, 1, white.darkened(0.3))
	box(cx - 3, g - high - 26, 6, 10, Color(0.26, 0.30, 0.36))
	hall_window(cx - 1, g - high - 8, 3, 8, false)
	box(cx - 3, g - 13, 7, 13, Color(0.42, 0.28, 0.20))
	box(cx, g - 13, 1, 13, Color(0.28, 0.18, 0.13))
	for i in 14:
		var half := (14 - i) / 2
		box(cx - half, top - 1 - i, half * 2, 1, tone.lightened(0.12) if season != "winter" or i % 3 else SNOW)
		box(cx + half / 2, top - 1 - i, half - half / 2, 1, tone.darkened(0.2))
	box(cx, top - 21, 1, 7, RegionBake.GOLD)
	box(cx - 1, top - 19, 3, 1, RegionBake.GOLD)


## The collective's machine shed, a harvester's red nose in the doorway.
func _shed(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var iron := Color(0.60, 0.66, 0.67) if s.development > 0.35 else Color(0.62, 0.50, 0.42)
	_plaster(x, w, high, Color(0.76, 0.52, 0.40), Color(0.52, 0.36, 0.30))
	for y in range(g - high + 3, g - 3, 3):
		shade(x, y, w - 1, 1, Color(0.52, 0.34, 0.28), 0.35)
	roof(x, g - high, w, 8, 5, iron, 4)
	box(x + 7, g - 15, w - 16, 15, Color(0.16, 0.15, 0.16))
	box(x + 5, g - 15, 2, 15, Color(0.36, 0.48, 0.42))
	box(x + w - 9, g - 15, 2, 15, Color(0.30, 0.41, 0.36))
	if s.works_running:
		box(x + 13, g - 11, 13, 8, Color(0.80, 0.24, 0.17))
		box(x + 13, g - 11, 13, 1, Color(0.95, 0.46, 0.34))
		box(x + 20, g - 14, 5, 4, GLASS_SKY)
		box(x + 10, g - 4, 7, 3, Color(0.92, 0.74, 0.22))
		box(x + 19, g - 5, 5, 5, Color(0.10, 0.10, 0.11))
		dot(x + 21, g - 3, Color(0.92, 0.74, 0.22))


## The house of culture: ochre stucco, white columns, a shallow pediment, the
## flag over it. It is the state's face here: where the state's reach has gone the
## hall still stands, boarded up, with no flag; where another authority holds the
## town (`RegionScene.held`) it is in use, under that one's.
func _culture(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var stucco := hall_wall.lerp(Color(0.68, 0.60, 0.50), clampf(0.55 - s.development, 0.0, 0.5))
	var white := Color(0.97, 0.95, 0.90)
	_plaster(x, w, high - 6, stucco, Color(0.62, 0.55, 0.48))
	roof(x, g - high + 6, w, 7, 6, hall_roof, 4)
	for wx in [x + 3, x + 11, x + w - 17, x + w - 9]:
		for st in 2:
			pane(wx, g - 14 - st * 12, wx * 17 + st)
			box(wx - 1, g - 17 - st * 12, 6, 1, white)
	# The portico stands forward: columns, their shadow on the wall, the pediment.
	var px := x + w / 2 - 13
	box(px, g - high + 4, 27, high - 4, stucco.darkened(0.30))
	box(px + 9, g - 16, 9, 14, Color(0.38, 0.24, 0.16))
	box(px + 13, g - 16, 1, 14, Color(0.26, 0.16, 0.11))
	glow(px + 10, g - 15, 3, 4, RegionBake.LIT)
	glow(px + 14, g - 15, 3, 4, RegionBake.LIT)
	for cx in [px, px + 7, px + 17, px + 24]:
		box(cx, g - high + 6, 3, high - 9, white)
		box(cx + 2, g - high + 6, 1, high - 9, white.darkened(0.24))
	box(px - 2, g - high + 2, 31, 4, white)
	box(px - 2, g - high + 5, 31, 1, white.darkened(0.3))
	for i in 9:
		box(px - 3 + i * 16 / 9, g - high + 1 - i, 33 - i * 32 / 9, 1, white if i in [0, 8] else stucco.lightened(0.16))
		dot(px - 3 + i * 16 / 9, g - high + 1 - i, white)
		dot(px + 29 - i * 16 / 9, g - high + 1 - i, white.darkened(0.2))
	if season == "winter":
		for i in 9:
			box(px - 3 + i * 16 / 9, g - high - i, 3, 1, SNOW)
			box(px + 27 - i * 16 / 9, g - high - i, 3, 1, SNOW_SHADE)
	box(px + 11, g - high - 4, 5, 4, Color(0.80, 0.27, 0.20))
	for st in 3:
		box(px - 2 - st * 2, g - 3 + st, 31 + st * 4, 1, Color(0.84, 0.81, 0.75).darkened(0.09 * st))
	var pole := s.flag_at
	if s.held:                                                     # the republic's emblem is down, somebody else's flag is up
		box(px + 11, g - high - 4, 5, 4, stucco.darkened(0.15))
	if s.reach > RegionScene.HALL_OPEN or s.held:
		if pole.x >= 0:
			box(pole.x, pole.y, 1, g - high - 8 - pole.y, white)
		return
	RegionUpkeep.shut_hall(self, x, w, px)
	box(px + 11, g - high - 4, 5, 4, stucco.darkened(0.15))        # where the emblem was


# --- the street -----------------------------------------------------------------------------

func _verge() -> void:
	var g := s.ground
	var snow := season == "winter"
	var path := SNOW_SHADE if snow else path_tone
	box(0, g, s.cols, s.road_top - g, path)
	for x in s.cols:
		if grain(x, 11) < 0.22:
			dot(x, g + 2 + int(grain(x, 12) * 4.0), path.darkened(0.14))
		if grain(x, 13) < 0.10:
			dot(x, g + 2 + int(grain(x, 14) * 4.0), path.lightened(0.3))
	for b in s.buildings:                         # the houses' shade on the path
		if int(b["kind"]) != RegionScene.Build.LOT or RegionLegacy.built(b):
			shade(int(b["x"]) + 2, g, int(b["w"]) + 3, 2, Color(0.34, 0.33, 0.42), 0.40)
	# Grass where nobody walks: along the kerb and round every pole.
	var turf := SNOW if snow else turf_tone
	if city:
		for x in range(0, s.cols, 9):
			box(x, g + 2, 1, s.road_top - g - 3, path.darkened(0.10))
		box(0, g + (s.road_top - g) / 2, s.cols, 1, path.darkened(0.08))
		box(0, s.road_top - 1, s.cols, 1, path.lightened(0.35))
	for x in 0 if city else s.cols:
		var n := sin(x * 0.045) + sin(x * 0.017 + 2.0)
		if n > 0.1:
			var h := 1 + int(grain(x, 15) * 2.6)
			box(x, s.road_top - h, 1, h, turf.darkened(0.14 * grain(x, 16)))
	for lx in s.lamps:
		box(lx, g - 27, 1, 30, Color(0.52, 0.44, 0.36))
		box(lx - 1, g - 1, 3, 4, Color(0.60, 0.58, 0.55))    # a concrete foot
		box(lx, g - 26, 5, 1, STEEL)
		if s.dark_lamps.has(lx):
			RegionUpkeep.dead_lamp(self, lx)
		else:
			box(lx + 3, g - 25, 3, 2, STEEL.lightened(0.3))
	RegionUpkeep.verge(self)
	_wires()


## Old trees on the path, either side of the hall they shade.
func _lindens() -> void:
	var tones := leaves()
	for b in s.buildings:
		if int(b["kind"]) == RegionScene.Build.CIVIC:
			for tx in [int(b["x"]) - 5, int(b["x"]) + int(b["w"]) + 3]:
				if not RegionUpkeep._hides_a_name(s, tx - 6, tx + 6):
					street_tree(tx, 10, 13, tones)


func street_tree(x: int, r: int, trunk: int, tones: Array[Color], kind: int = -1) -> void:
	shade(x - 8, s.ground + 3, r + 14, 3, Color(0.30, 0.30, 0.40), 0.35)
	tree(x, s.ground + 4, r, trunk, tones, x % 3 if kind < 0 else kind)


## Where the buses and trams stop, told to the life layer once.
func _stops() -> void:
	if not s.paved:
		return
	for sx in range(30, s.cols, 160):
		box(sx, s.road_top - 17, 1, 17, STEEL.darkened(0.2))
		box(sx - 3, s.road_top - 21, 7, 5, Color(0.96, 0.78, 0.26))
		box(sx - 2, s.road_top - 19, 5, 1, Color(0.20, 0.24, 0.34))
		RegionUpkeep.shelter(self, sx)
		if night:
			s.stops.append(sx)


## Rails set in the near lane and the wire over them, where `RegionExtras` runs trams.
func _tramline() -> void:
	if not s.tram():
		return
	var y := s.road_top + 3 + int(s.road_h * 0.45)
	for r in [y + 2, y + 5]:
		box(0, r, s.cols, 1, Color(0.74, 0.74, 0.76))
		box(0, r + 1, s.cols, 1, tar_tone.darkened(0.30))
	for x in s.cols:
		RegionBake.blend(img, x, s.ground - 30, ink(Color(0.18, 0.20, 0.24)), 0.6)


func _wires() -> void:
	for i in s.lamps.size() - 1:
		var a := s.lamps[i]
		var z := s.lamps[i + 1]
		for x in range(a, z):
			var u := float(x - a) / float(z - a)
			RegionBake.blend(img, x, s.ground - 26 + int(18.0 * u * (1.0 - u)), ink(Color(0.22, 0.22, 0.26)), 0.45)


func _road() -> void:
	var y0 := s.road_top
	var tar := tar_tone.darkened(0.10 * s.polish).lerp(Color(0.56, 0.54, 0.52), 0.5 * s.road_wear) if s.paved else earth_tone.lightened(0.18)
	if season == "winter":
		tar = tar.lerp(SNOW_SHADE, 0.45)
	for i in s.road_h:
		var u := float(i) / (s.road_h - 1)
		box(0, y0 + i, s.cols, 1, tar.lightened(0.10 * sin(PI * u)))
	for x in s.cols:                                # grit thrown to the edges
		if grain(x, 21) < 0.5:
			dot(x, y0, path_tone if season != "winter" else SNOW)
		if grain(x, 22) < 0.4:
			dot(x, s.front - 1, path_tone.darkened(0.12) if season != "winter" else SNOW)
	for i in int(s.cols / 3):
		dot(int(grain(i, 23) * s.cols), y0 + 1 + int(grain(i, 24) * (s.road_h - 2)), tar.darkened(0.12) if i % 2 else tar.lightened(0.14))
	for i in int(s.cols / 130) + 1:                 # a patch or two, and cracks elsewhere
		var px := int((i + s.roll(i, 795)) * 130.0)
		var py := y0 + 3 + int(s.roll(i, 796) * (s.road_h - 9))
		var long := 14 + int(s.roll(i, 797) * 20.0)
		if s.roll(i, 794) < 0.6:
			for k in 4:
				box(px + k % 2, py + k, long - k % 3, 1, tar.darkened(0.10))
		var wander := 0.0
		for k in long * 2:
			wander += grain(k, i + 60) - 0.5
			if grain(k, i + 61) > 0.25:
				dot(px + 50 + k, clampi(py + int(wander), y0 + 1, s.front - 2), tar.darkened(0.22))
	var mid := y0 + s.road_h / 2
	if s.paved:
		for x in range(6, s.cols, 22):
			for k in 11:
				if grain(x + k, 25) > 0.22 + 0.7 * s.road_wear:      # the line wears off with the road
					dot(x + k, mid, Color(0.95, 0.92, 0.80))
	else:
		for lane in [-4, 4]:                          # ruts
			box(0, mid + lane, s.cols, 2, tar.darkened(0.17))
	RegionUpkeep.road_worn(self, tar)
	RegionUpkeep.road_kept(self)
	# Tree shade falling across the near lane from this side of the road.
	for i in int(s.cols / 120) + 1:
		var tx := int((i + 0.3 + 0.5 * s.roll(i, 798)) * 120.0)
		for k in 46:
			var ox := int((grain(k, i + 30) - 0.5) * 44.0)
			var oy := int(grain(k, i + 31) * 7.0)
			shade(tx + ox, s.front - 1 - oy, 4 + k % 3, 1, Color(0.20, 0.20, 0.32), 0.16)


# --- open country ---------------------------------------------------------------------------

func _haze(c: Color, y: int) -> Color:
	var t := clampf(1.0 - float(y - s.horizon) / (float(s.ground - s.horizon) * 0.62), 0.0, 1.0)
	return c.lerp(haze, t * t * 0.62)


## Plots in true perspective: a row of the picture is a distance, and the crop
## under each pixel is looked up from where that lands on the ground.
func _fields() -> void:
	var hz := s.horizon
	var deep := s.ground - hz
	var crops: Array = crops_of[season]
	var furrows := deep * 0.62
	for y in range(hz, s.ground):
		var t := float(y - hz) + 1.0
		var z := deep / t                      # 1 at the street, deep at the horizon
		var band := int(log(z) / log(1.62))
		var edge_z := pow(1.62, band)
		var at_edge := z - edge_z < z / t * 1.1 and band > 0
		var plot := plot_w * (1.0 + 0.4667 * s.roll(band, 752))
		var x := 0
		while x < s.cols:
			var wx := (x - _vx) * z + plot * 40.0 + s.roll(band, 753) * plot
			var p := int(wx / plot)
			var into := wx - p * plot
			var run := maxi(1, int(ceil((plot - into) / z)))
			var crop: Array = crops[_crop(band, p)]
			if season != "winter" and s.roll(band * 31 + p, 759) < s.wear * 0.5:
				crop = FALLOW                      # land nobody could afford to sow
			var a := _haze(crop[0], y)
			var b := _haze(crop[1], y)
			run = mini(run, s.cols - x)
			box(x, y, run, 1, a)
			if t > furrows * 0.28:
				# Furrows run away from us, so they close up with distance.
				var gap := 9.0 / z
				var f := fposmod(-into / z, gap)
				while f < run:
					box(x + int(f), y, maxi(1, int(gap * 0.42)), 1, b)
					f += gap
			elif y % 2 == 0:
				box(x, y, run, 1, a.lerp(b, 0.5))
			if at_edge or z < 14.0:
				var track := _haze(Color(0.36, 0.46, 0.22) if season != "winter" else SNOW_SHADE, y)
				if x > 0:
					box(x, y, maxi(1, int(4.0 / z)), 1, track)
				if at_edge:
					box(x, y, run, 1, track)
			x += run
	_belts(deep)
	_harvest(deep)


func _crop(band: int, p: int) -> int:
	return int(s.roll(band * 31 + p, 754) * 5.0) % 5


## What the season leaves lying in the near plots.
func _harvest(_deep: int) -> void:
	pass


## Windbreaks: poplars in file along the far edges of plots, with gaps where one
## has died, and lone rounds of bush. Each file is as small as it is far.
func _belts(deep: int) -> void:
	var tones := leaves(true)
	for row: Array in [[0.10, 6, 3, 0.55], [0.20, 9, 5, 0.48], [0.36, 14, 8, 0.34]]:
		var base := s.horizon + int(deep * float(row[0]))
		var tall: int = row[1]
		var pace: int = row[2]
		var x := int(s.roll(tall, 755) * 20.0)
		while x < s.cols:
			var clump := sin(x * 0.0165 + tall * 1.7) + 0.35 * sin(x * 0.05 + tall)
			if clump > 1.0 - float(row[3]) * 2.0 and s.roll(x, tall, 756) < 0.9:
				var h := tall + int(s.roll(x, tall, 757) * tall * 0.35)
				if tall > 8:
					shade(x, base - 1, h / 2, 1, Color(0.20, 0.30, 0.18), 0.35)
				if s.roll(x, tall, 758) < 0.82:
					poplar(x, base, h, tones, x % 3)
				else:
					tree(x, base, maxi(2, h / 4), 1, tones, x % 3)
			x += pace

