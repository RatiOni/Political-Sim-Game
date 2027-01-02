extends RefCounted
## Everything in the square that stands still, painted once into a picture of one
## pixel to the authoring unit: the house fronts, the trees, the Assembly (the
## yellow and white one of Vashtera's own picture), its steps and the paving.
## The sky, the flag, the lamps and the people are drawn over and under it live.

const WALL := Color(0.90, 0.72, 0.38)
const WHITE := Color(0.93, 0.90, 0.80)
const COPPER := Color(0.34, 0.60, 0.48)
const LIT := Color(1.0, 0.80, 0.44)
const GLASS := Color(0.17, 0.24, 0.34)
const SLATE := Color(0.33, 0.36, 0.42)
const LEAF := Color(0.27, 0.44, 0.20)
const IRON := Color(0.13, 0.15, 0.16)
const PAVING := Color(0.60, 0.56, 0.49)
## House fronts: plaster, roof.
const FRONTS := [[Color(0.88, 0.80, 0.62), Color(0.33, 0.36, 0.42)], [Color(0.86, 0.68, 0.40), Color(0.50, 0.26, 0.20)],
	[Color(0.80, 0.78, 0.72), Color(0.30, 0.44, 0.40)], [Color(0.78, 0.56, 0.44), Color(0.33, 0.36, 0.42)]]
const AWNINGS := [Color(0.62, 0.20, 0.18), Color(0.20, 0.40, 0.34), Color(0.22, 0.32, 0.54)]
const GROUND := 281
const HOUSE := 46
## Where the paving's joints meet.
const VANISH := Vector2(320, 208)
const COLUMNS := [156, 196, 236, 276, 350, 390, 430, 470]

static var _made := {}

var image: Image
var from := 0
## Panes that can be lit after dark, in authoring units.
var panes: Array[Rect2] = []


## The picture that reaches from `left` to `right` and down to `bottom`, and the
## texture of it. One is kept: a window resized makes another.
static func of(left: float, right: float, bottom: float) -> Dictionary:
	var key := Vector3i(floori(left), ceili(right), ceili(bottom))
	if _made.get("key") != key:
		var plate := new()
		plate.from = key.x
		plate.image = Image.create_empty(key.y - key.x, key.z, false, Image.FORMAT_RGBA8)
		plate._paint()
		_made = {"key": key, "texture": ImageTexture.create_from_image(plate.image), "lit": plate._lit(), "skyline": plate._skyline(),
			"at": Rect2(key.x, 0, key.y - key.x, key.z)}
	return _made


## How far down the sky reaches in each column, as a share of the height.
func _skyline() -> ImageTexture:
	var line := Image.create_empty(image.get_width(), 1, false, Image.FORMAT_RF)
	for x in image.get_width():
		var y := 0
		while y < GROUND and image.get_pixel(x, y).a < 0.5:
			y += 1
		line.set_pixel(x, 0, Color(float(y) / image.get_height(), 0, 0))
	return ImageTexture.create_from_image(line)


func _paint() -> void:
	_paving()
	var n := 0
	for x in range(floori(from / float(HOUSE)) * HOUSE, from + image.get_width(), HOUSE):
		if x < 60 or x > 534:           # as far as the wings, which stand before them
			_house(x, n)
		n += 1
	for x: int in [34, 52, 590, 606]:
		_tree(x, GROUND + 1, 17)
	_wing(60, 152)
	_wing(488, 580)
	_portico()
	_attic()
	_drum_and_dome()
	_gable()
	_steps()
	for x: int in [96, 544]:
		_hedge(x)


## The same picture's windows after dark: only the glass still to be seen is lit,
## so nothing shines through a tree, a column or what stands in a shop.
func _lit() -> ImageTexture:
	var glow := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	for i in panes.size():
		var pane := panes[i]
		if (i * 7 + int(pane.position.x)) % 5 > 1 and pane.size.x < 20.0:
			continue
		for y in range(int(pane.position.y), int(pane.end.y)):
			for x in range(maxi(int(pane.position.x) - from, 0), mini(int(pane.end.x) - from, image.get_width())):
				var c := image.get_pixel(x, y)
				if c.b > c.r and c.b > c.g:
					glow.set_pixel(x, y, LIT)
	return ImageTexture.create_from_image(glow)


