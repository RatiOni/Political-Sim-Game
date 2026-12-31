class_name RegionPaint
extends RefCounted

## The brush for a town that has its own daylight. A town picture used to be
## painted once, at night, and brightened by a shader; whatever was near black
## stayed near black at noon. Here a town is authored in DAY colours and painted
## twice from the same code: `ink` turns a day colour into its moonlit one on the
## night pass, and what gives light (`glow`) is laid only then. `RegionView`
## crossfades the two, so nothing on screen needs grading.
##
## Everything that repeats (trees, flower heads) is a stamp: modelled once from
## overlapping rounds lit from the upper left, then copied, so a bake stays
## within the budget `RegionBake` keeps to.

const MOON := Color(0.33, 0.37, 0.49)
const SMOKE := Color(0.50, 0.45, 0.41)
const SKY_HIGH := Color(0.16, 0.42, 0.74)
const SKY_MID := Color(0.42, 0.68, 0.87)
const SKY_EDGE := Color(0.87, 0.90, 0.82)
## Foliage, dark to light, and what the seasons make of it.
const LEAF: Array[Color] = [Color(0.10, 0.24, 0.17), Color(0.17, 0.36, 0.19), Color(0.31, 0.51, 0.21), Color(0.52, 0.67, 0.28)]
const NIGHT_HIGH := Color(0.022, 0.036, 0.095)
const NIGHT_EDGE := Color(0.135, 0.185, 0.310)
const LEAF_FAR: Array[Color] = [Color(0.27, 0.43, 0.36), Color(0.33, 0.50, 0.38), Color(0.43, 0.60, 0.40), Color(0.53, 0.68, 0.44)]
const CYPRESS: Array[Color] = [Color(0.07, 0.17, 0.13), Color(0.12, 0.26, 0.17), Color(0.20, 0.36, 0.21), Color(0.32, 0.46, 0.27)]
const LEAF_TURN: Array[Color] = [Color(0.36, 0.20, 0.11), Color(0.58, 0.31, 0.12), Color(0.79, 0.50, 0.16), Color(0.91, 0.69, 0.26)]
const BLOSSOM: Array[Color] = [Color(0.36, 0.44, 0.34), Color(0.62, 0.62, 0.52), Color(0.86, 0.78, 0.76), Color(0.97, 0.93, 0.90)]
const TWIG: Array[Color] = [Color(0.27, 0.22, 0.21), Color(0.36, 0.30, 0.28), Color(0.50, 0.45, 0.43), Color(0.90, 0.92, 0.96)]
const BARK := Color(0.33, 0.23, 0.16)
const SNOW := Color(0.92, 0.94, 0.98)
const SNOW_SHADE := Color(0.72, 0.78, 0.88)
const GLASS := Color(0.17, 0.27, 0.36)
const GLASS_SKY := Color(0.50, 0.68, 0.80)
const FRAME := Color(0.95, 0.94, 0.89)

var img: Image
var s: RegionScene
var night := false
var season := "summer"
var _inks := {}
## Stamps outlive the painter: a town is painted again whenever its figures
## move, and its trees are the same trees.
static var _cut := {}
var _stamps: Dictionary


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	img = picture
	s = scene
	night = at_night
	season = scene.season()
	var lit := [scene.id, night, season, snappedf(scene.gloom, 0.001)]
	if not _cut.has(lit):
		if _cut.size() >= 8:
			_cut.clear()
		_cut[lit] = {}
	_stamps = _cut[lit]


# --- the brush --------------------------------------------------------------

## A day colour as this pass sees it: moonlit at night, hazed by smoke by day
## in a town in revolt.
func ink(c: Color) -> Color:
	if _inks.has(c):
		return _inks[c]
	var l := c.get_luminance()
	var out := c
	if night:
		out = Color(lerpf(l, c.r, 0.62) * MOON.r, lerpf(l, c.g, 0.62) * MOON.g, lerpf(l, c.b, 0.62) * MOON.b, c.a)
	elif s.gloom > 0.0:
		out = c.lerp(Color(l * 0.62, l * 0.58, l * 0.54, c.a), s.gloom * 0.7)
	_inks[c] = out
	return out


