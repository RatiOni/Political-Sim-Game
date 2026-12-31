class_name RegionKelvet
extends RegionTown

## Kelvet and its port, Tavri (`lore/geography.json`: the main port, a fishing
## fleet, customs houses, container yards, an Osmene-era quarter older and warmer
## than the rest).
##
##   behind   the roads of the harbour, open water with ships waiting on it; the
##            container yard and its gantries on the left, the Osmene quarter's
##            dome and minaret on the right
##   subject  the harbour clock on its stone tower
##   street   overhanging timber houses, rose and ochre, warehouses and tiled roofs
##   front    the fish quay: boats two deep, nets, crates of the morning's catch

const CREAM := Color(0.95, 0.88, 0.74)
const CLAY := Color(0.79, 0.41, 0.25)
const TIMBER := Color(0.40, 0.25, 0.17)
const BAY_FAR := Color(0.56, 0.77, 0.80)
const BAY := Color(0.13, 0.45, 0.55)
const QUAY := Color(0.74, 0.67, 0.57)
const GANTRY: Array[Color] = [Color(0.24, 0.45, 0.66), Color(0.80, 0.36, 0.22), Color(0.24, 0.45, 0.66)]


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [Color(0.94, 0.72, 0.52), CREAM, Color(0.89, 0.58, 0.46), Color(0.95, 0.80, 0.50), Color(0.72, 0.80, 0.76)]
	trims = [TIMBER, Color(0.16, 0.44, 0.48), Color(0.50, 0.22, 0.16), Color(0.18, 0.34, 0.50)]
	roofs = [CLAY, CLAY.lightened(0.08), Color(0.70, 0.34, 0.22), CLAY.darkened(0.08)]
	hall_wall = Color(0.60, 0.76, 0.82)
	hall_roof = CLAY
	path_tone = Color(0.83, 0.76, 0.63)
	tar_tone = Color(0.55, 0.51, 0.49)
	haze = Color(0.74, 0.85, 0.86)
	city = true
	widest = 50


func bands() -> void:
	s.horizon = int(s.h * 0.46)
	s.ground = int(s.h * 0.68)
	s.road_top = s.ground + maxi(6, int(s.h * 0.04))
	s.road_h = maxi(14, int(s.h * 0.095))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.water_top = s.front + 9
	s.landmark = "clocktower"
	s.landmark_x = int(s.cols * (0.62 if wide else 0.70))
	s.clock_at = Vector2i(s.landmark_x, s.ground - 88)
	var foot: Array[Vector2i] = [Vector2i(s.landmark_x - 22, s.landmark_x + 22)]
	street(4, int(s.cols * 0.30) if wide else 4, s.cols * 0.30, foot)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if r < 0.20:
		return {"w": 46, "h": 27, "kind": RegionScene.Build.WAREHOUSE, "storeys": 1}
	if r < 0.40:
		return {"w": 32 + int(s.roll(k, 742) * 8.0), "h": 20, "kind": RegionScene.Build.SHOP, "storeys": 1}
	var floors := 3 if near and s.roll(k, 744) < 0.35 else 2
	return {"w": 32 + int(s.roll(k, 742) * 10.0), "h": floors * 12 + 5, "kind": RegionScene.Build.TOWNHOUSE, "storeys": floors, "shop": floors > 2}


func gap(k: int, _near: bool) -> int:
	return 2 if s.roll(k, 743) < 0.6 else 6 + int(s.roll(k, 746) * 10.0)


# --- the harbour ------------------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var g := s.ground
	sea(hz, g, BAY_FAR, BAY.lightened(0.05))
	# A low headland closes the bay, and the mole runs out from it.
	var shore := Color(0.50, 0.66, 0.60).lerp(haze, 0.35)
	for x in range(int(s.cols * 0.70), s.cols):
		var u := float(x - s.cols * 0.70) / (s.cols * 0.30)
		var up := int(7.0 * sqrt(u) + 1.5 * sin(x * 0.12))
		box(x, hz + 1 - up, 1, up + 1, shore)
	var mole := int(s.cols * 0.44)
	box(mole, hz + 7, int(s.cols * 0.32), 2, Color(0.74, 0.72, 0.68).lerp(haze, 0.3))
	box(mole, hz + 9, int(s.cols * 0.32), 1, BAY.lerp(haze, 0.2))
	box(mole + 2, hz - 1, 3, 8, Color(0.84, 0.36, 0.28).lerp(haze, 0.2))
	glow(mole + 2, hz - 2, 3, 1, RegionBake.LIT)
	ship(int(s.cols * 0.50), hz + 3, 34, Color(0.30, 0.34, 0.42), haze, 0.45, false)
	ship(int(s.cols * 0.33), hz + 6, 58, Color(0.62, 0.26, 0.22), haze, 0.28)
	if s.works_running:
		ship(int(s.cols * 0.04), hz + 19, 104, Color(0.18, 0.28, 0.40), haze, 0.10)