func _box(x: float, y: float, w: float, h: float, c: Color) -> void:
	image.fill_rect(Rect2i(roundi(x) - from, roundi(y), roundi(w), roundi(h)), c)


func _dot(x: int, y: int, c: Color) -> void:
	if x >= from and x < from + image.get_width() and y >= 0 and y < image.get_height():
		image.set_pixel(x - from, y, c)


static func _noise(x: int, y: int) -> float:
	return absi(hash(Vector2i(x, y))) % 1000 / 1000.0


## A wall with worn stones: a few a shade off the rest, in courses.
func _masonry(x: int, y: int, w: int, h: int, c: Color, course := 6) -> void:
	_box(x, y, w, h, c)
	for row in ceili(h / float(course)):
		var top := y + row * course
		_box(x, top, w, 1, c.darkened(0.07))
		for k in range(0, w, 12):
			if _noise(x + k, top) > 0.72:
				var at := k + (6 if row % 2 else 0)
				_box(x + at, top + 1, mini(11, w - at), mini(course - 1, y + h - top - 1), c.darkened(0.05) if _noise(top, x + k) > 0.5 else c.lightened(0.08))


## A framed window with a light on its glass; `lit` lets it burn after dark.
func _window(x: int, y: int, w: int, h: int, trim: Color, lit := true) -> void:
	_box(x - 1, y - 1, w + 2, h + 2, trim)
	_box(x - 2, y + h + 1, w + 4, 1, trim.darkened(0.25))
	_box(x - 1, y + h, w + 2, 1, trim.lightened(0.15))
	_box(x, y, w, h, GLASS)
	_box(x, y, w, 1, GLASS.darkened(0.4))
	_box(x, y + 1, 1, maxi(1, h / 2 - 1), Color(0.48, 0.60, 0.70))
	if w >= 5:
		_box(x + w / 2, y, 1, h, trim.darkened(0.12))
	_box(x, y + h / 2, w, 1, trim.darkened(0.12))
	if lit:
		panes.append(Rect2(x, y, w, h))


