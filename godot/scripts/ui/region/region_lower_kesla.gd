class_name RegionLowerKesla
extends RegionTown

## The Lower Kesla (`lore/geography.json`: Brodets, a market town at a road
## bridge on a wet plain of levees; the municipal pumping station; the railway to
## Tavri on its embankment; villages on slight rises; floods in spring).
##
##   behind   water meadows, more water than meadow in spring, willows, a village
##            on its rise, the railway bank along the horizon
##   subject  the pumping station: tall arched windows in red brick, its pipes
##            emptying into the drain
##   street   low plastered houses on raised footings
##   front    the drain: reeds, lilies, a punt tied up, a heron that has seen it all

const BRICK := Color(0.72, 0.36, 0.27)
const STILL := Color(0.52, 0.72, 0.80)
const DRAIN := Color(0.16, 0.34, 0.34)
const MEADOW := Color(0.47, 0.64, 0.30)
const PIPE := Color(0.28, 0.46, 0.44)


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [Color(0.93, 0.90, 0.82), Color(0.90, 0.80, 0.56), Color(0.76, 0.84, 0.78), Color(0.90, 0.72, 0.60), Color(0.94, 0.92, 0.88)]
	trims = [Color(0.22, 0.46, 0.34), Color(0.20, 0.40, 0.56), Color(0.52, 0.30, 0.20), Color(0.34, 0.42, 0.30)]
	roofs = [Color(0.66, 0.33, 0.24), Color(0.50, 0.42, 0.34), Color(0.60, 0.36, 0.26), Color(0.46, 0.50, 0.50)]
	hall_wall = Color(0.92, 0.84, 0.62)
	hall_roof = Color(0.62, 0.32, 0.24)
	path_tone = Color(0.76, 0.69, 0.54)
	turf_tone = Color(0.44, 0.60, 0.27)
	haze = Color(0.76, 0.86, 0.86)


func bands() -> void:
	s.horizon = int(s.h * 0.45)
	s.ground = int(s.h * 0.68)
	s.road_h = maxi(14, int(s.h * 0.09))
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.water_top = s.front + 8
	s.landmark = "pumps"
	s.landmark_x = int(s.cols * (0.36 if wide else 0.68))
	var yard: Array[Vector2i] = [Vector2i(s.landmark_x - (66 if wide else 44), s.landmark_x + (88 if wide else 52))]
	street(8, int(s.cols * 0.66) if wide else 6, s.cols * 0.16, yard)
	s.chimneys.append({"x": s.landmark_x + 54, "y": s.ground - 88, "kind": "stack"})