func box(x: int, y: int, w: int, h: int, c: Color) -> void:
	RegionBake.fill(img, x, y, w, h, ink(c))


func dot(x: int, y: int, c: Color) -> void:
	RegionBake.dot(img, x, y, ink(c))


func shade(x: int, y: int, w: int, h: int, c: Color, a: float) -> void:
	var tone := ink(c)
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			RegionBake.blend(img, xx, yy, tone, a)


## Lamplight: laid at its own strength, and only at night.
func glow(x: int, y: int, w: int, h: int, c: Color) -> void:
	if night:
		RegionBake.fill(img, x, y, w, h, c)


## A stable 0..1 speckle for a pixel, the same on both passes.
static func grain(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 1023) / 1023.0


# --- the sky -------------------------------------------------------------------

func sky() -> void:
	if night:
		var low := NIGHT_EDGE.lerp(RegionBake.SKY_EMBER, s.trouble * 0.85)
		RegionBake.gradient(img, 0, 0, s.cols, s.horizon + 1, NIGHT_HIGH, low, 14)
		_moon()
		return
	# Snow falls out of a low pale sky, not a blue one.
	var snowy := season == "winter"
	var high := (Color(0.50, 0.60, 0.70) if snowy else SKY_HIGH).lerp(SMOKE.darkened(0.25), s.gloom)
	var mid := (Color(0.70, 0.77, 0.82) if snowy else SKY_MID).lerp(SMOKE, s.gloom)
	var edge := (Color(0.90, 0.89, 0.86) if snowy else SKY_EDGE).lerp(SMOKE.lightened(0.2), s.gloom)
	var turn := int(s.horizon * 0.62)
	RegionBake.gradient(img, 0, 0, s.cols, turn, high, mid, 9)
	RegionBake.gradient(img, 0, turn, s.cols, s.horizon + 1, mid, edge, 8)


## The moon in the phase of the game's day: only its lit part is drawn.
func _moon() -> void:
	if s.trouble >= 0.6:
		return
	var mx := int(s.cols * (0.15 + s.roll(1) * 0.7))
	if absi(mx - s.landmark_x) < 75:                   # never half behind a tower or a chimney
		mx = s.landmark_x + (-95 if s.landmark_x > s.cols / 2 else 95)
	var my := s.sky_from + int((s.horizon - s.sky_from) * 0.22)
	var phase := s.moon_phase()
	var side := 1.0 if phase < 0.5 else -1.0
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			if dx * dx + dy * dy >= 28:
				continue
			var half := sqrt(maxf(0.0, 28.0 - dy * dy))
			var lit := dx * side > cos(phase * TAU) * half
			RegionBake.blend(img, mx + dx, my + dy, Color(0.95, 0.93, 0.82), 1.0 if lit else 0.07)


## A strip of cloud as wide as the scene, to drift across the day sky. `near`
## is the big fair-weather heaps; the far strip is small and low.
static func clouds(scene: RegionScene, near: bool) -> Image:
	var w := scene.cols
	var hz := scene.horizon
	var strip := Image.create_empty(w, hz, false, Image.FORMAT_RGBA8)
	var count := maxi(1, w / (230 if near else 120))
	for i in count:
		var k := i + (0 if near else 50)
		var cx := int((float(i) + 0.15 + 0.6 * scene.roll(k, 701)) * w / count)
		var big := (0.75 + 0.6 * scene.roll(k, 702)) * (1.0 if near else 0.36)
		var foot := int(hz * ((0.28 + 0.34 * scene.roll(k, 703)) if near else (0.70 + 0.14 * scene.roll(k, 703))))
		_cloud(strip, scene, cx, foot, big, k, near)
	return strip