func _house(x: int, n: int) -> void:
	var kind: Array = FRONTS[posmod(n * 3 + n / 3, FRONTS.size())]
	var wall: Color = kind[0]
	var roof: Color = kind[1]
	var tall: int = [0, 9, 4, 13][posmod(n * 5, 4)]
	var top := 211 - tall
	var w := HOUSE
	_masonry(x, top, w, GROUND - top, wall)
	_box(x, top, 1, GROUND - top, wall.lightened(0.22))
	_box(x + w - 2, top, 2, GROUND - top, wall.darkened(0.30))
	# The roof: slates in rows, lit from the left, dormers and a chimney.
	for row in 15:
		var inset := row / 4
		var y := top - 3 - row
		_box(x - 1 + inset, y, w + 2 - inset * 2, 1, roof.lightened(0.10) if row % 3 == 2 else roof)
		_box(x + w - 6 - inset, y, 7, 1, roof.darkened(0.22))
		if row % 3 == 1:
			for k in range(inset + row % 2 * 3, w - inset, 6):
				_dot(x + k, y, roof.darkened(0.28))
	_box(x + 3, top - 18, w - 6, 1, roof.darkened(0.35))
	for dx: int in [10, 29]:
		_box(x + dx - 2, top - 14, 10, 11, WHITE.darkened(0.08))
		_box(x + dx - 3, top - 15, 12, 2, roof.darkened(0.3))
		_window(x + dx, top - 12, 6, 8, WHITE.darkened(0.08))
	_box(x + 20 + n % 3 * 2, top - 25, 6, 10, Color(0.55, 0.30, 0.24))
	_box(x + 24 + n % 3 * 2, top - 25, 2, 10, Color(0.40, 0.21, 0.17))
	_box(x + 19 + n % 3 * 2, top - 26, 8, 2, WHITE.darkened(0.2))
	# The cornice and its shadow, then the floors.
	_box(x - 1, top - 3, w + 2, 3, WHITE.darkened(0.04))
	_box(x - 1, top - 1, w + 2, 1, WHITE.darkened(0.35))
	_box(x, top, w, 2, wall.darkened(0.28))
	var y := top + 6
	while y + 12 < GROUND - 21:
		for dx: int in [6, 20, 34]:
			_window(x + dx, y, 6, 10, WHITE)
			if posmod(n + dx, 3) == 0:            # a balcony
				_box(x + dx - 3, y + 8, 12, 1, IRON)
				for k in range(0, 12, 2):
					_box(x + dx - 3 + k, y + 8, 1, 4, IRON)
				_box(x + dx - 3, y + 12, 12, 1, IRON.lightened(0.15))
		y += 17
	# The street floor: a shop under its awning and the house door.
	_box(x, GROUND - 21, w, 2, WHITE.darkened(0.12))
	_box(x, GROUND - 19, w, 19, wall.darkened(0.30))
	_box(x + 4, GROUND - 13, 25, 11, GLASS)
	panes.append(Rect2(x + 4, GROUND - 13, 25, 11))
	for k: int in [4, 12, 20, 28]:
		_box(x + k, GROUND - 13, 1, 12, WHITE.darkened(0.25))
	for k in 5:                                    # what is in the window
		_box(x + 6 + k * 5, GROUND - 5 - k % 2, 3, 3 + k % 2, [Color(0.70, 0.42, 0.26), Color(0.78, 0.74, 0.60), Color(0.36, 0.48, 0.36)][(k + n) % 3])
	var cloth: Color = AWNINGS[posmod(n, 3)]
	for k in 14:
		_box(x + 2 + k * 2, GROUND - 18, 2, 5 + k % 2, cloth if k % 2 else WHITE.darkened(0.06))
	_box(x + 2, GROUND - 18, 28, 1, cloth.darkened(0.3))
	_box(x + 34, GROUND - 17, 8, 17, Color(0.25, 0.17, 0.12))
	_box(x + 35, GROUND - 16, 6, 3, GLASS.lightened(0.2))
	_box(x + 40, GROUND - 8, 1, 1, Color(0.85, 0.68, 0.30))


## A tree in leaf: clumps lit from the upper left.
func _tree(x: int, foot: int, r: int) -> void:
	_box(x - 1, foot - r, 4, r, Color(0.30, 0.21, 0.14))
	_box(x - 1, foot - r, 1, r, Color(0.44, 0.32, 0.21))
	var mid := foot - r - 10
	for py in range(mid - r, mid + r):
		for px in range(x - r, x + r + 1):
			var d := Vector2(px - x, (py - mid) * 1.1) / r
			var ragged := d.length() + (_noise(px / 2, py / 2) - 0.5) * 0.34
			if ragged > 1.0:
				continue
			var light := -d.x * 0.5 - d.y * 0.8 + (_noise(px / 3, py / 3 + 7) - 0.5) * 1.1
			_dot(px, py, LEAF.lightened(0.24) if light > 0.5 else LEAF.lightened(0.08) if light > 0.05 else LEAF.darkened(0.16) if light > -0.45 else LEAF.darkened(0.38))


func _hedge(x: int) -> void:
	for px in range(x - 34, x + 35):
		for py in range(GROUND - 9, GROUND + 1):
			if py > GROUND - 8 or _noise(px / 2, 3) > 0.4:
				_dot(px, py, LEAF.darkened(0.30) if _noise(px / 2, py / 2) > 0.55 or py > GROUND - 3 else LEAF.lightened(0.05))


