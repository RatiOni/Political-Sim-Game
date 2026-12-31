class_name RegionLowland
extends RefCounted

## The low country behind three towns that used to be drawn as mountains. The
## world map made Ardenia low forest and savanna country (DECISIONS 7b), so
## Anera, Karsen and Orvena have no ridge, snow cap, pass or crag any more:
##
##   anera    forest and savanna back country: a forest edge on the horizon
##            with acacias standing out of it, dry grass, an orchard, and a
##            monastery in its walled yard on level ground
##   karsen   a broad river behind the town and a long bowstring bridge
##            across it, lit lamp by lamp, with poplars on the far bank
##   orvena   smallholdings: fields between hedgerows and poplars
##            (`RegionFields`), and the transport co-operative's yard beside
##            the tents of the families the ceasefire displaced
##
## `RegionBake` calls these in its usual order, so the far line is painted
## before the far town on the horizon (`_skyline`), and the land and the
## landmark before the street: the houses overlap their foot, and
## `front_top` hides the life layer's traffic behind them. Same night
## palette and pixel scale as the town; the day grade lifts it with the rest.

const FAR := Color(0.085, 0.125, 0.150)         # distant forest, hazed toward the sky
const CANOPY := Color(0.030, 0.078, 0.048)
const CANOPY_LIT := Color(0.090, 0.175, 0.100)  # moonlit crown tops
const SCRUB := Color(0.105, 0.115, 0.050)
const TRUNK := Color(0.125, 0.085, 0.055)
const GRASS := Color(0.150, 0.135, 0.060)       # dry-season savanna
const GRASS_LIT := Color(0.285, 0.245, 0.095)
const EARTH := Color(0.245, 0.155, 0.080)
const HEDGE := Color(0.040, 0.075, 0.045)
const RIVER := Color(0.050, 0.110, 0.180)
const RIVER_FAR := Color(0.150, 0.230, 0.340)     # the far reach, holding the sky
const RIVER_DEEP := Color(0.028, 0.065, 0.120)
const GLINT := Color(0.42, 0.56, 0.68)
const CONCRETE := Color(0.38, 0.38, 0.36)
const WASH := Color(0.56, 0.54, 0.48)           # whitewash under the moon
const CANVAS := Color(0.50, 0.48, 0.40)
const TIN := Color(0.30, 0.31, 0.31)
const DARK := Color(0.045, 0.05, 0.06)
## One span of the bridge, and how high its arch rises above the deck.
const SPAN := 38
const ARCH := 14


## True for the three towns this file draws.
static func owns(s: RegionScene) -> bool:
	return s.land in [RegionScene.Land.BACKCOUNTRY, RegionScene.Land.CROSSING, RegionScene.Land.SMALLHOLD]


## Where the bridge's piers stand: the bake paints them, the life layer hangs
## its lamp reflections from the same columns.
static func piers(s: RegionScene) -> Array[int]:
	var xs: Array[int] = []
	for px in range(6, s.cols, SPAN):
		xs.append(px)
	return xs


# --- the shapes -------------------------------------------------------------

## A crown: a filled ellipse, its upper-left rim moonlit, its underside shaded.
static func crown(img: Image, cx: int, cy: int, rx: int, ry: int, tone: Color, lit: Color) -> void:
	for dy in range(-ry, ry + 1):
		var half := int(roundf(float(rx) * sqrt(maxf(0.0, 1.0 - float(dy * dy) / float(ry * ry + 1)))))
		var row := tone.darkened(0.3) if dy == ry and ry > 1 else tone
		RegionBake.fill(img, cx - half, cy + dy, half * 2 + 1, 1, row)
		if dy < 0:
			RegionBake.dot(img, cx - half, cy + dy, lit)
		if dy == -ry:
			RegionBake.fill(img, cx - half, cy + dy, half + 1, 1, lit)


## An acacia: a bare trunk forking into a flat umbrella of foliage.
static func acacia(img: Image, x: int, base: int, h: int, tone: Color, lit: Color) -> void:
	RegionBake.fill(img, x, base - h, 1, h, TRUNK)
	RegionBake.dot(img, x - 1, base - h + 1, TRUNK)
	RegionBake.dot(img, x + 1, base - h + 1, TRUNK)
	var rx := maxi(4, int(h * 0.85))
	crown(img, x, base - h - 1, rx, maxi(2, h / 5), tone, lit)
	crown(img, x - rx / 2, base - h + 2, rx * 2 / 3, maxi(1, h / 7), tone, lit)


