class_name RegionVashtera
extends RegionTown

## Vashtera, the capital, where the Kesla bends south (`lore/geography.json`:
## a core of yellow stucco and ministries, Kestrel Square before the Chamber, a
## Union ring of eleven-storey blocks, currency kiosks on every corner, trams).
##
##   behind   the ring of panel towers in the haze, then the old town's roofs
##   subject  the Assembly, whole: a copper dome over a white portico, standing
##            back across Kestrel Square so that no house hides it
##   street   four floors of yellow stucco under slate and copper, shoulder to
##            shoulder, a tram wire over the road
##   front    the granite embankment and the city upside down in the river

const STUCCO := Color(0.93, 0.73, 0.38)
const COPPER := Color(0.36, 0.60, 0.51)
const STONE := Color(0.95, 0.92, 0.84)
const GRANITE := Color(0.66, 0.60, 0.57)
const RIVER := Color(0.14, 0.33, 0.44)


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [STUCCO, Color(0.95, 0.84, 0.60), Color(0.88, 0.62, 0.42), Color(0.93, 0.89, 0.80), Color(0.80, 0.80, 0.68)]
	trims = [Color(0.34, 0.24, 0.18), Color(0.20, 0.36, 0.32), Color(0.48, 0.22, 0.18), Color(0.24, 0.30, 0.42)]
	roofs = [Color(0.38, 0.41, 0.47), COPPER, Color(0.58, 0.29, 0.22), Color(0.44, 0.46, 0.50)]
	path_tone = Color(0.80, 0.75, 0.67)
	tar_tone = Color(0.43, 0.42, 0.45)
	city = true
	widest = 58


func bands() -> void:
	s.horizon = int(s.h * 0.42)
	s.ground = int(s.h * 0.68)
	s.road_top = s.ground + maxi(6, int(s.h * 0.04))
	s.road_h = maxi(15, int(s.h * 0.105))
	s.front = s.road_top + s.road_h


## Half the Assembly's front: the whole of it on a dossier panel, its middle on
## a narrow one.
func _half() -> int:
	return 86 if s.cols >= 420 else 54


func layout() -> void:
	var wide := s.cols >= 420
	s.water_top = s.front + 7
	s.landmark = "parliament"
	s.landmark_x = int(s.cols * (0.5 if wide else 0.68))
	var square: Array[Vector2i] = [Vector2i(s.landmark_x - _half() - 14, s.landmark_x + _half() + 14)]
	street(3, int(s.cols * 0.16) if wide else 3, s.cols * 0.5, square, 62 if wide else 58)
	if s.reach > RegionScene.HALL_OPEN or s.held:
		s.flag_at = Vector2i(s.landmark_x, s.ground - 120)


func lot(k: int, r: float, _near: bool) -> Dictionary:
	if r < 0.20:
		return {"w": 52, "h": 64, "kind": RegionScene.Build.BLOCK, "storeys": 5}
	var floors := 3 + (1 if s.roll(k, 742) < 0.55 else 0)
	return {"w": 40 + int(s.roll(k, 744) * 3.0) * 6, "h": floors * 12 + 7, "kind": RegionScene.Build.TOWNHOUSE, "storeys": floors, "shop": s.roll(k, 745) < 0.62}


func gap(k: int, _near: bool) -> int:
	return 2 if s.roll(k, 743) < 0.72 else 17


# --- the city behind -----------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var deep := s.ground - hz
	var air := haze
	box(0, hz, s.cols, deep, Color(0.52, 0.62, 0.46) if season != "winter" else SNOW_SHADE)
	var grown := clampf(0.35 + s.population * s.development * 0.6, 0.3, 0.9)
	estate(hz + 3, 10, 22, air, 0.68, 3, grown)
	forest(hz + 6, 3, _far_leaves(), 0.75, 4)
	estate(hz + 12, 20, 38, air, 0.44, 5, grown * 0.62)
	_mast(int(s.cols * 0.86), hz + 8)
	forest(hz + 16, 5, _far_leaves(), 0.7, 6)
	roofscape(hz + int(deep * 0.55), 10, 20, walls, roofs, air, 0.42, 7)
	_steeple(int(s.cols * 0.27), hz + int(deep * 0.62), 0.30)
	roofscape(hz + int(deep * 0.86), 12, 24, walls, roofs, air, 0.24, 9)
	_steeple(int(s.cols * 0.77), hz + int(deep * 0.90), 0.16)


func _far_leaves() -> Array[Color]:
	return leaves(true)