func _wing(x: int, x1: int) -> void:
	var w := x1 - x
	_masonry(x, 190, w, 72, WALL)
	_box(x + w - 3 if x > 320 else x, 190, 3, 72, WALL.darkened(0.25) if x > 320 else WALL.lightened(0.2))
	# A rusticated foot, the string course, the cornice with its teeth and the balustrade.
	_masonry(x - 2, 244, w + 4, GROUND - 244, WHITE.darkened(0.16), 7)
	_box(x - 3, 242, w + 6, 2, WHITE)
	_box(x - 3, 244, w + 6, 1, WHITE.darkened(0.42))
	_box(x - 4, 186, w + 8, 4, WHITE)
	_box(x - 4, 190, w + 8, 1, WALL.darkened(0.42))
	for k in range(x - 3, x1 + 3, 4):
		_box(k, 188, 2, 2, WHITE.darkened(0.28))
	_box(x - 4, 180, w + 8, 2, WHITE.lightened(0.2))
	for k in range(x - 3, x1 + 3, 4):
		_box(k, 182, 2, 4, WHITE.darkened(0.10))
		_box(k + 2, 182, 2, 4, WHITE.darkened(0.46))
	for k in 4:
		var wx := x + 9 + k * 21
		# Tall windows under their own small gables, the basement's under them.
		_window(wx, 204, 9, 28, WHITE)
		_box(wx - 3, 200, 15, 2, WHITE)
		_box(wx - 1, 198, 11, 2, WHITE.darkened(0.05))
		_box(wx + 2, 196, 5, 2, WHITE.darkened(0.10))
		_box(wx - 3, 202, 15, 1, WALL.darkened(0.35))
		_window(wx + 1, 252, 7, 10, WHITE.darkened(0.3))


func _portico() -> void:
	# In the shade behind the columns: the wall, tall windows and the great door.
	_masonry(140, 166, 360, 96, WALL.darkened(0.34))
	_box(140, 166, 360, 6, WALL.darkened(0.58))
	for x: int in [177, 217, 257, 373, 413, 453]:
		_window(x, 186, 12, 46, WHITE.darkened(0.30))
		_box(x - 3, 181, 18, 3, WHITE.darkened(0.34))
	var wood := Color(0.34, 0.20, 0.12)
	_box(297, 188, 46, 74, WHITE.darkened(0.24))
	_box(294, 184, 52, 4, WHITE.darkened(0.12))
	_box(301, 192, 38, 70, wood)
	_box(301, 192, 38, 14, GLASS)
	for k in range(301, 340, 6):
		_box(k, 192, 1, 14, WHITE.darkened(0.3))
	panes.append(Rect2(301, 192, 38, 14))
	_box(319, 206, 2, 56, wood.darkened(0.55))
	for x: int in [304, 323]:
		for y: int in [210, 228, 245]:
			_box(x, y, 13, 14, wood.darkened(0.35))
			_box(x + 1, y + 1, 12, 13, wood.lightened(0.12))
			_box(x + 2, y + 2, 10, 11, wood)
	for x: int in [316, 322]:
		_box(x, 234, 2, 5, Color(0.90, 0.72, 0.32))
	# Eight columns, each fluted, lit on its left.
	for x: int in COLUMNS:
		_box(x + 15, 172, 5, 90, WALL.darkened(0.55))      # its shadow on the wall
		for k in 14:
			var tone := WHITE.lightened(0.35) if k in [2, 3] else WHITE if k < 8 else WHITE.darkened(0.16) if k < 11 else WHITE.darkened(0.34)
			_box(x + k, 172, 1, 84, tone.darkened(0.11) if k % 3 == 1 else tone)
		_box(x - 1, 170, 16, 2, WHITE.darkened(0.16))
		_box(x - 2, 166, 18, 4, WHITE)
		_box(x - 2, 169, 18, 1, WHITE.darkened(0.3))
		_box(x - 1, 256, 16, 2, WHITE)
		_box(x - 2, 258, 18, 4, WHITE.darkened(0.12))
	# The entablature.
	_box(132, 152, 376, 14, WHITE.darkened(0.03))
	_box(132, 157, 376, 1, WHITE.darkened(0.22))
	for k in range(140, 500, 20):
		_box(k, 159, 8, 4, WHITE.darkened(0.12))
	_box(130, 150, 380, 3, WHITE.lightened(0.3))
	_box(132, 165, 376, 1, WHITE.darkened(0.45))
	for k in range(133, 506, 5):
		_box(k, 153, 3, 2, WHITE.darkened(0.28))


