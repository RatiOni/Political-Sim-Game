class_name FrontPageProps
extends RefCounted

## The story props of the front page's cut, painted onto a baked city still
## (`RegionBake`) after the town is drawn: a ballot queue, a tank, a march,
## a press pack. Same pixel scale and night palette as the town, so a prop
## reads as part of the street rather than a sticker on it. Pure functions
## of the scene: the same story always paints the same props.

const SKIN := Color(0.62, 0.50, 0.40)
const LEGS := Color(0.10, 0.10, 0.12)
const COATS: Array[Color] = [
	Color(0.28, 0.25, 0.22), Color(0.16, 0.18, 0.24), Color(0.36, 0.30, 0.22),
	Color(0.22, 0.24, 0.20), Color(0.40, 0.18, 0.15), Color(0.50, 0.48, 0.44),
]
const PAPER := Color(0.86, 0.84, 0.76)
const OLIVE := Color(0.26, 0.29, 0.18)
const TRACK := Color(0.07, 0.07, 0.07)
const SMOKE := Color(0.10, 0.09, 0.09)
const EMBER := Color(1.0, 0.45, 0.15)
const BANNER := Color(0.20, 0.32, 0.58)
const FLAG_A: Array[Color] = [Color(0.20, 0.45, 0.30), Color(0.90, 0.88, 0.80), Color(0.75, 0.22, 0.20)]
const FLAG_B := Color(0.18, 0.30, 0.62)
const HULL := Color(0.42, 0.14, 0.12)
const CABIN := Color(0.64, 0.62, 0.57)
const CRATES: Array[Color] = [Color(0.25, 0.40, 0.55), Color(0.70, 0.42, 0.16), Color(0.30, 0.45, 0.28), Color(0.55, 0.20, 0.17)]
const RISE := Color(0.40, 0.72, 0.36)
const FALL := Color(0.72, 0.30, 0.22)
const BOARD_FACE := Color(0.80, 0.77, 0.66)
const SUIT := Color(0.08, 0.08, 0.10)
const MIC := Color(0.24, 0.24, 0.26)
const VAN := Color(0.78, 0.76, 0.70)


## Paints `motif`'s props; returns the points where camera flashes go off.
static func paint(motif: String, img: Image, s: RegionScene, rising: bool) -> Array[Vector2i]:
	var flashes: Array[Vector2i] = []
	match motif:
		"ELECTION": election(img, s)
		"WAR": war(img, s)
		"INSURGENCY": insurgency(img, s)
		"CROWD": crowd(img, s)
		"SCANDAL": flashes = scandal(img, s)
		"CABINET": cabinet(img, s)
		"WORLD": world(img, s)
		"ECONOMY": economy(img, s, rising)
	return flashes


# --- shared -----------------------------------------------------------------

