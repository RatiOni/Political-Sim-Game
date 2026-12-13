class_name EpilogueProps
extends RefCounted

## What the two open wounds became, painted onto the baked Vashtera of 2005
## (`RegionBake`): Vetrenka on the left third of the frame, Vasca on the
## far range to the right. Each ending returns its layer name for
## `EpilogueScene.layers()`. Pure functions of the scene and the status.

const STONE := Color(0.58, 0.55, 0.50)
const STEEL := Color(0.34, 0.38, 0.42)
const RANGE := Color(0.19, 0.19, 0.27)
const SNOW := Color(0.66, 0.68, 0.76)
const CHAR := Color(0.05, 0.045, 0.045)
const EMBER := Color(1.0, 0.45, 0.15)
const WIRE := Color(0.30, 0.31, 0.33)
const FLAG_ARDENIA := Color(0.89, 0.60, 0.23)
const FLAG_VETRENKA := Color(0.22, 0.42, 0.62)
const CANDLE := Color(1.0, 0.86, 0.55)
const HULL := Color(0.24, 0.20, 0.17)
const BARRIER := Color(0.60, 0.58, 0.52)
const PALE_WAX := Color(0.86, 0.84, 0.76)


## The third of the frame that is Vetrenka's.
static func left(s: RegionScene) -> int:
	return s.cols / 3


static func sky_bottom(s: RegionScene, x: int) -> int:
	return int(roundf(s.sky_mask.get_pixel(clampi(x, 0, s.cols - 1), 0).r * s.h))


# --- Vetrenka ---------------------------------------------------------------

static func vetrenka(img: Image, s: RegionScene, status: String) -> String:
	match status:
		"settled":
			bridge(img, s)
			return "vetrenka_bridge"
		"partitioned":
			fence(img, s, false)
			return "vetrenka_fence"
		"partitioned_contested":
			fence(img, s, true)
			return "vetrenka_fence_alarm"
		"retaken":
			monument(img, s)
			return "vetrenka_monument"
		"routed":
			lost(img, s)
			return "vetrenka_lost"
	checkpoint(img, s)
	return "vetrenka_line"


## A steel arch over the Kesla, lamps along its deck, a flag at either end.
static func bridge(img: Image, s: RegionScene) -> void:
	var x0 := 6
	var x1 := left(s) + 10
	var deck := s.water_top + 5
	var rise := 34
	fill(img, x0 - 6, deck, x1 - x0 + 12, 3, STONE.darkened(0.2))
	fill(img, x0 - 6, deck, x1 - x0 + 12, 1, STONE.lightened(0.1))
	for px in [x0, x1 - 4]:
		fill(img, px, deck + 3, 4, s.h - deck - 3, STONE.darkened(0.35))
	for x in range(x0, x1):
		var u := float(x - x0) / float(x1 - x0)
		var y := deck - int(rise * 4.0 * u * (1.0 - u))
		fill(img, x, y, 1, 3, STEEL)
		RegionBake.dot(img, x, y, STEEL.lightened(0.35))
		if (x - x0) % 8 == 4:
			fill(img, x, y + 3, 1, maxi(0, deck - y - 3), STEEL.darkened(0.2))   # hangers
		if (x - x0) % 24 == 12:
			fill(img, x, deck - 4, 1, 4, RegionBake.IRON.lightened(0.3))
			RegionBake.dot(img, x, deck - 5, RegionLife.LAMP)
			FrontPageProps.glow(img, x, deck - 5, 4, RegionLife.LAMP, 0.35)
	for k in 2:
		var fx: int = [x0 + 1, x1 - 3][k]
		fill(img, fx, deck - 16, 1, 16, RegionBake.IRON.lightened(0.45))
		var c: Color = [FLAG_ARDENIA, FLAG_VETRENKA][k]
		var dir := 1 if k == 0 else -8
		fill(img, fx + dir, deck - 16, 7, 5, c)
		fill(img, fx + dir, deck - 12, 7, 1, c.darkened(0.3))


