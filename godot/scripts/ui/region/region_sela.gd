class_name RegionSela
extends RegionTown

## Sela, the grain plain (`lore/geography.json`: "grows grain, sunflower and
## sugar beet", 120,000 hectares of collective land dissolved in 1991 and
## contested since). What the picture is made of follows from that:
##
##   behind   the plain itself, plots running to a low horizon between lines of
##            windbreak poplars, each a crop of the season
##   subject  the collective's concrete elevator with its wagons, standing off
##            centre and far taller than anything the village built
##   street   low whitewashed farmhouses with painted shutters, each with a yard,
##            a fence and a tree, closing up into shops round the house of culture
##   front    sunflowers at the roadside, near enough to touch
##
## The season changes the crops and the flowers (green in spring, gold in summer,
## stubble and dead heads in autumn, snow in winter); the figures change paint,
## windows, the road and how closely the street is built.

const PETAL := Color(0.99, 0.80, 0.12)
const HEART := Color(0.33, 0.19, 0.11)
## Each season's plots: [ground, furrow]. The first two are the grain.
const CROPS := {
	"spring": [[Color(0.48, 0.66, 0.26), Color(0.41, 0.59, 0.24)], [Color(0.55, 0.71, 0.30), Color(0.47, 0.64, 0.27)],
		[Color(0.52, 0.38, 0.26), Color(0.44, 0.31, 0.21)], [Color(0.60, 0.45, 0.30), Color(0.50, 0.37, 0.25)], [Color(0.40, 0.57, 0.27), Color(0.50, 0.40, 0.26)]],
	"summer": [[Color(0.93, 0.77, 0.36), Color(0.85, 0.66, 0.27)], [Color(0.86, 0.70, 0.31), Color(0.77, 0.59, 0.24)],
		[Color(0.35, 0.55, 0.23), Color(0.27, 0.45, 0.20)], [Color(0.92, 0.74, 0.17), Color(0.45, 0.55, 0.19)], [Color(0.52, 0.65, 0.29), Color(0.45, 0.58, 0.26)]],
	"autumn": [[Color(0.85, 0.73, 0.46), Color(0.76, 0.62, 0.37)], [Color(0.79, 0.66, 0.41), Color(0.70, 0.56, 0.33)],
		[Color(0.46, 0.31, 0.21), Color(0.38, 0.25, 0.17)], [Color(0.55, 0.38, 0.25), Color(0.46, 0.31, 0.20)], [Color(0.60, 0.60, 0.29), Color(0.53, 0.52, 0.25)]],
	"winter": [[Color(0.93, 0.95, 0.98), Color(0.85, 0.89, 0.95)], [Color(0.90, 0.93, 0.97), Color(0.80, 0.85, 0.92)],
		[Color(0.86, 0.90, 0.95), Color(0.66, 0.64, 0.66)], [Color(0.93, 0.95, 0.98), Color(0.88, 0.91, 0.96)], [Color(0.88, 0.92, 0.96), Color(0.76, 0.77, 0.76)]],
}


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	crops_of = CROPS


# --- where things stand ---------------------------------------------------------

## The bands of the picture: a low horizon for a flat country, and room at the
## front for what grows at the roadside.
func bands() -> void:
	s.horizon = int(s.h * 0.45)
	s.road_h = maxi(14, int(s.h * 0.10))
	s.front = s.road_top + s.road_h


## The street, left to right: open field, farmsteads, the centre round the house
## of culture, farmsteads, the elevator's yard, farmsteads, field.
func layout() -> void:
	var wide := s.cols >= 420
	s.landmark = "silos"
	s.landmark_x = int(s.cols * 0.70)
	s.signs.append(Vector2i(s.landmark_x - 84, s.landmark_x - 48))           # the slogan on the yard wall
	var yard: Array[Vector2i] = [Vector2i(s.landmark_x - (84 if wide else 58), s.landmark_x + (100 if wide else 52))]
	street(34 if wide else 6, int(s.cols * 0.25), s.cols * (0.09 + 0.07 * s.development), yard)
	# The old post mill out on the plain, where nothing hides its sails.
	s.mill_at = Vector2i(int(s.cols * 0.085), s.horizon + 9)