## The building's own top storey, set back behind the great cornice, and the
## square base on it that carries the drum: the dome stands on these, and the
## gable is only the porch's, in front.
func _attic() -> void:
	_masonry(150, 133, 340, 17, WALL.darkened(0.06))
	_box(487, 133, 3, 17, WALL.darkened(0.28))
	_box(147, 130, 346, 3, WHITE)
	_box(147, 133, 346, 1, WALL.darkened(0.42))
	for x: int in [160, 182, 204, 428, 450, 472]:
		_window(x, 138, 8, 7, WHITE.darkened(0.06))
	_masonry(246, 122, 148, 28, WHITE.darkened(0.14), 7)
	_box(246, 122, 2, 28, WHITE.lightened(0.15))
	_box(390, 122, 4, 28, WHITE.darkened(0.36))
	_box(243, 119, 154, 3, WHITE)
	_box(243, 122, 154, 1, WHITE.darkened(0.42))


## The porch stands forward over the four middle columns: its own length of the
## cornice, and the gable on that.
func _gable() -> void:
	_box(414, 151, 5, 15, WHITE.darkened(0.34))          # the shade it throws beside it
	_box(226, 152, 188, 15, WHITE.lightened(0.12))
	_box(226, 157, 188, 1, WHITE.darkened(0.18))
	_box(226, 166, 188, 1, WHITE.darkened(0.48))
	for k in range(234, 408, 20):
		_box(k, 159, 8, 4, WHITE.darkened(0.08))
	_box(223, 149, 194, 4, WHITE.lightened(0.35))
	for k in range(225, 414, 5):
		_box(k, 153, 3, 2, WHITE.darkened(0.26))
	for row in 24:
		var half := 95.0 * (row + 1) / 24.0
		var y := 125 + row
		_box(320 - half, y, half * 2 + 3, 1, WHITE.darkened(0.40))   # its shade on the base behind
		_box(320 - half, y, half * 2, 1, WHITE.lightened(0.12))
		if half > 14.0 and row < 22:
			_box(320 - half + 12, y, half * 2 - 24, 1, WALL.darkened(0.16))
			_box(320 - half + 11, y, 3, 1, WHITE.darkened(0.42))
	# The arms in it: a sun between two sheaves.
	var gold := Color(0.93, 0.74, 0.32)
	for r in range(-4, 5):
		var s := roundi(sqrt(16.0 - r * r))
		_box(320 - s, 140 + r, s * 2 + 1, 1, gold)
	for k: int in [-11, -8, 8, 11]:
		_box(320 + k, 136 + absi(k) - 8, 2, 9 - absi(k) + 8, gold.darkened(0.15))