## The partition: a line of posts and wire standing in the Kesla itself,
## a boom across the water, floodlit from a pole at its end.
static func fence(img: Image, s: RegionScene, alarm: bool) -> void:
	var top := s.water_top - 8
	var bottom := s.water_top + 16
	var w := left(s)
	for x in range(0, w, 7):
		fill(img, x, top, 2, bottom - top, WIRE.lightened(0.15))
		fill(img, x + 1, top, 1, bottom - top, WIRE.darkened(0.3))
		for k in range(2, 10, 2):   # its reflection, broken
			RegionBake.dot(img, x + (k / 2) % 2, bottom + k, WIRE.darkened(0.1))
	for row in [top + 2, top + 7, top + 12]:
		fill(img, 0, row, w, 1, WIRE.lightened(0.05))
	for x in range(0, w):
		for y in range(top + 3, bottom - 2):
			if (x + y) % 5 == 0 and (x - y) % 3 == 0:
				RegionBake.dot(img, x, y, WIRE)
	for x in range(0, w, 2):   # razor wire coiled along the top
		RegionBake.dot(img, x, top - 1 - (x / 2) % 2, WIRE.lightened(0.35))
		RegionBake.dot(img, x + 1, top - 2 + (x / 2) % 2, WIRE.lightened(0.15))
	fill(img, 0, bottom - 3, w, 3, BARRIER.darkened(0.55))   # the floating boom
	for x in range(0, w, 8):
		fill(img, x, bottom - 3, 4, 1, BARRIER.darkened(0.2))
	if alarm:
		for x in range(14, w, 28):
			FrontPageProps.glow(img, x + 1, top - 4, 7, UiPalette.BAD, 0.35)
			fill(img, x, top - 5, 3, 2, UiPalette.BAD)
	var px := w - 4
	fill(img, px, s.ground - 30, 2, 30, RegionBake.IRON.lightened(0.3))
	fill(img, px - 3, s.ground - 31, 8, 3, RegionBake.IRON.lightened(0.15))
	fill(img, px - 2, s.ground - 29, 6, 1, RegionBake.LIT_COOL)
	FrontPageProps.glow(img, px + 1, s.ground - 28, 10, RegionBake.LIT_COOL, 0.25)



## Vetrenka retaken: a floodlit obelisk on the embankment, a gold tip.
static func monument(img: Image, s: RegionScene) -> void:
	var cx := left(s) / 2
	var base := s.road_top - 2
	var tall := 120
	for k in 4:
		fill(img, cx - 12 + k * 2, base - 4 + k, 24 - k * 4, 1, STONE.darkened(0.3 - k * 0.05))
	fill(img, cx - 9, base - 12, 18, 8, STONE.darkened(0.15))
	fill(img, cx - 9, base - 12, 18, 1, STONE.lightened(0.15))
	for y in tall:
		var half := int(lerpf(3.0, 5.0, float(y) / tall))
		var row := base - 12 - tall + y
		fill(img, cx - half, row, half * 2, 1, STONE.lerp(RegionBake.LIT, 0.25 * float(y) / tall))
		fill(img, cx + half - 2, row, 2, 1, STONE.darkened(0.3))
		RegionBake.dot(img, cx - half, row, STONE.lightened(0.25))
	for i in 5:
		fill(img, cx - 3 + i * 3 / 4, base - 12 - tall - 5 + i, 6 - i * 3 / 2, 1, RegionBake.GOLD)
	fill(img, cx - 1, base - 12 - tall - 7, 2, 2, RegionBake.GOLD.lightened(0.3))
	FrontPageProps.glow(img, cx, base - 10, 22, RegionBake.LIT, 0.30)
	for lx in [cx - 14, cx + 13]:   # the floodlights at its foot
		fill(img, lx, base - 3, 2, 2, RegionLife.LAMP)