func lot(k: int, r: float, near: bool) -> Dictionary:
	var w := 30 + int(s.roll(k, 742) * 9.0)
	if near and r < 0.46:
		return {"w": w, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	if near or r < 0.22:
		return {"w": w, "h": 29, "kind": RegionScene.Build.TOWNHOUSE, "storeys": 2}
	return {"w": w, "h": 18, "kind": RegionScene.Build.COTTAGE, "storeys": 1}


# --- the wet plain ---------------------------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var g := s.ground
	var deep := g - hz
	var snow := season == "winter"
	var flood := 0.78 if season == "spring" else (0.52 if snow else (0.34 if season == "autumn" else 0.24))
	var grass := MEADOW if season != "autumn" else Color(0.64, 0.60, 0.32)
	var water := STILL if not snow else Color(0.78, 0.86, 0.92)
	for y in range(hz, g):
		var v := float(y - hz) / deep
		for x in range(0, s.cols, 2):
			# The levels: strips of water lying between strips of grass, long and thin.
			var z := 1.0 / (v + 0.09)
			var wx := (x - _vx) * z * 0.10
			var n := sin(wx * 0.42 + z * 1.9) + 0.7 * sin(wx * 0.19 - z * 3.1 + 1.0) + 0.4 * sin(z * 6.0)
			var wet := n * 0.5 + 0.5 < flood
			var c := water if wet else (grass if not snow else SNOW)
			if wet:
				c = c.lerp(SEA, 0.42 * v)
				if grain(x, y) < 0.06:
					c = c.lightened(0.35)
			elif grain(x, y) < 0.35:
				c = c.darkened(0.10) if x % 4 else c.lightened(0.10)
			box(x, y, 2, 1, _haze(c, y))
	# The railway's bank, dead straight, with its culverts.
	var bank := Color(0.42, 0.54, 0.34).lerp(haze, 0.36) if not snow else SNOW_SHADE
	box(0, hz - 1, s.cols, 5, bank)
	box(0, hz - 1, s.cols, 1, Color(0.62, 0.56, 0.50).lerp(haze, 0.3))
	for x in range(20, s.cols, 96):
		box(x, hz + 1, 5, 3, bank.darkened(0.35))
	for x in range(8, s.cols, 34):
		box(x, hz - 9, 1, 8, bank.darkened(0.2))
	for x in s.cols:                                    # and the wire between its poles
		dot(x, hz - 9 + int(2.4 * sin(PI * posmod(x - 8, 34) / 34.0)), bank.lerp(haze, 0.45))
	far_done()
	# A village keeping its feet dry.
	var vx := int(s.cols * 0.76)
	for x in range(-52, 53):
		var up := int(9.0 * (1.0 - x * x / 2809.0))
		box(vx + x, hz + 9 - up, 1, up + 2, _haze(grass if not snow else SNOW, hz + 12))
	for k in 8:
		var hx := vx - 40 + k * 10
		var y := hz + 2 + absi(k - 4)
		box(hx, y - 5, 7, 5, Color(0.93, 0.90, 0.82).lerp(haze, 0.2))
		for i in 3:
			box(hx - 1 + i, y - 6 - i, 9 - i * 2, 1, Color(0.66, 0.36, 0.28).lerp(haze, 0.25))
		glow(hx + 2, y - 3, 2, 2, RegionBake.LIT.darkened(0.2))
	box(vx + 4, hz - 16, 5, 16, FRAME.lerp(haze, 0.2))
	for i in 9:
		box(vx + 4 + i / 4, hz - 17 - i, 5 - i / 4 * 2, 1, Color(0.42, 0.54, 0.56).lerp(haze, 0.2))
	# Pollard willows down the droves.
	for row: Array in [[0.24, 4, 30], [0.44, 7, 46]]:
		var y := hz + int(deep * float(row[0]))
		var r: int = row[1]
		var x := int(s.roll(r, 930) * 30.0)
		while x < s.cols:
			if s.roll(x, r, 931) < 0.7:
				_willow(x, y, r)
			x += int(row[2]) / 2 + int(s.roll(x, r, 932) * int(row[2]))


func _willow(x: int, base: int, r: int) -> void:
	shade(x - r, base, r * 2 + 3, 1, Color(0.18, 0.30, 0.24), 0.35)
	box(x - r / 4, base - r, maxi(2, r / 2), r, BARK.lightened(0.1))
	var tones := leaves(true)
	if season in ["spring", "summer"]:
		tones = [Color(0.34, 0.48, 0.33), Color(0.46, 0.60, 0.38), Color(0.58, 0.71, 0.44), Color(0.72, 0.81, 0.52)]
	tree(x, base, r, r - 1, tones, x % 3)


func backdrop() -> void:
	var g := s.ground
	var tones := leaves()
	for x in s.cols:                                 # the levee the street is built on
		box(x, g - 6 - int(1.5 * sin(x * 0.03)), 1, 8, turf_tone.darkened(0.14 + 0.10 * grain(x, 3)) if season != "winter" else SNOW_SHADE)
	var x := 10
	while x < s.cols - 8:
		if absi(x - s.landmark_x - 8) > 74:
			tree(x, g - 4, 7 + int(s.roll(x, 765) * 6.0), 5, tones, x % 3)
		x += 16 + int(s.roll(x, 767) * 16.0)


# --- the pumping station ------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var half := 56 if s.cols >= 420 else 38
	var live := s.works_running
	var stone := Color(0.94, 0.88, 0.76)
	shaft(cx + half - 2, g - 88, g - 40, 3.0, 4.6, BRICK)
	box(cx + half - 6, g - 88, 9, 2, stone)
	# The hall: brick piers, arched windows two floors high, a stepped gable.
	box(cx - half, g - 46, half * 2, 46, BRICK)
	box(cx + half - 6, g - 46, 6, 46, BRICK.darkened(0.22))
	for y in range(g - 44, g - 6, 3):
		shade(cx - half, y, half * 2 - 1, 1, BRICK.darkened(0.38), 0.26)
	box(cx - half - 1, g - 7, half * 2 + 2, 7, stone.darkened(0.12))
	box(cx - half - 2, g - 48, half * 2 + 4, 3, stone)
	box(cx - half - 2, g - 45, half * 2 + 4, 1, BRICK.darkened(0.45))
	roof(cx - half, g - 48, half * 2, 9, 10, Color(0.40, 0.53, 0.50), 4)
	for side: int in [-1, 1]:
		for k in (half - 16) / 14:
			var wx := cx + side * (20 + k * 14) - (0 if side > 0 else 8)
			_arch(wx, g - 38, 8, 28, live and s.roll(wx, 772) < 0.85, stone)
			box(wx + 9 if side > 0 else wx - 4, g - 44, 3, 37, BRICK.lightened(0.10))
	# The middle bay carries the arms of the town and its date.
	box(cx - 15, g - 60, 30, 60, BRICK.lightened(0.06))
	for i in 4:
		box(cx - 12 + i * 3, g - 63 - i * 3, 24 - i * 6, 3, BRICK.lightened(0.06))
		box(cx - 13 + i * 3, g - 64 - i * 3, 4, 1, stone)
		box(cx + 9 - i * 3, g - 64 - i * 3, 4, 1, stone)
	box(cx - 16, g - 61, 3, 1, stone)
	box(cx + 13, g - 61, 3, 1, stone)
	for dy in range(-5, 6):
		var w := int(sqrt(25.0 - dy * dy))
		box(cx - w, g - 62 + dy, w * 2 + 1, 1, stone)
	for k in 3:
		box(cx - 3 + (k % 2), g - 64 + k * 2, 6, 1, Color(0.22, 0.48, 0.62))
	_arch(cx - 6, g - 50, 12, 26, live, stone)
	box(cx - 5, g - 17, 10, 17, stone)
	box(cx - 4, g - 16, 8, 16, Color(0.20, 0.36, 0.34))
	box(cx, g - 16, 1, 16, Color(0.12, 0.22, 0.22))
	glow(cx - 4, g - 16, 8, 4, RegionBake.LIT.darkened(0.1))
	if s.cols < 420:
		return
	# The rising mains leave the hall, cross the yard and go under the road.
	for k in 3:
		var y := g - 22 + k * 8
		for i in 7:
			box(cx + half, y + i, 20 + k * 5, 1, tinted(PIPE, 1.25 - 0.10 * i))
		for i in 7:
			box(cx + half + 17 + k * 5 + i, y, 1, g - y + 4, tinted(PIPE, turned((i + 0.5) / 7.0) * 1.1))
		box(cx + half + 7, y - 1, 2, 9, PIPE.darkened(0.3))
		box(cx + half + 16 + k * 5, g - 2, 9, 2, PIPE.darkened(0.3))


func _arch(x: int, y: int, w: int, high: int, on: bool, stone: Color) -> void:
	box(x - 1, y - 1, w + 2, high + 1, stone)
	box(x + 1, y - 2, w - 2, 1, stone)
	box(x, y, w, high, GLASS)
	box(x, y, w, 2, stone)
	box(x + 1, y + 1, w - 2, 1, GLASS)
	box(x + 1, y + 2, w / 2, high / 3, GLASS_SKY)
	if on:
		glow(x, y + 2, w, high - 2, RegionBake.LIT.darkened(0.10))
	for gx in range(x + 3, x + w - 1, 4):
		box(gx, y + 1, 1, high - 1, FRAME.darkened(0.2) if not night else TYRE)
	for gy in range(y + 6, y + high, 6):
		box(x, gy, w, 1, FRAME.darkened(0.2) if not night else TYRE)


# --- the drain -------------------------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var edge := s.water_top
	var snow := season == "winter"
	mirror(edge, DRAIN if not snow else Color(0.44, 0.56, 0.62), 0.40)
	var turf := turf_tone if not snow else SNOW
	box(0, top, s.cols, edge - top, earth_tone.darkened(0.25))
	for x in s.cols:
		var lip := edge + int(1.5 * sin(x * 0.05) + sin(x * 0.17))
		box(x, top, 1, lip - top, turf.darkened(0.10))
		box(x, lip - 1, 1, 2, earth_tone.darkened(0.25))
		var h := 1 + int(grain(x, 68) * 4.0)
		box(x, top + 1 - h, 1, h, turf.lightened(0.15 * grain(x, 69)))
	if s.cols >= 420:                                  # the outfall, running while the pumps do
		var ox := s.landmark_x + 74
		box(ox - 6, top + 1, 44, edge - top + 5, Color(0.72, 0.69, 0.62))
		box(ox - 6, top, 44, 2, Color(0.88, 0.85, 0.77) if not snow else SNOW)
		for k in 3:
			box(ox + k * 12, top + 4, 8, 8, PIPE.darkened(0.2))
			box(ox + 1 + k * 12, top + 5, 6, 6, TYRE)
			if s.works_running:
				for i in 8:                              # it falls in ropes, not in rings
					var fall := s.h - edge - 9 - int(grain(i, k + 80) * 6.0)
					box(ox + k * 12 + i, top + 9 + (1 if i in [0, 7] else 0), 1, fall, [FRAME, STILL.lightened(0.45), STILL.lightened(0.15)][int(grain(i + k * 9, 81) * 3.0) % 3])
		if s.works_running:
			for i in 60:
				dot(ox - 8 + int(s.roll(i, 940) * 56.0), s.h - 14 + int(s.roll(i, 941) * 12.0), FRAME)
	# Lily pads, and flowers on them in summer.
	for i in int(s.cols / 9):
		var x := int(s.roll(i, 942) * s.cols)
		var y := edge + 6 + int(s.roll(i, 943) * (s.h - edge - 8))
		if sin(x * 0.026) < 0.1 or snow or absi(x - s.landmark_x - 90) < 44:
			continue
		var w := 4 + (y - edge) / 5
		box(x, y, w, 1, Color(0.42, 0.60, 0.30))
		box(x + 1, y + 1, w - 1, 1, Color(0.26, 0.44, 0.26))
		if season == "summer" and i % 3 == 0:
			box(x + w / 2, y - 2, 3, 2, Color(0.98, 0.93, 0.90))
			dot(x + w / 2 + 1, y - 2, Color(0.96, 0.80, 0.30))
	var i := 0
	var x := -12
	while x < s.cols:
		var w := 26 + int(s.roll(i, 944) * 34.0)
		if absi(x + w / 2 - s.landmark_x - 90) > 60:
			reeds(x, x + w, s.h + 2, 22 + int(s.roll(i, 945) * 9.0), i)
		x += w + 26 + int(s.roll(i, 946) * 70.0)
		i += 1
	var px := int(s.cols * 0.60)                         # the punt
	box(px, edge + 11, 46, 3, Color(0.40, 0.30, 0.22))
	box(px + 1, edge + 10, 44, 1, Color(0.66, 0.52, 0.36) if not snow else SNOW)
	box(px + 3, edge + 14, 40, 1, DRAIN.darkened(0.4))
	box(px + 12, edge + 8, 5, 2, Color(0.66, 0.52, 0.36))
	box(px + 42, edge - 6, 1, 20, Color(0.58, 0.46, 0.32))
	_heron(int(s.cols * 0.84), edge + 12)


func _heron(x: int, foot: int) -> void:
	var grey := Color(0.66, 0.72, 0.78)
	box(x, foot - 8, 1, 9, Color(0.70, 0.60, 0.40))
	box(x + 2, foot - 8, 1, 9, Color(0.70, 0.60, 0.40))
	box(x - 3, foot - 12, 8, 4, grey)
	box(x - 5, foot - 10, 4, 2, grey.darkened(0.35))
	for i in 7:
		box(x + 4 + (1 if i > 2 else 0), foot - 13 - i, 1, 1, FRAME)
	box(x + 4, foot - 21, 3, 2, FRAME)
	box(x + 3, foot - 21, 2, 1, TYRE)
	box(x + 7, foot - 20, 4, 1, Color(0.92, 0.70, 0.26))
