class_name RegionVetrenka
extends RegionTown

## Vetrenka, a strip of coast with a small port behind the ceasefire line
## (`lore/geography.json`). Fishing town first, disputed territory second.
##
##   behind   an inlet of the sea, sand spits with pines on them, and across it the
##            forest the map shows over most of the region, open water only
##            past the light
##   subject  the lighthouse on its rocks, half in the water
##   street   gabled boat-houses in every colour of leftover boat paint; at the
##            far end the blocks and barrier where the road is cut
##   front    the shingle, boats drawn up on it, two jetties, clear green water
##
## A town the state has lost has its lamp out and scorched, its windows boarded
## and one hull left on the beach.

const SAND := Color(0.91, 0.82, 0.62)
const SHALLOW := Color(0.36, 0.68, 0.68)
const DEEP := Color(0.13, 0.42, 0.56)
const PLANK := Color(0.60, 0.47, 0.34)
const ROCK := Color(0.55, 0.53, 0.52)
## Where the two jetties run out, across the width; the boats work between them.
const JETTIES := [0.30, 0.80]


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [Color(0.74, 0.26, 0.20), Color(0.93, 0.92, 0.88), Color(0.24, 0.48, 0.62), Color(0.93, 0.74, 0.36), Color(0.44, 0.66, 0.58)]
	trims = [FRAME, Color(0.90, 0.88, 0.80), Color(0.20, 0.32, 0.42), Color(0.60, 0.22, 0.18)]
	roofs = [Color(0.40, 0.42, 0.47), Color(0.56, 0.28, 0.22), Color(0.46, 0.44, 0.42), Color(0.34, 0.40, 0.44)]
	hall_wall = Color(0.93, 0.93, 0.90)
	hall_roof = Color(0.28, 0.46, 0.60)
	path_tone = Color(0.86, 0.79, 0.64)
	turf_tone = Color(0.58, 0.64, 0.34)
	haze = Color(0.76, 0.87, 0.88)


