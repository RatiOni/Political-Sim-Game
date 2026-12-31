class_name RegionFields
extends RefCounted

## Orvena's smallholdings behind the street (DECISIONS 7b). Two earlier tries
## laid bright plots behind every house, at the walls' own height and value, so
## a wall in front of a plot merged into one mass.
## The rule now: whatever stands behind a house is
## quieter than the house, and the fields get a place where they read as fields.
## The street opens onto them at both ends, between the hamlets and around the
## co-operative yard; there the plots run back to the horizon in full, with a
## lane, hedges, haystacks and a hut, and a quiet grove stands behind each
## hamlet (`RegionLowland.clearings` leaves the room). This was chosen over
## a tree line along the whole street.
##
## Distance drains the plots toward the sky's haze, so the far ones are quiet
## and the near ones carry the colour.

const HAZE := Color(0.105, 0.140, 0.165)         # a plot at the horizon, drained toward the sky
const LANE := Color(0.255, 0.185, 0.110)
const VERGE := Color(0.095, 0.120, 0.052)
const HAY := Color(0.330, 0.250, 0.095)
const BODY := Color(0.034, 0.078, 0.050)         # the shade inside a belt, behind the roofs
const BODY_MID := Color(0.048, 0.100, 0.060)     # lighter behind the walls, which are far brighter
const BODY_LOW := Color(0.026, 0.056, 0.038)     # and dim at its foot
const OLIVE := Color(0.055, 0.080, 0.032)
const AUTUMN := Color(0.110, 0.096, 0.034)
## Each crop: its ground, then its rows.
const CROPS: Array = [
	[Color(0.100, 0.155, 0.050), Color(0.155, 0.230, 0.070)],   # maize
	[Color(0.205, 0.135, 0.072), Color(0.135, 0.085, 0.050)],   # ploughed
	[Color(0.255, 0.205, 0.082), Color(0.205, 0.160, 0.065)],   # stubble
	[Color(0.080, 0.150, 0.060), Color(0.125, 0.215, 0.085)],   # vegetable beds
	[Color(0.125, 0.145, 0.062), Color(0.160, 0.175, 0.075)],   # pasture
]
const TIERS := 4
const ROW_STEP: Array[int] = [2, 2, 3, 3]
const HAZE_MAX := 0.45


## Full-depth fields in each stretch the street leaves open, a grove behind
## each run of houses between them.
static func paint(img: Image, s: RegionScene) -> void:
	RegionBake.gradient(img, 0, s.horizon, s.cols, s.ground,
		RegionLowland.EARTH.darkened(0.35), RegionLowland.EARTH.darkened(0.7), 4)
	var top := s.horizon + maxi(4, (s.ground - s.horizon) / 9)
	_strip(img, s, 0, s.cols, s.horizon, top + 1)
	var zones: Array[Vector2i] = []
	for z in s.open_ground:
		zones.append(z)
	zones.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	for z in zones:
		# A track only where there is room for plots either side of it, and not
		# through the co-operative's yard.
		_fan(img, s, z.x, z.y, z.y - z.x >= 40 and absi((z.x + z.y) / 2 - s.landmark_x) > 20)
	var edge := 0
	for z in zones:
		if z.x - edge >= 12:
			_belt(img, s, edge - 9, z.x + 9, top)
		edge = maxi(edge, z.y)
	if s.cols - edge >= 12:
		_belt(img, s, edge - 9, s.cols + 9, top)


# --- the distant patchwork --------------------------------------------------------

## A plot's colour at row `y`: drained toward the haze the nearer it lies to the
## horizon.
static func _hazed(s: RegionScene, y: int, c: Color) -> Color:
	var depth := float(s.ground - s.horizon)
	var t := clampf(1.0 - float(y - s.horizon) / (depth * 0.75), 0.0, 1.0)
	return c.lerp(HAZE, t * HAZE_MAX)


static func _px(img: Image, s: RegionScene, x: int, y: int, c: Color) -> void:
	RegionBake.dot(img, x, y, _hazed(s, y, c))