## One heap of cloud: rounds piled on a flat foot, lit from the upper left.
static func _cloud(strip: Image, scene: RegionScene, cx: int, foot: int, big: float, k: int, near: bool) -> void:
	var rounds: Array[Vector3] = []
	var lumps := 8
	for j in lumps:
		var u := (float(j) + 0.5) / lumps * 2.0 - 1.0
		var r := (5.0 + 11.0 * (1.0 - u * u) * (0.6 + 0.5 * scene.roll(k, j, 704))) * big
		rounds.append(Vector3(u * 44.0 * big, -r * 0.55, r))
		if absf(u) < 0.6:
			rounds.append(Vector3(u * 34.0 * big + 3.0, -r * 1.25, r * 0.72))
	var snowy := scene.season() == "winter"
	var white := (Color(0.90, 0.91, 0.92) if snowy else Color(0.99, 0.98, 0.95)).lerp(SMOKE.lightened(0.3), scene.gloom)
	var body := (Color(0.80, 0.83, 0.86) if snowy else Color(0.86, 0.91, 0.95)).lerp(SMOKE.lightened(0.1), scene.gloom)
	var under := (Color(0.66, 0.71, 0.77) if snowy else Color(0.68, 0.79, 0.89)).lerp(SMOKE, scene.gloom)
	if not near:
		white = white.lerp(SKY_EDGE, 0.35)
		body = body.lerp(SKY_EDGE, 0.35)
		under = under.lerp(SKY_EDGE, 0.3)
	var reach := int(62.0 * big)
	for y in range(-int(34.0 * big), 1):
		for x in range(-reach, reach + 1):
			var best := -9.0
			for r in rounds:
				var dx := (float(x) - r.x) / r.z
				var dy := (float(y) - r.y) / r.z
				var d := dx * dx + dy * dy
				if d < 1.0:
					best = maxf(best, sqrt(1.0 - d) * 0.35 - dx * 0.30 - dy * 0.62)
			if best < -8.0 or foot + y < 0:
				continue
			best += (float(RegionBake.BAYER[(posmod(y, 4)) * 4 + posmod(x, 4)]) / 16.0 - 0.5) * 0.16
			var tone := white if best > 0.36 else (body if best > 0.06 else under)
			strip.set_pixel(posmod(cx + x, strip.get_width()), foot + y, tone)


# --- things that grow ----------------------------------------------------------

func leaves(far: bool = false) -> Array[Color]:
	if season == "winter":
		return TWIG
	if season == "autumn":
		return LEAF_TURN
	return LEAF_FAR if far else LEAF


## A broad crown of leaf, `r` across its main round, standing on (cx, base).
func tree(cx: int, base: int, r: int, trunk: int, tones: Array[Color], kind: int = 0) -> void:
	box(cx, base - trunk - r / 3, maxi(1, r / 5), trunk + r / 3, BARK)
	if r >= 6:
		box(cx, base - trunk, 1, trunk, BARK.lightened(0.2))
	_stamp(_crown(r, tones, kind % 3), cx, base - trunk - int(r * 0.55))


## A Lombardy poplar: the windbreak tree of the plain.
func poplar(cx: int, base: int, tall: int, tones: Array[Color], kind: int = 0) -> void:
	box(cx, base - 3, 1, 3, BARK)
	_stamp(_flame(tall, tones, kind % 3), cx, base - 2 - tall / 2)


func _stamp(st: Image, cx: int, cy: int) -> void:
	img.blend_rect(st, Rect2i(Vector2i.ZERO, st.get_size()), Vector2i(cx - st.get_width() / 2, cy - st.get_height() / 2))