static func fill(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	RegionBake.fill(img, x, y, w, h, c)


## A standing figure ten pixels tall, feet on `foot`, as `RegionExtras` draws
## them live. `face` -1 or 1 puts an arm forward on that side.
static func figure(img: Image, x: int, foot: int, coat: Color, face: int = 0) -> void:
	var y := foot - 10
	fill(img, x, y, 2, 2, SKIN.darkened(0.3))
	fill(img, x, y + 2, 3, 4, coat)
	fill(img, x, y + 2, 1, 4, coat.lightened(0.12))
	fill(img, x, y + 6, 1, 4, LEGS)
	fill(img, x + 2, y + 6, 1, 4, LEGS)
	if face != 0:
		fill(img, x + (3 if face > 0 else -1), y + 3, 1, 2, coat.darkened(0.25))


## Sends the town's own passers-by elsewhere so a baked group reads clearly.
static func clear_street(s: RegionScene, from: int, to: int) -> void:
	s.people.assign(s.people.filter(func(p: Dictionary) -> bool: return float(p["x"]) < from or float(p["x"]) > to))


static func civic(s: RegionScene) -> Dictionary:
	for b in s.buildings:
		if int(b["kind"]) == RegionScene.Build.CIVIC:
			return b
	return {"x": int(s.cols * 0.26) - 22, "w": 44, "h": 52}


## Top of open sky in column x (the bake's sky mask).
static func sky_bottom(s: RegionScene, x: int) -> int:
	return int(roundf(s.sky_mask.get_pixel(clampi(x, 0, s.cols - 1), 0).r * s.h))


## A plume of smoke leaning downwind, darkening what is behind it.
static func plume(img: Image, s: RegionScene, x: int, base: int, tall: int, lean: float) -> void:
	for k in tall:
		var y := base - k
		var r := 2.0 + k * 0.16
		var cx := x + lean * k + sin(k * 0.21 + x) * 2.0
		for dx in range(int(-r), int(r) + 1):
			var edge := absf(dx) / r
			RegionBake.blend(img, int(cx) + dx, y, SMOKE, 0.55 * (1.0 - edge * edge) * (1.0 - float(k) / tall * 0.6))


static func glow(img: Image, x: int, y: int, r: int, c: Color, a: float) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d := Vector2(dx, dy).length() / r
			if d < 1.0:
				RegionBake.blend(img, x + dx, y + dy, c, a * (1.0 - d) * (1.0 - d))


# --- the eight stories --------------------------------------------------------

## Polling day: a queue out of the civic hall to a ballot box on a trestle
## by the door, a banner down the facade, bunting along the street.
static func election(img: Image, s: RegionScene) -> void:
	var b := civic(s)
	var x := int(b["x"])
	var w := int(b["w"])
	var top := s.ground - int(b["h"])
	var door := x + w / 2
	clear_street(s, x - 50, x + w + 20)
	# The banner hangs over the columns, gold-edged, with a white star.
	fill(img, door - 7, top + 6, 15, 20, BANNER)
	fill(img, door - 7, top + 6, 15, 1, RegionBake.GOLD)
	fill(img, door - 7, top + 25, 15, 1, RegionBake.GOLD)
	fill(img, door - 7, top + 6, 1, 20, BANNER.lightened(0.2))
	for p in [[0, -2], [-2, 0], [-1, 0], [0, 0], [1, 0], [2, 0], [-1, 1], [1, 1], [0, -1]]:
		RegionBake.dot(img, door + p[0], top + 14 + p[1], PAPER)
	for k in 5:
		RegionBake.dot(img, door - 6 + k * 3, top + 26, BANNER.darkened(0.3))
	# Bunting from the hall's flagpole to the first lamp right of it.
	var lamp := s.cols - 20
	for lx in s.lamps:
		if lx > x + w + 20:
			lamp = lx
			break
	for k in range(0, lamp - (x + w) + 1):
		var u := float(k) / float(lamp - (x + w))
		var y := top + 2 + int(10.0 * 4.0 * u * (1.0 - u))
		RegionBake.dot(img, x + w + k, y, RegionBake.IRON.lightened(0.35))
		if k % 4 == 1:
			var c: Color = [BANNER, RegionBake.GOLD, PAPER][(k / 4) % 3]
			fill(img, x + w + k, y + 1, 2, 2, c)
			RegionBake.dot(img, x + w + k, y + 3, c)
	# The trestle and box, right of the steps.
	var bx := x + w + 4
	fill(img, bx, s.ground - 4, 12, 1, RegionBake.BOARD.lightened(0.25))
	fill(img, bx + 1, s.ground - 3, 1, 3, RegionBake.BOARD)
	fill(img, bx + 10, s.ground - 3, 1, 3, RegionBake.BOARD)
	fill(img, bx + 3, s.ground - 10, 7, 6, PAPER)
	fill(img, bx + 8, s.ground - 10, 1, 6, PAPER.darkened(0.25))
	fill(img, bx + 4, s.ground - 10, 4, 1, LEGS)
	fill(img, bx + 5, s.ground - 8, 2, 2, RegionBake.GOLD)
	figure(img, bx + 12, s.ground + 1, COATS[1], -1)   # the clerk
	# The queue stretches back along the pavement, one with a paper.
	for i in 9:
		var qx := bx - 4 - i * 5
		if qx < 2:
			break
		figure(img, qx, s.ground + 3 + (i % 2), COATS[(i * 7 + 2) % COATS.size()], 1 if i == 0 else 0)
	fill(img, bx - 1, s.ground - 6, 2, 3, PAPER)


## The front: the ceasefire line in alarm-red dashes along the quay, a tank
## on the road, the town smouldering behind it.
static func war(img: Image, s: RegionScene) -> void:
	for f in s.fires:
		var fx := int(f["x"])
		glow(img, fx + 3, s.ground - 6, int(18.0 * float(f["size"])), EMBER, 0.35)
		plume(img, s, fx + 3, s.ground - 14, s.ground - 20, 0.35)
	plume(img, s, int(s.cols * 0.82), s.ground - 30, s.ground - 40, 0.30)
	# The line itself: dashes along the near kerb, the full width.
	for dx in range(0, s.cols, 9):
		fill(img, dx, s.front, 5, 2, UiPalette.BAD)
	# The tank, facing left, on the far lane.
	var tx := int(s.cols * 0.58)
	var ty := s.road_top + 6
	fill(img, tx, ty + 6, 38, 6, TRACK)
	for k in 7:
		fill(img, tx + 2 + k * 5, ty + 8, 3, 3, RegionBake.IRON.lightened(0.3))
	fill(img, tx + 1, ty + 1, 36, 6, OLIVE)
	fill(img, tx + 1, ty + 1, 36, 1, OLIVE.lightened(0.2))
	fill(img, tx + 1, ty + 5, 36, 1, OLIVE.darkened(0.35))
	fill(img, tx + 12, ty - 5, 15, 6, OLIVE.lightened(0.05))
	fill(img, tx + 12, ty - 5, 15, 1, OLIVE.lightened(0.3))
	fill(img, tx + 24, ty - 4, 3, 5, OLIVE.darkened(0.3))
	fill(img, tx - 12, ty - 3, 25, 2, OLIVE.lightened(0.1))   # the gun
	fill(img, tx - 12, ty - 3, 25, 1, OLIVE.lightened(0.3))
	fill(img, tx - 15, ty - 4, 3, 4, OLIVE.lightened(0.05))
	fill(img, tx + 18, ty - 8, 4, 3, OLIVE.lightened(0.15))     # hatch, a commander
	fill(img, tx + 19, ty - 10, 2, 2, SKIN.darkened(0.1))
	fill(img, tx + 31, ty + 2, 3, 3, PAPER.darkened(0.3))      # a hull number


## The mountains: one window lit high on the ridge where no one should be,
## and a patrol truck idling on the road below.
static func insurgency(img: Image, s: RegionScene) -> void:
	var best := int(s.cols * 0.8)
	for x in range(int(s.cols * 0.68), int(s.cols * 0.95)):
		if sky_bottom(s, x) < sky_bottom(s, best):
			best = x
	var y := sky_bottom(s, best) + 3
	fill(img, best - 6, y, 13, 7, RegionBake.RIDGE_NEAR.darkened(0.3))
	for i in 4:
		fill(img, best - 7 + i * 2, y - 1 - i, 15 - i * 4, 1, RegionBake.ROOF.darkened(0.5))
	fill(img, best + 3, y - 5, 2, 4, RegionBake.RIDGE_NEAR.darkened(0.3))
	glow(img, best, y + 3, 10, RegionBake.LIT, 0.45)
	fill(img, best - 1, y + 2, 3, 3, RegionBake.LIT)
	RegionBake.dot(img, best, y + 2, RegionBake.LIT.darkened(0.4))
	# The patrol: a canvas-backed truck, headlights on, a soldier at the tailgate.
	var tx := int(s.cols * 0.30)
	var ty := s.road_top + int(s.road_h * 0.45) + 1
	fill(img, tx, ty, 26, 7, OLIVE.darkened(0.1))
	fill(img, tx, ty - 6, 18, 7, OLIVE.lightened(0.12))
	for k in range(0, 18, 4):
		fill(img, tx + k, ty - 6, 1, 7, OLIVE.darkened(0.2))
	fill(img, tx + 19, ty - 4, 7, 5, OLIVE)
	fill(img, tx + 22, ty - 3, 3, 2, RegionBake.DARK_GLASS.lightened(0.2))
	fill(img, tx + 25, ty + 1, 1, 2, PAPER)
	for wx in [tx + 3, tx + 19]:
		fill(img, wx, ty + 6, 4, 4, TRACK)
		RegionBake.dot(img, wx + 1, ty + 7, RegionBake.IRON.lightened(0.4))
	glow(img, tx + 32, ty + 2, 6, RegionLife.LAMP, 0.25)
	figure(img, tx - 4, ty + 9, OLIVE.darkened(0.2), -1)


## A march down the middle of the road behind a long banner, placards up.
static func crowd(img: Image, s: RegionScene) -> void:
	var lead := int(s.cols * 0.36)
	var foot := s.road_top + 8
	var words := "WORK FOR ALL"
	var bw := RegionDetails.text_width(words) + 8
	for i in 22:
		var row := i % 3
		var mx := lead + (i / 3) * 8 + row * 3 - 4 + int(s.roll(i, 401) * 3.0)
		var f := foot + row * 4
		figure(img, mx, f, COATS[(i * 5 + 1) % COATS.size()], 0)
		if i % 4 == 1:
			var high := f - 19 - int(s.roll(i, 402) * 3.0)
			fill(img, mx + 1, high + 4, 1, 6, RegionBake.BOARD.lightened(0.2))
			fill(img, mx - 2, high, 7, 5, PAPER if i % 8 == 1 else FALL.lightened(0.1))
			fill(img, mx - 1, high + 2, 5, 1, LEGS if i % 8 == 1 else PAPER)
	# The banner in front, carried on two poles.
	var bx := lead - bw - 4
	var by := foot - 4
	for px in [bx + 1, bx + bw - 2]:
		figure(img, px - 1, foot + 4, COATS[1], 1)
		fill(img, px, by - 10, 1, 10, RegionBake.BOARD.lightened(0.2))
	fill(img, bx, by - 10, bw, 8, PAPER)
	fill(img, bx, by - 3, bw, 1, PAPER.darkened(0.3))
	RegionDetails.text(img, bx + 4, by - 9, words, FALL.darkened(0.1))


## The minister in the doorway, the press pack below the steps, lenses up.
## A minister on the steps under two lights, a few reporters with notebooks:
## a press call, with no camera flashes and no broadcast van.
static func cabinet(img: Image, s: RegionScene) -> void:
	var b := civic(s)
	var door := int(b["x"]) + int(b["w"]) / 2
	clear_street(s, door - 30, door + 30)
	glow(img, door, s.ground - 8, 14, RegionBake.LIT, 0.4)
	figure(img, door - 1, s.ground - 2, SUIT, 0)
	fill(img, door, s.ground - 10, 1, 4, PAPER)
	for i in 4:
		var px: int = door + [-18, -11, 10, 17][i]
		var face := 1 if px < door else -1
		figure(img, px, s.ground + 3 + (i % 2), COATS[(i * 5) % COATS.size()], face)
		fill(img, px + (2 if face > 0 else -1), s.ground - 4 + (i % 2), 2, 2, PAPER)  # a notebook


static func scandal(img: Image, s: RegionScene) -> Array[Vector2i]:
	var b := civic(s)
	var door := int(b["x"]) + int(b["w"]) / 2
	clear_street(s, door - 40, door + 40)
	# Two television lights on stands, washing the doorway cold white.
	glow(img, door, s.ground - 8, 18, RegionBake.LIT_COOL, 0.55)
	for lx in [door - 32, door + 30]:
		var head := s.ground - 16
		fill(img, lx, head + 2, 1, 15, RegionBake.IRON.lightened(0.4))
		RegionBake.dot(img, lx - 1, s.ground + 1, RegionBake.IRON.lightened(0.4))
		RegionBake.dot(img, lx + 1, s.ground + 1, RegionBake.IRON.lightened(0.4))
		fill(img, lx - 1, head, 3, 2, RegionBake.IRON.lightened(0.2))
		fill(img, lx + (2 if lx < door else -1), head, 1, 2, PAPER.lightened(0.5))
	figure(img, door - 1, s.ground - 2, SUIT, 0)
	fill(img, door, s.ground - 10, 1, 4, PAPER)   # a white shirt front
	var flashes: Array[Vector2i] = []
	var spots := [-24, -19, -14, -9, 10, 15, 20, 25]
	for i in spots.size():
		var px: int = door + spots[i]
		var foot := s.ground + 3 + (i % 2)
		var face := 1 if spots[i] < 0 else -1
		figure(img, px, foot, COATS[(i * 3) % COATS.size()], face)
		var lens := px + (3 if face > 0 else -3)
		if i % 3 != 2:
			fill(img, lens, foot - 9, 3, 2, LEGS)
			RegionBake.dot(img, lens + (2 if face > 0 else 0), foot - 9, RegionBake.LIT_COOL)
			flashes.append(Vector2i(lens + 1, foot - 10))
		else:   # a microphone on a boom over the pack
			for k in 8:
				RegionBake.dot(img, px + 1 + face * k, foot - 12 - k / 2, RegionBake.IRON.lightened(0.4))
			fill(img, px + 1 + face * 8 - 1, foot - 18, 3, 3, MIC)
	# The outside-broadcast van at the kerb, its dish up.
	var vx := door + 34
	var vy := s.road_top + 2
	fill(img, vx, vy - 8, 28, 10, VAN)
	fill(img, vx, vy - 8, 28, 1, VAN.lightened(0.2))
	fill(img, vx + 22, vy - 5, 5, 3, RegionBake.DARK_GLASS.lightened(0.2))
	fill(img, vx + 2, vy - 4, 10, 3, BANNER)
	RegionDetails.text(img, vx + 3, vy - 6, "TV", PAPER)
	for wx in [vx + 3, vx + 20]:
		fill(img, wx, vy + 1, 4, 3, TRACK)
	fill(img, vx + 8, vy - 10, 2, 2, RegionBake.IRON.lightened(0.3))
	for k in 5:
		fill(img, vx + 5 + k, vy - 16 + k, 1, 6 - k, VAN.darkened(0.15))
	RegionBake.dot(img, vx + 9, vy - 15, RegionBake.IRON.lightened(0.5))
	return flashes


## Diplomacy at the port: two foreign flags on the quay and a ship alongside.
static func world(img: Image, s: RegionScene) -> void:
	var q := s.road_top - 1
	for k in 2:
		var fx := int(s.cols * (0.60 + k * 0.10))
		fill(img, fx, q - 40, 1, 40, RegionBake.IRON.lightened(0.45))
		RegionBake.dot(img, fx, q - 41, RegionBake.GOLD)
		if k == 0:
			for band in 3:
				fill(img, fx + 1, q - 39 + band * 3, 13, 3, FLAG_A[band])
		else:
			fill(img, fx + 1, q - 39, 13, 9, FLAG_B)
			fill(img, fx + 5, q - 39, 2, 9, RegionBake.GOLD)
			fill(img, fx + 1, q - 35, 13, 2, RegionBake.GOLD)
	# The ship: a red hull, a white bridge aft, containers forward.
	var sx := int(s.cols * 0.06)
	var wl := s.water_top + 15
	var len := 120
	for row in 8:
		var inset := row / 2
		fill(img, sx + inset, wl - 8 + row, len - inset * 2 - (8 - row), 1, HULL.darkened(0.06 * row))
	fill(img, sx, wl - 9, len - 8, 1, PAPER.darkened(0.2))
	fill(img, sx + 10, wl - 4, len - 22, 1, PAPER.darkened(0.45))
	for c in 12:
		var tier := 1 + int(s.roll(c, 411) * 2.5)
		for tr in tier:
			fill(img, sx + 26 + c * 7, wl - 14 - tr * 5, 6, 4, CRATES[(c + tr * 3) % CRATES.size()])
	fill(img, sx + 6, wl - 26, 16, 17, CABIN)
	fill(img, sx + 4, wl - 28, 20, 2, CABIN.lightened(0.1))
	for wy in [wl - 24, wl - 19, wl - 14]:
		for wx in range(sx + 8, sx + 20, 3):
			RegionBake.dot(img, wx, wy, RegionBake.LIT)
	fill(img, sx + 12, wl - 34, 4, 6, HULL)
	fill(img, sx + 12, wl - 34, 4, 1, PAPER)


## The works and a hoarding with the month's step chart, rising or falling.
## The works and a hoarding with the month's step chart, rising or falling,
## lit from its top rail like the shopfronts below it.
static func economy(img: Image, s: RegionScene, rising: bool) -> void:
	var bw := 58
	var bh := 30
	var bx := int(s.cols * 0.06)
	var by := s.ground - 64
	for lx in [bx + 8, bx + bw - 10]:
		fill(img, lx, by + bh, 2, s.ground - by - bh, RegionBake.IRON.lightened(0.2))
	fill(img, bx - 1, by - 1, bw + 2, bh + 2, RegionBake.IRON.lightened(0.3))
	RegionBake.gradient(img, bx, by, bw, by + bh, BOARD_FACE, BOARD_FACE.darkened(0.45), 5)
	for k in 3:   # lamps on the hoarding's top rail
		fill(img, bx + 8 + k * 20, by - 3, 3, 2, RegionLife.LAMP)
	var c := RISE if rising else FALL
	RegionDetails.text(img, bx + 3, by + 3, "KRON", RegionBake.IRON, 0.9)
	var steps := [1, 4, 3, 7, 10, 15] if rising else [15, 12, 13, 8, 5, 2]
	var x0 := bx + 4
	var floor_y := by + bh - 4
	fill(img, x0, floor_y + 1, bw - 8, 1, RegionBake.IRON.lightened(0.2))
	var prev := floor_y - int(steps[0])
	for i in steps.size():
		var y: int = floor_y - int(steps[i])
		var sx := x0 + i * 7
		fill(img, sx, y + 2, 7, maxi(0, floor_y - y - 1), c.darkened(0.45))
		fill(img, sx, mini(prev, y), 2, absi(prev - y) + 2, c)
		fill(img, sx, y, 7, 2, c)
		prev = y
	# The arrowhead past the last step, pointing the way the month went.
	var tip := x0 + steps.size() * 7
	var last: int = floor_y - int(steps[-1])
	for k in 4:
		var dy := -k if rising else k
		fill(img, tip + k, last + dy - (3 - k) + 1, 1, (3 - k) * 2, c)
