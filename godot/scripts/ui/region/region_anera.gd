class_name RegionAnera
extends RegionTown

## Anera (`lore/geography.json`: forest and savanna, cattle and orchards, the
## monastery and the market town of Kavor beneath it).
##
##   behind   the forest edge, umbrella trees standing out of yellow grass, herds
##   subject  the monastery: whitewash, a bell tower, a cloister, black cypresses
##   street   thatch and shingle, timber porches
##   front    the brothers' hives in the long grass

const LIME := Color(0.97, 0.94, 0.86)
const TILE := Color(0.72, 0.38, 0.25)
const GRASS := Color(0.85, 0.72, 0.38)
const WOOD := Color(0.50, 0.35, 0.23)


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [Color(0.94, 0.88, 0.74), Color(0.80, 0.60, 0.40), Color(0.90, 0.76, 0.54), LIME, Color(0.70, 0.52, 0.36)]
	trims = [WOOD, Color(0.22, 0.44, 0.38), Color(0.58, 0.26, 0.18), Color(0.24, 0.40, 0.54)]
	roofs = [Color(0.70, 0.56, 0.33), Color(0.62, 0.48, 0.28), Color(0.54, 0.42, 0.30), Color(0.74, 0.60, 0.38)]
	hall_wall = Color(0.90, 0.76, 0.54)
	hall_roof = TILE
	path_tone = Color(0.84, 0.67, 0.45)
	earth_tone = Color(0.66, 0.42, 0.26)
	turf_tone = Color(0.64, 0.62, 0.30)
	haze = Color(0.84, 0.86, 0.76)