## The television mast on the ring road.
func _mast(x: int, base: int) -> void:
	var c := Color(0.86, 0.84, 0.80).lerp(haze, 0.35)
	var high := mini(74, base - 6)
	for y in high:
		var half := 2 if y > high * 0.55 else (1 if y > high * 0.25 else 0)
		box(x - half, base - high + y, half * 2 + 1, 1, c if (y / 6) % 2 or y > high * 0.5 else Color(0.80, 0.34, 0.26).lerp(haze, 0.25))
	box(x - 4, base - high / 2 - 3, 9, 4, c.darkened(0.12))
	box(x - 3, base - high / 2 + 1, 7, 2, c.darkened(0.28))
	glow(x - 4, base - high / 2 - 2, 9, 1, RegionBake.LIT.darkened(0.2))
	glow(x, base - high, 1, 1, RegionBake.ALARM)


## An old town church: a drum and a gilt cupola over the roofs.
func _steeple(x: int, base: int, fade: float) -> void:
	var c := STONE.lerp(haze, fade)
	box(x - 5, base - 40, 11, 40, c)
	box(x + 2, base - 40, 4, 40, c.darkened(0.16))
	box(x - 6, base - 41, 13, 1, c.lightened(0.3))
	hall_window(x - 1, base - 35, 3, 8, false)
	dome(x, base - 41, 6, RegionBake.GOLD.lerp(haze, fade * 0.6), 1.3)
	box(x, base - 54, 1, 6, RegionBake.GOLD.lerp(haze, fade * 0.6))
	box(x - 1, base - 52, 3, 1, RegionBake.GOLD.lerp(haze, fade * 0.6))


## Park trees behind the street, which set the yellow fronts off from the roofs.
func backdrop() -> void:
	var tones := leaves()
	var x := 2
	while x < s.cols:
		tree(x, s.ground - 2, 8 + int(s.roll(x, 765) * 5.0), 6, tones, x % 3)
		x += 12 + int(s.roll(x, 767) * 8.0)


# --- the Assembly ----------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var half := _half()
	var lit := s.trouble < 0.8
	# Wings: a rusticated ground floor, tall windows above, a balustrade.
	box(cx - half, g - 42, half * 2, 42, STUCCO)
	box(cx - half, g - 14, half * 2, 14, STONE.darkened(0.08))
	for y: int in [g - 10, g - 6]:
		box(cx - half, y, half * 2, 1, STONE.darkened(0.22))
	box(cx - half - 1, g - 15, half * 2 + 2, 1, STONE.lightened(0.3))
	box(cx - half - 2, g - 44, half * 2 + 4, 3, STONE)
	box(cx - half - 2, g - 41, half * 2 + 4, 1, STONE.darkened(0.34))
	# Behind the balustrade, the roof, and the square base that comes up through it
	# to carry the drum.
	roof(cx - half + 12, g - 44, half * 2 - 24, 9, 6, COPPER, 6)
	box(cx - 34, g - 55, 69, 11, STONE.darkened(0.24))
	box(cx - 34, g - 54, 69, 1, STONE.darkened(0.34))
	box(cx + 29, g - 53, 6, 9, STONE.darkened(0.38))
	for x in range(cx - half, cx + half, 3):
		box(x, g - 48, 1, 4, STONE.darkened(0.05))
	box(cx - half - 1, g - 49, half * 2 + 2, 1, STONE.lightened(0.3) if season != "winter" else SNOW)
	for side: int in [-1, 1]:
		for k in range(0, (half - 34) / 10):
			var wx := cx + side * (38 + k * 10) - (0 if side > 0 else 4)
			var on := lit and s.roll(wx, 772) < 0.6
			box(wx - 1, g - 37, 6, 17, STONE)
			hall_window(wx, g - 36, 4, 15, on)
			box(wx - 2, g - 39, 8, 2, STONE.lightened(0.2))
			hall_window(wx, g - 11, 4, 7, on and s.roll(wx, 773) < 0.5, false)
			box(wx + 6 if side > 0 else wx - 4, g - 40, 2, 25, STONE)
		_pavilion(cx + side * (half - 9), g)
	_portico(cx, g, lit)
	_drum(cx, g)
	shade(cx + 32, g - 40, 9, 40, Color(0.36, 0.26, 0.20), 0.30)


## The corner blocks that close the wings, each under a small copper roof.
func _pavilion(cx: int, g: int) -> void:
	box(cx - 10, g - 50, 21, 50, STUCCO.lightened(0.10))
	box(cx + 6, g - 50, 5, 50, STUCCO.darkened(0.14))
	for x: int in [cx - 10, cx + 8]:
		box(x, g - 50, 3, 50, STONE if x < cx else STONE.darkened(0.16))
	box(cx - 11, g - 52, 23, 3, STONE)
	box(cx - 11, g - 49, 23, 1, STONE.darkened(0.34))
	roof(cx - 9, g - 52, 19, 7, 6, COPPER, 4)
	hall_window(cx - 3, g - 40, 7, 19, s.roll(cx, 774) < 0.7)
	box(cx, g - 40, 1, 19, STONE)
	box(cx - 5, g - 43, 11, 2, STONE.lightened(0.2))
	hall_window(cx - 2, g - 12, 5, 9, false)