func _crown(r: int, tones: Array[Color], kind: int) -> Image:
	var key := [r, tones[1], kind]
	if _stamps.has(key):
		return _stamps[key]
	var rf := float(r)
	var rounds: Array[Vector3] = [Vector3(0, 0, rf * 0.82)]
	for j in 6:
		var a := TAU * (float(j) / 6.0 + 0.13 * s.roll(r, kind, 710 + j))
		rounds.append(Vector3(cos(a) * rf * 0.62, sin(a) * rf * 0.42, rf * (0.42 + 0.16 * s.roll(r, kind, 720 + j))))
	var st := _model(rounds, int(rf * 1.35) + 1, int(rf * 1.1) + 1, tones, kind)
	_stamps[key] = st
	return st


func _flame(tall: int, tones: Array[Color], kind: int) -> Image:
	var key := [-tall, tones[1], kind]
	if _stamps.has(key):
		return _stamps[key]
	var rounds: Array[Vector3] = []
	var wide := maxf(1.4, tall / 7.0)
	for j in 7:
		var u := float(j) / 6.0
		var r := wide * (0.45 + 0.75 * sin(PI * (0.12 + 0.80 * u)))
		rounds.append(Vector3((s.roll(tall, kind, 730 + j) - 0.5) * wide * 0.5, (u - 0.5) * (tall - r), r))
	var st := _model(rounds, int(wide * 1.6) + 1, tall / 2 + 1, tones, kind)
	_stamps[key] = st
	return st


## Rounds of leaf shaded as one mass: each pixel takes the light of the round
## that faces it most, broken up so that no edge is a clean circle.
func _model(rounds: Array[Vector3], rx: int, ry: int, tones: Array[Color], kind: int) -> Image:
	if season == "winter" and tones != CYPRESS:
		return _bare(rx, ry, kind)
	var st := Image.create_empty(rx * 2 + 1, ry * 2 + 1, false, Image.FORMAT_RGBA8)
	for y in range(-ry, ry + 1):
		for x in range(-rx, rx + 1):
			var best := -9.0
			var rim := 1.0
			for r in rounds:
				var dx := (float(x) - r.x) / r.z
				var dy := (float(y) - r.y) / r.z
				var d := dx * dx + dy * dy
				if d < 1.0:
					rim = minf(rim, d)
					best = maxf(best, sqrt(1.0 - d) * 0.25 - dx * 0.38 - dy * 0.58)
			if best < -8.0:
				continue
			var n := grain(x + kind * 97, y + rx * 31)
			if rim > 0.72 and n < 0.42:
				continue
			best += (n - 0.5) * 0.42 - 0.16 * float(y) / ry
			var tone := tones[3] if best > 0.50 else (tones[2] if best > 0.20 else (tones[1] if best > -0.14 else tones[0]))
			st.set_pixel(x + rx, y + ry, ink(tone))
	return st


## The same crown in winter: boughs from the fork out to where the leaves were,
## each with a few twigs, and snow along the upper side of the thick ones.
func _bare(rx: int, ry: int, kind: int) -> Image:
	var st := Image.create_empty(rx * 2 + 1, ry * 2 + 1, false, Image.FORMAT_RGBA8)
	var boughs := clampi(rx + 1, 3, 11)
	for j in boughs:
		var u := (float(j) + 0.5) / boughs * 2.0 - 1.0
		var tip := Vector2(u * rx * 0.92, -ry * (0.95 - 0.55 * u * u) * (0.8 + 0.2 * s.roll(j, kind, 735)))
		var fork := Vector2(0, ry * 0.75)
		var bend := Vector2(u * rx * 0.25, ry * 0.05)
		var steps := int(fork.distance_to(tip)) + 1
		for k in steps:
			var a := float(k) / steps
			var at := fork.lerp(bend, a).lerp(bend.lerp(tip, a), a)
			var tone := TWIG[0].lerp(TWIG[2], a)
			_twig(st, at, tone)
			if a < 0.6 and k % 3 == 1 and rx > 5:
				_twig(st, at + Vector2(0, -1), SNOW)
			if k > steps / 3 and k % 3 == 0:
				for m in 1 + rx / 4:
					_twig(st, at + Vector2((m + 1) * (1.0 if (k + j) % 2 else -1.0), -m - 1), TWIG[1].lerp(TWIG[2], 0.5))
	return st


