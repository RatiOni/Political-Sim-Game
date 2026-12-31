class_name RegionKit
extends RegionPaint

## Things more than one town is made of, each drawn once here in day colours:
## round towers and domes, water that mirrors the town above it, boats, rails and
## wagons, containers, pylons, grass and forest. Light always falls from the upper
## left, so a round thing turns dark on its right.

const STEEL := Color(0.45, 0.47, 0.49)
const CONCRETE := Color(0.87, 0.83, 0.74)
const RUST := Color(0.60, 0.31, 0.20)
const TYRE := Color(0.15, 0.14, 0.15)
const SEA := Color(0.16, 0.42, 0.55)
const CARGO: Array[Color] = [Color(0.72, 0.28, 0.20), Color(0.22, 0.42, 0.60), Color(0.85, 0.62, 0.24), Color(0.30, 0.50, 0.40), Color(0.80, 0.79, 0.74), Color(0.52, 0.30, 0.24)]


# --- round and tall ----------------------------------------------------------------

## How much light a round wall holds `u` of the way across it.
static func turned(u: float) -> float:
	return 1.08 - 1.10 * (u - 0.30) * (u - 0.30)


func tinted(c: Color, k: float) -> Color:
	return Color(minf(1.0, c.r * k), minf(1.0, c.g * k), minf(1.0, c.b * (k * 0.86 + 0.14)))


## A straight-sided bin, tank or tower.
func cylinder(x: int, top: int, w: int, high: int, c: Color) -> void:
	for i in w:
		box(x + i, top, 1, high, tinted(c, turned((i + 0.5) / w)))


## A shaft that narrows: `r0` half-width at the top, `r1` at the foot. `waist`
## pulls the middle in, as on a cooling tower.
func shaft(cx: int, top: int, base: int, r0: float, r1: float, c: Color, waist: float = 0.0) -> void:
	var high := maxi(1, base - top)
	var steps := 7
	for y in high:
		var u := float(y) / high
		var half := lerpf(r0, r1, u) - waist * sin(PI * minf(1.0, u * 0.86))
		var w := maxi(1, int(half * 2.0))
		var x := cx - int(half)
		for k in steps:
			var a := w * k / steps
			var z := w * (k + 1) / steps
			if z > a:
				box(x + a, top + y, z - a, 1, tinted(c, turned((k + 0.5) / steps)))


## A dome of radius `r` standing on row `base`, `tall` times as high as a half circle.
func dome(cx: int, base: int, r: int, c: Color, tall: float = 1.0) -> void:
	var high := int(r * tall)
	for y in high:
		var v := (y + 0.5) / high
		var half := int(r * sqrt(maxf(0.0, 1.0 - v * v)))
		for dx in range(-half, half + 1):
			var u := float(dx) / r
			var l := 0.98 - u * 0.42 + v * 0.16 - (0.18 if u > 0.55 else 0.0)
			l += (float(RegionBake.BAYER[(y % 4) * 4 + posmod(dx, 4)]) / 16.0 - 0.5) * 0.10
			dot(cx + dx, base - 1 - y, tinted(c, snappedf(l, 0.13)))
	if season == "winter" and r > 6:
		snow_cap(cx, base, r, high)


## Snow lying on a dome's crown, its lower edge slid down in tongues.
func snow_cap(cx: int, base: int, r: int, high: int) -> void:
	for y in range(high / 3, high):
		var v := (y + 0.5) / high
		var half := int(r * sqrt(maxf(0.0, 1.0 - v * v)))
		for dx in range(-half, half + 1):
			if y >= high * (0.46 + 0.10 * absf(sin(dx * PI / 9.0))) + 1.6 * grain(dx, r):
				dot(cx + dx, base - 1 - y, SNOW if dx < half * 0.3 else SNOW_SHADE)


