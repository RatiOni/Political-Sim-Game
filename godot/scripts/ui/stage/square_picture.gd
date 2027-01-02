extends RefCounted
## The square outside the Assembly, painted for DeskView (640 x 420). The
## crowd is seen from behind, facing the steps, with its banner.
## data: heads (int), banner (String), daylight (0..1), still (bool), speaking
## (bool), spoken (bool: a fifth have gone home). Records the figures drawn as
## the view's "figures" meta.

const Square = preload("res://scripts/native/presentation/stage/square.gd")
const Plate = preload("res://scripts/ui/stage/square_plate.gd")
## Picture rows: twice a room's, for the detail of the fronts and the faces.
const ROWS := 420
const BURGUNDY := Color("#7a2232")
const CREAM := Color("#d8cfb4")
const GOLD := Color("#c9962e")
const COATS: Array[Color] = [
	Color(0.44, 0.20, 0.18), Color(0.20, 0.27, 0.42), Color(0.48, 0.37, 0.22), Color(0.24, 0.34, 0.26),
	Color(0.38, 0.28, 0.40), Color(0.44, 0.43, 0.40), Color(0.22, 0.22, 0.25), Color(0.56, 0.47, 0.34),
]
const TROUSERS: Array[Color] = [Color(0.16, 0.17, 0.22), Color(0.24, 0.20, 0.17), Color(0.20, 0.26, 0.38), Color(0.27, 0.27, 0.28)]
const SCARVES: Array[Color] = [Color(0.72, 0.28, 0.24), Color(0.80, 0.72, 0.56), Color(0.34, 0.46, 0.60)]
const SKINS: Array[Color] = [Color(0.88, 0.70, 0.55), Color(0.80, 0.61, 0.46), Color(0.72, 0.53, 0.39)]
## One pixel of the banner's lettering, in authoring units (two art pixels).
const LETTER := 4.0
## At banner size the map's 3x5 letters read V as Y, W as H and N as a box,
## so these are drawn five wide.
const WIDE := {"M": [17, 27, 21, 17, 17], "N": [17, 25, 21, 19, 17], "V": [17, 17, 17, 10, 4], "W": [17, 17, 21, 21, 10]}


static func paint(v: DeskView, t: float, d: Dictionary) -> void:
	var clock := 0.0 if bool(d.get("still", false)) else t
	var day := float(d.get("daylight", 1.0))
	v.picture_rows = ROWS
	# Painted by daylight: the converter brings the night, the lamps give it back.
	v.dusk(0.88 * (1.0 - day), true)
	_sky(v, clock, day)
	var plate := Plate.of(v.left, v.right, v.bottom)
	var at: Rect2 = plate["at"]
	v.sky_line(plate["skyline"])
	v.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	v.draw_texture_rect(plate["texture"], Rect2(v.at(at.position), v.at(at.end) - v.at(at.position)), false)
	_flag(v, clock)
	_lamps(v, day, plate, at)
	if bool(d.get("speaking", false)):
		v.figure(314.0, 262.0, CREAM, "point", clock, 36.0)
	_crowd(v, clock, int(d.get("heads", 12)), String(d.get("banner", "")), bool(d.get("spoken", false)))


static func _sky(v: DeskView, clock: float, day: float) -> void:
	# The towns' own sky. It is blue, so it keeps its light when the rest goes dark.
	var high := Color(0.03, 0.05, 0.12).lerp(Color(0.20, 0.45, 0.82), day)
	var low := Color(0.14, 0.18, 0.32).lerp(Color(0.64, 0.80, 0.93), day)
	var bands := 28
	for i in bands:
		var y := lerpf(v.top, 282.0, float(i) / bands)
		v.rect(v.left, y, v.right - v.left + 3.0, (282.0 - v.top) / bands + 1.0, high.lerp(low, i / (bands - 1.0)))
	if day < 0.5:
		for i in 70:
			var x := v.left + fposmod(i * 137.0, v.right - v.left)
			var big := 2.0 if i % 9 == 0 else 1.0
			v.rect(x, v.top + fposmod(i * 59.0 + i * i * 7.0, 170.0), big, big, Color(0.80, 0.85, 0.97, (1.0 - day * 2.0) * (0.5 + 0.5 * (i % 3) / 2.0)))
	# Clouds drifting, flat-footed, shaded beneath.
	var span := v.right - v.left + 160.0
	for c: Array in [[40.0, 52.0, 1.0], [200.0, 24.0, 0.7], [470.0, 40.0, 1.15], [640.0, 84.0, 0.75], [800.0, 30.0, 0.9]]:
		var x := v.left - 80.0 + fposmod(c[0] - v.left + clock * 1.2, span)
		var s: float = c[2]
		for layer in 2:
			var tone := Color(0.72, 0.80, 0.90) if layer == 0 else Color(0.97, 0.98, 1.0)
			tone = Color(0.10, 0.13, 0.24).lerp(tone, day)
			for puff: Array in [[-30.0, 0.0, 9.0], [-15.0, -6.0, 14.0], [4.0, -11.0, 18.0], [22.0, -4.0, 13.0], [35.0, 1.0, 8.0]]:
				var r: float = puff[2] * s
				var centre := Vector2(roundf(x + puff[0] * s), c[1] + puff[1] * s - layer * 3.0 * s)
				for row in range(-roundi(r), roundi(r), 2):
					var py := centre.y + row
					if py < c[1] + 7.0 * s - layer * 3.0:
						var half := roundf(sqrt(maxf(0.0, r * r - row * row)))
						v.rect(centre.x - half, py, half * 2.0, 2.0, tone)
	# The sky again under the drum's sill and the ends of the great cornice.
	for r: Rect2 in [Rect2(258, 96, 8, 23), Rect2(374, 96, 8, 23),
			Rect2(130, 166, 10, 14), Rect2(500, 166, 10, 14)]:
		v.accent(r.position.x, r.position.y, r.size.x, r.size.y)