## Two tiers of small plots between `y0` and `y1`, each plot its own crop, a
## hedge between them and a low hedge along each tier's foot.
static func _strip(img: Image, s: RegionScene, x0: int, x1: int, y0: int, y1: int) -> void:
	var mid := y0 + (y1 - y0) * 2 / 5
	for tier in 2:
		var ya := y0 if tier == 0 else mid
		var yb := mid if tier == 0 else y1
		var x := x0 - int(s.roll(tier, 82) * 9.0)
		var last := -1
		var k := tier * 41
		while x < x1:
			var w := 8 + int(s.roll(k, 83) * float(8 + 5 * tier))
			var crop := int(s.roll(k, 84) * float(CROPS.size()))
			if crop == last:
				crop = (crop + 1) % CROPS.size()
			last = crop
			var c: Array = CROPS[crop]
			var a := maxi(x, x0)
			var b := mini(x + w, x1)
			for yy in range(ya, yb):
				var banded := yb - ya > 2 and (yy - ya) % 2 == 0
				RegionBake.fill(img, a, yy, b - a, 1, _hazed(s, yy, c[1] if banded else c[0]))
				_px(img, s, x, yy, RegionLowland.HEDGE)
			x += w
			k += 1
		for xx in range(x0, x1):
			if xx % 2 == 0:
				_px(img, s, xx, yb - 1, RegionLowland.HEDGE)


# --- full-depth fields ------------------------------------------------------------

## Where a hedge that meets the street at `b` stands at row `y`: the lots narrow
## toward the horizon about the middle of the opening, `vx`.
static func _x_at(vx: int, b: int, y: int, s: RegionScene) -> int:
	var t := float(y - s.horizon) / float(s.ground - s.horizon)
	return int(roundf(float(vx) + float(b - vx) * (0.4 + 0.6 * t)))


## Long lots running back to the horizon across the open ground [x0, x1), four
## tiers deep and each tier its own crop, hedges narrowing toward the horizon,
## and a lane down the middle where `lane` is set.
static func _fan(img: Image, s: RegionScene, x0: int, x1: int, lane: bool) -> void:
	var hz := s.horizon
	var g := s.ground
	var depth := g - hz
	var vx := (x0 + x1) / 2
	# Where each hedge meets the street.
	var bx: Array[int] = []
	var edge := x0 - 12
	var k := 0
	while edge < x1 + 12:
		bx.append(edge)
		edge += 14 + int(s.roll(x0 + k, 73) * 12.0)
		k += 1
	bx.append(edge)
	var lots := bx.size() - 1
	var crops: Array = []
	for j in TIERS:
		var row: Array[int] = []
		for i in lots:
			var c := int(s.roll(x0 + i * 5, 74, j) * float(CROPS.size()))
			if i > 0 and c == row[i - 1]:
				c = (c + 1) % CROPS.size()
			if j > 0 and c == (crops[j - 1] as Array)[i]:
				c = (c + 2) % CROPS.size()
			row.append(c)
		crops.append(row)
	var cuts: Array[int] = [hz, hz + depth / 7, hz + depth * 3 / 10, hz + depth * 3 / 5, g]
	var before: Array[int] = []
	for b in bx:
		before.append(_x_at(vx, b, hz, s))
	for y in range(hz, g):
		var tier := 0
		while tier < TIERS - 1 and y >= cuts[tier + 1]:
			tier += 1
		var on_row := (y - cuts[tier]) % ROW_STEP[tier] == 0
		var now: Array[int] = []
		for b in bx:
			now.append(_x_at(vx, b, y, s))
		for i in lots:
			var a := now[i] + 1
			var z := now[i + 1] - 1
			if z < a:
				continue
			var c: Array = CROPS[crops[tier][i]]
			RegionBake.fill(img, a, y, z - a + 1, 1, _hazed(s, y, c[1] if on_row else c[0]))
			if s.roll(a + y * 13, 75) < 0.10:
				_px(img, s, a + int(s.roll(y, a, 76) * float(z - a + 1)), y, c[1] if not on_row else c[0])
		for i in bx.size():
			for xx in range(mini(before[i], now[i]), maxi(before[i], now[i]) + 1):
				_px(img, s, xx, y, RegionLowland.HEDGE)
			if (y + i) % 7 == 0:
				_px(img, s, now[i] + 1 - 2 * ((y + i) % 2), y, RegionLowland.HEDGE.lightened(0.22))
		if tier > 0 and y == cuts[tier]:
			for xx in range(now[0], now[lots] + 1):
				if (xx + tier) % 2 == 0:
					_px(img, s, xx, y, RegionLowland.HEDGE)
		before = now
	if lane:
		_lane(img, s, vx)
	_details(img, s, bx, vx, lane, cuts)