## The gable end of a house over a wall `w` wide: plaster to the peak, and the
## roof's edge as a thick line down each side.
func gable(x: int, eave: int, w: int, rows: int, wall: Color, tone: Color) -> void:
	for i in rows:
		var half := (w / 2) * (i + 1) / rows
		var mid := x + w / 2
		box(mid - half, eave - rows + i, half * 2, 1, wall if i > 1 else tone)
		box(mid - half - 2, eave - rows + i, 3, 1, tone.lightened(0.20))
		box(mid + half - 1, eave - rows + i, 3, 1, tone.darkened(0.18))
		if season == "winter":
			box(mid - half - 2, eave - rows + i - 1, 3, 1, SNOW)
			box(mid + half - 1, eave - rows + i - 1, 3, 1, SNOW_SHADE)
	box(x - 2, eave, w + 4, 1, wall.darkened(0.28))


## A triangle of stone over a colonnade.
func pediment(cx: int, base: int, w: int, rows: int, c: Color) -> void:
	for i in rows:
		var half := w / 2 * (i + 1) / rows
		var y := base - rows + i
		box(cx - half, y, half * 2, 1, c.darkened(0.12))
		box(cx - half, y, 3, 1, c.lightened(0.2) if season != "winter" else SNOW)
		box(cx + half - 3, y, 3, 1, c.darkened(0.22) if season != "winter" else SNOW_SHADE)
	box(cx - w / 2 - 1, base - 1, w + 2, 2, c)
	box(cx - w / 2 - 1, base + 1, w + 2, 1, c.darkened(0.34))


func column(x: int, top: int, high: int, c: Color, w: int = 3) -> void:
	box(x, top, w, high, c)
	box(x + w - 1, top, 1, high, c.darkened(0.26))
	box(x - 1, top, w + 2, 1, c.lightened(0.2))
	box(x - 1, top + high - 1, w + 2, 1, c.darkened(0.12))


## A tall window that is part of a public building: lit by night while `on`.
func hall_window(x: int, y: int, w: int, high: int, on: bool, arched: bool = true) -> void:
	box(x, y, w, high, GLASS)
	box(x, y, 1, high, GLASS.darkened(0.3))
	box(x, y + (1 if arched else 0), maxi(1, w / 2), maxi(1, high / 4), GLASS_SKY)
	if on:
		glow(x, y, w, high, RegionBake.LIT.darkened(0.12))
		glow(x + w / 2, y, 1, high, RegionBake.LIT.darkened(0.55))


# --- water -------------------------------------------------------------------------------

## Open sea or a broad river from row `y0` to `y1`: pale where it meets the sky,
## deep near us, with the light lying on it in short strokes.
func sea(y0: int, y1: int, far: Color, near: Color) -> void:
	RegionBake.gradient(img, 0, y0, s.cols, y1, ink(far), ink(near), 7)
	for i in int(s.cols * (y1 - y0) / 90):
		var v := grain(i, 81)
		var y := y0 + 1 + int(v * v * (y1 - y0 - 2))
		var long := 2 + int(9.0 * float(y - y0) / (y1 - y0))
		box(int(grain(i, 82) * s.cols), y, long, 1, near.lightened(0.34) if i % 3 else near.darkened(0.12))


## The near water: the town above it upside down, broken by ripples, sinking into
## the water's own colour toward us. Copied by rows, so it costs next to nothing.
func mirror(top: int, deep: Color, clear: float = 0.52) -> void:
	var rows := s.h - top
	var above := img.get_region(Rect2i(0, 0, s.cols, s.ground))
	for y in rows:
		var from := s.ground - 2 - int(y * 1.7)
		if from < 0:
			break
		var sway := int(roundf(sin(y * 1.9) * (0.6 + 2.4 * y / rows)))
		img.blit_rect(above, Rect2i(0, from, s.cols, 1), Vector2i(sway, top + y))
		if sway > 0:
			img.blit_rect(above, Rect2i(0, from, sway, 1), Vector2i(0, top + y))
		elif sway < 0:
			img.blit_rect(above, Rect2i(s.cols + sway, from, -sway, 1), Vector2i(s.cols + sway, top + y))
	var key := ["mirror", s.cols, rows, deep, clear]
	if not _stamps.has(key):
		_stamps[key] = _film(rows, deep, clear)
	img.blend_rect(_stamps[key], Rect2i(0, 0, s.cols, rows), Vector2i(0, top))


