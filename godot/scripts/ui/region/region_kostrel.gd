class_name RegionKostrel
extends RegionTown

## Kostrel (`lore/geography.json`: Rovets, steppe pasture, orchards, vineyards,
## irrigation canals, silos and cold stores, wine cellars under everything).
##
##   behind   vine rows running to a vanishing point, a canal straight through them,
##            the open steppe beyond
##   subject  the covered market, iron and glass, with the wine co-operative's
##            tower and cellar door beside it
##   street   warm plaster, blue shutters, a pergola on every other house
##   front    the nearest row of the vineyard, close enough to pick

const HONEY := Color(0.93, 0.80, 0.56)
const IRONWORK := Color(0.22, 0.44, 0.40)
const PANE := Color(0.62, 0.80, 0.84)
const VINE: Array[Color] = [Color(0.12, 0.28, 0.14), Color(0.22, 0.42, 0.17), Color(0.38, 0.57, 0.22), Color(0.60, 0.72, 0.32)]
const VINE_TURN: Array[Color] = [Color(0.38, 0.16, 0.12), Color(0.62, 0.24, 0.13), Color(0.84, 0.44, 0.16), Color(0.94, 0.70, 0.28)]
const GRAPE := Color(0.38, 0.17, 0.42)


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [HONEY, Color(0.95, 0.90, 0.78), Color(0.90, 0.66, 0.48), Color(0.94, 0.84, 0.66), Color(0.86, 0.74, 0.60)]
	trims = [Color(0.20, 0.42, 0.68), Color(0.24, 0.50, 0.62), Color(0.18, 0.36, 0.58), Color(0.46, 0.24, 0.36)]
	roofs = [Color(0.76, 0.42, 0.26), Color(0.70, 0.36, 0.24), Color(0.80, 0.48, 0.30), Color(0.66, 0.38, 0.28)]
	hall_wall = Color(0.93, 0.76, 0.52)
	hall_roof = Color(0.74, 0.40, 0.26)
	path_tone = Color(0.87, 0.75, 0.55)
	turf_tone = Color(0.60, 0.62, 0.30)
	haze = Color(0.86, 0.87, 0.76)


