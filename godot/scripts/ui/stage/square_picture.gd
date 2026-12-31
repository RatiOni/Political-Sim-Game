extends RefCounted
## The square outside the Assembly, painted for DeskView (640 x 420). The
## crowd is seen from behind, facing the steps, with its banner.
## data: heads (int), banner (String), daylight (0..1), still (bool), speaking
## (bool), spoken (bool: a fifth have gone home). Records the figures drawn as
## the view's "figures" meta.

const Square = preload("res://scripts/native/presentation/stage/square.gd")
const STONE := Color(0.62, 0.56, 0.44)
const BURGUNDY := Color("#7a2232")
const CREAM := Color("#d8cfb4")
const GOLD := Color("#c9962e")
const COATS: Array[Color] = [
	Color(0.55, 0.22, 0.18), Color(0.22, 0.32, 0.52), Color(0.58, 0.44, 0.20),
	Color(0.26, 0.42, 0.30), Color(0.46, 0.30, 0.46), Color(0.50, 0.48, 0.44),
]
## One pixel of the banner's lettering, in authoring units (two art pixels).
const LETTER := 4.0
## At banner size the map's 3x5 letters read V as Y, W as H and N as a box,
## so these are drawn five wide.
const WIDE := {"M": [17, 27, 21, 17, 17], "N": [17, 25, 21, 19, 17], "V": [17, 17, 17, 10, 4], "W": [17, 17, 21, 21, 10]}


static func paint(v: DeskView, t: float, d: Dictionary) -> void:
	var clock := 0.0 if bool(d.get("still", false)) else t
	var day := float(d.get("daylight", 1.0))
	_sky(v, day)
	_town(v, day)
	_assembly(v, clock, day)
	_ground(v, day)
	if bool(d.get("speaking", false)):
		v.figure(306.0, 262.0, _lit(CREAM, day), "point", clock, 46.0)
	_crowd(v, clock, day, int(d.get("heads", 12)), String(d.get("banner", "")), bool(d.get("spoken", false)))


static func _lit(c: Color, day: float) -> Color:
	return c.darkened(0.45 * (1.0 - day))


## The open sky beside the Assembly in columns, [from x, to x, down to y], each
## ending on the roofs, dome or flag so the glyph accent never stops in mid-air.
const SKY_COLUMNS := [[130, 232, 150], [232, 258, 140], [258, 270, 66], [270, 296, 51], [296, 310, 48],
	[310, 319, 38], [319, 351, 8], [351, 370, 54], [370, 382, 66], [382, 408, 140], [408, 510, 150]]


static func _sky(v: DeskView, day: float) -> void:
	var high := Color(0.05, 0.06, 0.14).lerp(Color(0.34, 0.50, 0.70), day)
	var low := Color(0.20, 0.13, 0.20).lerp(Color(0.80, 0.70, 0.56), day)
	for i in 10:
		var y := lerpf(v.top, 282.0, i / 10.0)
		v.rect(v.left, y, v.right - v.left, (282.0 - v.top) / 10.0 + 1.0, high.lerp(low, i / 9.0))
	if day < 0.5:
		for i in 40:
			var x := v.left + fposmod(i * 137.0, v.right - v.left)
			v.rect(x, v.top + fposmod(i * 59.0, 150.0), 2, 2, Color(0.85, 0.86, 0.95, 1.0 - day * 2.0))
	v.accent(v.left, v.top, 130.0 - v.left, 180.0 - v.top)  # down to the wing's roof
	v.accent(510.0, v.top, v.right - 510.0, 180.0 - v.top)
	for c in SKY_COLUMNS:
		v.accent(c[0], v.top, c[1] - c[0], c[2] - v.top)
	for x in [258.0, 374.0]:  # between the drum and the dome's brim
		v.accent(x, 96.0, 8.0, 41.0)  # short of the pediment's slope
	v.accent(331.0, 30.0, 20.0, 18.0)  # under the flag; 16 places is the converter's cap


static func _town(v: DeskView, day: float) -> void:
	var x := floorf(v.left / 48.0) * 48.0
	while x < v.right:
		var k := absi(int(x / 48.0) * 7919) % 5
		var top := 196.0 + k * 8.0
		v.rect(x, top, 44, 282.0 - top, _lit(Color(0.34, 0.24, 0.22), day))  # down to the cobbles
		v.rect(x - 2, top - 6, 48, 6, _lit(Color(0.46, 0.22, 0.18), day))
		for wy in [top + 12.0, top + 30.0]:
			for wx in [x + 8.0, x + 28.0]:
				var on := day < 0.5 and (int(wx + wy) % 3 == 0)
				v.rect(wx, wy, 8, 10, DeskView.LAMP if on else _lit(Color(0.16, 0.18, 0.22), day))
		x += 48.0