func _film(rows: int, deep: Color, clear: float) -> Image:
	var st := Image.create_empty(s.cols, rows, false, Image.FORMAT_RGBA8)
	var tone := ink(deep)
	for y in rows:
		var u := float(y) / rows
		var c := tone.lightened(0.10 * (1.0 - u))
		c.a = lerpf(1.0 - clear, 0.92, u)
		st.fill_rect(Rect2i(0, y, s.cols, 1), c)
	var lit := ink(deep.lightened(0.42))
	var dim := ink(deep.darkened(0.30))
	for i in int(s.cols * rows / 46):
		var u := grain(i, 91)
		var y := int(u * rows)
		var long := 2 + int(u * 9.0 * grain(i, 93))
		var c := lit if i % 5 < 3 else dim
		c.a = 0.55
		st.fill_rect(Rect2i(int(grain(i, 92) * s.cols), y, long, 1), c)
	return st


## A wall of dressed stone down to the water, with a coping, courses and weed.
func quay(top: int, high: int, c: Color) -> void:
	box(0, top, s.cols, high, c)
	box(0, top, s.cols, 2, c.lightened(0.24) if season != "winter" else SNOW)
	box(0, top + 2, s.cols, 1, c.darkened(0.34))
	for row in range(top + 3, top + high, 4):
		box(0, row + 3, s.cols, 1, c.darkened(0.16))
		for x in range((row / 4 % 2) * 6, s.cols, 12):
			box(x, row, 1, 3, c.darkened(0.16))
			if grain(x, row) < 0.3:
				box(x + 1, row, 11, 3, c.darkened(0.07))
	box(0, top + high - 2, s.cols, 2, Color(0.24, 0.32, 0.24))


## A boat lying at (x, waterline): `kind` 0 a rowing boat, 1 a fishing boat with a
## wheelhouse, 2 a sailing boat with its sail furled.
func boat(x: int, line: int, long: int, hull: Color, kind: int) -> void:
	var high := maxi(3, long / 6)
	for i in high:
		var inset := i * 2 / 3
		box(x + inset, line - high + i, long - inset * 2, 1, hull.darkened(0.08 * i))
	box(x, line - high - 1, long, 1, FRAME)
	box(x + long - 3, line - high - 2, 4, 2, hull.lightened(0.15))
	box(x + 2, line - 1, long - 4, 1, Color(0.55, 0.24, 0.18))
	if kind == 1:
		var cx := x + long / 5
		box(cx, line - high - 8, long / 3, 7, FRAME)
		box(cx, line - high - 9, long / 3 + 1, 1, hull)
		box(cx + 1, line - high - 6, long / 3 - 2, 3, GLASS)
		glow(cx + 1, line - high - 6, long / 3 - 2, 3, RegionBake.LIT.darkened(0.1))
		box(x + long * 3 / 5, line - high - 17, 1, 16, STEEL.darkened(0.2))
		for k in 7:
			dot(x + long * 3 / 5 + k, line - high - 15 + k * 2, STEEL)
	elif kind == 2:
		box(x + long / 2, line - high - long, 1, long, Color(0.50, 0.38, 0.26))
		box(x + long / 4, line - high - 5, long / 2, 2, Color(0.90, 0.86, 0.76))


# --- rails and freight -----------------------------------------------------------------------