## A poplar (or, tall and dark, a cypress): a narrow crown on a short trunk.
static func poplar(img: Image, x: int, base: int, h: int, tone: Color, lit: Color) -> void:
	RegionBake.fill(img, x, base - 3, 1, 3, TRUNK)
	crown(img, x, base - 3 - h / 2, maxi(1, h / 6), h / 2, tone, lit)


## A pane in a building's wall; a 4x6 one is also a window the life layer
## may darken now and then.
static func pane(img: Image, s: RegionScene, x: int, y: int, key: int) -> void:
	RegionBake._window(img, s, x, y, 4, 6, key)


## A tiled gable of `rows` rows over a wall `w` wide centred on `cx`.
static func gable(img: Image, cx: int, w: int, top: int, rows: int, tone: Color) -> void:
	for i in rows:
		var half := (w / 2 + 2) * (rows - i) / rows
		var row := tone.darkened(0.25) if i % 2 == 0 else tone
		RegionBake.fill(img, cx - half, top - 1 - i, half * 2, 1, row)
		RegionBake.dot(img, cx - half, top - 1 - i, row.lightened(0.3))


# --- the far line (where the ridges were) ---------------------------------------

static func horizon_line(img: Image, s: RegionScene) -> void:
	match s.land:
		RegionScene.Land.BACKCOUNTRY: _forest_edge(img, s)
		RegionScene.Land.CROSSING: _far_bank(img, s)
		RegionScene.Land.SMALLHOLD: _hedge_line(img, s)


## The haze over far country: the bake's far-ridge purple, mostly drained of
## its purple so that it reads as distance and not as hills.
static func _haze() -> Color:
	return FAR.lerp(RegionBake.RIDGE_FAR, 0.3)


## A faint low swell of far country, never a range.
static func _swell(img: Image, s: RegionScene, base: float, amp: float, bottom: int) -> void:
	var ys := RegionBake.ridge(s, base, s.horizon * amp, 0.6)
	var tone := _haze()
	for x in s.cols:
		var y := clampi(int(ys[x]), 0, bottom)
		RegionBake.fill(img, x, y, 1, bottom - y, tone)


## Anera: hazed forest crowns shoulder to shoulder along the horizon, and
## acacias standing out of it with their flat crowns cut against the sky.
static func _forest_edge(img: Image, s: RegionScene) -> void:
	var hz := s.horizon
	_swell(img, s, hz - 7.0, 0.05, hz)
	var x := -4
	while x < s.cols:
		var rx := s.rng.randi_range(3, 6)
		var ry := s.rng.randi_range(3, 4)
		crown(img, x, hz - 3 - s.rng.randi_range(0, 4), rx, ry, FAR, FAR.lightened(0.07))
		x += rx + s.rng.randi_range(0, 3)
	for i in int(s.cols / 58):
		var ax := int((float(i) + s.rng.randf_range(0.1, 0.9)) * 58.0)
		acacia(img, ax, hz - 1, s.rng.randi_range(11, 19), FAR.lerp(CANOPY, 0.55), CANOPY_LIT.darkened(0.15))


## Karsen: the far bank of the river, low crowns with a poplar now and then.
static func _far_bank(img: Image, s: RegionScene) -> void:
	var top := s.river_top
	_swell(img, s, top - 6.0, 0.03, top)
	var x := -4
	while x < s.cols:
		var rx := s.rng.randi_range(3, 7)
		var ry := s.rng.randi_range(2, 5)
		crown(img, x, top - 2 - s.rng.randi_range(0, 4), rx, ry, FAR.lerp(CANOPY, 0.3), FAR.lightened(0.14))
		x += rx + s.rng.randi_range(0, 3)
	for i in int(s.cols / 46):
		var px := int((float(i) + s.rng.randf_range(0.15, 0.85)) * 46.0)
		poplar(img, px, top, s.rng.randi_range(13, 21), CANOPY.lerp(FAR, 0.4), CANOPY_LIT.darkened(0.1))