## A track from the street to the horizon: wide and rutted near, a thread far
## off, winding a little so that it does not read as a post.
static func _lane(img: Image, s: RegionScene, vx: int) -> void:
	var depth := float(s.ground - s.horizon)
	var phase := s.roll(vx, 96) * TAU
	for y in range(s.horizon, s.ground):
		var t := float(y - s.horizon) / depth
		var cx := vx + int(roundf(sin(t * 5.0 + phase) * 5.0 * t))
		var half := int(roundf(7.0 * t * t))
		RegionBake.fill(img, cx - half - 2, y, half * 2 + 5, 1, _hazed(s, y, VERGE))
		RegionBake.fill(img, cx - half, y, half * 2 + 1, 1, _hazed(s, y, LANE))
		if half >= 3:
			_px(img, s, cx - half / 2, y, LANE.darkened(0.4))
			_px(img, s, cx + half / 2, y, LANE.darkened(0.4))


## Haystacks in the near tier, a tin hut in the middle one, poplars on a hedge.
static func _details(img: Image, s: RegionScene, bx: Array[int], vx: int, lane: bool, cuts: Array[int]) -> void:
	var lots := bx.size() - 1
	var near := cuts[3] + 4
	var mid := cuts[2] + 5
	var huts := 0
	for i in lots:
		var a := _x_at(vx, bx[i], near, s)
		var z := _x_at(vx, bx[i + 1], near, s)
		if lane and a < vx + 12 and z > vx - 12:
			continue
		if z - a >= 9 and s.roll(i, 85, vx) < 0.45:
			_stack(img, (a + z) / 2, near + 3)
		var ma := _x_at(vx, bx[i], mid, s)
		var mz := _x_at(vx, bx[i + 1], mid, s)
		if huts == 0 and mz - ma >= 12 and s.roll(i, 86, vx) < 0.5:
			_hut(img, s, ma + (mz - ma - 10) / 2, mid + 2)
			huts += 1
	var trees := 0
	for i in range(1, lots):
		if trees < 2 and not (lane and absi(bx[i] - vx) <= 14) and s.roll(i, 87, vx) < 0.4:
			var tx := _x_at(vx, bx[i], cuts[1] + 3, s)
			RegionLowland.poplar(img, tx, cuts[1] + 4, 9 + int(s.roll(i, 88) * 4.0),
				RegionLowland.FAR.lerp(RegionLowland.CANOPY, 0.5), RegionLowland.CANOPY_LIT.darkened(0.2))
			trees += 1


static func _stack(img: Image, x: int, y: int) -> void:
	for r in 3:
		var w := 2 + r * 2
		RegionBake.fill(img, x - w / 2, y - 2 + r, w, 1, HAY.darkened(0.12 * float(r)))
		RegionBake.dot(img, x - w / 2, y - 2 + r, HAY.lightened(0.15))


static func _hut(img: Image, s: RegionScene, x: int, y: int) -> void:
	var tin := RegionLowland.TIN
	RegionBake.fill(img, x, y - 5, 10, 5, tin.darkened(0.3))
	RegionBake.fill(img, x - 1, y - 7, 12, 2, tin.darkened(0.55))
	RegionBake.fill(img, x + 6, y - 4, 2, 2, RegionBake.LIT.darkened(0.2) if s.roll(x, 12) < 0.6 else RegionLowland.DARK)


# --- the belt of foliage behind the houses ----------------------------------------

## A foliage crown's colour: a dark green, sometimes olive, in autumn now and
## then a turning one.
static func _foliage(s: RegionScene, x: int, autumn: bool) -> Color:
	var r := s.roll(x, 81)
	if autumn and r < 0.09:
		return AUTUMN
	return RegionLowland.CANOPY.lerp(OLIVE, r)