func rails(y: int) -> void:
	var stone := Color(0.56, 0.52, 0.48) if season != "winter" else SNOW_SHADE
	box(0, y - 1, s.cols, 6, stone)
	for x in range(0, s.cols):
		if grain(x, y) < 0.4:
			dot(x, y - 1 + int(grain(x, y + 1) * 6.0), stone.darkened(0.2))
	for x in range(0, s.cols, 6):
		box(x, y, 3, 4, Color(0.36, 0.28, 0.23))
	for r in [y, y + 3]:
		box(0, r, s.cols, 1, Color(0.80, 0.80, 0.80))
		box(0, r + 1, s.cols, 1, Color(0.30, 0.26, 0.25))


## A goods wagon standing on row `base`: "box", "hopper" (with its load), "tank",
## "flat" (steel coils) or "loco".
func wagon(x: int, base: int, kind: String, c: Color, load: Color = Color(0.13, 0.13, 0.15)) -> int:
	var long := 30
	match kind:
		"box":
			box(x, base - 15, long, 12, c)
			box(x, base - 16, long, 1, c.lightened(0.3) if season != "winter" else SNOW)
			for i in range(2, long, 4):
				box(x + i, base - 15, 1, 12, c.darkened(0.20))
			box(x + 11, base - 14, 8, 11, c.darkened(0.10))
		"hopper":
			for i in long - 4:
				var up := int(3.0 * sin(PI * (i + 1.0) / (long - 3.0)) + grain(x + i, 5) * 1.6)
				box(x + 2 + i, base - 14 - up, 1, up + 1, load.lightened(0.10 * grain(x + i, 6)))
			for i in 10:
				box(x + maxi(0, i - 5), base - 13 + i, long - maxi(0, i - 5) * 2, 1, c if i else c.lightened(0.3))
			for i in range(4, long - 2, 6):
				box(x + i, base - 12, 1, 7, c.darkened(0.25))
		"tank":
			for i in 11:
				box(x + (1 if i in [0, 10] else 0), base - 14 + i, long - (2 if i in [0, 10] else 0), 1, tinted(c, 1.15 - 0.055 * i))
			box(x + 12, base - 17, 6, 3, c.darkened(0.1))
			box(x, base - 9, long, 1, FRAME.darkened(0.1))
		"flat":
			box(x, base - 6, long, 3, c)
			for k in 3:
				for i in 8:
					var half := int(sqrt(16.0 - (i - 3.5) * (i - 3.5))) + 1
					box(x + 5 + k * 10 - half, base - 14 + i, half * 2, 1, STEEL.lightened(0.45 - 0.07 * i))
				box(x + 4 + k * 10, base - 11, 2, 2, STEEL.darkened(0.5))
		"loco":
			long = 40
			box(x, base - 14, long, 11, c)
			box(x, base - 7, long, 2, Color(0.93, 0.77, 0.30))
			box(x + 2, base - 20, 11, 7, c.lightened(0.10))
			box(x + 3, base - 18, 9, 4, GLASS_SKY)
			glow(x + 3, base - 18, 9, 4, RegionBake.LIT.darkened(0.15))
			box(x + 1, base - 21, 13, 1, c.darkened(0.3))
			for i in range(17, long - 3, 4):
				box(x + i, base - 12, 2, 4, c.darkened(0.35))
	box(x + 2, base - 3, long - 4, 2, TYRE.lightened(0.10))
	for wheel in [3, 8, long - 12, long - 7]:
		box(x + wheel, base - 2, 4, 3, TYRE)
		dot(x + wheel + 1, base - 1, STEEL)
	return long + 2


## Shipping containers stacked on row `base`, `across` wide and up to `high` tall.
func containers(x: int, base: int, across: int, high: int, seed: int) -> void:
	for i in across:
		var up := 1 + int(s.roll(i, seed, 811) * high)
		for k in up:
			var c := CARGO[int(s.roll(i, k, seed + 812) * CARGO.size())]
			var bx := x + i * 19
			var by := base - 8 - k * 8
			box(bx, by, 18, 8, c)
			box(bx, by, 18, 1, c.lightened(0.28) if season != "winter" or k < up - 1 else SNOW)
			for r in range(2, 17, 2):
				box(bx + r, by + 1, 1, 6, c.darkened(0.14))
			box(bx, by + 7, 18, 1, c.darkened(0.40))
			box(bx + 17, by, 1, 8, c.darkened(0.35))