func bands() -> void:
	s.horizon = int(s.h * 0.43)
	s.ground = int(s.h * 0.67)
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.road_h = maxi(14, int(s.h * 0.09))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.water_top = s.front + maxi(8, int(s.h * 0.055))
	s.landmark = "lighthouse"
	s.landmark_x = int(s.cols * (0.66 if wide else 0.74))
	var clear: Array[Vector2i] = [Vector2i(s.landmark_x - (46 if wide else 26), s.landmark_x + (46 if wide else 26))]
	if s.cols >= 600:
		clear.append(Vector2i(s.cols - 74, s.cols))
	street(6, int(s.cols * 0.20) if wide else 6, s.cols * 0.16, clear)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if near and r < 0.34:
		return {"w": 30 + int(s.roll(k, 742) * 8.0), "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	var tall := s.roll(k, 744) < 0.42
	return {"w": 22 + int(s.roll(k, 742) * 5.0) * 2, "h": 28 if tall else 17, "kind": RegionScene.Build.TOWNHOUSE if tall else RegionScene.Build.COTTAGE,
		"storeys": 2 if tall else 1, "roof": "gable"}


func gap(k: int, near: bool) -> int:
	return 5 if near else 7 + int(s.roll(k, 743) * 13.0)


# --- the coast -----------------------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var g := s.ground
	sea(hz, g, Color(0.52, 0.76, 0.82), SHALLOW)
	_far_shore(0.0, 0.50, hz)
	_far_shore(0.88, 1.0, hz)
	_spit(0.0, 0.34, hz + 5, 5, 0.42)
	_spit(0.80, 1.0, hz + 3, 4, 0.50)
	if s.trouble < 0.6:
		for k in 3:                                     # a few sails, far out
			var x := int(s.cols * (0.42 + 0.13 * k + 0.05 * s.roll(k, 890)))
			for i in 7:
				box(x, hz - 4 + i - k, 1 + i / 2, 1, FRAME.lerp(haze, 0.25))
				dot(x - 1 - i / 3, hz - 4 + i - k, FRAME.lerp(haze, 0.45))
			box(x - 3, hz + 3 - k, 8, 1, Color(0.42, 0.30, 0.26).lerp(haze, 0.3))
	_spit(0.10, 0.52, hz + 20, 9, 0.12)


## The wooded shore across the inlet, from `a` to `z` of the width: low ground
## and the forest standing thick on it, pale with distance.
func _far_shore(a: float, z: float, hz: int) -> void:
	var x0 := int(s.cols * a)
	var x1 := int(s.cols * z)
	var tones: Array[Color] = []
	for c in leaves():
		tones.append(c.lerp(haze, 0.50))
	for x in range(x0, x1):
		var u := float(x - x0) / maxi(1, x1 - x0)
		var ends := minf(1.0, minf(u if a > 0.0 else 1.0, 1.0 - u if z < 1.0 else 1.0) * 5.0)
		var up := int(ends * (5.0 + 2.0 * sin(x * 0.021) + 1.5 * sin(x * 0.067)))
		box(x, hz - up, 1, up + 2, tones[1])
		box(x, hz + 2, 1, 1, SAND.lerp(haze, 0.4))
	var x := x0 + 3
	while x < x1 - 3:
		var u := float(x - x0) / maxi(1, x1 - x0)
		var ends := minf(1.0, minf(u if a > 0.0 else 1.0, 1.0 - u if z < 1.0 else 1.0) * 5.0)
		if ends > 0.3:
			tree(x, hz - int(ends * 4.0) + int(s.roll(x, 893) * 3.0), 4 + int(s.roll(x, 894) * 3.0), 2, tones, x % 3)
		x += 4 + int(s.roll(x, 895) * 3.0)


## A tongue of sand with trees standing on it, from `a` to `z` of the width.
func _spit(a: float, z: float, y: int, r: int, fade: float) -> void:
	var x0 := int(s.cols * a)
	var x1 := int(s.cols * z)
	var tones: Array[Color] = []
	for c in leaves():
		tones.append(c.lerp(haze, fade))
	for x in range(x0, x1):
		var u := float(x - x0) / maxi(1, x1 - x0)
		var ends := minf(1.0, minf(u if a > 0.0 else 1.0, 1.0 - u if z < 1.0 else 1.0) * 6.0)
		var up := int(ends * (r * 0.4 + 1.3 * sin(x * 0.07)))
		box(x, y - up, 1, up + 2, SAND.lerp(haze, fade))
		box(x, y + 2, 1, 1, FRAME.lerp(haze, fade))
	var x := x0 + (r if a > 0.0 else 0)
	while x < x1 - r:
		if sin(x * 0.045 + r) > -0.35:
			tree(x, y - r / 4, r + int(s.roll(x, 891) * r * 0.4), r / 2 + 1, tones, x % 3)
		x += r + int(s.roll(x, 892) * r)


## Dune grass and trees behind the houses.
func backdrop() -> void:
	var g := s.ground
	for x in s.cols:
		var up := 7 + int(3.0 * sin(x * 0.031) + 2.0 * sin(x * 0.083))
		box(x, g - up, 1, up, SAND.darkened(0.08) if season != "winter" else SNOW)
		if grain(x, 5) < 0.5:
			var h := 2 + int(grain(x, 6) * 4.0)
			box(x, g - up - h + 2, 1, h, turf_tone.darkened(0.25 * grain(x, 8)) if season != "winter" else Color(0.66, 0.60, 0.48))
	var tones := leaves()
	var x := 12
	while x < s.cols - 20:
		if absi(x - s.landmark_x) > 52:
			tree(x, g - 5, 8 + int(s.roll(x, 765) * 5.0), 11, tones, x % 3)
		x += 22 + int(s.roll(x, 767) * 34.0)


# --- the lighthouse --------------------------------------------------------------------------

## Lantern at (cx, ground - 102) and gallery at ground - 96, where the life layer
## has the beam and the keeper.
func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var band := Color(0.78, 0.24, 0.18)
	var white := FRAME
	if s.abandoned:
		band = band.lerp(Color(0.40, 0.34, 0.30), 0.45)
		white = white.lerp(Color(0.56, 0.52, 0.48), 0.5)
	rocks(cx, g + 1, 88 if s.cols >= 420 else 54, 17, ROCK, 1)
	# The keeper's house leans against the tower.
	if s.cols >= 420:
		box(cx - 36, g - 27, 26, 18, white)
		box(cx - 14, g - 27, 4, 18, white.darkened(0.16))
		roof(cx - 36, g - 27, 26, 8, 6, Color(0.56, 0.28, 0.22))
		pane(cx - 31, g - 21, 401)
		pane(cx - 21, g - 21, 402)
	for k in 4:
		var y0 := g - 94 + k * 21
		var r0 := 7.5 + k * 1.1
		shaft(cx, y0, y0 + 21, r0, r0 + 1.1, white if k % 2 == 0 else band)
	for y in [g - 80, g - 58, g - 36]:
		box(cx - 2, y, 4, 6, GLASS)
		if not s.abandoned:
			glow(cx - 2, y, 4, 6, RegionBake.LIT.darkened(0.15))
	box(cx - 4, g - 20, 8, 11, Color(0.24, 0.34, 0.42))
	# Gallery, lantern, cap.
	box(cx - 11, g - 96, 23, 2, STEEL.darkened(0.3))
	box(cx - 9, g - 94, 19, 1, STEEL.darkened(0.5))
	for x in range(cx - 11, cx + 12, 3):
		box(x, g - 100, 1, 4, STEEL)
	box(cx - 11, g - 100, 23, 1, STEEL.lightened(0.2))
	box(cx - 6, g - 108, 13, 12, Color(0.30, 0.36, 0.40))
	box(cx - 5, g - 107, 11, 10, GLASS_SKY if not s.abandoned else Color(0.12, 0.10, 0.10))
	if not s.abandoned:
		box(cx - 2, g - 105, 5, 6, Color(0.88, 0.94, 0.94))      # the lens; lit after dark
		glow(cx - 5, g - 107, 11, 10, Color(1.0, 0.88, 0.58))
	for x in [cx - 2, cx + 3]:
		box(x, g - 107, 1, 10, Color(0.30, 0.36, 0.40))
	for i in 6:
		box(cx - 8 + i, g - 109 - i, 17 - i * 2, 1, band.darkened(0.05 * i) if season != "winter" else SNOW)
	box(cx, g - 119, 1, 5, STEEL)
	if s.abandoned:                                   # what the fire left
		for i in 26:
			shade(cx - 8 + int(s.roll(i, 893) * 15.0), g - 110 + int(s.roll(i, 894) * 30.0), 2, 3, Color(0.09, 0.08, 0.08), 0.5)
	elif night:
		s.beacons.append(Vector2i(cx - 1, g - 115))


# --- where the road stops, and the beach --------------------------------------------------------

func trees() -> void:
	super()
	if s.cols < 600:
		return
	var g := s.ground
	var x := s.cols - 66
	box(x, g - 14, 15, 14, Color(0.62, 0.66, 0.56))           # the hut
	box(x + 11, g - 14, 4, 14, Color(0.50, 0.54, 0.45))
	box(x + 2, g - 11, 7, 5, GLASS)
	glow(x + 2, g - 11, 7, 5, RegionBake.LIT.darkened(0.1))
	box(x - 1, g - 16, 17, 2, Color(0.44, 0.48, 0.42) if season != "winter" else SNOW)
	for i in 3:                                              # sandbags
		for k in 4 - i:
			box(x + 18 + k * 6 + i * 3, g - 1 - i * 3, 6, 3, Color(0.76, 0.67, 0.48).darkened(0.08 * ((k + i) % 2)))
	for i in 34:                                             # the barrier, down
		box(x + 30 + i, g - 9, 1, 2, Color(0.82, 0.24, 0.20) if (i / 5) % 2 else FRAME)
	box(x + 29, g - 12, 3, 14, STEEL.darkened(0.3))
	signpost(x + 50, g + 3, 24, "STOP", Color(0.82, 0.24, 0.20), FRAME)


func front() -> void:
	var top := s.front
	var edge := s.water_top
	var snow := season == "winter"
	var sand := SNOW if snow else SAND
	RegionBake.gradient(img, 0, edge, s.cols, s.h, ink(SHALLOW.lightened(0.06)), ink(DEEP), 6)
	mirror(edge, DEEP.lerp(SHALLOW, 0.35), 0.22)
	box(0, top, s.cols, edge - top, SAND.darkened(0.26))
	for x in s.cols:                                         # shingle, wet at its foot
		var lip := edge + int(1.6 * sin(x * 0.043) + 1.2 * sin(x * 0.11 + 1.0))
		box(x, top, 1, lip - top, sand)
		box(x, lip - 2, 1, 2, SAND.darkened(0.26))
		box(x, lip, 1, 1, FRAME)
		if grain(x, 61) < 0.4:
			dot(x, lip + 2, FRAME.lerp(SHALLOW, 0.5))
		for k in 2:
			if grain(x, 62 + k) < 0.30:
				dot(x, top + 1 + int(grain(x, 64 + k) * (edge - top - 3)), sand.darkened(0.18) if k else ROCK.lightened(0.2))
		if grain(x, 66) < 0.4 and sin(x * 0.05) > -0.2:
			box(x, top - 1 - int(grain(x, 67) * 3.0), 1, 3, turf_tone.darkened(0.2) if not snow else SNOW_SHADE)
	for at: float in JETTIES:
		_jetty(int(s.cols * at), edge - 2)
	var hulls: Array[Color] = [Color(0.24, 0.50, 0.64), Color(0.80, 0.30, 0.22), FRAME, Color(0.92, 0.72, 0.30), Color(0.30, 0.56, 0.46)]
	var i := 0
	for at in [0.07, 0.17, 0.43, 0.52, 0.64, 0.92]:
		i += 1
		if s.abandoned and i != 3:
			continue
		var x := int(s.cols * at)
		var long := 20 + int(s.roll(i, 895) * 9.0)
		shade(x, edge - 1, long + 3, 2, Color(0.26, 0.22, 0.20), 0.4)
		boat(x, edge - 1 - i % 2, long, hulls[i % 5], 0)
		box(x + long / 3, edge - 8, 2, 2, PLANK)
	_nets(int(s.cols * 0.355), top + 2)                     # past the jetty, clear of the crossing


## A plank jetty running out over the water, its piles dark where they go in.
func _jetty(x: int, top: int) -> void:
	for y in range(top + 3, s.h):
		for px in [x - 1, x + 13]:
			box(px, y, 3, 1, PLANK.darkened(0.48))
	for y in range(top, s.h - 6):
		var in_shade := (y - top) % 4 == 3
		box(x - 2 - (y - top) / 6, y, 18 + (y - top) / 3, 1, PLANK.darkened(0.30) if in_shade else (PLANK.lightened(0.10) if season != "winter" else SNOW))
	for y in range(top + 2, s.h - 4, 12):
		var reach := (y - top) / 6
		for px in [x - 3 - reach, x + 15 + reach]:
			box(px, y - 5, 2, 7, PLANK.darkened(0.2))
			box(px, y - 6, 2, 1, PLANK.lightened(0.35) if season != "winter" else SNOW)


## Nets hung to dry on poles above the beach.
func _nets(x: int, foot: int) -> void:
	for k in 3:
		box(x + k * 13, foot - 14, 1, 15, PLANK.darkened(0.2))
	for i in 26:
		var sag := int(3.0 * sin(PI * (i % 13) / 13.0))
		for y in range(foot - 13 + sag, foot - 3 + sag / 2):
			if (i + y) % 2 == 0:
				dot(x + i, y, Color(0.30, 0.48, 0.44))
