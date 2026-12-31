class_name RegionUpkeep
extends RefCounted

## How a town's upkeep shows, laid over what `RegionTown` paints. `wear` is a
## place running down: holes and patches in the road, lines worn off it, weeds
## and litter on the path, stains and tin patches on the houses, the landmark
## streaked and peeling, lamps dead. `polish` is a place done up: a remade road
## with its lines and a crossing, benches, bins, flower tubs, young trees,
## shelters at the stops. Both come from development (`RegionScene.wear`,
## `.polish`), so a region that is looked after changes face, and so does one
## that is left.

const STAIN := Color(0.30, 0.26, 0.24)
const TIMBER := Color(0.62, 0.47, 0.32)


# --- the road --------------------------------------------------------------------------

## Holes with water standing in them, and earth coming through at the edges.
static func road_worn(p: RegionTown, tar: Color) -> void:
	var s := p.s
	var wear := s.road_wear
	if wear <= 0.05 or p.season == "winter":
		return
	var y0 := s.road_top
	for i in int(s.cols / 34.0 * wear):
		var x := int(s.roll(i, 931) * (s.cols - 12))
		var y := y0 + 2 + int(s.roll(i, 932) * (s.road_h - 6))
		var w := 7 + int(s.roll(i, 933) * 7.0 * wear)
		p.box(x + 1, y, w - 2, 1, tar.darkened(0.30))
		p.box(x, y + 1, w, 2, p.earth_tone.darkened(0.22))
		p.box(x + 1, y + 3, w - 2, 1, tar.darkened(0.38))
		if s.roll(i, 934) < 0.6:                                # rain in it, holding the sky
			p.box(x + 1, y + 1, w - 3, 1, Color(0.56, 0.68, 0.76))
			p.dot(x + 2, y + 1, Color(0.82, 0.90, 0.94))
	if not s.paved or wear < 0.4:
		return
	for x in s.cols:                                           # the edges breaking up
		for edge in 2:
			var bite := int((p.grain(x / 3, 935 + edge) - 0.45) * 7.0 * wear)
			if bite > 0:
				p.box(x, y0 if edge == 0 else s.front - bite, 1, bite, p.earth_tone.lightened(0.10))


## A road remade: edge lines, and a crossing in front of the hall.
static func road_kept(p: RegionTown) -> void:
	var s := p.s
	if not s.paved or s.polish < 0.25 or p.season == "winter":
		return
	var line := Color(0.95, 0.93, 0.84)
	p.box(0, s.road_top + 1, s.cols, 1, line.darkened(0.12))
	p.box(0, s.front - 2, s.cols, 1, line.darkened(0.12))
	for b in s.buildings:
		if int(b["kind"]) == RegionScene.Build.CIVIC:
			var x := int(b["x"]) + int(b["w"]) / 2 - 7
			for k in 4:
				p.box(x + k * 4, s.road_top + 2, 2, s.road_h - 4, line)


# --- the path --------------------------------------------------------------------------