## Orvena: a thin hedgerow line with poplars standing along it, farmland to
## the horizon.
static func _hedge_line(img: Image, s: RegionScene) -> void:
	var hz := s.horizon
	_swell(img, s, hz - 5.0, 0.04, hz)
	var x := -4
	while x < s.cols:
		var rx := s.rng.randi_range(2, 4)
		crown(img, x, hz - 1 - s.rng.randi_range(0, 2), rx, s.rng.randi_range(1, 2), FAR.lerp(HEDGE, 0.4), FAR.lightened(0.07))
		x += rx + s.rng.randi_range(0, 4)
	for i in int(s.cols / 38):
		var px := int((float(i) + s.rng.randf_range(0.1, 0.9)) * 38.0)
		poplar(img, px, hz + 1, s.rng.randi_range(8, 14), FAR.lerp(CANOPY, 0.5), CANOPY_LIT.darkened(0.2))
	for i in 3:
		crown(img, int((float(i) + s.rng.randf_range(0.2, 0.8)) * s.cols / 3.0), hz - 4, 8, 5, FAR.lerp(CANOPY, 0.5), CANOPY_LIT.darkened(0.2))


# --- the land behind the street ---------------------------------------------------

static func land(img: Image, s: RegionScene) -> void:
	match s.land:
		RegionScene.Land.BACKCOUNTRY: _savanna(img, s)
		RegionScene.Land.CROSSING: _river(img, s)
		RegionScene.Land.SMALLHOLD: RegionFields.paint(img, s)


## Anera: dry grass darkening toward the town, forest patches where the
## country is thick, scattered acacia where it is open, an orchard to the east.
static func _savanna(img: Image, s: RegionScene) -> void:
	var hz := s.horizon
	var g := s.ground
	RegionBake.gradient(img, 0, hz, s.cols, g, GRASS.darkened(0.25), GRASS.darkened(0.7), 5)
	for i in int(s.cols / 2):
		var tx := s.rng.randi_range(0, s.cols)
		var ty := s.rng.randi_range(hz + 3, g - 6)
		var shade := 0.3 + 0.5 * float(ty - hz) / float(g - hz)
		RegionBake.dot(img, tx, ty, GRASS_LIT.darkened(shade))
		RegionBake.dot(img, tx, ty + 1, GRASS_LIT.darkened(0.6))
	var phase := s.roll(11) * TAU
	for x in range(0, s.cols, 5):
		var d := 0.5 + 0.5 * sin(float(x) * 0.012 + phase) * cos(float(x) * 0.031 + phase * 0.7)
		if d > 0.52:
			crown(img, x + s.rng.randi_range(-2, 2), hz + 4 + s.rng.randi_range(-2, 4), s.rng.randi_range(4, 7), s.rng.randi_range(3, 5), CANOPY, CANOPY_LIT)
			if d > 0.7:
				crown(img, x, hz + 14 + s.rng.randi_range(-2, 3), s.rng.randi_range(5, 8), s.rng.randi_range(4, 6), CANOPY, CANOPY_LIT)
		elif s.rng.randf() < 0.07:
			var by := s.rng.randi_range(hz + 8, g - 12)
			acacia(img, x, by, 6 + (by - hz) / 4, CANOPY.lerp(SCRUB, 0.4), CANOPY_LIT)
	for row in 3:
		var oy := hz + 12 + row * 8
		for ox in range(int(s.cols * 0.72), s.cols, 9):
			crown(img, ox + (row % 2) * 4, oy, 3, 3, SCRUB, SCRUB.lightened(0.3))