func _portico(cx: int, g: int, lit: bool) -> void:
	box(cx - 32, g - 42, 64, 42, STUCCO.darkened(0.34))
	for k in 3:                                    # the three doors behind the columns
		var dx := cx - 19 + k * 16
		box(dx - 1, g - 24, 8, 24, STONE.darkened(0.18))
		box(dx, g - 23, 6, 21, Color(0.36, 0.20, 0.13))
		box(dx + 3, g - 23, 1, 21, Color(0.24, 0.13, 0.09))
		if lit:
			glow(dx, g - 23, 6, 7, RegionBake.LIT.darkened(0.08))
	for k in 8:
		column(cx - 31 + k * 8 + (0 if k < 4 else 3), g - 36, 33, STONE.lightened(0.15))
	box(cx - 34, g - 42, 69, 6, STONE.lightened(0.12))
	box(cx - 34, g - 37, 69, 1, STONE.darkened(0.34))
	pediment(cx, g - 42, 70, 13, STONE)
	box(cx - 5, g - 48, 11, 4, RegionBake.GOLD)      # the arms of the republic
	box(cx - 2, g - 50, 5, 7, RegionBake.GOLD.lightened(0.15))
	for st in 5:
		box(cx - 34 - st * 3, g - 4 + st, 69 + st * 6, 1, STONE.darkened(0.05 + 0.07 * st))


## Attic, drum and dome. The life layer keeps a lamp burning in the drum's middle
## window, at (cx + 4, ground - 73), so the windows stand on that rhythm.
func _drum(cx: int, g: int) -> void:
	box(cx - 34, g - 60, 69, 6, STONE.darkened(0.04))
	box(cx - 34, g - 61, 69, 1, STONE.lightened(0.3) if season != "winter" else SNOW)
	cylinder(cx - 27, g - 80, 55, 20, STONE)
	for k in 8:
		var wx := cx - 24 + k * 7
		box(wx - 1, g - 75, 5, 13, STONE.darkened(0.14))
		hall_window(wx, g - 74, 3, 11, s.trouble < 0.6 and k in [1, 2, 5])
	box(cx - 29, g - 82, 59, 3, STONE)
	box(cx - 29, g - 79, 59, 1, STONE.darkened(0.34))
	dome(cx, g - 82, 26, COPPER)
	for k: int in [-17, -9, 0, 9, 17]:                    # ribs, closing on the lantern
		for y in 24:
			var v := y / 26.0
			dot(cx + int(k * sqrt(1.0 - v * v)), g - 83 - y, COPPER.lightened(0.24) if k < 6 else COPPER.darkened(0.26))
	if season == "winter":
		snow_cap(cx, g - 82, 26, 26)                       # over the ribs
	box(cx - 5, g - 115, 11, 8, STONE)
	box(cx + 3, g - 115, 3, 8, STONE.darkened(0.2))
	for k in 3:
		hall_window(cx - 4 + k * 3, g - 114, 2, 6, true)
	dome(cx, g - 115, 5, RegionBake.GOLD, 0.8)
	box(cx, g - 125, 1, 8, STEEL.lightened(0.4))


## The tenements of the old centre: a ministry is one of them, longer and cleaner.
func _culture(b: Dictionary) -> void:
	var x := int(b["x"])
	var w := int(b["w"])
	var g := s.ground
	var fake := b.duplicate()
	fake.merge({"h": 55, "storeys": 4, "tint": 0, "shop": false, "roof": 1}, true)
	_tenement(fake)
	var mid := x + w / 2
	uncover(mid - 14, mid + 14)
	box(mid - 11, g - 57, 22, 57, STUCCO.lightened(0.12))
	for k in 4:
		column(mid - 11 + k * 6 + (1 if k > 1 else 0), g - 46, 31, STONE)
	for st in 2:
		for k in 3:
			hall_window(mid - 7 + k * 6, g - 43 + st * 15, 2, 11, s.roll(k, st, 775) < 0.5)
	box(mid - 13, g - 49, 26, 3, STONE)
	pediment(mid, g - 57, 28, 7, STONE)
	box(mid - 11, g - 15, 22, 15, STONE.darkened(0.08))
	box(mid - 4, g - 13, 8, 13, Color(0.30, 0.18, 0.12))
	glow(mid - 3, g - 12, 6, 5, RegionBake.LIT)
	box(mid - 6, g - 1, 12, 1, STONE.darkened(0.2))
	if s.reach <= RegionScene.HALL_OPEN and not s.held:
		RegionUpkeep.shut_hall(self, x, w, mid - 13)