# --- open ground -------------------------------------------------------------------------------

## A transmission mast; the wires are the caller's.
func pylon(x: int, base: int, high: int, c: Color) -> void:
	for y in high:
		var half := int(lerpf(0.0, high * 0.16, float(y) / high))
		dot(x - half, base - high + y, c)
		dot(x + half, base - high + y, c.darkened(0.2))
		if y % 6 == 3:
			box(x - half, base - high + y, half * 2, 1, c)
	for k in 3:
		var arm := maxi(2, high / 6 + (1 if k == 1 else 0))
		box(x - arm, base - high + 2 + k * maxi(2, high / 9), arm * 2 + 1, 1, c)


## Rough grass from row `y0` to `y1`, tufts growing toward us, in the tones given
## (ground, dark blade, light blade).
func tufts(y0: int, y1: int, tones: Array[Color], thick: float = 1.0) -> void:
	RegionBake.gradient(img, 0, y0, s.cols, y1, ink(tones[0].lightened(0.06)), ink(tones[0].darkened(0.16)), 5)
	var deep := maxi(1, y1 - y0)
	for i in int(s.cols * deep / 14.0 * thick):
		var v := grain(i, 101)
		var y := y0 + int(v * deep)
		var h := 1 + int(v * deep * 0.12 * (0.5 + grain(i, 103)))
		var x := int(grain(i, 102) * s.cols)
		var c := tones[1] if i % 2 else tones[2]
		box(x, y - h, 1, h, c)
		if h > 2:
			dot(x + 1, y - h + 1, c)


## A wall of trees along row `base`, their crowns overlapping; it opens where
## `gaps` is high.
func forest(base: int, r: int, tones: Array[Color], gaps: float, seed: int) -> void:
	var x := -r
	while x < s.cols + r:
		var open := sin(x * 0.011 + seed) + 0.5 * sin(x * 0.037 + seed * 2.0)
		if open > gaps * 2.0 - 1.5:
			tree(x, base - int(s.roll(x, seed, 821) * r * 0.5), r + int(s.roll(x, seed, 822) * r * 0.5), maxi(1, r / 3), tones, x % 3)
		x += maxi(2, int(r * (0.8 + 0.7 * s.roll(x, seed, 823))))


## An umbrella tree of the savanna: a leaning trunk that forks under flat plates.
func acacia(x: int, base: int, tall: int, tones: Array[Color]) -> void:
	var lean := 1 if s.roll(x, 825) < 0.5 else -1
	for k in tall:
		var w := maxi(1, tall / 12)
		box(x + lean * k * k / (tall * 5), base - k, w, 1, BARK if k % 5 else BARK.lightened(0.15))
	var hx := x + lean * tall / 5
	for j in 3:
		for k in tall / 3:
			dot(hx + (j - 1) * k, base - tall + tall / 6 - k / 2, BARK)
	for plate: Array in [[0, 0, 1.0], [-1, 3, 0.62], [1, 4, 0.55]]:
		var rx := int(tall * 0.62 * float(plate[2]))
		var ry := maxi(2, int(tall * 0.13))
		var key := ["plate", rx, tones[1]]
		if not _stamps.has(key):
			var rounds: Array[Vector3] = []
			for q in 7:
				var u := float(q) / 3.0 - 1.0
				rounds.append(Vector3(u * rx * 0.8, (absf(u) - 0.4) * ry * 0.6, ry * 1.1))
			_stamps[key] = _model(rounds, rx + 1, ry + 1, tones, 1)
		_stamp(_stamps[key], hx + int(plate[0]) * int(tall * 0.42), base - tall - 1 + int(plate[1]) * tall / 22)


