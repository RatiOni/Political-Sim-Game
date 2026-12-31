class_name RegionKarsen
extends RegionTown

## Karsen, the upper Kesla crossings (`lore/geography.json`: Karvel and Lestara,
## the bridge, the hydro station, a garrison, the livestock market, lorries in
## a queue).
##
##   behind   the river, broad and moving, a wooded far bank, the hydro station
##            at its weir
##   subject  the bridge: steel arches from edge to edge, what the town is for
##   street   low, so the bridge shows over it: slate roofs, a church, depots
##   front    market day: pens of cattle and sheep on straw
##
## `river_top` and `deck` are where the life layer runs its lorry, cars and barge.

const RIVER_FAR := Color(0.60, 0.80, 0.86)
const RIVER := Color(0.15, 0.43, 0.54)
const GIRDER := Color(0.34, 0.50, 0.50)
const PIER := Color(0.80, 0.76, 0.68)
## One span of the bridge, and how high its arch rises above the deck.
const SPAN := 76
const ARCH := 25


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [Color(0.92, 0.88, 0.78), Color(0.84, 0.74, 0.56), Color(0.74, 0.79, 0.78), Color(0.86, 0.64, 0.50), Color(0.90, 0.82, 0.66)]
	trims = [Color(0.24, 0.38, 0.46), Color(0.48, 0.26, 0.18), Color(0.26, 0.44, 0.34), Color(0.30, 0.30, 0.40)]
	roofs = [Color(0.40, 0.44, 0.52), Color(0.36, 0.40, 0.47), Color(0.46, 0.48, 0.54), Color(0.54, 0.34, 0.28)]
	hall_wall = Color(0.86, 0.80, 0.68)
	hall_roof = Color(0.38, 0.42, 0.50)
	path_tone = Color(0.76, 0.71, 0.60)
	turf_tone = Color(0.42, 0.57, 0.28)
	haze = Color(0.76, 0.86, 0.86)
	widest = 48


## Where the bridge's piers stand; the life layer hangs its lamp reflections
## from the same columns.
static func piers(scene: RegionScene) -> Array[int]:
	var xs: Array[int] = []
	for px in range(posmod(scene.cols / 2 - SPAN / 2, SPAN), scene.cols, SPAN):
		xs.append(px)
	return xs


func bands() -> void:
	s.horizon = int(s.h * 0.45)
	s.ground = int(s.h * 0.69)
	s.road_h = maxi(14, int(s.h * 0.09))
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.front = s.road_top + s.road_h