func backdrop() -> void:
	var g := s.ground
	var tones := leaves()
	# The yard: concrete, stacks of containers, the gantries over them.
	var yard := int(s.cols * 0.46)
	box(0, g - 14, yard, 14, Color(0.70, 0.68, 0.64) if season != "winter" else SNOW_SHADE)
	box(0, g - 15, yard, 1, Color(0.86, 0.83, 0.76))
	for k in 3:
		_gantry(int(s.cols * (0.05 + k * 0.125)), g - 12, k)
	containers(int(s.cols * 0.01), g - 9, yard / 20, 3 if s.works_running else 1, 1)
	# The Osmene quarter: roofs stepping down to the water round its mosque.
	var from := int(s.cols * 0.56)
	var slope := Color(0.80, 0.70, 0.52) if season != "winter" else SNOW_SHADE
	for x in range(from - 24, s.cols):
		var up := mini(26, 4 + (x - from + 24) / 3)
		box(x, g - up, 1, up, slope)
	for rank in 3:
		var base := g - 24 + rank * 10
		var x := from + 18 - rank * 8 + int(s.roll(rank, 870) * 9.0)
		while x < s.cols:
			var w := 15 + int(s.roll(x, rank, 871) * 10.0)
			var up := 11 + int(s.roll(x, rank, 872) * 6.0)
			var c := walls[int(s.roll(x, rank, 873) * 4.0)].lerp(haze, 0.26 - rank * 0.09)
			if s.roll(x, rank, 876) < 0.16:
				poplar(x + 3, base, 20, CYPRESS, x % 3)
			else:
				box(x, base - up, w, up, c)
				box(x + w - 4, base - up, 4, up, c.darkened(0.14))
				for wx in range(x + 3, x + w - 4, 6):
					box(wx, base - up + 4, 3, 4, GLASS.lerp(c, 0.25))
					if s.roll(wx, rank, 874) < 0.35:
						glow(wx, base - up + 4, 3, 4, RegionBake.LIT.darkened(0.3))
				roof(x, base - up, w, 5, 4, roofs[int(s.roll(x, rank, 875) * 4.0)].lerp(haze, 0.20 - rank * 0.07), 2)
			x += w + 3
	_mosque(int(s.cols * 0.82), g - 22)


## A ship-to-shore crane: portal, boom over the water, the driver's cab under it.
func _gantry(x: int, base: int, k: int) -> void:
	var c := GANTRY[k].lerp(haze, 0.06)
	var high := 62 - k * 4
	for lx in [x, x + 16]:
		box(lx, base - high, 3, high, c)
		box(lx + 2, base - high, 1, high, c.darkened(0.25))
	box(x, base - high / 2, 19, 2, c.darkened(0.1))
	for i in 16:
		dot(x + 1 + i, base - high / 2 - i * (high / 2 - 4) / 16, c.darkened(0.15))
	box(x - 14, base - high - 3, 56, 4, c.lightened(0.10))
	box(x - 14, base - high, 56, 1, c.darkened(0.35))
	for i in range(x - 13, x + 41, 4):
		dot(i, base - high - 2, c.darkened(0.25))
	box(x + 6, base - high - 17, 3, 14, c)
	for i in 32:                                    # the stays from the apex
		dot(x + 8 + i, base - high - 17 + i * 14 / 32, STEEL)
		if i < 20:
			dot(x + 6 - i, base - high - 17 + i * 14 / 20, STEEL)
	box(x + 21, base - high + 1, 6, 5, FRAME)
	box(x + 22, base - high + 2, 4, 3, GLASS)
	glow(x + 22, base - high + 2, 4, 3, RegionBake.LIT)
	if s.works_running:
		box(x + 29, base - high + 1, 1, 15 + k * 5, STEEL.darkened(0.2))
		box(x + 23, base - high + 16 + k * 5, 14, 6, CARGO[k + 1])
		box(x + 23, base - high + 16 + k * 5, 14, 1, CARGO[k + 1].lightened(0.3))
	if night:
		s.crane_tips.append(Vector2i(x + 40, base - high - 5))


