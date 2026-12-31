class_name RegionMiningBasin
extends RegionTown

## The Mining Basin (`lore/geography.json`: Haldovo, a pit town under a long
## spoil ridge, five-storey miners' housing, the union hall, a short branch line).
##
##   behind   the spoil ridge, terraced and grassing over, with a fresh cone on it
##   subject  the pit head: a red winding tower, its wheels turning while the pit
##            works, the washery and its belt up to the tip
##   street   flats for the miners, the union hall in brick, garages
##   front    the miners' allotments: cabbages, sheds, a pigeon loft

const SPOIL := Color(0.52, 0.47, 0.46)
const COAL := Color(0.13, 0.13, 0.15)
const FRAME_RED := Color(0.78, 0.27, 0.18)
const BRICK := Color(0.68, 0.38, 0.28)


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [Color(0.88, 0.82, 0.70), Color(0.80, 0.58, 0.42), Color(0.72, 0.78, 0.74), BRICK, Color(0.90, 0.76, 0.52)]
	trims = [Color(0.22, 0.42, 0.46), Color(0.50, 0.24, 0.18), Color(0.26, 0.36, 0.28), Color(0.28, 0.32, 0.44)]
	roofs = [Color(0.46, 0.44, 0.44), Color(0.54, 0.32, 0.26), Color(0.42, 0.44, 0.48), Color(0.50, 0.46, 0.42)]
	hall_wall = BRICK.lightened(0.10)
	hall_roof = Color(0.42, 0.44, 0.48)
	path_tone = Color(0.70, 0.65, 0.58)
	tar_tone = Color(0.44, 0.43, 0.44)
	turf_tone = Color(0.44, 0.55, 0.26)
	haze = Color(0.80, 0.81, 0.78)
	widest = 58


func bands() -> void:
	s.horizon = int(s.h * 0.47)
	s.ground = int(s.h * 0.69)
	s.road_h = maxi(14, int(s.h * 0.09))
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.landmark = "headframe"
	s.landmark_x = int(s.cols * (0.36 if wide else 0.70))
	var pit: Array[Vector2i] = [Vector2i(s.landmark_x - (100 if wide else 60), s.landmark_x + (82 if wide else 50))]
	street(4, int(s.cols * 0.68) if wide else 4, s.cols * 0.3, pit)
	s.beacons.append(Vector2i(s.landmark_x - 1, s.ground - 121))
	s.chimneys.append({"x": s.landmark_x + 66, "y": s.ground - 62, "kind": "stack"})