func layout() -> void:
	s.landmark = "bridge"
	s.landmark_x = int(s.cols * 0.5)
	var none: Array[Vector2i] = []
	if s.cols >= 600:
		none.append(Vector2i(int(s.cols * 0.53), int(s.cols * 0.53) + 62))      # a gap down to the water
	street(6, int(s.cols * 0.24) if s.cols >= 420 else 6, s.cols * 0.15, none)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if k == 2 and s.cols >= 420:
		return {"w": 34, "h": 22, "kind": RegionScene.Build.CHURCH, "storeys": 1}
	if k % 5 == 1:
		return {"w": 46, "h": 20, "kind": RegionScene.Build.WAREHOUSE, "storeys": 1}
	if near and r < 0.5:
		return {"w": 32, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	return {"w": 28 + int(s.roll(k, 742) * 10.0), "h": 28 if r < 0.44 else 17, "kind": RegionScene.Build.TOWNHOUSE if r < 0.44 else RegionScene.Build.COTTAGE, "storeys": 2 if r < 0.44 else 1}


# --- the river -------------------------------------------------------------------------------------

func country() -> void:
	var top := s.river_top
	var g := s.ground
	# The far bank: forest to the water, poplars standing out of it.
	for x in s.cols:
		var up := int(9.0 + 4.0 * sin(x * 0.010 + 0.8) + 2.0 * sin(x * 0.031))
		box(x, top - up, 1, up + 1, Color(0.54, 0.70, 0.66).lerp(haze, 0.35) if season != "winter" else SNOW_SHADE.darkened(0.08))
	forest(top + 1, 5, leaves(true), 0.9, 3)
	for i in int(s.cols / 60):
		poplar(int((i + 0.2 + 0.6 * s.roll(i, 950)) * 60.0), top + 1, 17 + int(s.roll(i, 951) * 9.0), leaves(true), i % 3)
	sea(top, g, RIVER_FAR, RIVER)
	for i in int(s.cols / 7):                       # the current, combed one way
		var y := top + 3 + int(pow(s.roll(i, 952), 1.6) * (g - top - 6))
		var long := 6 + (y - top) / 2
		var x := int(s.roll(i, 953) * s.cols)
		box(x, y, long, 1, RIVER_FAR.lerp(RIVER, 0.25))
		box(x + long / 3, y + 1, long / 2, 1, RIVER.darkened(0.10))
	box(0, top, s.cols, 1, Color(0.86, 0.88, 0.76).lerp(haze, 0.3))
	_hydro(int(s.cols * 0.70), top)


## The hydro station at the weir: a white wall of gates, water standing under them.
func _hydro(x: int, top: int) -> void:
	var c := Color(0.93, 0.90, 0.83).lerp(haze, 0.22)
	box(x, top - 13, 124, 15, c.darkened(0.06))
	for k in 9:
		box(x + 4 + k * 10, top - 11, 6, 13, Color(0.40, 0.56, 0.62).lerp(haze, 0.2))
		if s.works_running:
			box(x + 4 + k * 10, top - 4, 6, 9, FRAME)
			box(x + 3 + k * 10, top + 3, 9, 3, FRAME.lerp(RIVER_FAR, 0.4))
		box(x + 1 + k * 10, top - 16, 2, 19, c.lightened(0.2))
	box(x, top - 17, 96, 2, c)
	box(x + 94, top - 30, 34, 32, c)
	box(x + 120, top - 30, 8, 32, c.darkened(0.16))
	box(x + 93, top - 32, 36, 2, c.lightened(0.3))
	for wx in range(x + 98, x + 118, 5):
		box(wx, top - 26, 3, 20, Color(0.44, 0.60, 0.68).lerp(haze, 0.15))
		glow(wx, top - 26, 3, 20, RegionBake.LIT.darkened(0.2))
	pylon(x + 140, top, 34, STEEL.lerp(haze, 0.3))


func backdrop() -> void:
	var g := s.ground
	var snow := season == "winter"
	for x in s.cols:
		var up := 6 + int(1.6 * sin(x * 0.04) + grain(x, 3) * 2.0)
		box(x, g - up, 1, up, turf_tone.darkened(0.16 + 0.12 * grain(x, 4)) if not snow else SNOW_SHADE)
	var i := 0
	var x := 0
	while x < s.cols:
		reeds(x, x + 18 + int(s.roll(i, 954) * 26.0), g - 4, 11, i + 40)
		x += 48 + int(s.roll(i, 955) * 60.0)
		i += 1
	x = 14
	while x < s.cols:
		if s.roll(x, 768) < 0.62:
			tree(x, g - 3, 7 + int(s.roll(x, 765) * 4.0), 5, leaves(), x % 3)
		x += 30 + int(s.roll(x, 767) * 30.0)


# --- the bridge ---------------------------------------------------------------------------------------

func landmark() -> void:
	var deck := s.deck
	var foot := s.ground - 4
	for px in piers(s):
		box(px - 3, deck + 3, 8, foot - deck - 3, PIER)
		box(px + 2, deck + 3, 3, foot - deck - 3, PIER.darkened(0.24))
		for y in range(deck + 9, foot, 6):
			box(px - 3, y, 8, 1, PIER.darkened(0.16))
		box(px - 5, deck + 3, 12, 3, PIER.lightened(0.2))
		for k in 9:                                  # white water round its foot
			dot(px - 6 + int(s.roll(px, k, 956) * 14.0), foot - 12 + int(s.roll(px, k, 957) * 5.0), FRAME)
	for px in piers(s) + [piers(s)[0] - SPAN]:
		for i in SPAN + 1:
			var x: int = px + 1 + i
			var ay := deck - 1 - int(roundf(ARCH * sin(PI * float(i) / SPAN)))
			var low := deck - 1 - int(roundf((ARCH - 6) * sin(PI * float(i) / SPAN)))
			box(x, ay, 1, 3, GIRDER.lightened(0.16))
			dot(x, ay, GIRDER.lightened(0.45) if season != "winter" else SNOW)
			if ay < deck - 7:
				box(x, low, 1, 1, GIRDER.darkened(0.10))
				if i % 6 < 2 and low > ay + 3:
					box(x, ay + 3, 1, low - ay - 3, GIRDER)
			if i % 8 == 4 and low < deck - 2:
				box(x, low, 1, deck - low, GIRDER.darkened(0.12))
		var lx: int = px + 1
		box(lx, deck - 11, 1, 11, GIRDER.darkened(0.2))
		box(lx - 1, deck - 12, 3, 2, FRAME)
		glow(lx - 1, deck - 12, 3, 2, RegionBake.LIT)
	box(0, deck, s.cols, 4, PIER.darkened(0.06))
	box(0, deck, s.cols, 1, PIER.lightened(0.35) if season != "winter" else SNOW)
	box(0, deck + 3, s.cols, 1, PIER.darkened(0.45))
	for x in range(0, s.cols, 4):
		box(x, deck - 3, 1, 3, GIRDER.darkened(0.25))
	box(0, deck - 4, s.cols, 1, GIRDER.darkened(0.15))


# --- market day ------------------------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var tones: Array[Color] = [turf_tone, turf_tone.darkened(0.22), turf_tone.lightened(0.18)]
	if season == "autumn":
		tones = [Color(0.60, 0.58, 0.32), Color(0.46, 0.44, 0.24), Color(0.74, 0.70, 0.42)]
	if snow:
		tones = [SNOW, SNOW_SHADE, SNOW_SHADE.darkened(0.12)]
	tufts(top, s.h, tones, 0.6)
	var foot := s.h - 9
	var x := 4
	var pen := 0
	var wood := Color(0.62, 0.48, 0.34)
	while x < s.cols:
		var w := 62 + int(s.roll(pen, 960) * 40.0)
		if s.roll(pen, 961) < 0.78:
			for y in range(top + 10, foot + 3):             # trodden straw
				box(x - (y - top) / 6, y, w + (y - top) / 6, 1, Color(0.85, 0.72, 0.42).darkened(0.05 * (y % 3)))
			for i in w:
				dot(x + int(s.roll(i, pen, 962) * w), top + 11 + int(s.roll(i, pen, 963) * (foot - top - 9)), Color(0.96, 0.86, 0.56))
			fence(x, x + w, top + 13, 9, wood.darkened(0.12), 11)
			if s.trouble < 0.75:
				if pen % 2 == 0:
					var hides: Array[Color] = [Color(0.56, 0.30, 0.18), Color(0.20, 0.18, 0.18), Color(0.80, 0.62, 0.42)]
					for k in 3:
						cow(x + 4 + k * (w - 10) / 3, foot - 3 + k % 2 * 3, 17, hides[int(s.roll(pen, k, 964) * 3.0)], s.roll(pen, k, 965) < 0.45, k % 2 == 0)
				else:
					for k in w / 13:
						sheep(x + 4 + k * 12, foot - 5 + (k * 5) % 9, s.roll(pen, k, 966) < 0.6)
			fence(x - 5, x + w - 3, foot + 7, 11, wood, 13)
		else:
			_lorry(x + 6, foot - 1, pen)
			w = 66
		x += w + 9
		pen += 1


## A cattle lorry waiting with its tailboard down.
func _lorry(x: int, base: int, k: int) -> void:
	var c: Color = [Color(0.26, 0.46, 0.60), Color(0.70, 0.30, 0.22), Color(0.36, 0.50, 0.34)][k % 3]
	box(x, base - 21, 34, 16, Color(0.66, 0.50, 0.34))
	for y in range(base - 19, base - 6, 4):
		box(x, y, 34, 2, Color(0.30, 0.22, 0.17))
	for i in range(x, x + 35, 8):
		box(i, base - 21, 1, 16, Color(0.48, 0.36, 0.25))
	box(x + 36, base - 18, 13, 13, c)
	box(x + 36, base - 18, 13, 1, c.lightened(0.35))
	box(x + 41, base - 16, 7, 5, GLASS_SKY)
	box(x + 47, base - 8, 3, 3, FRAME)
	box(x, base - 5, 49, 2, TYRE)
	for wheel in [4, 24, 39]:
		box(x + wheel, base - 6, 7, 7, TYRE)
		box(x + wheel + 2, base - 4, 3, 3, STEEL)