static func verge(p: RegionTown) -> void:
	var s := p.s
	var g := s.ground
	var deep := s.road_top - g
	if p.season != "winter":
		for i in int(s.cols * 0.5 * s.wear):                    # weeds through the path, litter on it
			var x := int(s.roll(i, 941) * s.cols)
			var h := 1 + int(s.roll(i, 942) * 3.0)
			if i % 5 == 0:
				p.dot(x, g + 1 + int(s.roll(i, 943) * (deep - 1)), [Color(0.90, 0.88, 0.82), Color(0.50, 0.62, 0.74), Color(0.80, 0.42, 0.30)][i % 3])
			else:
				p.box(x, s.road_top - h, 1, h, p.turf_tone.darkened(0.12 + 0.2 * s.roll(i, 944)))
	if s.wear > 0.55:
		for i in int(s.cols / 150) + 1:                         # bags nobody has fetched
			var x := int((i + 0.2 + 0.6 * s.roll(i, 945)) * 150.0)
			for k in 3:
				p.box(x + k * 3 - k / 2, g + 1 - (k % 2) * 2, 4, 3 + (k % 2) * 2, Color(0.16, 0.16, 0.18).lightened(0.10 * k))
	if s.polish < 0.3:
		return
	for i in int(s.cols / 110) + 1:                             # a bench, a bin, a tub of flowers
		var x := int((i + 0.35 + 0.3 * s.roll(i, 946)) * 110.0)
		if _taken(s, x, 22):
			continue
		p.box(x, g - 1, 11, 1, TIMBER)
		p.box(x, g - 4, 11, 1, TIMBER.lightened(0.2))
		p.box(x + 1, g - 3, 1, 4, RegionKit.STEEL)
		p.box(x + 9, g - 3, 1, 4, RegionKit.STEEL)
		p.box(x + 14, g - 4, 3, 5, Color(0.26, 0.44, 0.36))
		if s.polish > 0.6:
			p.box(x - 7, g - 2, 5, 3, Color(0.70, 0.66, 0.60))
			if p.season in ["spring", "summer"]:
				for k in 5:
					p.dot(x - 7 + k, g - 3 - k % 2, [Color(0.86, 0.26, 0.30), Color(0.98, 0.84, 0.24), Color(0.95, 0.94, 0.90)][k % 3])
			else:
				p.box(x - 7, g - 3, 5, 1, Color(0.30, 0.44, 0.26) if p.season != "winter" else RegionPaint.SNOW)


## True where a lamp post already stands within `w` of `x`, or a painted name does.
static func _taken(s: RegionScene, x: int, w: int) -> bool:
	if _hides_a_name(s, x - 8, x + 18):
		return true
	for lx in s.lamps:
		if absi(lx - x) < w:
			return true
	return false


static func _hides_a_name(s: RegionScene, x0: int, x1: int) -> bool:
	return s.signs.any(func(sign: Vector2i) -> bool: return x1 >= sign.x and x0 <= sign.y)


## A dead lamp: the post leaning, the head hanging off it.
static func dead_lamp(p: RegionTown, lx: int) -> void:
	var g := p.s.ground
	p.box(lx + 3, g - 25, 3, 2, Color(0.30, 0.30, 0.32))
	p.dot(lx + 5, g - 23, Color(0.30, 0.30, 0.32))


## A shelter at the stop where the town can afford one.
static func shelter(p: RegionTown, sx: int) -> void:
	var s := p.s
	if s.polish < 0.25 and not s.legacies.has("works") or _hides_a_name(s, sx + 3, sx + 18):
		return
	var y := s.road_top
	p.box(sx + 3, y - 14, 15, 1, Color(0.30, 0.44, 0.52))
	p.box(sx + 3, y - 13, 15, 1, Color(0.20, 0.30, 0.36))
	p.box(sx + 17, y - 13, 1, 13, RegionKit.STEEL)
	p.shade(sx + 4, y - 12, 13, 9, Color(0.62, 0.78, 0.86), 0.35)
	p.box(sx + 5, y - 4, 10, 1, TIMBER)
	p.glow(sx + 4, y - 12, 13, 1, Color(1.0, 0.92, 0.70))


## The hall where the state no longer reaches: boards over its door and windows.
static func shut_hall(p: RegionTown, x: int, w: int, porch: int) -> void:
	var g := p.s.ground
	var board := Color(0.50, 0.38, 0.25)
	for wx: int in [x + 3, x + 11, x + w - 17, x + w - 9]:
		for st in 2:
			p.box(wx, g - 14 - st * 12, 4, 6, board)
			p.box(wx, g - 12 - st * 12, 4, 1, board.lightened(0.2))
			p.glow(wx, g - 14 - st * 12, 4, 6, RegionBake.BOARD)
	p.box(porch + 9, g - 16, 9, 14, board)
	for k in 3:
		p.box(porch + 9, g - 14 + k * 4, 9, 1, board.lightened(0.2))
	p.glow(porch + 9, g - 16, 9, 14, RegionBake.BOARD)
	p.uncover(x, x + w)