func _twig(st: Image, at: Vector2, c: Color) -> void:
	RegionBake.dot(st, int(at.x + st.get_width() * 0.5), int(at.y + st.get_height() * 0.5), ink(c))


# --- windows and roofs ------------------------------------------------------------

## A 4x6 pane in a white frame. Whether it is lit, dark or boarded follows the
## town's figures exactly as `RegionBake._window` does; a lit one is told to the
## life layer once, on the night pass.
func pane(wx: int, wy: int, key: int, frame: Color = FRAME) -> void:
	var r := s.roll(key, wx, wy)
	var boarded := s.unemployment * 0.85 + s.trouble * 0.2 - 0.06
	box(wx - 1, wy - 1, 6, 8, frame)
	box(wx - 1, wy + 7, 6, 1, frame.darkened(0.35))
	if r < boarded:
		box(wx, wy, 4, 6, Color(0.50, 0.38, 0.25))
		box(wx, wy + 1, 4, 1, Color(0.62, 0.49, 0.33))
		box(wx, wy + 4, 4, 1, Color(0.62, 0.49, 0.33))
		glow(wx, wy, 4, 6, RegionBake.BOARD)            # not lit, but told from dark glass
		return
	box(wx, wy, 4, 6, GLASS)
	dot(wx, wy, GLASS_SKY)
	dot(wx + 1, wy, GLASS_SKY)
	dot(wx, wy + 1, GLASS_SKY)
	if s.roll(key, 3) < 0.45:
		box(wx + 2, wy, 2, 4, Color(0.86, 0.83, 0.74))   # a net curtain
	box(wx, wy + 2, 4, 1, frame.darkened(0.12))
	if not night or r < boarded + 0.22 + s.trouble * 0.35 - s.development * 0.18:
		return
	var tone := RegionBake.LIT_COOL if s.roll(key, 1) < 0.15 else RegionBake.LIT.darkened(s.roll(key, 2) * 0.3)
	glow(wx, wy, 4, 6, tone)
	glow(wx, wy + 2, 4, 1, tone.darkened(0.45))
	if s.roll(key, 3) < 0.45:
		glow(wx + 2, wy, 2, 2, tone.darkened(0.35))
	if s.roll(key, 4) < 0.12:
		s.tv_windows.append(Vector2i(wx, wy))
	s.lit_windows.append(Vector2i(wx + 2, wy + 3))


## A long roof seen from the street: `rows` high over a wall `w` wide at `x`,
## its slope drawn in by `slope` at each end, ribbed like sheet iron or slates.
func roof(x: int, eave: int, w: int, rows: int, slope: int, tone: Color, rib: int = 3) -> void:
	for i in rows:
		var up := float(rows - 1 - i) / maxf(1.0, rows - 1)
		var inset := int(up * slope) - 2
		var row := tone.lightened(0.14 * up) if i % 3 != 2 else tone.darkened(0.10)
		box(x + inset, eave - rows + i, w - inset * 2, 1, row)
	for rx in range(x, x + w, rib):
		for i in rows:
			var inset := int(float(rows - 1 - i) / maxf(1.0, rows - 1) * slope) - 2
			if rx > x + inset and rx < x + w - inset - 1:
				dot(rx, eave - rows + i, tone.darkened(0.16))
	var top := slope - 2
	box(x + top, eave - rows, w - top * 2, 1, tone.lightened(0.38))
	box(x - 2, eave - 1, w + 4, 1, tone.darkened(0.38))
	if season == "winter":
		for i in rows - 2:
			var inset := int(float(rows - 1 - i) / maxf(1.0, rows - 1) * slope) - 2
			box(x + inset, eave - rows + i - 1, w - inset * 2, 1, SNOW if i % 3 else SNOW_SHADE)