## Karsen: the river from the far bank to the foot of the town, ripples
## catching the sky, reeds and a willow now and then on the near bank.
static func _river(img: Image, s: RegionScene) -> void:
	var top := s.river_top
	var bottom := s.ground
	RegionBake.gradient(img, 0, top, s.cols, bottom, RIVER_FAR, RIVER_DEEP, 6)
	RegionBake.fill(img, 0, top, s.cols, 1, CANOPY)
	for i in int(s.cols / 5):
		var rx := s.rng.randi_range(0, s.cols)
		var ry := s.rng.randi_range(top + 3, bottom - 8)
		RegionBake.fill(img, rx, ry, s.rng.randi_range(2, 6), 1, GLINT.darkened(0.55 + 0.3 * float(ry - top) / float(bottom - top)))
	for x in range(0, s.cols, 3):
		var rh := s.rng.randi_range(3, 7)
		RegionBake.fill(img, x + s.rng.randi_range(0, 2), bottom - rh, 1, rh, CANOPY.lightened(0.05 * s.rng.randf()))
	for i in int(s.cols / 70):
		var wx := int((float(i) + s.rng.randf_range(0.1, 0.9)) * 70.0)
		crown(img, wx, bottom - 15, 8, 6, CANOPY, CANOPY_LIT)
		for k in range(-6, 7, 2):
			RegionBake.fill(img, wx + k, bottom - 10, 1, 5 + s.rng.randi_range(0, 3), CANOPY)


## The stretches of Orvena's street left open so that the fields come down to
## it: both ends, one between the hamlets either side of the
## co-operative yard, and the yard itself (`yard` columns either side of
## `centre`). `RegionScene` keeps houses out of them; `RegionFields` fills them.
## A narrow panel has no room to spare, so it keeps its houses and no openings.
static func clearings(cols: int, centre: int, yard: int) -> Array[Vector2i]:
	var zones: Array[Vector2i] = []
	if cols < 420:
		return zones
	var end := maxi(36, int(cols * 0.055))
	zones.append(Vector2i(0, end))
	if cols >= 600:
		var mid := maxi(30, int(cols * 0.045))
		var at := int(cols * 0.17)
		zones.append(Vector2i(at, at + mid))
		zones.append(Vector2i(cols - at - mid, cols - at))
	zones.append(Vector2i(centre - yard, centre + yard))
	zones.append(Vector2i(cols - end, cols))
	return zones


# --- the three landmarks ------------------------------------------------------------

## Anera's monastery on level ground: a chapel, a bell tower and a cloister
## inside a low yard wall with a lamp in its gate, cypresses and orchard.
static func monastery(img: Image, s: RegionScene) -> void:
	var cx := s.landmark_x
	var g := s.ground
	for k in 3:
		crown(img, cx - 74 - k * 9, g - 22 + (k % 2) * 3, 5, 4, SCRUB, SCRUB.lightened(0.3))
		crown(img, cx + 74 + k * 9, g - 22 + (k % 2) * 3, 5, 4, SCRUB, SCRUB.lightened(0.3))
	poplar(img, cx - 58, g - 12, 28, CANOPY, CANOPY_LIT)
	poplar(img, cx + 60, g - 12, 24, CANOPY, CANOPY_LIT)
	# The chapel, left of the tower: a nave under a steep tiled gable.
	var nave := WASH.darkened(0.12)
	RegionBake.fill(img, cx - 48, g - 32, 38, 32, nave)
	RegionBake.fill(img, cx - 14, g - 32, 4, 32, nave.darkened(0.35))
	gable(img, cx - 29, 38, g - 32, 11, s.roof)
	RegionBake.fill(img, cx - 29, g - 48, 1, 6, RegionBake.GOLD.darkened(0.25))
	RegionBake.fill(img, cx - 31, g - 46, 5, 1, RegionBake.GOLD.darkened(0.25))
	for wx in [cx - 42, cx - 29, cx - 20]:
		pane(img, s, wx, g - 28, wx * 3)
	# The cloister, right of the tower: a long low range with a lit arcade.
	var range_wall := WASH.darkened(0.2)
	RegionBake.fill(img, cx + 8, g - 24, 48, 24, range_wall)
	RegionBake.fill(img, cx + 8, g - 25, 48, 2, range_wall.lightened(0.15))
	RegionBake.fill(img, cx + 8, g - 30, 48, 5, s.roof.darkened(0.15))
	RegionBake.fill(img, cx + 8, g - 30, 48, 1, s.roof.lightened(0.25))
	for ax in range(cx + 12, cx + 52, 8):
		RegionBake.fill(img, ax, g - 21, 5, 8, DARK)
		RegionBake.fill(img, ax, g - 22, 5, 1, DARK)
		if s.roll(ax, 21) < 0.6 and s.trouble < 0.7:
			RegionBake.fill(img, ax + 1, g - 19, 3, 5, RegionBake.LIT.darkened(0.25))
	# The bell tower: a square shaft, an arched belfry with its bell lit, a
	# pyramid roof and a cross.
	RegionBake.fill(img, cx - 8, g - 64, 16, 64, WASH)
	RegionBake.fill(img, cx + 4, g - 64, 4, 64, WASH.darkened(0.35))
	RegionBake.fill(img, cx - 8, g - 64, 16, 1, WASH.lightened(0.2))
	RegionBake.fill(img, cx - 3, g - 58, 6, 11, DARK)
	RegionBake.fill(img, cx - 2, g - 59, 4, 1, DARK)
	RegionBake.fill(img, cx - 1, g - 54, 2, 4, RegionBake.GOLD.darkened(0.2))
	RegionBake.fill(img, cx - 1, g - 56, 2, 1, RegionBake.LIT.darkened(0.3))
	pane(img, s, cx - 2, g - 42, 991)
	for i in 9:
		var half := 9 - i
		RegionBake.fill(img, cx - half, g - 65 - i, half * 2, 1, s.roof.darkened(0.25) if i % 2 == 0 else s.roof)
	RegionBake.fill(img, cx, g - 80, 1, 7, RegionBake.GOLD.darkened(0.2))
	RegionBake.fill(img, cx - 2, g - 77, 5, 1, RegionBake.GOLD.darkened(0.2))
	# The yard wall in front of it all, with the gate and its lamp.
	var wall := WASH.darkened(0.32)
	RegionBake.fill(img, cx - 62, g - 14, 125, 14, wall)
	RegionBake.fill(img, cx - 62, g - 15, 125, 2, wall.lightened(0.2))
	for bx in range(cx - 60, cx + 60, 20):
		RegionBake.fill(img, bx, g - 15, 3, 15, wall.lightened(0.08))
	RegionBake.fill(img, cx - 5, g - 11, 10, 11, DARK)
	RegionBake.fill(img, cx - 4, g - 12, 8, 1, DARK)
	RegionBake.fill(img, cx - 1, g - 9, 3, 4, RegionBake.LIT.darkened(0.15))