# --- the houses ------------------------------------------------------------------------

## A house's own upkeep: damp down the wall and tin on the roof, or tubs by the door.
static func house(p: RegionTown, b: Dictionary) -> void:
	var s := p.s
	var kind := int(b["kind"])
	if kind in [RegionScene.Build.LOT, RegionScene.Build.CIVIC]:
		return
	var g := s.ground
	var x := int(b["x"])
	var w := int(b["w"])
	var high := int(b["h"])
	for i in int(w / 9.0 * s.wear * 1.4):                      # damp running from the eave
		var sx := x + 2 + int(s.roll(x, i, 951) * (w - 5))
		var long := 4 + int(s.roll(x, i, 952) * high * 0.6)
		for k in long:
			p.shade(sx + (1 if k > long / 2 and i % 2 else 0), g - high + 2 + k, 1, 1, STAIN, 0.30 * (1.0 - float(k) / long))
	if s.wear > 0.45 and not bool(b.get("flat", false)) and s.roll(x, 953) < s.wear:
		var px := x + 3 + int(s.roll(x, 954) * maxf(1.0, w - 12))  # a sheet of tin where tiles went
		p.box(px, g - high - 4, 6, 3, Color(0.56, 0.60, 0.62))
		p.box(px, g - high - 4, 6, 1, Color(0.72, 0.76, 0.78))
		p.dot(px + 4, g - high - 2, RegionKit.RUST)
	if s.polish > 0.35 and kind in [RegionScene.Build.COTTAGE, RegionScene.Build.TOWNHOUSE, RegionScene.Build.SHOP] and p.season != "winter":
		for tub in [x + 2, x + w - 6]:                          # tubs either side of the front
			p.box(tub, g - 2, 4, 3, Color(0.66, 0.42, 0.30))
			p.box(tub, g - 4, 4, 2, Color(0.28, 0.48, 0.24))
			if p.season in ["spring", "summer"]:
				p.dot(tub + 1, g - 5, [Color(0.90, 0.30, 0.36), Color(0.98, 0.84, 0.24), Color(0.95, 0.94, 0.90)][(x + tub) % 3])
				p.dot(tub + 3, g - 4, Color(0.95, 0.94, 0.90))


# --- the landmark ----------------------------------------------------------------------

## Weather on whatever `landmark` painted since `before` was copied: streaks
## from every top edge, and patches where the paint has let go.
static func weather(p: RegionTown, before: PackedByteArray) -> void:
	var s := p.s
	if s.wear < 0.2:
		return
	var was := before.to_int32_array()
	var data := p.img.get_data()
	var now := data.to_int32_array()
	var cols := s.cols
	var rows := mini(s.ground, s.h)
	var strength := 0.05 + 0.11 * s.wear
	var painted := PackedInt32Array()                        # the rows a strip of 16 columns has anything new in
	for x in cols:
		if x % 16 == 0:
			painted.clear()
			for y in rows:
				var from := y * cols + x
				var to := mini(from + 16, (y + 1) * cols)
				if now.slice(from, to) != was.slice(from, to):
					painted.append(y)
		if painted.is_empty():
			continue
		var streak := 0
		var last := -1
		var runs := p.grain(x, 961) < 0.04 + 0.15 * s.wear
		for y in painted:
			var i := y * cols + x
			if now[i] == was[i]:
				streak = 0
				continue
			if y != last + 1:
				streak = 0
			last = y
			if streak == 0 and runs:
				streak = 4 + int(p.grain(x, y + 962) * 14.0)
			var patch := p.grain(x / 4, y / 3 + 963) < 0.07 * s.wear
			if streak > 0 or patch:
				var o := i * 4
				var k := 1.0 - (strength if streak > 0 else strength * 0.7)
				data[o] = int(data[o] * k + 6.0 * (1.0 - k))
				data[o + 1] = int(data[o + 1] * k)
				data[o + 2] = int(data[o + 2] * k * 0.96)
				streak -= 1
	p.img.set_data(cols, s.h, false, Image.FORMAT_RGBA8, data)