func lot(k: int, r: float, _near: bool) -> Dictionary:
	if r < 0.55:
		return {"w": 52, "h": 64, "kind": RegionScene.Build.BLOCK, "storeys": 5}
	if r < 0.72:
		return {"w": 34, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	return {"w": 32 + int(s.roll(k, 742) * 8.0), "h": 28 if r < 0.88 else 17, "kind": RegionScene.Build.TOWNHOUSE if r < 0.88 else RegionScene.Build.COTTAGE, "storeys": 2 if r < 0.88 else 1}


func gap(k: int, _near: bool) -> int:
	return 6 + int(s.roll(k, 743) * 15.0)


# --- the ridge ---------------------------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var g := s.ground
	var snow := season == "winter"
	RegionBake.gradient(img, 0, hz, s.cols, g, ink(Color(0.60, 0.68, 0.44) if not snow else SNOW_SHADE), ink(turf_tone.darkened(0.12) if not snow else SNOW), 6)
	forest(hz + 2, 3, leaves(true), 0.7, 3)
	# The long tip: flat on top, benched, green where it is oldest.
	var from := int(s.cols * 0.14)
	var to := s.cols + 40
	var foot := hz + 16
	for x in range(from, s.cols):
		var u := float(x - from) / (to - from)
		var rise := smoothstep(0.0, 0.22, u) * (1.0 - 0.30 * smoothstep(0.72, 1.0, u))
		var up := int(rise * s.h * 0.17 + 1.3 * sin(x * 0.05) + 0.9 * sin(x * 0.13))
		var old := smoothstep(0.35, 0.95, u + 0.12 * sin(x * 0.03))
		for y in range(foot - up, foot + 5):
			var v := float(y - foot + up) / maxi(1, up)
			var bench := posmod(y - foot + int(x * 0.02), 9)
			var c := SPOIL.lightened(0.14 * (1.0 - v)).lerp(haze, 0.26)
			if bench == 0:
				c = c.lightened(0.16)
			elif bench == 1:
				c = c.darkened(0.14)
			if snow:   # it lies on the benches and slides off the steps between them, where bare scrub shows
				if bench == 0 or bench > 3 or grain(x / 7, y - bench) > 0.55:
					c = SNOW.lerp(SNOW_SHADE, bench / 9.0).lerp(haze, 0.2)
				if grain(x / 2, y) < old * 0.10:
					c = TWIG[2].lerp(haze, 0.24)
			elif grain(x / 2, y) < old * 0.72:
				c = Color(0.50, 0.60, 0.34).lerp(haze, 0.24).darkened(0.12 * (bench / 9.0))
			dot(x, y, c)
	# The working cone, black at the tip where the belt drops.
	var cone := int(s.cols * 0.80)
	var tall := int(s.h * 0.19)
	for y in tall:
		var v := float(y) / tall                # slumped, not pointed: it is a heap
		var half := int(tall * (0.34 + 1.30 * pow(v, 0.85))) + int(2.0 * sin(y * 0.5))
		for x in range(-half, half + 1):
			var lit := x < half * 0.15 + 3.0 * sin(y * 0.4)
			var c := SPOIL.darkened(0.06 if lit else 0.30).lerp(COAL, 0.4 * (1.0 - float(y) / tall)).lerp(haze, 0.14)
			if grain(cone + x, y) < 0.16:
				c = c.lightened(0.12)
			var gully := floori((x - signf(x) * 1.2 * y) / 3.0)      # snow lies down its gullies, none where it is freshly tipped
			if snow and grain(gully + 90, y / 9) < (0.66 if lit else 0.45) * smoothstep(0.10, 0.5, float(y) / tall):
				c = SNOW_SHADE if lit else SNOW_SHADE.darkened(0.24)
			dot(cone + x, foot - tall + y + 4, c)
	# The tramway up its flank and the frame that tips the tubs.
	var crest := foot - tall + 4
	for i in 64:
		box(cone - 12 - i, crest + i * tall / 78, 2, 1, STEEL.lerp(haze, 0.2))
		if i % 9 == 0:
			box(cone - 12 - i, crest + i * tall / 78, 1, 5, STEEL.lerp(haze, 0.2))
	for i in 11:
		box(cone - 10 + i, crest - i, 1, 2, FRAME_RED.lerp(haze, 0.2))
		box(cone + 11 - i, crest - i, 1, 2, FRAME_RED.lerp(haze, 0.2))
	box(cone - 12, crest - 11, 26, 2, STEEL.lerp(haze, 0.15))
	box(cone + 7, crest - 15, 7, 4, RUST.lerp(haze, 0.1))
	forest(g - 10, 5, leaves(true), 0.72, 8)


func backdrop() -> void:
	var x := 8
	var tones := leaves()
	while x < s.cols:
		if absi(x - s.landmark_x + 8) > 96:
			tree(x, s.ground - 2, 7 + int(s.roll(x, 765) * 6.0), 6, tones, x % 3)
		x += 14 + int(s.roll(x, 767) * 14.0)


# --- the pit head --------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var live := s.works_running
	box(cx - 98, g - 4, 180, 4, Color(0.34, 0.31, 0.31) if season != "winter" else SNOW_SHADE)
	if s.cols >= 420:
		_washery(cx - 62, g, live)
	# The winding house, right, whose cables run up to the wheels.
	var hx := cx + 34
	box(hx, g - 32, 42, 32, BRICK)
	box(hx + 36, g - 32, 6, 32, BRICK.darkened(0.22))
	for y in range(g - 30, g - 2, 3):
		shade(hx, y, 41, 1, BRICK.darkened(0.4), 0.3)
	roof(hx, g - 32, 42, 7, 5, Color(0.44, 0.46, 0.50), 4)
	for wx in range(hx + 5, hx + 34, 9):
		box(wx - 1, g - 26, 7, 15, FRAME.darkened(0.12))
		hall_window(wx, g - 25, 5, 13, live)
	shaft(hx + 33, g - 62, g - 38, 2.5, 3.5, BRICK)
	for i in 46:
		var u := i / 46.0
		for k in 2:
			RegionBake.blend(img, cx + 6 + int(u * 32.0), g - 112 + k * 9 + int(u * (76.0 - k * 9)), ink(TYRE), 0.75)
	# The headframe: four legs, bracing, and a raking strut toward the engine.
	var red := FRAME_RED if s.development > 0.3 else FRAME_RED.lerp(RUST, 0.6)
	for i in 96:
		var y := g - 96 + i
		var half := 6 + i / 12
		box(cx - half, y, 3, 1, red)
		box(cx + half - 2, y, 3, 1, red.darkened(0.25))
		box(cx + 8 + i * 28 / 96, y, 3, 1, red.darkened(0.12))
	for row in range(0, 92, 14):
		var half := 6 + row / 12
		box(cx - half, g - 96 + row, half * 2, 2, red.darkened(0.08))
		for i in 14:
			var x := cx - half + 1 + i * (half * 2 - 2) / 14
			dot(x, g - 95 + row + i, red.darkened(0.18))
			dot(cx * 2 - x, g - 95 + row + i, red.darkened(0.18))
	box(cx - 13, g - 98, 28, 3, red.lightened(0.18))
	box(cx - 13, g - 95, 28, 1, red.darkened(0.4))
	for w in [Vector2i(cx - 6, g - 106), Vector2i(cx + 7, g - 106)]:
		for k in 40:
			var a := k * TAU / 40.0
			dot(w.x + int(roundf(cos(a) * 7.0)), w.y + int(roundf(sin(a) * 7.0)), TYRE.lightened(0.12) if k > 8 else STEEL)
		dot(w.x, w.y, STEEL.lightened(0.3))
	for i in 5:
		box(cx - 15 + i, g - 115 - i, 32 - i * 2, 1, red.darkened(0.06 * i) if season != "winter" else SNOW)
	box(cx, g - 120, 1, 2, STEEL)
	box(cx - 9, g - 30, 19, 30, PLATE)
	box(cx + 6, g - 30, 4, 30, PLATE.darkened(0.25))
	box(cx - 5, g - 14, 10, 14, COAL)
	glow(cx - 5, g - 14, 10, 3, RegionBake.LIT.darkened(0.1))
	_tubs(cx - 30, g)


const PLATE := Color(0.56, 0.62, 0.62)


func _washery(cx: int, g: int, live: bool) -> void:
	box(cx - 30, g - 46, 44, 46, PLATE)
	for x in range(cx - 30, cx + 14, 4):
		box(x, g - 46, 1, 46, PLATE.darkened(0.12))
	box(cx + 9, g - 46, 5, 46, PLATE.darkened(0.25))
	box(cx - 32, g - 49, 48, 3, PLATE.lightened(0.25) if season != "winter" else SNOW)
	for y in [g - 40, g - 28]:
		for x in range(cx - 26, cx + 6, 8):
			box(x, y, 5, 5, GLASS)
			box(x, y, 5, 1, GLASS_SKY)
			if live and s.roll(x, y, 772) < 0.7:
				glow(x, y, 5, 5, RegionBake.LIT.darkened(0.15))
	for i in 24:
		shade(cx - 29 + int(s.roll(i, 770) * 40.0), g - 46, 1, 5 + int(s.roll(i, 771) * 26.0), COAL, 0.30)
	box(cx - 24, g - 16, 14, 16, Color(0.18, 0.17, 0.18))
	# A covered belt from the shaft across to it.
	for i in 44:
		box(cx + 12 + i, g - 38 - i * 2 / 3, 1, 7, PLATE.lightened(0.10))
		box(cx + 12 + i, g - 38 - i * 2 / 3, 1, 1, PLATE.lightened(0.4))
		box(cx + 12 + i, g - 32 - i * 2 / 3, 1, 1, PLATE.darkened(0.4))
	for lx in [cx + 22, cx + 38]:
		box(lx, g - 40, 1, 40, STEEL.darkened(0.2))
	# The day's coal, heaped.
	for x in 34:
		var up := int(13.0 * (1.0 - absf(x - 17.0) / 17.0) + grain(x, 9) * 2.0)
		box(cx - 34 - 17 + x, g - up, 1, up, COAL.lightened(0.10 * grain(x, 10)))
		dot(cx - 34 - 17 + x, g - up, COAL.lightened(0.28) if season != "winter" else SNOW)


func _tubs(x: int, g: int) -> void:
	box(x - 34, g - 2, 64, 1, STEEL.lightened(0.2))
	for k in 4:
		box(x - 30 + k * 12, g - 9, 10, 6, RUST.darkened(0.1 * (k % 2)))
		box(x - 29 + k * 12, g - 11, 8, 2, COAL)
		for w in [1, 7]:
			box(x - 30 + k * 12 + w, g - 3, 2, 2, TYRE)


# --- the allotments ---------------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var soil := earth_tone.darkened(0.12) if not snow else SNOW_SHADE
	RegionBake.gradient(img, 0, top, s.cols, s.h, ink(turf_tone if not snow else SNOW), ink(turf_tone.darkened(0.35) if not snow else SNOW_SHADE), 5)
	fence(0, s.cols, top + 4, 7, Color(0.52, 0.42, 0.32), 7)
	var x := 6
	var plot := 0
	while x < s.cols:
		var w := 58 + int(s.roll(plot, 900) * 34.0)
		for y in range(top + 8, s.h):
			box(x - (y - top) / 5, y, w, 1, soil.darkened(0.10 * float(y - top) / (s.h - top)))
		if not snow:
			_beds(x, w, top + 8, plot)
		else:                                        # last year's stumps, in their rows
			for row in 5:
				for k in range(3, w - 4, 6 + row):
					var y := top + 13 + row * 8
					var stub := 2 + int(s.roll(plot, row, k) * (3.0 + row))
					box(x + k - (y - top) / 5, y - stub, 1 + row / 3, stub, BARK.lightened(0.18))
					box(x + k - (y - top) / 5, y - stub, 1 + row / 3, 1, SNOW)
		if s.roll(plot, 901) < 0.55:
			_shack(x + w - 24, top + maxi(16, (s.h - top) / 2), plot)
		x += w + 16
		plot += 1


func _beds(x: int, w: int, top: int, plot: int) -> void:
	var crop := plot % 3
	var ripe := season != "spring"
	var y := top + 3
	var row := 0
	while y < s.h + 4:
		var size := 2 + row
		for k in range(0, w - 6, size * 2 + 2):
			var px := x + k + 2 - (y - top) / 5
			if s.roll(px, row, 903) < 0.12:
				continue
			match crop if ripe else 1:
				0:                                       # cabbages
					var c := Color(0.42, 0.62, 0.42) if season == "summer" else Color(0.50, 0.58, 0.44)
					for i in size:
						var half := maxi(1, int(size * sin(PI * (i + 1.0) / (size + 1.0))))
						box(px + size - half, y - size + i, half * 2, 1, c.lightened(0.22 - 0.10 * i))
					dot(px + size, y - size + size / 2, c.darkened(0.3))
				1:                                       # potatoes in ridges
					for i in 3:
						box(px + i * size / 2, y - size + (i % 2), maxi(1, size / 2), size, Color(0.24, 0.44, 0.20).lightened(0.16 * i))
				2:                                       # beans on poles, tomatoes
					box(px, y - size * 3, 1, size * 3, Color(0.62, 0.50, 0.34))
					box(px - 1, y - size * 2, 3, size * 2 - 1, Color(0.24, 0.46, 0.20))
					box(px - 1, y - size - 1, 2, 2, Color(0.88, 0.26, 0.16))
					dot(px + 1, y - size * 2, Color(0.88, 0.26, 0.16))
		row += 1
		y += 5 + row


## A shed of doors and leftovers; every other one has a loft of pigeons on it.
func _shack(x: int, foot: int, plot: int) -> void:
	var c: Color = [Color(0.36, 0.52, 0.58), Color(0.66, 0.46, 0.30), Color(0.44, 0.54, 0.36)][plot % 3]
	box(x, foot - 14, 20, 16, c)
	for i in range(x, x + 20, 3):
		box(i, foot - 14, 1, 16, c.darkened(0.16))
	box(x + 16, foot - 14, 4, 16, c.darkened(0.22))
	box(x + 3, foot - 10, 6, 12, c.darkened(0.40))
	pane(x + 11, foot - 9, x * 31)
	if plot % 2 == 0:
		box(x + 2, foot - 25, 15, 9, Color(0.52, 0.66, 0.72))
		for i in range(x + 3, x + 16, 3):
			box(i, foot - 22, 2, 3, TYRE)
		box(x, foot - 19, 19, 1, Color(0.52, 0.42, 0.32))
		for i in 3:
			box(x + 1 + i * 6, foot - 21, 3, 2, Color(0.70, 0.72, 0.78))
			dot(x + 3 + i * 6, foot - 22, Color(0.50, 0.52, 0.60))
		box(x, foot - 27, 19, 2, Color(0.60, 0.30, 0.22) if season != "winter" else SNOW)
		if season == "winter":
			box(x, foot - 25, 19, 1, SNOW_SHADE.darkened(0.42))
	box(x - 1, foot - 16, 22, 2, STEEL.lightened(0.1) if season != "winter" else SNOW)
	if season == "winter":                              # the eave's shadow parts a white roof from white ground
		box(x - 1, foot - 14, 22, 1, SNOW_SHADE.darkened(0.42))