static func _assembly(v: DeskView, clock: float, day: float) -> void:
	var stone := _lit(STONE, day)
	var window := DeskView.LAMP if day < 0.5 else _lit(Color(0.20, 0.24, 0.30), day)
	# Wings, then the colonnade under its pediment, the drum and the dome.
	for wing in [64.0, 488.0]:
		v.rect(wing, 186, 88, 76, stone.darkened(0.15))
		v.rect(wing - 4, 180, 96, 8, stone.darkened(0.05))
		for i in 4:
			v.rect(wing + 10 + i * 20, 204, 8, 16, window)
	v.rect(140, 160, 360, 102, stone.darkened(0.3))
	for x in range(148, 492, 28):
		v.rect(x, 166, 12, 92, stone.lightened(0.12))
		v.rect(x + 10, 166, 2, 92, stone.darkened(0.15))
	v.rect(130, 150, 380, 14, stone.lightened(0.2))
	v.poly(PackedVector2Array([Vector2(232, 150), Vector2(408, 150), Vector2(320, 118)]), stone.lightened(0.06))
	v.rect(300, 208, 40, 54, _lit(Color(0.24, 0.16, 0.12), day))
	v.rect(332, 234, 4, 4, GOLD)
	v.rect(266, 94, 108, 30, stone.darkened(0.05))
	for i in 6:
		v.rect(276 + i * 16, 102, 6, 16, window)
	var dome := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		dome.append(Vector2(320 + cos(a) * 62.0, 94 + sin(a) * 46.0))
	v.poly(dome, _lit(Color(0.36, 0.52, 0.46), day))
	v.rect(310, 38, 20, 12, stone.lightened(0.1))
	v.rect(319, 8, 2, 30, _lit(Color(0.20, 0.18, 0.18), day))
	var flap := roundf(sin(clock * 2.0)) * 2.0
	for i in 3:
		v.rect(321, 8 + i * 6 + flap * (i % 2), 28, 6, _lit(CREAM if i == 1 else BURGUNDY, day))
	v.rect(331, 14 + flap, 4, 4, GOLD)
	# Steps down to the square.
	for i in 3:
		v.rect(132 - i * 12, 262 + i * 6, 376 + i * 24, 6, stone.lightened(0.12 - i * 0.07))


static func _ground(v: DeskView, day: float) -> void:
	var base := _lit(Color(0.30, 0.27, 0.26), day)
	v.rect(v.left, 280, v.right - v.left, v.bottom - 280, base)
	for row in range(0, int((v.bottom - 280) / 12.0) + 1):
		var x := floorf(v.left / 24.0) * 24.0 + (row % 2) * 12.0
		while x < v.right:
			v.rect(x, 282 + row * 12, 20, 8, base.lightened(0.07))
			x += 24.0
	# Lamp posts at the square's corners.
	for post in [56.0, 580.0]:
		v.rect(post, 230, 4, 76, _lit(Color(0.14, 0.14, 0.16), day))
		v.rect(post - 4, 220, 12, 10, DeskView.LAMP if day < 0.5 else _lit(CREAM, day))
		if day < 0.5:
			v.disc(Vector2(post + 2, 225), 20.0, Color(DeskView.LAMP, 0.16))


## Five rows back to front; a bigger crowd is denser and wider.
static func _crowd(v: DeskView, clock: float, day: float, heads: int, banner: String, spoken: bool) -> void:
	var half := clampf(70.0 + heads * 3.0, 100.0, (v.right - v.left) * 0.5 - 16.0)
	var index := -1
	var drawn := 0
	for row in 5:
		@warning_ignore("integer_division")
		var count := heads / 5 + (1 if row < heads % 5 else 0)
		var foot := 298.0 + row * 29.0
		var tall := 28.0 + row * 7.0
		var step := 2.0 * half / maxf(1.0, count)
		for i in count:
			index += 1
			if spoken and Square.gone_home(index, heads):
				continue
			drawn += 1
			var k := absi(hash([row, i]))
			var x := 320.0 - half + step * (i + 0.5 + 0.25 * (row % 2)) + (k % 9) - 4.0
			var bob := 2.0 if sin(clock * 3.0 + k % 17) > 0.75 else 0.0
			var coat := _lit(COATS[k % COATS.size()], day)
			var y := foot - bob
			v.figure(x - tall / 9.0, y, coat, "back", clock, tall)
			if k % 7 == 0:
				v.rect(x + tall * 0.12, y - tall * 1.3, 2, tall * 0.55, _lit(Color(0.34, 0.24, 0.14), day))
				v.rect(x - tall * 0.12, y - tall * 1.55, tall * 0.5, tall * 0.28, _lit(CREAM if k % 2 else BURGUNDY, day))
		if row == 1 and banner != "":
			_banner(v, day, banner, foot)
	v.set_meta("figures", drawn)


static func banner_width(words: String) -> float:
	var columns := -1  # no gap after the last letter
	for c in words:
		columns += 6 if WIDE.has(c) else 4
	return columns * LETTER


## Words on a cloth between two poles, held up over the second row.
static func _banner(v: DeskView, day: float, words: String, foot: float) -> void:
	var width := banner_width(words)
	var x := 320.0 - width * 0.5
	var y := foot - 62.0
	v.rect(x - 14, y - 8, 4, 62, _lit(Color(0.34, 0.24, 0.14), day))
	v.rect(x + width + 10, y - 8, 4, 62, _lit(Color(0.34, 0.24, 0.14), day))
	v.rect(x - 10, y - 8, width + 20, 36, _lit(CREAM, maxf(day, 0.6)))
	v.rect(x - 10, y - 8, width + 20, 4, BURGUNDY)
	v.rect(x - 10, y + 24, width + 20, 4, BURGUNDY)
	var column := 0
	for c in words:
		var cols := 5 if WIDE.has(c) else 3
		var glyph: Array = WIDE.get(c, RegionDetails.GLYPHS.get(c, RegionDetails.GLYPHS[" "]))
		for r in 5:
			for b in cols:
				if int(glyph[r]) & (1 << (cols - 1 - b)):
					v.rect(x + (column + b) * LETTER, y + r * LETTER, LETTER, LETTER, BURGUNDY.darkened(0.3))
		column += cols + 1