## Karsen's bridge: a concrete deck on piers across the whole river, a
## bowstring arch to every span with hangers to the deck, a lamp at every
## pier, and the lamps' reflections falling into the water below.
static func bridge(img: Image, s: RegionScene) -> void:
	var deck := s.deck
	var steel := RegionBake.IRON.lightened(0.24)
	var foot := s.ground - 6
	for px in piers(s):
		RegionBake.fill(img, px, deck + 3, 4, foot - deck - 3, CONCRETE.darkened(0.45))
		RegionBake.fill(img, px, deck + 3, 1, foot - deck - 3, CONCRETE.darkened(0.2))
	RegionBake.fill(img, 0, deck, s.cols, 3, CONCRETE.darkened(0.12))
	RegionBake.fill(img, 0, deck, s.cols, 1, CONCRETE.lightened(0.2))
	RegionBake.fill(img, 0, deck + 3, s.cols, 1, CONCRETE.darkened(0.55))
	for px in piers(s):
		for i in range(0, SPAN + 1):
			var ax := px + 2 + i
			var ay := deck - 1 - int(roundf(float(ARCH) * sin(PI * float(i) / float(SPAN))))
			RegionBake.fill(img, ax, ay, 1, 2, steel)
			if i % 5 == 2 and ay < deck - 2:
				RegionBake.fill(img, ax, ay + 2, 1, deck - ay - 2, steel.darkened(0.25))
		RegionBake.fill(img, px + 1, deck - 7, 1, 7, steel)
		RegionBake.fill(img, px, deck - 8, 3, 1, RegionBake.LIT)
		for dy in range(-2, 3):
			for dx in range(-3, 4):
				RegionBake.blend(img, px + 1 + dx, deck - 8 + dy, RegionBake.LIT, 0.10)
		for ry in range(deck + 5, foot - 4, 3):
			RegionBake.blend(img, px + 6 + (ry / 3) % 3, ry, RegionBake.LIT, 0.34 * (1.0 - float(ry - deck) / float(foot - deck)))