static func _flag(v: DeskView, clock: float) -> void:
	v.rect(319, 6, 2, 30, Plate.IRON.lightened(0.2))
	v.rect(318, 4, 4, 2, GOLD)
	for k in 15:
		var wave := roundf(sin(clock * 3.0 - k * 0.55) * (0.3 + k * 0.13))
		var fold := 0.16 if cos(clock * 3.0 - k * 0.55) > 0.3 else 0.0
		for i in 3:
			v.rect(321 + k * 2, 7 + i * 6 + wave, 2, 6, (CREAM if i == 1 else BURGUNDY.lightened(0.12)).darkened(fold))
		if k in [6, 7]:
			v.rect(321 + k * 2, 14 + wave, 2, 4, GOLD)


const POSTS := [70.0, 166.0, 470.0, 566.0]


## Lamp posts down both sides; after dark they and the windows are lit.
static func _lamps(v: DeskView, day: float, plate: Dictionary, at: Rect2) -> void:
	var night := 1.0 - smoothstep(0.35, 0.65, day)
	if night > 0.0:
		v.draw_texture_rect(plate["lit"], Rect2(v.at(at.position), v.at(at.end) - v.at(at.position)), false, Color(1, 1, 1, night))
		v.light(Vector2(320, 214), Vector2(230, 90), 0.75)
		v.light(Vector2(320, 84), Vector2(90, 70), 0.5)
		v.light(Vector2(320, 340), Vector2(280, 110), 0.35)
	for i in POSTS.size():
		var x: float = POSTS[i]
		var foot := 300.0 if i in [1, 2] else 330.0
		var s := 1.0 if i in [1, 2] else 1.3
		var iron := Plate.IRON
		v.rect(x - 5 * s, foot - 2, 12 * s, 3, Color(0, 0, 0, 0.25))
		v.rect(x - 3 * s, foot - 7 * s, 7 * s, 7 * s, iron)
		v.rect(x, foot - 70 * s, 2 * s, 66 * s, iron)
		v.rect(x, foot - 70 * s, 1, 66 * s, iron.lightened(0.30))
		v.rect(x - 2 * s, foot - 24 * s, 6 * s, 2 * s, iron)
		v.rect(x - 9 * s, foot - 64 * s, 20 * s, 2 * s, iron)
		var globe := Color(0.90, 0.90, 0.84).lerp(Color(1.0, 0.86, 0.54), night)
		for arm: Vector2 in [Vector2(-9, -71), Vector2(9, -71), Vector2(0, -79)]:
			v.rect(x + (arm.x - 2) * s, foot + arm.y * s, 6 * s, 6 * s, globe)
			v.rect(x + (arm.x - 1) * s, foot + (arm.y - 1) * s, 4 * s, 8 * s, globe)
			v.rect(x + (arm.x - 1) * s, foot + (arm.y + 7) * s, 4 * s, 1, iron)
		v.light(Vector2(x, foot - 70 * s), Vector2(62, 62) * s, 0.9)
		v.light(Vector2(x, foot), Vector2(86, 30) * s, 0.8)


## Five rows back to front; a bigger crowd is denser and wider.
static func _crowd(v: DeskView, clock: float, heads: int, banner: String, spoken: bool) -> void:
	var half := clampf(70.0 + heads * 3.0, 100.0, (v.right - v.left) * 0.5 - 16.0)
	var index := -1
	var drawn := 0
	for row in 5:
		@warning_ignore("integer_division")
		var count := heads / 5 + (1 if row < heads % 5 else 0)
		var foot := 298.0 + row * 27.0
		var tall := 30.0 + row * 8.0
		var step := 2.0 * half / maxf(1.0, count)
		for i in count:
			index += 1
			if spoken and Square.gone_home(index, heads):
				continue
			drawn += 1
			var k := absi(hash([row, i]))
			var x := 320.0 - half + step * (i + 0.5 + 0.25 * (row % 2)) + (k % 13) - 6.0
			_person(v, clock, roundf(x), foot + k % 7 - 3.0, tall * (0.92 + k % 11 * 0.014), k)
		if row == 1 and banner != "":
			_banner(v, banner, foot)
	v.set_meta("figures", drawn)