func _mosque(x: int, base: int) -> void:
	var c := Color(0.95, 0.91, 0.82).lerp(haze, 0.08)
	var lead := Color(0.44, 0.58, 0.60)
	box(x - 21, base - 17, 42, 17, c)
	box(x + 15, base - 17, 6, 17, c.darkened(0.15))
	box(x - 22, base - 18, 44, 2, c.lightened(0.3))
	for k in 5:
		hall_window(x - 17 + k * 7, base - 13, 3, 8, k % 2 == 0)
	for dx in [-15, 15]:
		dome(x + dx, base - 18, 6, lead, 0.9)
	cylinder(x - 12, base - 24, 25, 7, c)
	dome(x, base - 24, 13, lead, 0.95)
	box(x, base - 41, 1, 5, RegionBake.GOLD)
	var mx := x + 29
	cylinder(mx - 2, base - 52, 5, 52, c)
	box(mx - 4, base - 38, 9, 2, c.darkened(0.14))
	box(mx - 4, base - 39, 9, 1, c.lightened(0.3))
	glow(mx - 3, base - 40, 7, 1, RegionBake.LIT)
	for i in 10:
		box(mx - (10 - i) / 4, base - 53 - i, (10 - i) / 4 * 2 + 1, 1, lead)
	box(mx, base - 66, 1, 4, RegionBake.GOLD)


# --- the harbour clock ----------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var pale := Color(0.93, 0.85, 0.70)
	box(cx - 15, g - 20, 31, 20, pale.darkened(0.06))
	box(cx + 9, g - 20, 7, 20, pale.darkened(0.22))
	for y in range(g - 17, g, 4):
		box(cx - 15, y, 31, 1, pale.darkened(0.16))
	box(cx - 17, g - 22, 35, 3, pale.lightened(0.25))
	box(cx - 5, g - 15, 11, 15, pale.lightened(0.2))
	box(cx - 4, g - 13, 9, 13, TIMBER)
	glow(cx - 3, g - 12, 7, 4, RegionBake.LIT)
	# The shaft, banded in the red stone of the quarter.
	box(cx - 11, g - 104, 23, 82, pale)
	box(cx + 6, g - 104, 6, 82, pale.darkened(0.18))
	for y in range(g - 30, g - 72, -9):
		box(cx - 11, y, 17, 3, CLAY.lerp(pale, 0.25))
		box(cx + 6, y, 6, 3, CLAY.darkened(0.12))
	for y in [g - 62, g - 44]:
		box(cx - 3, y - 1, 7, 12, pale.lightened(0.25))
		hall_window(cx - 2, y, 5, 10, s.roll(y, 877) < 0.7)
	box(cx - 13, g - 75, 27, 2, pale.lightened(0.25))
	box(cx - 13, g - 73, 27, 1, pale.darkened(0.35))
	# The face: `clock_at`, whose hands the life layer turns.
	var at := s.clock_at
	for dy in range(-10, 11):
		for dx in range(-10, 11):
			var d := Vector2(dx, dy).length()
			if d < 10.4:
				var c := FRAME if d < 8.7 else TIMBER
				dot(at.x + dx, at.y + dy, c)
				if night and d < 8.7:
					RegionBake.dot(img, at.x + dx, at.y + dy, Color(1.0, 0.90, 0.64) if s.trouble < 0.7 else ink(c))
	for k in 12:
		var a := k * TAU / 12.0
		RegionBake.dot(img, at.x + int(roundf(cos(a) * 7.4)), at.y + int(roundf(sin(a) * 7.4)), Color(0.20, 0.14, 0.12))
	box(cx - 14, g - 106, 29, 3, pale.lightened(0.25))
	box(cx - 14, g - 103, 29, 1, pale.darkened(0.35))
	# An open lantern with the harbour bell, under a small lead dome.
	var tall := mini(1, g - 122)
	if tall > 0:
		box(cx - 8, g - 107, 17, 1, pale.darkened(0.1))
		for x in [cx - 8, cx - 3, cx + 2, cx + 7]:
			box(x, g - 116, 2, 10, pale if x < cx else pale.darkened(0.15))
		box(cx - 1, g - 113, 3, 4, RegionBake.GOLD)
		dome(cx, g - 116, 9, Color(0.40, 0.56, 0.58), 0.8)


# --- the street -------------------------------------------------------------------------------

func _house(b: Dictionary) -> void:
	if int(b["kind"]) == RegionScene.Build.TOWNHOUSE and int(b["storeys"]) == 2:
		_overhang(b)
	else:
		super(b)