func lot(k: int, r: float, near: bool) -> Dictionary:
	var w := 30 + int(s.roll(k, 742) * 9.0)
	if near and r < 0.30:
		return {"w": 42, "h": 40, "kind": RegionScene.Build.BLOCK, "storeys": 3}
	if near and r < 0.68:
		return {"w": w, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	if near:
		return {"w": w, "h": 28, "kind": RegionScene.Build.TOWNHOUSE, "storeys": 2}
	if r < 0.16 and s.cols >= 420:
		return {"w": 44, "h": 20, "kind": RegionScene.Build.BARN, "storeys": 1}
	return {"w": w, "h": 17, "kind": RegionScene.Build.COTTAGE, "storeys": 1}


# --- the plain ------------------------------------------------------------------------

func country() -> void:
	_far()
	_fields()
	_mill()


## The last of the plain: a hazed line of trees, a village with its church and
## water tower, another collective's elevator miles off.
func _far() -> void:
	var hz := s.horizon
	var line := Color(0.55, 0.69, 0.70)
	for x in s.cols:
		var d := sin(x * 0.021 + 1.3) + sin(x * 0.057) * 0.6 + (grain(x / 3, 7) - 0.5) * 1.2
		box(x, hz - 1 - maxi(0, int(1.4 + d)), 1, 2 + maxi(0, int(1.4 + d)), line)
	var vx := int(s.cols * 0.47)
	var wall := Color(0.82, 0.80, 0.72)
	for k in 9:
		var hx := vx + k * 8 - 34 + int(s.roll(k, 751) * 4.0)
		box(hx, hz - 3, 6, 3, wall)
		box(hx - 1, hz - 5, 8, 2, Color(0.64, 0.45, 0.41))
		glow(hx + 2, hz - 2, 1, 1, RegionBake.LIT.darkened(0.25))
	box(vx + 3, hz - 11, 4, 11, wall)
	box(vx + 2, hz - 13, 6, 2, Color(0.50, 0.62, 0.66))
	box(vx + 4, hz - 17, 2, 4, Color(0.50, 0.62, 0.66))
	box(vx + 26, hz - 12, 1, 12, line.darkened(0.15))
	box(vx + 24, hz - 15, 5, 4, line.darkened(0.15))
	var ex := int(s.cols * 0.93)
	box(ex, hz - 13, 16, 13, Color(0.74, 0.79, 0.78))
	box(ex + 16, hz - 18, 5, 18, Color(0.68, 0.74, 0.74))

## What the season leaves lying in the near plots: round bales in autumn.
func _harvest(deep: int) -> void:
	if season != "autumn":
		return
	for i in int(s.cols / 26):
		var bx := int(s.roll(i, 760) * s.cols)
		var y := s.horizon + int(deep * (0.30 + 0.45 * s.roll(i, 761)))
		var r := 2 + int(3.0 * float(y - s.horizon) / deep)
		box(bx, y - r, r * 2, r, Color(0.84, 0.68, 0.36))
		box(bx, y - r, r * 2 - 1, 1, Color(0.95, 0.83, 0.52))
		box(bx + r, y - r + 1, r, r - 1, Color(0.68, 0.51, 0.26))


## The post mill's body; the life layer turns its sails.
func _mill() -> void:
	var m := s.mill_at
	var wood := Color(0.54, 0.41, 0.29)
	shade(m.x - 2, m.y + 5, 20, 2, Color(0.20, 0.26, 0.14), 0.35)
	for r in 9:
		box(m.x - 4 - r / 3, m.y - 3 + r, 9 + r / 3 * 2, 1, Color(0.70, 0.66, 0.60).darkened(0.05 * (r % 2)))
	box(m.x - 5, m.y - 22, 11, 19, wood)
	for k in range(0, 11, 2):
		box(m.x - 5 + k, m.y - 22, 1, 19, wood.lightened(0.12))
	box(m.x + 3, m.y - 22, 3, 19, wood.darkened(0.28))
	for i in 6:
		box(m.x - 6 + i, m.y - 23 - i, 13 - i * 2, 1, wood.darkened(0.22 + 0.06 * (i % 2)))
	box(m.x - 1, m.y - 11, 3, 5, wood.darkened(0.55))

# --- the village behind the street ------------------------------------------------------

## Orchard and garden trees close behind the houses: they set the white walls off
## from the bright plain (whatever stands behind a house is quieter than it).
func backdrop() -> void:
	var g := s.ground
	var tones := BLOSSOM if season == "spring" else leaves()
	var full := leaves()
	for x in range(0, s.cols):
		box(x, g - 5 - int(2.0 * grain(x / 2, 3)), 1, 7, turf_tone.darkened(0.25) if season != "winter" else SNOW_SHADE)
	var x := 22
	while x < s.cols - 10:
		var by_yard := absi(x - s.landmark_x + 8) < 84
		if not by_yard:
			var r := 7 + int(s.roll(x, 765) * 6.0)
			tree(x, g - 3, r, 5, tones if s.roll(x, 766) < 0.4 else full, x % 3)
		x += 13 + int(s.roll(x, 767) * 9.0)


## The collective's elevator: a row of concrete bins under one gallery, the
## working tower beside them, wagons on the siding, and a wall of precast slabs.
func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var live := s.works_running
	var body := CONCRETE if s.development > 0.35 else CONCRETE.lerp(Color(0.62, 0.58, 0.52), 0.6)
	shade(cx + 44, g - 14, 34, 10, Color(0.24, 0.30, 0.16), 0.40)
	# Bins. The light falls from the upper left, so each turns away to the right.
	var bin_w := 17
	var left := cx - 48
	var top := g - 82
	var turn: Array[float] = [0.86, 0.95, 1.0, 1.05, 1.07, 1.05, 1.02, 0.98, 0.94, 0.89, 0.84, 0.78, 0.72, 0.66, 0.61, 0.57, 0.52]
	for b in 5:
		for i in bin_w:
			var k := turn[i]
			var c := Color(minf(1.0, body.r * k), minf(1.0, body.g * k), minf(1.0, body.b * (k * 0.86 + 0.14)))
			box(left + b * bin_w + i, top, 1, 82, c)
		# Rust and rain below the gallery, different on every bin.
		for i in 5:
			var rx := left + b * bin_w + 2 + int(s.roll(b, i, 770) * 13.0)
			var fall := 8 + int(s.roll(b, i, 771) * 34.0)
			shade(rx, top, 1, fall, Color(0.52, 0.36, 0.24), 0.30)
	for y in range(top + 11, g, 12):              # the lifts the forms were raised in
		shade(left, y, bin_w * 5, 1, Color(0.42, 0.38, 0.34), 0.28)
	_wheat_ear(left + bin_w * 2 + 8, top + 18)
	# The gallery along the top.
	box(left - 3, top - 11, bin_w * 5 + 6, 11, body.darkened(0.06))
	box(left - 3, top - 12, bin_w * 5 + 6, 1, body.lightened(0.35))
	box(left - 3, top - 1, bin_w * 5 + 6, 2, body.darkened(0.42))
	for wx in range(left + 1, left + bin_w * 5 - 2, 7):
		box(wx, top - 8, 4, 4, GLASS)
		dot(wx, top - 8, GLASS_SKY)
		if live:
			glow(wx, top - 8, 4, 4, RegionBake.LIT.darkened(0.2))
	# The working tower.
	var tx := left + bin_w * 5
	var high := mini(116, g - 8)
	box(tx, g - high, 24, high, body.lightened(0.10))
	box(tx + 17, g - high, 7, high, body.darkened(0.30))
	box(tx - 1, g - high - 1, 26, 2, body.lightened(0.4))
	box(tx + 4, g - high - 7, 13, 6, body.darkened(0.04))
	box(tx + 13, g - high - 7, 4, 6, body.darkened(0.34))
	box(tx + 10, g - high - 16, 1, 9, STEEL)
	if night:
		s.beacons.append(Vector2i(tx + 10, g - high - 17))
	for y in range(g - high + 6, g - 20, 13):
		box(tx + 4, y, 9, 6, GLASS)
		box(tx + 4, y, 9, 1, GLASS_SKY)
		box(tx + 7, y, 1, 6, FRAME.darkened(0.15))
		if live and s.roll(y, 772) < 0.75:
			glow(tx + 4, y, 9, 6, RegionBake.LIT.darkened(0.15))
			glow(tx + 7, y, 1, 6, RegionBake.LIT.darkened(0.6))
		shade(tx + 17, y + 2, 7, 1, Color(0.30, 0.28, 0.28), 0.3)
	# A covered belt runs down from the tower to the intake shed.
	for i in 40:
		var y := g - 62 + i
		box(tx + 24 + i * 2 / 3, y, 2, 7, STEEL.lightened(0.24))
		box(tx + 24 + i * 2 / 3, y, 2, 1, STEEL.lightened(0.55))
		box(tx + 24 + i * 2 / 3, y + 6, 2, 1, STEEL.darkened(0.35))
	for lx in [tx + 34, tx + 43]:
		box(lx, g - 40, 1, 40, STEEL.darkened(0.2))
	box(tx + 40, g - 20, 20, 20, Color(0.55, 0.63, 0.62))
	box(tx + 39, g - 23, 22, 3, Color(0.40, 0.47, 0.48))
	box(tx + 45, g - 14, 10, 14, Color(0.22, 0.22, 0.24))
	if season == "winter":
		box(left - 3, top - 13, bin_w * 5 + 6, 2, SNOW)
		box(tx - 1, g - high - 2, 26, 2, SNOW)
		box(tx + 4, g - high - 8, 13, 2, SNOW)
		box(tx + 39, g - 24, 22, 2, SNOW)
	_wagons(left - 34, g - 6)
	_slabs(left - 36, tx + (62 if s.cols >= 420 else 26))


## The collective's emblem, painted on the bins when the harvests were good.
func _wheat_ear(x: int, y: int) -> void:
	var red := Color(0.74, 0.28, 0.20).lerp(CONCRETE, 0.22)
	var gold := Color(0.86, 0.58, 0.18).lerp(CONCRETE, 0.10)
	for dy in range(-13, 14):
		var half := int(sqrt(169.0 - dy * dy))
		for dx in range(-half, half + 1):
			if grain(x + dx, y + dy) > 0.10 + 0.25 * (1.0 - s.development):
				dot(x + dx, y + 8 + dy, red)
	for k in 6:
		for side in [-1, 1]:
			for j in 4:
				dot(x + side * (1 + j), y - 1 + k * 3 - j, gold)
				dot(x + side * (1 + j), y + k * 3 - j, gold.darkened(0.12))
	box(x, y - 4, 1, 25, gold.lightened(0.2))


func _wagons(x: int, base: int) -> void:
	box(0, base + 1, s.cols, 1, Color(0.42, 0.34, 0.27))
	var rust: Array[Color] = [Color(0.60, 0.31, 0.20), Color(0.36, 0.46, 0.42), Color(0.60, 0.31, 0.20)]
	for k in 4:
		var wx := x + k * 26
		var c := rust[k % 3]
		box(wx, base - 13, 24, 10, c)
		box(wx, base - 14, 24, 1, c.lightened(0.3) if season != "winter" else SNOW)
		for i in range(1, 24, 4):
			box(wx + i, base - 13, 1, 10, c.darkened(0.22))
		box(wx + 3, base - 3, 18, 2, c.darkened(0.5))
		for wheel in [3, 7, 15, 19]:
			box(wx + wheel, base - 2, 3, 3, Color(0.16, 0.15, 0.16))


## A wall of precast slabs with the season's slogan on it; the gate stands open.
func _slabs(x0: int, x1: int) -> void:
	var g := s.ground
	var slab := Color(0.78, 0.76, 0.70)
	var gate := Vector2i(s.landmark_x + 14, s.landmark_x + 34)
	for x in range(x0, x1, 12):
		if x + 12 > gate.x and x < gate.y:
			continue
		box(x, g - 10, 11, 10, slab.darkened(0.05 * s.roll(x, 775)))
		box(x, g - 11, 11, 1, slab.lightened(0.3) if season != "winter" else SNOW)
		for k in 3:
			box(x + 1 + k * 3, g - 8, 2, 5, slab.darkened(0.13))
			dot(x + 1 + k * 3, g - 8, slab.lightened(0.15))
		box(x + 11, g - 11, 1, 11, slab.darkened(0.38))
	var ps := RegionDetails.parties(s)
	var p: Dictionary = ps[absi(hash(s.id)) % ps.size()]
	var tag := RegionDetails.initials(p)
	var words: String = ["VOTE " + tag, tag + " OUT", "OUR LAND"][absi(hash([s.id, "slogan"])) % 3]
	var wide := RegionDetails.text_width(words) + 4
	box(x0 + 1, g - 10, wide, 9, FRAME.darkened(0.06))
	RegionDetails.text(img, x0 + 3, g - 8, words, ink(RegionDetails.party_color(p).darkened(0.45)), 1.0)
	# A lorry waits to tip its load.
	var lx := gate.x + 1
	box(lx, g - 11, 14, 7, Color(0.36, 0.50, 0.62))
	box(lx, g - 12, 14, 1, Color(0.93, 0.77, 0.36))
	box(lx + 14, g - 10, 6, 7, Color(0.80, 0.42, 0.20))
	box(lx + 16, g - 9, 3, 3, GLASS_SKY)
	for wheel in [1, 8, 15]:
		box(lx + wheel, g - 4, 4, 4, Color(0.14, 0.14, 0.15))


func trees() -> void:
	super()
	if s.cols >= 420:
		street_tree(s.landmark_x - 101, 12, 12, leaves(), 1)


## The near side of the road: a ditch of long grass, then sunflowers, rank on
## rank, the last of them cut by the edge of the picture.
func front() -> void:
	var top := s.front
	var low := s.h
	var snow := season == "winter"
	var turf := SNOW if snow else (turf_tone if season != "autumn" else Color(0.62, 0.55, 0.28))
	var soil := SNOW_SHADE if snow else turf.darkened(0.48)
	RegionBake.gradient(img, 0, top, s.cols, low, ink(turf), ink(soil), 6)
	for x in s.cols:                                # the ditch's grass, blade by blade
		for k in 3:
			var n := grain(x, 40 + k)
			var h := 2 + int(n * 4.0)
			var y := top + 2 + k * 4
			box(x, y - h + 2, 1, h, turf.lightened(0.20 * n).darkened(0.11 * k) if not snow else SNOW.darkened(0.06 * k))
	if season == "spring":
		_seedlings(top + 12, low)
		return
	if snow:
		_stalks(top + 10, low)
		return
	var deep := low - top
	for rank: Array in [[0.40, 2, 6], [0.62, 3, 9], [0.86, 4, 14], [1.12, 7, 25]]:
		var r: int = rank[1]
		var pace: int = rank[2]
		var x := int(s.roll(r, 800) * pace)
		var i := 0
		while x < s.cols + r:
			i += 1
			var thick := sin(x * 0.013 + 0.6) + 0.5 * sin(x * 0.041 + r)
			if thick > (-0.9 if r < 5 else -0.25):
				var hy := top + int(deep * float(rank[0])) - r * 2 - int(s.roll(i, r, 801) * r * 1.8)
				_sunflower(x, hy, r, low, i)
			x += pace + int(s.roll(i, r, 802) * pace * 0.6)


## One plant: stalk to the bottom of the picture, broad leaves, and the head.
func _sunflower(x: int, y: int, r: int, low: int, i: int) -> void:
	var dead := season == "autumn"
	var stem := Color(0.36, 0.54, 0.20) if not dead else Color(0.50, 0.37, 0.20)
	var leaf := Color(0.26, 0.46, 0.18) if not dead else Color(0.44, 0.33, 0.18)
	box(x, y + r - 1, maxi(1, r / 3), low - y, stem.darkened(0.2))
	for k in 3:
		var side := 1 if (k + i) % 2 else -1
		var ly := y + r + 1 + k * (r + 1)
		for j in r + 1:
			var half := maxi(1, int(sin(PI * (j + 1.0) / (r + 2.0)) * r * 0.55))
			box(x + side * (j + 1), ly - half + j / 2, 1, half * 2, leaf.lightened(0.20) if j < r / 2 else leaf)
			dot(x + side * (j + 1), ly + j / 2, leaf.darkened(0.25))
	if dead:
		y += r / 2 + 1
	var key := ["head", r, i % 3]
	if not _stamps.has(key):
		_stamps[key] = _head(r, i % 3, dead)
	_stamp(_stamps[key], x, y)


func _head(r: int, kind: int, dead: bool) -> Image:
	var st := Image.create_empty(r * 2 + 3, r * 2 + 3, false, Image.FORMAT_RGBA8)
	var mid := r + 1
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var d := Vector2(dx, dy).length()
			var a := atan2(dy, dx)
			var petals := r + 0.35 + 0.75 * cos(a * (7.0 if r > 3 else 5.0) + kind * 2.0)
			if d > petals:
				continue
			var c := PETAL
			if dead:
				c = Color(0.55, 0.40, 0.18) if d > r * 0.6 else HEART.darkened(0.25)
			elif d <= r * 0.52:
				c = HEART if d > r * 0.26 or r < 3 else HEART.lightened(0.20)
			elif d <= r * 0.52 + 0.8 and r > 3:
				c = Color(0.86, 0.50, 0.10)
			elif dx + dy > r * 0.7:
				c = Color(0.93, 0.62, 0.09)
			elif dx + dy < -r * 0.7:
				c = Color(1.0, 0.90, 0.38)
			st.set_pixel(mid + dx, mid + dy, ink(c))
	return st


func _seedlings(top: int, low: int) -> void:
	for y in range(top, low):
		box(0, y, s.cols, 1, earth_tone.darkened(0.25 * float(y - top) / (low - top)))
	var row := 0
	var y := top + 2
	while y < low:
		var size := 1 + row
		for x in range(int(s.roll(row, 805) * 8.0), s.cols, 5 + row * 3):
			box(x, y - size, 1, size, Color(0.40, 0.62, 0.24))
			box(x - size, y - size, size, 1, Color(0.53, 0.74, 0.30))
			box(x + 1, y - size, size, 1, Color(0.46, 0.67, 0.27))
		row += 1
		y += 4 + row * 2


func _stalks(top: int, low: int) -> void:
	for x in range(3, s.cols, 6):
		var n := s.roll(x, 806)
		var y := top + int(n * (low - top - 4))
		var h := 4 + int(n * 7.0)
		box(x, y - h, 1, h, Color(0.50, 0.40, 0.30))
		box(x - 1, y - h - 1, 3, 2, Color(0.38, 0.29, 0.22))
		box(x - 1, y - h - 2, 3, 1, SNOW)
		shade(x + 1, y, 4, 1, Color(0.55, 0.64, 0.80), 0.5)