## Posts and a rail or two along row `foot`.
func fence(x0: int, x1: int, foot: int, high: int, c: Color, pace: int = 8) -> void:
	for x in range(x0, x1, pace):
		box(x, foot - high, 1 if high < 8 else 2, high, c)
	for k in 2:
		box(x0, foot - high + 1 + k * maxi(2, high / 2), x1 - x0, 1, c.lightened(0.14))
	if season == "winter":
		box(x0, foot - high, x1 - x0, 1, SNOW)


# --- a town seen over its own roofs -----------------------------------------------------------

## A rank of town houses behind the street, roofs and small windows only, faded
## `fade` of the way into the air. Drawn from the back rank forward.
func roofscape(base: int, low: int, high: int, plaster: Array[Color], tiles: Array[Color], air: Color, fade: float, seed: int, tight: float = 0.8) -> void:
	var x := -int(s.roll(seed, 831) * 20.0)
	var i := 0
	while x < s.cols:
		i += 1
		var w := 16 + int(s.roll(i, seed, 832) * 16.0)
		var up := low + int(s.roll(i, seed, 833) * (high - low))
		var c := plaster[int(s.roll(i, seed, 834) * plaster.size())].lerp(air, fade)
		var tile := tiles[int(s.roll(i, seed, 835) * tiles.size())].lerp(air, fade)
		box(x, base - up, w, up, c)
		box(x + w - 4, base - up, 4, up, c.darkened(0.12))
		for wy in range(base - up + 3, base - 4, 7):
			for wx in range(x + 3, x + w - 4, 6):
				box(wx, wy, 2, 4, GLASS.lerp(c, 0.40))
				if s.roll(wx, wy, seed) < 0.30:
					glow(wx, wy, 2, 4, RegionBake.LIT.darkened(0.35 + fade * 0.3))
		for k in 6:
			box(x - 1 + k, base - up - k - 1, w + 2 - k * 2, 1, tile.lightened(0.04 * k) if season != "winter" else SNOW_SHADE.lerp(SNOW, k / 6.0))
		box(x + w - 7, base - up - 9, 3, 5, c.darkened(0.22))
		x += w + (1 if s.roll(i, seed, 836) < tight else 9)


## Panel towers standing over a town, storey on storey; `thick` is how much of the
## line they fill.
func estate(base: int, low: int, high: int, air: Color, fade: float, seed: int, thick: float) -> void:
	var x := int(s.roll(seed, 841) * 16.0)
	var i := 0
	while x < s.cols:
		i += 1
		var w := 13 + int(s.roll(i, seed, 842) * 12.0)
		if s.roll(i, seed, 843) < thick:
			var up := low + int(s.roll(i, seed, 844) * (high - low))
			var c := Color(0.84, 0.82, 0.76).lerp(Color(0.72, 0.75, 0.76), s.roll(i, seed, 845)).lerp(air, fade)
			box(x, base - up, w, up, c)
			box(x + w - 4, base - up, 4, up, c.darkened(0.16))
			box(x, base - up, w, 1, c.lightened(0.3) if season != "winter" else SNOW)
			for wy in range(base - up + 3, base - 1, 3):
				for wx in range(x + 1, x + w - 1, 3):
					dot(wx, wy, c.darkened(0.30))
					dot(wx + 1, wy, c.darkened(0.30))
					if s.roll(wx, wy, seed + 1) < 0.26:
						glow(wx, wy, 1, 1, RegionBake.LIT.darkened(0.25 + fade * 0.3))
			if s.roll(i, seed, 846) < 0.4:
				box(x + w / 2, base - up - 6, 1, 6, c.darkened(0.25))
		x += w + 3 + int(s.roll(i, seed, 847) * 9.0)