func bands() -> void:
	s.horizon = int(s.h * 0.45)
	s.ground = int(s.h * 0.69)
	s.road_h = maxi(14, int(s.h * 0.09))
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.landmark = "monastery"
	s.landmark_x = int(s.cols * (0.63 if wide else 0.68))
	var close: Array[Vector2i] = [Vector2i(s.landmark_x - (82 if wide else 44), s.landmark_x + (88 if wide else 48))]
	street(18 if wide else 4, int(s.cols * 0.21) if wide else 4, s.cols * 0.11, close)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if near and r < 0.42:
		return {"w": 32, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	var tall := near and r > 0.7
	return {"w": 26 + int(s.roll(k, 742) * 11.0), "h": 28 if tall else 17, "kind": RegionScene.Build.TOWNHOUSE if tall else RegionScene.Build.COTTAGE, "storeys": 2 if tall else 1}


func gap(k: int, near: bool) -> int:
	return 6 if near else 18 + int(s.roll(k, 743) * 16.0)


# --- forest and savanna -------------------------------------------------------------------------------------------

func _tones(fade: float) -> Array[Color]:
	var out: Array[Color] = []
	for c in leaves(fade > 0.2):
		out.append(c.lerp(haze, fade))
	return out


func country() -> void:
	var hz := s.horizon
	var g := s.ground
	var deep := g - hz
	var snow := season == "winter"
	var straw := GRASS if season != "spring" else Color(0.62, 0.72, 0.36)
	for x in s.cols:
		var up := int(8.0 + 3.0 * sin(x * 0.009 + 1.0) + 1.5 * sin(x * 0.033))
		box(x, hz - up, 1, up + 1, Color(0.52, 0.66, 0.60).lerp(haze, 0.42) if not snow else SNOW_SHADE.darkened(0.08))
	far_done()
	forest(hz + 2, 6, _tones(0.24), 0.86, 3)
	RegionBake.gradient(img, 0, hz + 1, s.cols, g, ink(straw.lerp(haze, 0.40) if not snow else SNOW_SHADE), ink(straw.darkened(0.05) if not snow else SNOW), 7)
	for i in int(s.cols * 1.6):
		var v := grain(i, 121)
		var y := hz + 3 + int(v * (deep - 4))
		var h := 1 + int(v * 4.0)
		box(int(grain(i, 122) * s.cols), y - h, 1, h, (straw.lightened(0.22) if i % 2 else straw.darkened(0.18)) if not snow else Color(0.80, 0.74, 0.60))
	for i in 34:                                            # earth showing, and paths of cattle
		var v := s.roll(i, 990)
		var y := hz + 4 + int(v * (deep - 8))
		var long := 10 + int(v * 60.0)
		box(int(s.roll(i, 991) * s.cols), y, long, 1 + int(v * 2.0), Color(0.76, 0.54, 0.34).lerp(haze, 0.35 * (1.0 - v)) if not snow else SNOW_SHADE)
	# The woods come forward in tongues, and between them the acacias stand alone.
	for row: Array in [[0.16, 5, 0.14], [0.34, 8, 0.05]]:
		var y := hz + int(deep * float(row[0]))
		var r: int = row[1]
		var x := 0
		while x < s.cols:
			if sin(x * 0.012 + r) + 0.4 * sin(x * 0.047) > 0.55:
				tree(x, y + int(s.roll(x, 992) * 3.0), r + int(s.roll(x, 993) * r * 0.4), r / 3, _tones(row[2]), x % 3)
			x += r
	for i in int(s.cols / 58):
		var v := s.roll(i, 994)
		var x := int((i + 0.2 + 0.6 * s.roll(i, 995)) * 58.0)
		var y := hz + 5 + int(v * deep * 0.42)
		var tall := 9 + int(v * 22.0)
		shade(x - tall / 3, y, tall, 1, Color(0.40, 0.32, 0.18), 0.35)
		acacia(x, y, tall, _tones(0.18 * (1.0 - v)))


func backdrop() -> void:
	var g := s.ground
	var x := 6
	while x < s.cols:
		if absi(x - s.landmark_x - 2) > 92 and s.roll(x, 768) < 0.8:
			tree(x, g - 2, 8 + int(s.roll(x, 765) * 6.0), 6, leaves() if s.roll(x, 766) < 0.7 or season != "spring" else BLOSSOM, x % 3)
		x += 15 + int(s.roll(x, 767) * 14.0)


# --- the monastery ----------------------------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var wide := s.cols >= 420
	var quiet := s.trouble < 0.7
	# It stands a little above the street, on its own terrace.
	var half := 78 if wide else 40
	for x in range(-half - 8, half + 13):
		var up := int(14.0 * smoothstep(0.0, 0.16, minf(x + half + 8, half + 12 - x) / (half * 2.0)))
		box(cx + x, g - up, 1, up, Color(0.60, 0.62, 0.32).darkened(0.06 * grain(x + 200, 4)) if season != "winter" else SNOW)
	var f := g - 9
	if wide:
		for at in [-70, -62, 76]:
			poplar(cx + at, f, 38 + absi(at) % 7, CYPRESS, absi(at) % 3)
		# The refectory, long, with an outside stair.
		box(cx - 56, f - 26, 34, 26, LIME)
		box(cx - 26, f - 26, 4, 26, LIME.darkened(0.16))
		roof(cx - 56, f - 26, 34, 8, 6, TILE, 2)
		for wx in range(cx - 51, cx - 28, 9):
			_slit(wx, f - 21, quiet and s.roll(wx, 996) < 0.6)
			_slit(wx, f - 10, quiet and s.roll(wx, 997) < 0.4)
		# The cloister, two rows of arches.
		box(cx + 13, f - 30, 56, 30, LIME)
		box(cx + 64, f - 30, 5, 30, LIME.darkened(0.16))
		roof(cx + 13, f - 30, 56, 7, 5, TILE, 2)
		for st in 2:
			for ax in range(cx + 17, cx + 62, 9):
				var y := f - 25 + st * 14
				box(ax, y, 6, 11 - st, Color(0.42, 0.34, 0.30))
				box(ax + 1, y - 1, 4, 1, Color(0.42, 0.34, 0.30))
				if quiet and s.roll(ax, st, 998) < 0.6:
					glow(ax + 1, y + 2, 4, 8, RegionBake.LIT.darkened(0.22))
			box(cx + 13, f - 13 + st * 12, 51, 1, LIME.darkened(0.14))
	# The church: apse, nave, a tiled drum.
	box(cx - 24, f - 36, 34, 36, LIME.lightened(0.2))
	box(cx + 4, f - 36, 6, 36, LIME.darkened(0.14))
	gable(cx - 24, f - 36, 24, 11, LIME.lightened(0.2), TILE)
	for wx in [cx - 20, cx - 9]:
		_slit(wx, f - 30, quiet)
	box(cx - 16, f - 17, 9, 17, Color(0.80, 0.70, 0.54))
	box(cx - 15, f - 15, 7, 15, WOOD)
	glow(cx - 15, f - 15, 7, 4, RegionBake.LIT.darkened(0.1))
	for k in 8:                                             # a rose window
		var a := k * TAU / 8.0
		dot(cx - 12 + int(roundf(cos(a) * 2.0)), f - 41 + int(roundf(sin(a) * 2.0)), Color(0.34, 0.48, 0.60))
	_belfry(cx + 3, f)
	# The precinct wall along the street, and its gate.
	for x in range(cx - half, cx + half + 4, 1):
		if x > cx - 8 and x < cx + 8:
			continue
		var c := LIME.darkened(0.05 + 0.05 * grain(x / 5, 9))
		box(x, g - 10, 1, 10, c)
		box(x, g - 12, 1, 2, TILE if season != "winter" else SNOW)
		if x % 26 == 0:
			box(x, g - 10, 2, 10, LIME.darkened(0.2))
	box(cx - 10, g - 20, 20, 20, LIME)
	box(cx + 6, g - 20, 4, 20, LIME.darkened(0.16))
	for i in 5:
		box(cx - 12 + i * 2, g - 21 - i, 24 - i * 4, 1, TILE if season != "winter" else SNOW)
	box(cx - 5, g - 14, 10, 14, WOOD.darkened(0.25))
	box(cx - 4, g - 15, 8, 1, WOOD.darkened(0.25))
	box(cx, g - 14, 1, 14, WOOD.darkened(0.6))
	box(cx - 1, g - 19, 3, 3, RegionBake.GOLD)
	glow(cx - 1, g - 19, 3, 3, RegionBake.LIT)


func _slit(x: int, y: int, on: bool) -> void:
	box(x - 1, y - 1, 5, 9, Color(0.80, 0.70, 0.54))
	hall_window(x, y, 3, 7, on)


## The bell tower. Three stages and an open belfry, so its bell shows on the sky.
func _belfry(cx: int, f: int) -> void:
	box(cx - 9, f - 66, 19, 66, LIME)
	box(cx + 5, f - 66, 5, 66, LIME.darkened(0.17))
	for y in [f - 66, f - 46, f - 26]:
		box(cx - 10, y, 21, 2, Color(0.84, 0.74, 0.58))
		box(cx - 10, y + 2, 21, 1, LIME.darkened(0.32))
	for y in [f - 58, f - 38]:
		_slit(cx - 1, y, s.trouble < 0.7)
	box(cx - 9, f - 82, 19, 16, LIME)
	box(cx + 5, f - 82, 5, 16, LIME.darkened(0.17))
	box(cx - 5, f - 79, 10, 13, Color(0.30, 0.40, 0.50))
	box(cx - 4, f - 80, 8, 1, Color(0.30, 0.40, 0.50))
	glow(cx - 5, f - 79, 10, 13, Color(0.36, 0.26, 0.16))
	box(cx - 2, f - 77, 5, 4, RegionBake.GOLD)
	box(cx - 3, f - 74, 7, 2, RegionBake.GOLD.darkened(0.14))
	box(cx - 11, f - 84, 23, 2, Color(0.84, 0.74, 0.58))
	for i in 12:
		var half := 11 - i
		box(cx - half, f - 85 - i, half * 2 + 1, 1, (TILE.lightened(0.10) if i % 3 else TILE.darkened(0.12)) if season != "winter" else SNOW)
		if half > 2:
			box(cx + half / 2, f - 85 - i, half - half / 2 + 1, 1, TILE.darkened(0.22) if season != "winter" else SNOW_SHADE)
	box(cx, f - 103, 1, 7, RegionBake.GOLD)
	box(cx - 2, f - 101, 5, 1, RegionBake.GOLD)


# --- the hives -----------------------------------------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var tones: Array[Color] = [GRASS.darkened(0.12), Color(0.60, 0.48, 0.20), Color(0.97, 0.87, 0.55)]
	if season == "spring":
		tones = [Color(0.58, 0.68, 0.32), Color(0.40, 0.54, 0.22), Color(0.80, 0.84, 0.46)]
	if snow:
		tones = [SNOW, Color(0.76, 0.68, 0.52), SNOW_SHADE]
	tufts(top, s.h, tones, 1.3)
	fence(0, s.cols, top + 6, 8, WOOD.lightened(0.12), 15)
	var paint_pots: Array[Color] = [Color(0.30, 0.56, 0.74), Color(0.96, 0.80, 0.34), Color(0.95, 0.94, 0.88), Color(0.48, 0.70, 0.56), Color(0.86, 0.44, 0.30)]
	var x := 16
	var i := 0
	while x < s.cols - 12:
		if sin(x * 0.0145 + 0.6) > -0.35:
			var foot := s.h - 5 - int(s.roll(i, 1000) * 7.0)
			_hive(x, foot, paint_pots[int(s.roll(i, 1001) * 5.0)])
			x += 22 + int(s.roll(i, 1002) * 8.0)
		else:
			x += 9
		i += 1
	for k in int(s.cols * 0.7):                            # long grass before everything
		var gx := int(grain(k, 131) * s.cols)
		var h := 5 + int(grain(k, 132) * 9.0)
		box(gx, s.h - h, 1, h, tones[1 + k % 2])
		if k % 4 == 0 and not snow:
			box(gx, s.h - h - 2, 1, 3, tones[2].lightened(0.2))
		elif k % 9 == 1 and season in ["spring", "summer"]:
			box(gx - 1, s.h - h - 1, 2, 2, Color(0.62, 0.42, 0.78))


func _hive(x: int, foot: int, c: Color) -> void:
	shade(x + 2, foot, 18, 2, Color(0.34, 0.26, 0.14), 0.4)
	for leg in [x + 1, x + 13]:
		box(leg, foot - 4, 2, 5, WOOD)
	box(x, foot - 13, 16, 9, c)
	box(x + 12, foot - 13, 4, 9, c.darkened(0.18))
	box(x, foot - 20, 16, 7, c.lightened(0.12))
	box(x + 12, foot - 20, 4, 7, c.darkened(0.10))
	box(x, foot - 14, 16, 1, c.darkened(0.35))
	box(x + 3, foot - 6, 8, 1, TYRE)
	box(x + 2, foot - 5, 10, 1, WOOD.lightened(0.3))
	box(x - 1, foot - 22, 18, 2, STEEL.lightened(0.35) if season != "winter" else SNOW)
	if season in ["spring", "summer"]:
		for k in 5:
			dot(x + 1 + int(s.roll(x, k, 1003) * 16.0), foot - 8 - int(s.roll(x, k, 1004) * 20.0), Color(0.30, 0.20, 0.08))