func _drum_and_dome() -> void:
	_box(262, 120, 116, 4, WHITE)
	_box(262, 123, 116, 1, WHITE.darkened(0.35))
	for x in range(266, 374):
		var side := (x - 320) / 54.0
		_box(x, 97, 1, 23, WALL.lightened(0.12).darkened(clampf(0.05 + side * 0.30, 0.0, 0.4)))
	for k in 8:
		var x := 270 + k * 13
		if k < 7:
			_window(x + 4, 102, 6, 14, WHITE.darkened(0.1 + k * 0.03))
			_box(x + 5, 100, 4, 1, WHITE.darkened(0.1))
		_box(x - 1, 97, 3, 23, WHITE.darkened(k * 0.035))
		_box(x + 1, 97, 1, 23, WHITE.darkened(0.24 + k * 0.03))
	_box(260, 93, 120, 4, WHITE)
	_box(260, 96, 120, 1, WHITE.darkened(0.38))
	# The dome: copper gone green, ribbed, lit from the left.
	for y in range(48, 93):
		var half := 62.0 * sqrt(maxf(0.0, 1.0 - pow((94.0 - y) / 46.0, 2.0)))
		for x in range(ceili(320 - half), floori(320 + half) + 1):
			var u := (x - 320) / maxf(half, 1.0)
			var light := 0.62 - absf(u + 0.42) * 0.72 + (94 - y) * 0.004
			light += 0.06 if (x + y) % 2 else -0.06         # the tones break into each other
			var tone := COPPER.lightened(0.34) if light > 0.55 else COPPER.lightened(0.14) if light > 0.36 else COPPER if light > 0.12 else COPPER.darkened(0.20) if light > -0.14 else COPPER.darkened(0.38)
			var rib := asin(clampf(u, -1.0, 1.0)) / PI * 12.0
			if absf(rib - roundf(rib)) < 0.5 * 12.0 / PI / maxf(half, 4.0):
				tone = tone.darkened(0.20)
			_dot(x, y, tone)
	_box(306, 48, 28, 3, WHITE)
	_box(311, 38, 18, 10, WHITE.darkened(0.06))
	for k: int in [313, 318, 323]:
		_box(k, 40, 3, 7, GLASS)
	_box(326, 38, 3, 10, WHITE.darkened(0.3))
	_box(309, 36, 22, 2, WHITE.lightened(0.2))
	for k in 5:
		_box(312 + k * 2, 35 - k, 16 - k * 4, 1, COPPER.darkened(0.05 * k))


func _steps() -> void:
	for i in 7:
		var half := 184 + i * 6
		var y := 262 + i * 3
		_box(320 - half, y, half * 2, 1, WHITE.lightened(0.25))
		_box(320 - half, y + 1, half * 2, 2, WHITE.darkened(0.14 + i * 0.02))
		_box(320 - half, y + 2, half * 2, 1, WHITE.darkened(0.36))
	for x: int in [112, 500]:                       # the plinths at their ends
		_box(x, 258, 28, 24, WHITE.darkened(0.10))
		_box(x - 2, 255, 32, 4, WHITE)
		_box(x - 2, 258, 32, 1, WHITE.darkened(0.4))
		_box(x + 24, 259, 4, 23, WHITE.darkened(0.30))
		_box(x + 4, 263, 17, 14, WHITE.darkened(0.20))
		_box(x + 5, 264, 16, 13, WHITE.darkened(0.04))


## Slabs running away to the steps, each its own shade, a paler way to the door.
func _paving() -> void:
	var deep := 30.0
	for y in range(GROUND, image.get_height()):
		var drop := y + 0.5 - VANISH.y
		var far := 7600.0 / drop
		var row := floori(far / 8.0)
		var joint := floori(7600.0 / (drop + 1.0) / 8.0) != row
		var wide := deep * drop / 150.0
		var shift := 0.5 if row % 2 else 0.0
		var first := floori((from - VANISH.x) / wide + shift)
		var last := ceili((from + image.get_width() - VANISH.x) / wide + shift)
		for k in range(first, last + 1):
			var x0 := roundi(VANISH.x + (k - shift) * wide)
			var x1 := roundi(VANISH.x + (k + 1 - shift) * wide)
			var tone := PAVING.darkened((_noise(k, row) - 0.3) * 0.16)
			if absf(k + 0.5 - shift) < 3.1:
				tone = tone.lightened(0.20)
			elif absf(k + 0.5 - shift) < 4.1:
				tone = tone.darkened(0.16)
			if joint:
				tone = tone.darkened(0.22)
			_box(x0, y, x1 - x0, 1, tone)
			if not joint:
				_box(x0, y, 1, 1, tone.darkened(0.22))
				if _noise(k * 7 + y, row) > 0.86:
					_box(x0 + 2 + roundi(_noise(y, k) * (wide - 6.0)), y, 2, 1, tone.darkened(0.10))
	# The shade at the foot of the buildings.
	for y in range(GROUND, GROUND + 5):
		for x in range(from, from + image.get_width()):
			if (x + y) % 2 == 0 or y < GROUND + 2:
				_dot(x, y, image.get_pixel(x - from, y).darkened(0.26))