## An Osmene house: a plain plastered foot, and a timber-framed upper floor
## standing out over the pavement on brackets, all windows, under deep eaves.
func _overhang(b: Dictionary) -> void:
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	var wall := _wall(int(b["tint"]))
	var tone: Color = roofs[int(s.roll(x, 787) * roofs.size())]
	_plaster(x + 2, w - 4, 15, wall.lightened(0.10), Color(0.62, 0.54, 0.46))
	var door := x + 5 if int(b["tint"]) % 2 else x + w - 13
	box(door, g - 12, 7, 12, TIMBER)
	box(door + 1, g - 11, 5, 11, trims[int(b["tint"]) % 4])
	box(door + 3, g - 11, 1, 11, TIMBER)
	for wx in range(x + 6, x + w - 9, 10):
		if absi(wx - door) > 8:
			pane(wx, g - 11, wx * 31, TIMBER.lightened(0.25))
	# The upper floor, in shadow beneath.
	shade(x + 2, g - 15, w - 4, 3, Color(0.22, 0.16, 0.18), 0.55)
	box(x, g - high, w, high - 15, wall)
	box(x + w - 4, g - high, 4, high - 15, wall.darkened(0.14))
	for bx in range(x + 1, x + w, 9):
		box(bx, g - high, 1, high - 15, TIMBER)
	box(x, g - 16, w, 1, TIMBER)
	box(x, g - high + 1, w, 1, TIMBER)
	for bx in range(x + 3, x + w - 2, 9):
		dot(bx, g - 14, TIMBER)
		dot(bx - 1, g - 15, TIMBER)
	for wx in range(x + 3, x + w - 5, 9):
		pane(wx, g - high + 3, wx * 31 + 1, FRAME.darkened(0.04))
	roof(x - 2, g - high, w + 4, 8, 7, tone, 2)
	box(x + w - 9, g - high - 12, 4, 7, wall.darkened(0.12))
	box(x + w - 10, g - high - 13, 6, 1, tone)


func front() -> void:
	var top := s.front
	quay(top, s.water_top - top + 2, QUAY)
	mirror(s.water_top + 2, BAY.darkened(0.22), 0.44)
	for x in range(26, s.cols, 58):                 # bollards and mooring rings
		box(x, top - 3, 4, 5, TYRE.lightened(0.10))
		box(x - 1, top - 4, 6, 1, TYRE.lightened(0.28))
	for i in int(s.cols / 150) + 1:
		_catch(int((i + 0.2 + 0.5 * s.roll(i, 880)) * 150.0), top + 2)
	var line := s.water_top + 13
	var hulls: Array[Color] = [Color(0.18, 0.46, 0.60), Color(0.80, 0.30, 0.22), Color(0.94, 0.92, 0.84), Color(0.24, 0.52, 0.40), Color(0.92, 0.70, 0.26)]
	var x := 8 + int(s.roll(881) * 20.0)
	var k := 0
	while x < s.cols - 20:
		var long := 24 + int(s.roll(k, 882) * 20.0)
		if s.roll(k, 883) < (0.85 if s.trouble < 0.7 else 0.35):
			var deep := line + (k % 2) * 6
			shade(x + 2, deep, long - 2, 3, Color(0.04, 0.12, 0.18), 0.45)
			boat(x, deep, long, hulls[int(s.roll(k, 884) * 5.0)], 1 if long > 31 else 0)
			for j in 9:                                  # the painter up to the quay
				RegionBake.blend(img, x + 2 - j / 2, deep - 6 - j * (deep - 6 - top) / 9, ink(FRAME), 0.6)
		x += long + 14 + int(s.roll(k, 885) * 44.0)
		k += 1


## Fish boxes, a heap of net with its floats.
func _catch(x: int, foot: int) -> void:
	for k in 4:
		var c: Color = [Color(0.88, 0.62, 0.26), Color(0.30, 0.54, 0.68), Color(0.88, 0.62, 0.26)][k % 3]
		box(x + (k % 2) * 9 , foot - 4 - (k / 2) * 4, 8, 4, c)
		box(x + (k % 2) * 9, foot - 4 - (k / 2) * 4, 8, 1, Color(0.82, 0.88, 0.90))
	for i in 20:
		var up := int(6.0 * sin(PI * (i + 1) / 21.0) + grain(i, x) * 1.5)
		box(x + 22 + i, foot - up, 1, up, Color(0.22, 0.42, 0.40).lightened(0.18 * grain(i, x + 1)))
		if i % 5 == 2:
			box(x + 22 + i, foot - up - 1, 2, 2, Color(0.95, 0.52, 0.20))