## Vetrenka lost: the left of the skyline burnt black and still
## smouldering, the new ceasefire line in alarm red along the water.
static func lost(img: Image, s: RegionScene) -> void:
	var w := left(s)
	for x in w:
		var fade := clampf(float(w - x) / 24.0, 0.0, 1.0)
		var top := sky_bottom(s, x)
		for y in range(top, s.ground):
			var c := img.get_pixel(x, y)
			var lit := c.r > 0.7 and c.g > 0.5
			c = c.lerp(CHAR, 0.78 * fade)
			if lit and s.roll(x, y, 77) < 0.25:
				c = EMBER.darkened(0.25)
			img.set_pixel(x, y, c)
	for k in 3:
		var px := 20 + k * 62
		FrontPageProps.glow(img, px, s.ground - 10, 14, EMBER, 0.30)
		FrontPageProps.plume(img, s, px, s.ground - 16, s.ground - 30, 0.35)
	for dx in range(0, w, 9):
		fill(img, dx, s.front, 5, 2, UiPalette.BAD)


## Unresolved: a dim checkpoint on the embankment, the boom raised,
## sandbags and one weak lamp. Nothing settled, nothing burning.
static func checkpoint(img: Image, s: RegionScene) -> void:
	var hx := left(s) / 2 - 10
	var g := s.road_top - 1
	fill(img, hx, g - 16, 14, 16, WIRE.darkened(0.1))
	fill(img, hx + 11, g - 16, 3, 16, WIRE.darkened(0.4))
	fill(img, hx - 2, g - 18, 18, 2, WIRE.lightened(0.15))
	fill(img, hx + 3, g - 12, 6, 4, RegionBake.LIT.darkened(0.5))
	fill(img, hx + 5, g - 7, 3, 7, RegionBake.DARK_GLASS)
	for k in 5:   # sandbags
		fill(img, hx - 14 + k * 3, g - 3 - (k % 2) * 3, 5, 3, RegionBake.DIRT.lightened(0.35 - 0.05 * (k % 2)))
	# The boom, raised: a striped pole tilted up from its post.
	var post := hx + 18
	fill(img, post, g - 8, 3, 9, WIRE.lightened(0.1))
	for k in 34:
		var x := post + 2 + int(k * 0.8)
		var y := g - 8 - int(k * 0.6)
		var band := (k / 4) % 2 == 0
		fill(img, x, y, 1, 2, BARRIER if band else BARRIER.darkened(0.5))
	fill(img, hx + 6, g - 30, 1, 12, RegionBake.IRON.lightened(0.3))
	fill(img, hx + 4, g - 31, 4, 2, RegionBake.LIT.darkened(0.3))
	FrontPageProps.glow(img, hx + 6, g - 29, 8, RegionBake.LIT, 0.18)
	for dx in range(0, left(s), 4):   # the old line, painted on the kerb
		RegionBake.dot(img, dx, s.front, BARRIER.darkened(0.35))


# --- Vasca ------------------------------------------------------------------

## The far range on the right, highest at the edge, painted only into open
## sky so it stands behind the town. Returns the summit.
static func range_right(img: Image, s: RegionScene) -> Vector2i:
	var x0 := int(s.cols * 0.45)
	var ys := RegionBake.ridge(s, 0.0, 26.0, 0.68)
	var tops := PackedInt32Array()
	tops.resize(s.cols)
	for x in range(x0, s.cols):
		var u := float(x - x0) / float(s.cols - x0)
		# A rising mass, roughened by a smoothed ridge so it has summits and
		# saddles but no single-pixel spikes.
		var summits := 14.0 * pow(absf(sin(x * 0.043 + 0.6)), 4.0) + 8.0 * pow(absf(sin(x * 0.11)), 6.0)
		tops[x] = int(s.horizon - 4 - 64.0 * pow(u, 1.4) + (ys[x] - summits) * smoothstep(0.0, 0.4, u))
	var peak := Vector2i(s.cols - 30, s.h)
	var snowline := s.horizon - 58
	for x in range(x0, s.cols):
		var y := tops[x]
		var lit := x >= x0 + 3 and tops[x] < tops[x - 3]   # slopes facing the moon
		var cap := clampi((snowline - y) / 2, 0, 10)
		for yy in range(y, sky_bottom(s, x)):
			var k := clampf(float(yy - y) / 50.0, 0.0, 1.0)
			var c := RANGE.lightened(0.14).lerp(RANGE.darkened(0.3), k)
			if lit and yy < y + 10:
				c = c.lightened(0.10 * (1.0 - float(yy - y) / 10.0))
			if y < snowline and yy < y + cap + (1 if RegionBake.BAYER[(yy % 4) * 4 + x % 4] < 8 else 0):
				c = SNOW.darkened(0.05 if lit else 0.35)
			img.set_pixel(x, yy, c)
		if x > s.cols - 110 and x < s.cols - 16 and y < peak.y:
			peak = Vector2i(x, y)
	return peak