func bands() -> void:
	s.horizon = int(s.h * 0.43)
	s.ground = int(s.h * 0.68)
	s.road_h = maxi(14, int(s.h * 0.09))
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.landmark = "market"
	s.landmark_x = int(s.cols * (0.46 if wide else 0.66))
	s.signs.append(Vector2i(s.landmark_x - 16, s.landmark_x + 16))           # ROVETS
	var square: Array[Vector2i] = [Vector2i(s.landmark_x - (68 if wide else 46), s.landmark_x + (134 if wide else 46))]
	street(8, int(s.cols * 0.76) if wide else 4, s.cols * 0.14, square)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if near and r < 0.38:
		return {"w": 32, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	var tall := r < 0.62
	return {"w": 30 + int(s.roll(k, 742) * 11.0), "h": 29 if tall else 18, "kind": RegionScene.Build.TOWNHOUSE if tall else RegionScene.Build.COTTAGE, "storeys": 2 if tall else 1}


func gap(k: int, near: bool) -> int:
	return 5 if near else 13 + int(s.roll(k, 743) * 15.0)


func _leafage() -> Array[Color]:
	if season == "winter":
		return TWIG
	return VINE_TURN if season == "autumn" else VINE


# --- the vineyards ----------------------------------------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var g := s.ground
	var deep := g - hz
	var snow := season == "winter"
	var steppe := Color(0.84, 0.77, 0.48) if season != "spring" else Color(0.66, 0.74, 0.42)
	# The steppe, bare to the edge of the sky, silos far off on it.
	box(0, hz, s.cols, 9, steppe.lerp(haze, 0.35) if not snow else SNOW)
	for x in s.cols:
		if grain(x, 5) < 0.4:
			box(x, hz + 2 + int(grain(x, 6) * 6.0), 3, 1, steppe.darkened(0.08) if not snow else SNOW_SHADE)
	# The Kesla, which passes Rovets on its way down from Merova; the canal is cut from it.
	for x in range(0, s.landmark_x + 150):
		var y := hz + 4 + int(1.5 * sin(x * 0.016))
		box(x, y, 1, 2, Color(0.62, 0.80, 0.88).lerp(haze, 0.30))
		if grain(x, 9) < 0.3:
			dot(x, y, Color(0.86, 0.93, 0.95))
	forest(hz + 9, 3, leaves(true), 0.5, 6)
	for k in 5:
		cylinder(int(s.cols * 0.90) + k * 8, hz - 12, 7, 15, Color(0.86, 0.86, 0.82).lerp(haze, 0.3))
	# Rows of vines in true perspective: each closes on the vanishing point.
	var tones := _leafage()
	var soil := Color(0.76, 0.58, 0.40) if not snow else SNOW
	var vanish := s.landmark_x + 150
	for y in range(hz + 9, g):
		var v := float(y - hz) / deep
		var pitch := 15.0 * v
		var bed := soil.lerp(haze, 0.42 * (1.0 - v))
		box(0, y, s.cols, 1, bed)
		var k := int(floorf(-vanish / pitch)) - 1
		var bush := maxi(1, int(pitch * 0.56))
		while true:
			var x := vanish + int(k * pitch)
			if x > s.cols:
				break
			var n := grain(k + 300, y)
			var c := tones[2] if n > 0.45 else (tones[1] if n > 0.15 else tones[3])
			c = c.lerp(haze, 0.40 * (1.0 - v))
			box(x, y, bush, 1, c)
			if bush > 3:
				box(x, y, bush / 3, 1, c.lightened(0.22))
				box(x + bush - 1, y, 1, 1, c.darkened(0.30))
				dot(x + bush, y, bed.darkened(0.22))
			k += 1
	# The canal: a bright ribbon with a lane beside it.
	for y in range(hz + 7, g):
		var v := float(y - hz) / deep
		var x := vanish - int(v * 38.0)
		var w := maxi(1, int(v * 24.0))
		box(x - w / 4 - 1, y, w + w / 2 + 2, 1, Color(0.90, 0.85, 0.74).lerp(haze, 0.3 * (1.0 - v)))
		box(x, y, w, 1, Color(0.50, 0.75, 0.84).lerp(SEA, 0.40 * v))
		if grain(y, 8) < 0.4:
			box(x + w / 4, y, w / 3, 1, Color(0.80, 0.91, 0.94))


func backdrop() -> void:
	var g := s.ground
	var x := 4
	while x < s.cols:
		if absi(x - s.landmark_x - 16) > 88:
			var r := 7 + int(s.roll(x, 765) * 5.0)
			tree(x, g - 2, r, 5, BLOSSOM if season == "spring" and s.roll(x, 766) < 0.6 else leaves(), x % 3)
			if season in ["summer", "autumn"] and s.roll(x, 766) < 0.45:
				for k in 7:                                       # apricots
					dot(x - r / 2 + int(s.roll(x, k, 1010) * r), g - 7 - r + int(s.roll(x, k, 1011) * r), Color(0.97, 0.62, 0.20))
		x += 14 + int(s.roll(x, 767) * 12.0)


# --- the covered market -----------------------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var half := 60 if s.cols >= 420 else 40
	var open := s.trouble < 0.75
	var stone := Color(0.95, 0.88, 0.72)
	# Glass barrel over the hall, then the taller crossing with its lantern.
	for y in 17:
		var u := (y + 1) / 17.0
		var w := int(half * (0.80 + 0.20 * sqrt(1.0 - (1.0 - u) * (1.0 - u))))
		box(cx - w, g - 54 + y, w * 2, 1, PANE.lightened(0.22 * (1.0 - u)).darkened(0.10 * u))
		if open:
			glow(cx - w, g - 54 + y, w * 2, 1, RegionBake.LIT.darkened(0.42 - 0.18 * u))
		dot(cx - w, g - 54 + y, IRONWORK)
		dot(cx + w - 1, g - 54 + y, IRONWORK)
	for x in range(cx - half + 4, cx + half, 7):
		box(x, g - 53, 1, 16, IRONWORK)
	box(cx - half + 10, g - 55, half * 2 - 20, 1, IRONWORK.lightened(0.3) if season != "winter" else SNOW)
	box(cx - half, g - 46, half * 2, 1, IRONWORK)
	box(cx - half - 1, g - 38, half * 2 + 2, 3, IRONWORK.lightened(0.12))
	box(cx - half, g - 35, half * 2, 35, stone)
	for side: int in [-1, 1]:
		for k in (half - 20) / 13:
			var ax := cx + side * (20 + k * 13) - (0 if side > 0 else 10)
			_bay(ax, g, open, stone)
	# The gate-house in the middle: an iron arch full of glass over the doors.
	box(cx - 18, g - 48, 36, 48, stone.lightened(0.15))
	box(cx + 14, g - 48, 4, 48, stone.darkened(0.16))
	for y in 15:
		var w := int(13.0 * sqrt(1.0 - pow(1.0 - (y + 1) / 15.0, 2.0)))
		box(cx - w, g - 44 + y, w * 2, 1, PANE)
		if open:
			glow(cx - w, g - 44 + y, w * 2, 1, RegionBake.LIT.darkened(0.10))
	for k in 5:
		var a := PI * (k + 1) / 6.0
		for r in 14:
			dot(cx + int(cos(a) * r), g - 30 - int(sin(a) * r), IRONWORK)
	box(cx - 14, g - 29, 28, 2, IRONWORK)
	box(cx - 11, g - 17, 22, 17, IRONWORK.darkened(0.25))
	for dx: int in [cx - 10, cx + 1]:
		box(dx, g - 16, 9, 16, Color(0.30, 0.22, 0.18))
		glow(dx, g - 16, 9, 9, RegionBake.LIT.darkened(0.15))
	var sign := "ROVETS"
	box(cx - 14, g - 27, 28, 8, Color(0.52, 0.20, 0.24))
	RegionDetails.text(img, cx - RegionDetails.text_width(sign) / 2, g - 25, sign, ink(Color(0.98, 0.86, 0.52)), 1.0)
	pediment(cx, g - 48, 38, 8, stone)
	cylinder(cx - 7, g - 66, 15, 11, PANE)
	for x in range(cx - 7, cx + 9, 4):
		box(x, g - 66, 1, 11, IRONWORK)
	if open:
		glow(cx - 6, g - 65, 13, 9, RegionBake.LIT.darkened(0.2))
	dome(cx, g - 66, 9, IRONWORK.lightened(0.18), 0.8)
	box(cx, g - 78, 1, 5, RegionBake.GOLD)
	if s.cols >= 420:
		_cooperative(cx + 84, g)


func _bay(x: int, g: int, open: bool, stone: Color) -> void:
	box(x, g - 31, 10, 10, PANE.darkened(0.10))
	box(x + 1, g - 32, 8, 1, PANE.darkened(0.10))
	box(x, g - 31, 5, 4, PANE.lightened(0.25))
	if open:
		glow(x, g - 31, 10, 10, RegionBake.LIT.darkened(0.12))
	for gx: int in [x + 3, x + 6]:
		box(gx, g - 32, 1, 11, IRONWORK)
	box(x - 2, g - 33, 1, 33, stone.darkened(0.14))
	if not open:
		box(x, g - 17, 10, 17, Color(0.50, 0.38, 0.25))
		return
	# A stall in every bay, its awning, what is in season on it.
	var cloth: Color = [Color(0.80, 0.26, 0.20), Color(0.22, 0.46, 0.66), Color(0.24, 0.50, 0.34)][(x / 13) % 3]
	box(x, g - 14, 10, 8, Color(0.36, 0.27, 0.22))
	glow(x, g - 14, 10, 6, RegionBake.LIT.darkened(0.25))
	for i in 5:
		box(x - 1 + i * 2, g - 18, 1, 5, cloth)
		box(x + i * 2, g - 18, 2, 5, FRAME if i % 2 else cloth)
	box(x - 1, g - 7, 12, 7, Color(0.60, 0.42, 0.27))
	for i in 5:
		box(x + i * 2, g - 9, 2, 2, [Color(0.86, 0.24, 0.17), Color(0.95, 0.68, 0.20), GRAPE.lightened(0.15), Color(0.46, 0.64, 0.26)][int(s.roll(x, i, 1012) * 4.0)])


## The wine co-operative: its tank on legs, VIN on it, and the way down to the cellar
## at `x - 16`, where the life layer rolls its barrel out.
func _cooperative(x: int, g: int) -> void:
	for leg: int in [x - 4, x + 11]:
		box(leg, g - 52, 2, 52, STEEL.darkened(0.2))
	for i in 34:
		dot(x - 3 + i * 14 / 34, g - 50 + i, STEEL)
		dot(x + 11 - i * 14 / 34, g - 50 + i, STEEL.darkened(0.2))
	cylinder(x - 8, g - 70, 25, 18, Color(0.62, 0.26, 0.30))
	box(x - 9, g - 53, 27, 2, STEEL.darkened(0.3))
	for i in 7:
		box(x - 9 + i * 2, g - 71 - i, 27 - i * 4, 1, Color(0.52, 0.56, 0.58).lightened(0.05 * i) if season != "winter" else SNOW)
	RegionDetails.text(img, x - 3, g - 64, "VIN", ink(Color(0.98, 0.90, 0.70)), 1.0)
	# The cellar: a vaulted mouth in a grassed bank.
	for dx in range(-26, 19):
		var up := int(19.0 * sqrt(maxf(0.0, 1.0 - pow((dx + 4) / 23.0, 2.0))))
		box(x - 8 + dx, g - up, 1, up, turf_tone.darkened(0.08 + 0.10 * grain(dx + 90, 3)) if season != "winter" else SNOW)
	box(x - 24, g - 15, 19, 15, Color(0.84, 0.76, 0.62))
	box(x - 22, g - 17, 15, 2, Color(0.84, 0.76, 0.62))
	box(x - 21, g - 12, 13, 12, Color(0.18, 0.13, 0.12))
	box(x - 19, g - 14, 9, 2, Color(0.18, 0.13, 0.12))
	glow(x - 20, g - 9, 11, 9, RegionBake.LIT.darkened(0.55))
	for k in 6:
		var bx := x - 3 + (k % 3) * 7 + k / 3 * 3
		var by := g - 6 - k / 3 * 6
		if k == 5:
			break
		box(bx, by, 6, 6, Color(0.62, 0.40, 0.24))
		box(bx + 1, by - 0, 4, 6, Color(0.74, 0.50, 0.30))
		box(bx, by + 2, 6, 1, TYRE)
		dot(bx + 3, by + 4, TYRE)


## Every other house has a pergola on its flank with a vine over it.
func _yard(b: Dictionary) -> void:
	super(b)
	var x := int(b["x"]) + int(b["w"])
	if int(b["kind"]) != RegionScene.Build.TOWNHOUSE or s.roll(x, 1013) > 0.6:
		return
	var g := s.ground
	for px: int in [x + 1, x + 9]:
		box(px, g - 14, 1, 14, Color(0.52, 0.38, 0.26))
	box(x, g - 15, 12, 1, Color(0.52, 0.38, 0.26))
	var tones := _leafage()
	for i in 34:
		box(x - 1 + int(s.roll(x, i, 1014) * 12.0), g - 19 + int(s.roll(x, i, 1015) * 6.0), 2, 1, tones[i % 4])


# --- the near row -----------------------------------------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var soil := Color(0.78, 0.60, 0.42) if not snow else SNOW
	RegionBake.gradient(img, 0, top, s.cols, s.h, ink(soil.lightened(0.08)), ink(soil.darkened(0.20)), 5)
	for i in s.cols:
		dot(int(grain(i, 141) * s.cols), top + 2 + int(grain(i, 142) * (s.h - top - 3)), soil.darkened(0.16) if i % 2 else soil.lightened(0.2))
	for x in s.cols:
		if grain(x, 143) < 0.5:
			var h := 1 + int(grain(x, 144) * 3.0)
			box(x, top + 2 - h, 1, h, (turf_tone if not snow else SNOW_SHADE).darkened(0.12 * grain(x, 145)))
	var deep := s.h - top
	_row(top + deep * 2 / 5, deep / 4, 22, 1)
	_row(s.h - 3, deep * 3 / 5, 38, 2)
	if snow:
		return
	for i in int(s.cols / 190) + 1:                          # crates left at the end of a morning
		var x := int((i + 0.3 + 0.4 * s.roll(i, 1061)) * 190.0)
		for k in 2:
			var y := s.h - 4 - k * 7
			box(x + k * 2, y - 7, 15, 7, Color(0.88, 0.72, 0.48))
			box(x + k * 2, y - 5, 15, 1, Color(0.46, 0.32, 0.21))
			box(x + k * 2, y - 2, 15, 1, Color(0.46, 0.32, 0.21))
		for k in 7 if season in ["summer", "autumn"] else 0:
			box(x + 3 + k * 2, s.h - 20 + (k % 2), 2, 2, GRAPE.lightened(0.22 * (k % 2)))


## One row of vines on its wires, each plant to itself: stock, leaf and, from
## midsummer, the fruit hanging under it.
func _row(foot: int, high: int, pace: int, seed: int) -> void:
	var post := Color(0.66, 0.54, 0.40)
	shade(0, foot, s.cols, 1 + seed, Color(0.34, 0.24, 0.20), 0.35)
	for wire: int in [high, high * 3 / 5]:
		box(0, foot - wire, s.cols, 1, STEEL.lightened(0.15))
	for x in range(pace / 3, s.cols, pace * 2):
		box(x, foot - high - 4, seed, high + 5, post)
		box(x, foot - high - 5, seed, 1, post.lightened(0.4) if season != "winter" else SNOW)
	var i := 0
	for x in range(pace * 5 / 6, s.cols, pace):
		i += 1
		if s.roll(i, seed, 1070) < s.wear * 0.35:           # a vine that died and was not replaced
			for k in high * 3 / 5:
				box(x + int(roundf(1.4 * sin(k * 0.7 + i))), foot - k, 1 + seed, 1, BARK.lightened(0.06 + 0.10 * (k % 2)))
			for k in pace / 5:                              # two dry canes still on the wire
				box(x - k, foot - high * 3 / 5 - k / 3, 1, seed, TWIG[1])
				box(x + 1 + k, foot - high * 3 / 5 - k / 4, 1, seed, TWIG[1])
			continue
		_vine(x, foot, high, pace, i, seed)


func _vine(x: int, foot: int, high: int, pace: int, i: int, seed: int) -> void:
	var tones := _leafage()
	for k in high * 2 / 3:                                       # a twisted stock
		box(x + int(roundf(sin(k * 0.6 + i))), foot - k, 1 + seed, 1, BARK.lightened(0.12 * (k % 2)))
	var arm := foot - high * 3 / 5
	if season == "winter":                                       # pruned to two canes
		for k in pace * 2 / 5:
			box(x - k, arm - k / 5, 1, seed, TWIG[0])
			box(x + 1 + k, arm - k / 5, 1, seed, TWIG[0])
		return
	var size := 2 + seed
	var leaves_n := (26 if season != "spring" else 13) * seed
	for k in leaves_n:                                            # dark first, the lit ones over them
		var u := s.roll(i, k, seed + 1020) * 2.0 - 1.0
		var v := s.roll(i, k, seed + 1030)
		var lx := x + int(u * pace * 0.40 * (1.0 - 0.45 * v))
		var ly := foot - high - 1 + int(v * high * 0.55)
		var rank := clampi(int(4.0 * k / leaves_n - v * 1.2 + 0.6), 0, 3)
		box(lx - size / 2, ly, size, size - 1, tones[rank])
		box(lx - size / 2 + 1, ly - 1, maxi(1, size - 2), size + 1, tones[rank])
		if rank > 1:
			dot(lx - size / 2 + 1, ly - 1, tones[3].lightened(0.15))
	if season == "spring":
		return
	for k in 2 + i % 2:
		var ripe := season == "autumn" or s.roll(i, k, 1060) < 0.6
		_bunch(x + int((k - 1.0 + 0.3 * s.roll(i, k, 1041)) * pace * 0.26) - seed, foot - high / 2 + int(s.roll(i, k, 1051) * high * 0.12), seed,
			GRAPE if ripe else Color(0.66, 0.74, 0.34))


## Grapes, five rows of them narrowing to one; a single row on the far vines.
func _bunch(x: int, y: int, size: int, c: Color) -> void:
	if size == 1:
		box(x, y, 2, 2, c)
		dot(x, y + 2, c.darkened(0.2))
		return
	for row in 5:
		var n: int = [3, 4, 3, 2, 1][row]
		for k in n:
			var gx := x + 4 - n + k * 2
			box(gx, y + row * 2, 2, 2, c.darkened(0.10 * ((row + k) % 3)))
			dot(gx, y + row * 2, c.lightened(0.34))