## Orvena's co-operative yard: a barrel-roofed warehouse and its dock, a water
## tower, a prefab aid office with a flag, and the tents of the families
## the ceasefire displaced, lit from inside.
static func coop(img: Image, s: RegionScene) -> void:
	var cx := s.landmark_x
	var g := s.ground
	# Water tower.
	var wx := cx + 66
	for leg in [wx - 5, wx + 4]:
		RegionBake.fill(img, leg, g - 46, 1, 46, RegionBake.IRON.lightened(0.2))
	for k in range(0, 40, 8):
		RegionBake.dot(img, wx - 4 + k / 5, g - 44 + k, RegionBake.IRON.lightened(0.12))
		RegionBake.dot(img, wx + 3 - k / 5, g - 44 + k, RegionBake.IRON.lightened(0.12))
	RegionBake.fill(img, wx - 8, g - 60, 17, 14, TIN.darkened(0.1))
	RegionBake.fill(img, wx + 4, g - 60, 5, 14, TIN.darkened(0.4))
	RegionBake.fill(img, wx - 9, g - 62, 19, 2, TIN.lightened(0.15))
	# The warehouse: corrugated walls under a shallow barrel roof.
	var left := cx - 22
	RegionBake.fill(img, left, g - 28, 76, 28, TIN)
	for k in range(left, left + 76, 3):
		RegionBake.fill(img, k, g - 28, 1, 28, TIN.darkened(0.18))
	RegionBake.fill(img, left + 70, g - 28, 6, 28, TIN.darkened(0.4))
	for dx in range(-38, 39):
		var rise := int(roundf(10.0 * (1.0 - float(dx * dx) / 1444.0)))
		RegionBake.fill(img, cx + 16 + dx, g - 28 - rise, 1, rise, TIN.darkened(0.25 + 0.3 * float(dx + 38) / 76.0))
		RegionBake.dot(img, cx + 16 + dx, g - 28 - rise, TIN.lightened(0.25))
	RegionBake.fill(img, cx + 4, g - 18, 24, 18, DARK)
	RegionBake.fill(img, cx + 6, g - 16, 20, 16, RegionBake.LIT.darkened(0.55) if s.works_running else DARK.lightened(0.05))
	RegionBake.fill(img, cx + 15, g - 18, 1, 18, TIN.darkened(0.3))
	# The dock and a stack of sacks.
	RegionBake.fill(img, cx - 34, g - 8, 14, 8, CONCRETE.darkened(0.3))
	for k in 3:
		RegionBake.fill(img, cx - 33 + k * 4, g - 12, 4, 4, WASH.darkened(0.4 + 0.05 * k))
	# The aid office: a prefab with one lit window, a pole and a plain flag.
	var ox := cx - 54
	RegionBake.fill(img, ox, g - 14, 20, 14, WASH.darkened(0.25))
	RegionBake.fill(img, ox, g - 15, 20, 2, WASH.darkened(0.45))
	pane(img, s, ox + 3, g - 11, 77)
	RegionBake.fill(img, ox + 12, g - 10, 5, 10, DARK)
	RegionBake.fill(img, ox + 2, g - 38, 1, 24, RegionBake.IRON.lightened(0.4))
	RegionBake.fill(img, ox + 3, g - 38, 7, 5, WASH.lightened(0.15))
	# Tents.
	for tx in [cx - 92, cx - 76]:
		_tent(img, s, tx, g)


static func _tent(img: Image, s: RegionScene, x: int, base: int) -> void:
	for i in 11:
		var half := (i + 1) * 8 / 11
		RegionBake.fill(img, x + 8 - half, base - 11 + i, half, 1, CANVAS.lightened(0.04))
		RegionBake.fill(img, x + 8, base - 11 + i, half, 1, CANVAS.darkened(0.3))
	RegionBake.fill(img, x + 6, base - 6, 4, 6, DARK)
	if s.roll(x, 31) < 0.8:
		RegionBake.fill(img, x + 7, base - 5, 2, 5, RegionBake.LIT.darkened(0.25))
	RegionBake.fill(img, x + 8, base - 13, 1, 3, RegionBake.IRON.lightened(0.3))