## One of the crowd from behind, `h` tall: a hat, a scarf or bare hair, a long coat
## or a jacket, a bag, now and then a fist or a placard in the air.
static func _person(v: DeskView, clock: float, x: float, foot: float, h: float, k: int) -> void:
	var u := h / 30.0
	var coat := COATS[k % COATS.size()]
	var legs := TROUSERS[(k >> 3) % TROUSERS.size()]
	var skin := SKINS[(k >> 5) % SKINS.size()]
	var hair: Color = [Color(0.15, 0.11, 0.09), Color(0.32, 0.20, 0.12), Color(0.56, 0.42, 0.24), Color(0.62, 0.61, 0.60)][(k >> 7) % 4]
	var head := (k >> 9) % 5
	var long := (k >> 11) % 3 == 0
	var wide := 1.0 if (k >> 13) % 3 else 0.0
	var y := foot - h - (u if sin(clock * 3.0 + k % 17) > 0.75 else 0.0)
	v.rect(x - 6 * u, foot - 1.5 * u, 15 * u, 2.5 * u, Color(0.10, 0.08, 0.12, 0.30))       # its shadow
	# Legs and shoes, then the coat: lit on the left, a seam down the back.
	var hem := 23.0 if long else 17.0
	for side: float in [-2.6, 0.5]:
		v.rect(x + side * u, y + 15 * u, 2.3 * u, foot - y - 16.5 * u, legs if side > 0.0 else legs.lightened(0.10))
		v.rect(x + (side - 0.3) * u, foot - 1.8 * u, 2.8 * u, 1.8 * u, Color(0.10, 0.08, 0.08))
	v.rect(x - (4 + wide) * u, y + 7 * u, (8 + wide * 2) * u, 2 * u, coat.lightened(0.14))
	v.rect(x - (3.6 + wide) * u, y + 8 * u, (7.2 + wide * 2) * u, (hem - 8) * u, coat)
	v.rect(x - (3.6 + wide) * u, y + 8 * u, 1.2 * u, (hem - 8) * u, coat.lightened(0.16))
	v.rect(x + (2.2 + wide) * u, y + 8 * u, 1.4 * u, (hem - 8) * u, coat.darkened(0.26))
	v.rect(x - 0.4 * u, y + 10 * u, 0.9 * u, (hem - 10) * u, coat.darkened(0.18))
	v.rect(x - (3.6 + wide) * u, y + (hem - 1.2) * u, (7.2 + wide * 2) * u, 1.2 * u, coat.darkened(0.30))
	var raised := k % 7 == 0 or k % 11 == 3
	v.rect(x - (5.4 + wide) * u, y + 8 * u, 1.9 * u, 8.5 * u, coat.lightened(0.06))
	v.rect(x - (5.4 + wide) * u, y + 16.5 * u, 1.9 * u, 1.7 * u, skin)
	if raised:
		v.rect(x + (3.6 + wide) * u, y - 1 * u, 1.9 * u, 10 * u, coat.darkened(0.10))
		v.rect(x + (3.4 + wide) * u, y - 3.2 * u, 2.3 * u, 2.4 * u, skin)
	else:
		v.rect(x + (3.6 + wide) * u, y + 8 * u, 1.9 * u, 8.5 * u, coat.darkened(0.20))
		v.rect(x + (3.6 + wide) * u, y + 16.5 * u, 1.9 * u, 1.7 * u, skin.darkened(0.12))
	if (k >> 15) % 4 == 0:                          # a satchel on its strap
		for s in 5:
			v.rect(x + (2.6 - s * 1.3) * u, y + (7.5 + s * 1.5) * u, 1.4 * u, 1.6 * u, Color(0.26, 0.17, 0.10))
		v.rect(x - 6 * u, y + 14 * u, 4.6 * u, 4.4 * u, Color(0.42, 0.27, 0.15))
		v.rect(x - 6 * u, y + 14 * u, 4.6 * u, 1.3 * u, Color(0.56, 0.38, 0.22))
	# The neck and the ears, then what is on the head.
	v.rect(x - 1.3 * u, y + 5 * u, 2.6 * u, 2.4 * u, skin.darkened(0.14))
	v.rect(x - 2.7 * u, y + 2.6 * u, 5.4 * u, 1.6 * u, skin)
	v.rect(x - 2.2 * u, y + 0.4 * u, 4.4 * u, 5 * u, hair)
	v.rect(x - 1.6 * u, y - 0.3 * u, 3.2 * u, 1 * u, hair.lightened(0.16))
	match head:
		0:                                           # a flat cap
			v.rect(x - 2.9 * u, y - 0.6 * u, 5.8 * u, 2.2 * u, coat.darkened(0.30))
			v.rect(x - 2.4 * u, y - 1.2 * u, 4.4 * u, 0.9 * u, coat.darkened(0.12))
		1:                                           # a headscarf, knotted behind
			var scarf := SCARVES[(k >> 4) % SCARVES.size()]
			v.rect(x - 2.6 * u, y - 0.6 * u, 5.2 * u, 5.2 * u, scarf)
			v.rect(x - 2.6 * u, y - 0.6 * u, 1.2 * u, 5.2 * u, scarf.lightened(0.18))
			v.rect(x - 1 * u, y + 4.4 * u, 2 * u, 3.2 * u, scarf.darkened(0.20))
		2:                                           # a knitted hat
			var wool := SCARVES[(k >> 6) % SCARVES.size()].darkened(0.15)
			v.rect(x - 2.5 * u, y - 0.8 * u, 5 * u, 3 * u, wool)
			v.rect(x - 2.7 * u, y + 1.4 * u, 5.4 * u, 1.1 * u, wool.lightened(0.20))
		3:                                           # long hair
			v.rect(x - 2.5 * u, y + 1.5 * u, 5 * u, 7 * u, hair)
			v.rect(x - 2.5 * u, y + 1.5 * u, 1 * u, 7 * u, hair.lightened(0.14))
	if k % 7 == 0:
		_placard(v, x + (4.6 + wide) * u, y - 3 * u, u, k)