## A cargo ship lying at (x, waterline), her bridge aft (left), bows to the right.
func ship(x: int, line: int, long: int, hull: Color, air: Color, fade: float, laden: bool = true) -> void:
	var high := maxi(3, long / 9)
	var steel := hull.lerp(air, fade)
	for i in high:
		var rake := (high - i) * 2 / 3
		box(x + i / 2, line - high + i, long + rake - i / 2, 1, steel.darkened(0.03 * i))
	box(x + 1, line - 1, long - 1, 1, Color(0.55, 0.22, 0.17).lerp(air, fade))
	box(x, line - high - 1, long + high / 2, 1, FRAME.lerp(air, fade))
	var house := maxi(5, long / 6)
	var tall := maxi(5, long / 5)
	var white := FRAME.lerp(air, fade)
	box(x + 2, line - high - tall, house, tall, white)
	box(x + 2 + house - 2, line - high - tall, 2, tall, white.darkened(0.16))
	for wy in range(line - high - tall + 1, line - high - 1, 3):
		box(x + 3, wy, house - 3, 1, GLASS.lerp(air, fade))
		glow(x + 3, wy, house - 3, 1, RegionBake.LIT.darkened(0.2))
	box(x + 3, line - high - tall - 4, maxi(2, house / 3), 4, Color(0.75, 0.30, 0.20).lerp(air, fade))
	if laden:
		var size := maxi(3, long / 12)
		for cx in range(x + house + 5, x + long - 4, size + 1):
			for k in 1 + int(s.roll(cx, 851) * 2.6):
				var c := CARGO[int(s.roll(cx, k, 852) * CARGO.size())].lerp(air, fade)
				box(cx, line - high - 1 - (k + 1) * maxi(2, size / 2), size, maxi(2, size / 2), c)


## A heap of boulders `w` across and `high` tall, its foot on row `base`.
func rocks(cx: int, base: int, w: int, high: int, c: Color, seed: int) -> void:
	for k in int(w * high / 26.0) + 4:
		var v := float(k) / (int(w * high / 26.0) + 4)          # 0 at the top, 1 at the foot
		var half := w * 0.5 * (0.35 + 0.65 * v)
		var r := 3 + int(s.roll(k, seed, 861) * 4.0)
		var x := cx + int((s.roll(k, seed, 862) * 2.0 - 1.0) * (half - r))
		var y := base - int((1.0 - v) * (high - r))
		var tone := c.lightened(0.10 * s.roll(k, seed, 863)).darkened(0.12 * s.roll(k, seed, 864))
		for i in r:
			var wide := int(sqrt(maxf(1.0, r * r - i * i)))
			box(x - wide, y - i, wide * 2, 1, tone.lightened(0.16) if i > r - 3 else tone)
			box(x + wide / 2, y - i, wide - wide / 2, 1, tone.darkened(0.20))
		if season == "winter":
			box(x - r / 2, y - r, r, 1, SNOW)


## A post, pole or mast with a sign on it.
func signpost(x: int, foot: int, high: int, words: String, plate: Color, ink_tone: Color) -> void:
	var wide := RegionDetails.text_width(words) + 4
	box(x, foot - high, 1, high, STEEL)
	box(x - wide / 2, foot - high, wide, 9, plate)
	box(x - wide / 2, foot - high + 8, wide, 1, plate.darkened(0.3))
	RegionDetails.text(img, x - wide / 2 + 2, foot - high + 2, words, ink(ink_tone), 1.0)


# --- fire at a pipe's mouth ------------------------------------------------------------------------