# --- the square and the river -------------------------------------------------------------

func trees() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var half := _half()
	var tones := leaves()
	for x in range(cx - half - 12, cx + half + 12):    # setts, laid in courses
		for k in s.road_top - g:
			if (x + k * 2) % 4 == 0:
				dot(x, g + k, path_tone.darkened(0.12))
	for side: int in [-1, 1]:
		street_tree(cx + side * (half + 7), 11, 14, tones)
		if half > 60:
			_bed(cx + side * 58 - 14, g + 2, 28)
	if half > 60:
		_kestrel(cx - 58, g + 2)
	_kiosk(_beside_plots(cx + half + 18), g + 4)
	if s.cols >= 600:
		_kiosk(_beside_plots(int(s.cols * 0.06)), g + 4)


## Where a kiosk meant for `x` can stand without hiding what a programme built.
func _beside_plots(x: int) -> int:
	for b in s.buildings:
		if int(b["kind"]) == RegionScene.Build.LOT and x + 24 > int(b["x"]) and x < int(b["x"]) + RegionLegacy.W + 2:
			x = int(b["x"]) + RegionLegacy.W + 3
	return x


func _bed(x: int, foot: int, w: int) -> void:
	box(x, foot, w, 2, STONE.darkened(0.12))
	if season == "winter":
		box(x + 1, foot - 2, w - 2, 2, SNOW)
		return
	box(x + 1, foot - 2, w - 2, 2, turf_tone.darkened(0.2))
	for i in range(1, w - 1):
		var c: Color = [Color(0.86, 0.22, 0.20), Color(0.98, 0.80, 0.22), Color(0.96, 0.94, 0.90)][(i / 3) % 3]
		if season == "autumn":
			c = Color(0.72, 0.42, 0.20)
		dot(x + i, foot - 3 - i % 2, c)


## The kestrel on its column, from which the square has its name.
func _kestrel(x: int, foot: int) -> void:
	box(x - 5, foot - 7, 11, 7, GRANITE)
	box(x - 6, foot - 8, 13, 1, GRANITE.lightened(0.3))
	column(x - 1, foot - 32, 25, GRANITE.lightened(0.14))
	var bird := ["....####.....", "...######....", "..#######....", "....######...", "....#######..", "....########.", "....########.", "....########.", ".....#######.", ".....######..", "......#####..", ".....#.#.###.", "....##.##.###"]
	for row in bird.size():
		for col in 13:
			if bird[row][col] == "#":
				dot(x - 6 + col, foot - 45 + row, Color(0.38, 0.52, 0.45) if col < 6 else Color(0.17, 0.27, 0.24))
	dot(x - 2, foot - 44, FRAME)
	box(x - 5, foot - 43, 2, 1, Color(0.92, 0.70, 0.24))


func _kiosk(x: int, foot: int) -> void:
	var c := Color(0.20, 0.42, 0.58)
	box(x, foot - 17, 22, 17, c)
	box(x + 18, foot - 17, 4, 17, c.darkened(0.2))
	box(x + 2, foot - 11, 12, 6, FRAME)
	box(x + 3, foot - 10, 10, 4, GLASS)
	glow(x + 3, foot - 10, 10, 4, RegionBake.LIT)
	box(x - 1, foot - 19, 24, 2, c.lightened(0.3) if season != "winter" else SNOW)
	box(x, foot - 25, 20, 7, Color(0.97, 0.80, 0.24))
	RegionDetails.text(img, x + 2, foot - 24, "CASH", ink(Color(0.16, 0.16, 0.20)), 1.0)


func front() -> void:
	quay(s.front, s.water_top - s.front, GRANITE)
	mirror(s.water_top, RIVER)
	# The embankment's railing, on the near kerb.
	var y := s.front
	for x in range(0, s.cols, 4):
		box(x, y - 5, 1, 5, Color(0.17, 0.22, 0.22))
	box(0, y - 6, s.cols, 1, Color(0.24, 0.31, 0.30))
	for x in range(18, s.cols, 74):
		box(x, y - 9, 6, 9, GRANITE.lightened(0.08))
		box(x + 4, y - 9, 2, 9, GRANITE.darkened(0.16))
		box(x - 1, y - 10, 8, 1, GRANITE.lightened(0.3) if season != "winter" else SNOW)