static func _placard(v: DeskView, x: float, y: float, u: float, k: int) -> void:
	var red := k % 2 == 0
	var board := BURGUNDY if red else CREAM
	var ink := CREAM if red else BURGUNDY.darkened(0.2)
	v.rect(x - 0.6 * u, y - 7 * u, 1.3 * u, 9 * u, Color(0.46, 0.33, 0.20))
	v.rect(x - 7 * u, y - 15 * u, 14 * u, 9 * u, board)
	v.rect(x - 7 * u, y - 15 * u, 14 * u, 0.9 * u, board.lightened(0.20))
	v.rect(x - 7 * u, y - 6.9 * u, 14 * u, 0.9 * u, board.darkened(0.28))
	for line in 2:
		for word in 3:
			var at := -5.4 + word * 3.9
			v.rect(x + at * u, y + (-13 + line * 2.9) * u, (2.0 + (k >> (line * 3 + word)) % 3 * 0.5) * u, 1.5 * u, ink)


static func banner_width(words: String) -> float:
	var columns := -1  # no gap after the last letter
	for c in words:
		columns += 6 if WIDE.has(c) else 4
	return columns * LETTER


## Words on a cloth between two poles, held up over the second row.
static func _banner(v: DeskView, words: String, foot: float) -> void:
	var width := banner_width(words)
	var x := 320.0 - width * 0.5
	var y := foot - 62.0
	for pole: float in [x - 14.0, x + width + 10.0]:
		v.rect(pole, y - 12, 4, 66, Color(0.40, 0.28, 0.17))
		v.rect(pole, y - 12, 1, 66, Color(0.56, 0.42, 0.27))
		v.rect(pole - 1, y - 14, 6, 3, GOLD)
	v.rect(x - 10, y - 8, width + 20, 36, CREAM)
	# The cloth hangs in folds between the poles.
	var fold := x - 10.0
	while fold < x + width + 8.0:
		v.rect(fold, y - 4, 2, 28, CREAM.darkened(0.09))
		v.rect(fold + 2, y - 4, 1, 28, CREAM.lightened(0.25))
		fold += 17.0
	v.rect(x - 10, y - 8, width + 20, 4, BURGUNDY)
	v.rect(x - 10, y - 8, width + 20, 1, BURGUNDY.lightened(0.25))
	v.rect(x - 10, y + 24, width + 20, 4, BURGUNDY)
	v.rect(x - 10, y + 27, width + 20, 1, BURGUNDY.darkened(0.35))
	var column := 0
	for c in words:
		var cols := 5 if WIDE.has(c) else 3
		var glyph: Array = WIDE.get(c, RegionDetails.GLYPHS.get(c, RegionDetails.GLYPHS[" "]))
		for r in 5:
			for b in cols:
				if int(glyph[r]) & (1 << (cols - 1 - b)):
					v.rect(x + (column + b) * LETTER, y + r * LETTER, LETTER, LETTER, BURGUNDY.darkened(0.3))
		column += cols + 1