static func vasca(img: Image, s: RegionScene, status: String) -> String:
	var peak := range_right(img, s)
	match status:
		"captured":
			hut(img, peak, false)
			return "vasca_dark"
		"dead":
			memorial(img, s)
			return "vasca_stone"
		"exiled":
			boat(img, s)
			return "vasca_boat"
	hut(img, peak, true)
	return "vasca_light"


static func hut(img: Image, peak: Vector2i, lit: bool) -> void:
	var x := peak.x
	var y := peak.y + 6
	fill(img, x - 5, y, 11, 6, RANGE.darkened(0.45))
	for i in 3:
		fill(img, x - 6 + i * 2, y - 1 - i, 13 - i * 4, 1, RANGE.darkened(0.6))
	if lit:
		FrontPageProps.glow(img, x, y + 3, 9, RegionBake.LIT, 0.45)
		fill(img, x - 1, y + 2, 2, 2, RegionBake.LIT)
	else:
		fill(img, x - 1, y + 2, 2, 2, RegionBake.DARK_GLASS)


## A stone on the embankment, candles at its foot.
static func memorial(img: Image, s: RegionScene) -> void:
	var cx := int(s.cols * 0.86)
	var base := s.road_top - 1
	fill(img, cx - 6, base - 2, 13, 2, STONE.darkened(0.35))
	fill(img, cx - 4, base - 16, 9, 14, STONE.darkened(0.1))
	fill(img, cx - 3, base - 17, 7, 1, STONE.darkened(0.1))
	fill(img, cx + 3, base - 16, 2, 14, STONE.darkened(0.35))
	fill(img, cx - 2, base - 13, 5, 1, STONE.darkened(0.4))   # the carved name
	fill(img, cx - 2, base - 10, 4, 1, STONE.darkened(0.4))
	FrontPageProps.glow(img, cx, base - 3, 12, CANDLE, 0.40)
	for k in [-7, -5, 6, 8]:
		RegionBake.dot(img, cx + k, base - 2, PALE_WAX)
		RegionBake.dot(img, cx + k, base - 3, CANDLE)


## A small boat out on the Kesla with a lamp at the stern.
static func boat(img: Image, s: RegionScene) -> void:
	var x := int(s.cols * 0.80)
	var y := s.water_top + 18
	for row in 4:
		fill(img, x + row, y + row, 24 - row * 2, 1, HULL.darkened(0.1 * row))
	fill(img, x, y - 1, 24, 1, HULL.lightened(0.25))
	fill(img, x + 10, y - 16, 1, 15, HULL.lightened(0.2))
	for i in 10:
		fill(img, x + 11, y - 15 + i, i * 7 / 10, 1, PALE_WAX.darkened(0.25))
	fill(img, x + 2, y - 4, 1, 3, HULL.lightened(0.2))
	fill(img, x + 1, y - 6, 3, 2, RegionLife.LAMP)
	FrontPageProps.glow(img, x + 2, y - 5, 7, RegionLife.LAMP, 0.40)
	for k in range(2, s.h - y, 2):   # its light broken on the water
		fill(img, x + 1 + (k / 2) % 3 - 1, y + k, maxi(1, 3 - k / 8), 1, RegionLife.LAMP.darkened(0.3 + k * 0.03))


# --- shared -----------------------------------------------------------------

static func fill(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	RegionBake.fill(img, x, y, w, h, c)