## Gas burning off: a tongue bent by the wind, white at its root.
func flare(x: int, base: int, high: int) -> void:
	for i in high:
		var u := float(i) / high
		var half := int(roundf(high * 0.24 * sin(PI * (0.16 + 0.84 * u))))
		var lean := int(roundf(u * u * high * 0.45 + sin(i * 1.3) * 0.6))
		box(x + lean - half, base - i, half * 2 + 1, 1, Color(1.0, 0.56, 0.18))
		glow(x + lean - half, base - i, half * 2 + 1, 1, Color(1.0, 0.56, 0.18))
		if half > 0 and u < 0.6:
			box(x + lean - half + 1, base - i, half * 2 - 1, 1, Color(1.0, 0.86, 0.46))
			glow(x + lean - half + 1, base - i, half * 2 - 1, 1, Color(1.0, 0.86, 0.46))


# --- the waterside and the pasture -------------------------------------------------------------

## A bed of reeds from `x0` to `x1`, thick in the middle, some with their heads.
func reeds(x0: int, x1: int, foot: int, high: int, seed: int) -> void:
	var dry := season in ["autumn", "winter"]
	var dark := Color(0.26, 0.42, 0.22) if not dry else Color(0.56, 0.45, 0.26)
	var lit := Color(0.56, 0.68, 0.32) if not dry else Color(0.84, 0.74, 0.48)
	for i in (x1 - x0) * 3 / 2:
		var u := s.roll(i, seed, 871)
		var x := x0 + int(u * (x1 - x0))
		var h := int(high * (0.45 + 0.55 * sin(PI * u)) * (0.6 + 0.4 * s.roll(i, seed, 872)))
		var lean := int(s.roll(i, seed, 873) * 3.0) - 1
		box(x, foot - h * 2 / 3, 1, h * 2 / 3, dark if i % 3 else lit)
		box(x + lean, foot - h, 1, h / 3 + 1, lit if i % 3 else dark)
		if i % 7 == 0 and h > 6:
			box(x + lean, foot - h - 2, 2, 5, Color(0.40, 0.25, 0.15))


## A cow standing side on, or grazing; `big` is her length in the body.
func cow(x: int, foot: int, big: int, hide: Color, graze: bool, right: bool = true) -> void:
	var high := big * 3 / 5
	var leg := maxi(2, big / 3)
	var patch := FRAME.darkened(0.06)
	for lx in [0, big / 5, big - big / 4, big - 2]:
		box(x + lx, foot - leg, maxi(1, big / 9), leg, hide.darkened(0.25))
	box(x, foot - leg - high, big, high, hide)
	box(x + 1, foot - leg - high - 1, big - 2, 1, hide.lightened(0.2))
	box(x + 1, foot - leg - 1, big - 2, 1, hide.darkened(0.30))
	if big > 8:
		box(x + big / 4, foot - leg - high, big / 3, high / 2, patch)
		box(x + big * 2 / 3, foot - leg - high / 2, big / 6, high / 3, patch)
	var head := maxi(2, big / 4)
	var hx := x + big - 1 if right else x - head + 1
	var hy := foot - head - 1 if graze else foot - leg - high - head / 2
	if graze:
		for i in leg + 1:
			box(hx - (1 if right else -1) + (0 if right else head - 2), foot - leg - high / 2 + i, 2, 2, hide.darkened(0.08))
	box(hx, hy, head + 1, head, hide.darkened(0.08))
	box(hx + (head - 1 if right else 0), hy + head / 2, 2, maxi(1, head / 2), patch.darkened(0.1))
	dot(hx + (0 if right else head), hy - 1, FRAME.darkened(0.2))


func sheep(x: int, foot: int, right: bool) -> void:
	var wool := Color(0.94, 0.91, 0.82)
	for lx in [2, 7]:
		box(x + lx, foot - 3, 1, 3, TYRE)
	box(x + 1, foot - 8, 8, 6, wool)
	box(x, foot - 7, 10, 4, wool)
	box(x + 2, foot - 9, 5, 1, wool.lightened(0.4))
	box(x + 1, foot - 3, 8, 1, wool.darkened(0.25))
	box(x + 9 if right else x - 2, foot - 8, 3, 3, Color(0.28, 0.24, 0.22))