## The highest row a house paints within a few columns of `x`, or `s.ground`
## where none stands: the belt behind rises above it, so every roof is cut
## against foliage and the fields show only where no house is.
static func _roofline(s: RegionScene, x: int) -> int:
	var best := s.ground
	for b in s.buildings:
		var bx := int(b["x"])
		var w := int(b["w"])
		if x < bx - 6 or x > bx + w + 5:
			continue
		var top := s.ground - int(b["h"])
		var c := clampi(x, bx - 1, bx + w)
		var y := top - 2
		if not bool(b["flat"]):
			y = top - 1 - mini(mini(c - bx + 1, bx + w - c), w / 2)
		best = mini(best, y)
	return best


## A dark bank of foliage standing behind the houses from `x0` to `x1`, its
## crown line near `top` and higher behind a roof. The shade inside it is dim
## where a roof stands before it and lighter behind the walls, so whatever
## stands in front reads against it. The crowns taper to nothing at its ends.
static func _belt(img: Image, s: RegionScene, x0: int, x1: int, top: int) -> void:
	var g := s.ground
	var depth := maxi(1, g - top)
	var width := x1 - x0
	var autumn := s.season() == "autumn"
	var phase := s.roll(x0, 77) * TAU
	var line := PackedInt32Array()
	line.resize(width)
	for i in width:
		var swell := 2.0 * (0.5 + 0.5 * sin(float(x0 + i) * 0.09 + phase))
		var taper := maxf(0.0, 1.0 - float(mini(i, width - 1 - i)) / 10.0) * 8.0
		var y := top + int(swell) + int(taper)
		var roof := _roofline(s, x0 + i)
		if roof < s.ground:
			y = mini(y, maxi(s.horizon + 3, roof - 3))
		line[i] = y
	var high := top
	for i in width:
		high = mini(high, line[i])
	var shade := PackedColorArray()
	for y in range(high, g):
		var t := clampf(float(y - top) / float(depth), 0.0, 1.0)
		shade.append(BODY.lerp(BODY_MID, t / 0.55) if t < 0.55 else BODY_MID.lerp(BODY_LOW, (t - 0.55) / 0.45))
	for i in width:
		var cx := x0 + i
		if cx < 0 or cx >= s.cols:
			continue
		for y in range(line[i] + 3, g):
			RegionBake.dot(img, cx, y, shade[y - high])
	# The crown line.
	var x := x0 - 2
	while x < x1 + 2:
		var rx := 4 + int(s.roll(x, 78) * 4.0)
		var ry := 3 + int(s.roll(x, 79) * 3.0)
		var tone := _foliage(s, x, autumn)
		RegionLowland.crown(img, x, line[clampi(x - x0, 0, width - 1)] + ry - 1, rx, ry, tone, tone.lightened(0.14))
		x += rx + 1 + int(s.roll(x, 80) * 3.0)
	# Two ranks of crowns inside the bank, so it is foliage and not a flat shade.
	for rank in 2:
		x = x0 + 4 + rank * 5
		while x < x1:
			var cy := top + depth * (7 + 6 * rank) / 20 + int(s.roll(x, 89 + rank) * float(depth / 8))
			var body := BODY if rank == 0 else BODY_MID
			var tone := body.lerp(_foliage(s, x + rank, autumn), 0.45 + 0.2 * float(rank))
			RegionLowland.crown(img, x, cy, 4 + int(s.roll(x, 90) * 4.0), 3 + int(s.roll(x, 91) * 2.0), tone, tone.lightened(0.14))
			x += 9 + int(s.roll(x, 92 + rank) * 7.0)
	# Trunks at the foot, seen where no house stands before them.
	x = x0 + 6
	while x < x1:
		var th := 6 + int(s.roll(x, 97) * 5.0)
		RegionBake.fill(img, x, g - th, 1 + int(s.roll(x, 98) * 2.0), th, RegionLowland.TRUNK.darkened(0.35))
		x += 11 + int(s.roll(x, 99) * 12.0)
