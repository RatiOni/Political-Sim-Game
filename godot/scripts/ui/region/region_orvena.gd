class_name RegionOrvena
extends RegionTown

## Orvena (`lore/geography.json`: smallholdings round Ordel and Selvara, families
## the ceasefire displaced, aid tents, warehouses, transport cooperatives, a small
## shallow harbour).
##
##   behind   strips of a hundred owners between hedges, a creek with a few masts
##   subject  the transport co-operative: tin warehouse, dock, water tower, and
##            the tents that came to stand beside it
##   street   small farmhouses, wide apart, each behind its own fruit trees:
##            fields once blended into the buildings,
##            so a dark row of orchard always stands between the two
##   front    a hay meadow in flower and a dry stone wall

const TIN := Color(0.66, 0.72, 0.74)
const CANVAS := Color(0.90, 0.88, 0.76)
const AID := Color(0.28, 0.54, 0.76)
const CROPS := {
	"spring": [[Color(0.52, 0.70, 0.30), Color(0.44, 0.62, 0.27)], [Color(0.56, 0.42, 0.29), Color(0.47, 0.34, 0.23)],
		[Color(0.60, 0.74, 0.34), Color(0.50, 0.66, 0.30)], [Color(0.90, 0.82, 0.30), Color(0.62, 0.70, 0.28)], [Color(0.44, 0.60, 0.30), Color(0.52, 0.42, 0.28)]],
	"summer": [[Color(0.88, 0.76, 0.42), Color(0.79, 0.65, 0.33)], [Color(0.42, 0.60, 0.28), Color(0.34, 0.50, 0.24)],
		[Color(0.66, 0.74, 0.38), Color(0.57, 0.66, 0.32)], [Color(0.72, 0.60, 0.78), Color(0.52, 0.56, 0.44)], [Color(0.54, 0.68, 0.32), Color(0.46, 0.60, 0.28)]],
	"autumn": [[Color(0.84, 0.74, 0.48), Color(0.75, 0.63, 0.39)], [Color(0.52, 0.37, 0.25), Color(0.43, 0.30, 0.20)],
		[Color(0.64, 0.62, 0.34), Color(0.56, 0.54, 0.29)], [Color(0.80, 0.56, 0.26), Color(0.62, 0.46, 0.24)], [Color(0.58, 0.64, 0.34), Color(0.50, 0.55, 0.29)]],
	"winter": [[Color(0.93, 0.95, 0.98), Color(0.85, 0.89, 0.95)], [Color(0.88, 0.91, 0.96), Color(0.72, 0.70, 0.71)],
		[Color(0.91, 0.94, 0.98), Color(0.84, 0.88, 0.94)], [Color(0.93, 0.95, 0.98), Color(0.88, 0.91, 0.96)], [Color(0.87, 0.91, 0.95), Color(0.78, 0.79, 0.79)]],
}


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	crops_of = CROPS
	plot_w = 62.0
	walls = [Color(0.95, 0.93, 0.87), Color(0.94, 0.86, 0.68), Color(0.88, 0.92, 0.90), Color(0.93, 0.78, 0.66), Color(0.96, 0.94, 0.90)]
	trims = [Color(0.24, 0.48, 0.60), Color(0.30, 0.48, 0.30), Color(0.62, 0.32, 0.22), Color(0.44, 0.36, 0.52)]
	roofs = [Color(0.62, 0.42, 0.32), Color(0.56, 0.36, 0.28), Color(0.52, 0.50, 0.46), Color(0.66, 0.40, 0.28)]
	hall_wall = Color(0.93, 0.86, 0.68)
	path_tone = Color(0.82, 0.73, 0.55)
	widest = 44


## The stretches of the street left open so that the fields come down to it: both
## ends, one between the hamlets either side, and the co-operative's yard (`yard`
## columns either side of `centre`). A narrow panel keeps its houses instead.
static func clearings(cols: int, centre: int, yard: int) -> Array[Vector2i]:
	var zones: Array[Vector2i] = []
	if cols < 420:
		return zones
	var end := maxi(36, int(cols * 0.055))
	zones.append(Vector2i(0, end))
	if cols >= 600:
		var mid := maxi(30, int(cols * 0.045))
		var at := int(cols * 0.17)
		zones.append(Vector2i(at, at + mid))
		zones.append(Vector2i(cols - at - mid, cols - at))
	zones.append(Vector2i(centre - yard, centre + yard))
	zones.append(Vector2i(cols - end, cols))
	return zones


func bands() -> void:
	s.horizon = int(s.h * 0.44)
	s.ground = int(s.h * 0.69)
	s.road_h = maxi(14, int(s.h * 0.085))
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.front = s.road_top + s.road_h


func layout() -> void:
	s.landmark = "coop"
	s.landmark_x = int(s.cols * (0.56 if s.cols >= 420 else 0.66))
	s.open_ground = clearings(s.cols, s.landmark_x, 98)
	s.signs.assign([Vector2i(s.landmark_x - 8, s.landmark_x + 37), Vector2i(s.landmark_x - 96, s.landmark_x - 60)])   # the name, the tents
	var clear := s.open_ground.duplicate()
	if clear.is_empty():
		clear.append(Vector2i(s.landmark_x - 24, s.landmark_x + 56))
	street(4, mini(int(s.cols * 0.27), s.landmark_x - 162) if s.cols >= 420 else 4, s.cols * 0.10, clear)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if k == 2 and s.cols >= 420:
		return {"w": 32, "h": 21, "kind": RegionScene.Build.CHURCH, "storeys": 1}
	if near and r < 0.4:
		return {"w": 30, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	if r > 0.86:
		return {"w": 42, "h": 20, "kind": RegionScene.Build.BARN, "storeys": 1}
	return {"w": 28 + int(s.roll(k, 742) * 9.0), "h": 17, "kind": RegionScene.Build.COTTAGE, "storeys": 1, "roof": "gable" if s.roll(k, 747) < 0.4 else "hip"}


# --- a hundred owners ---------------------------------------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	for x in s.cols:
		var up := int(4.0 + 2.0 * sin(x * 0.013) + 1.4 * sin(x * 0.041))
		box(x, hz - up, 1, up + 1, Color(0.58, 0.72, 0.66).lerp(haze, 0.4) if season != "winter" else SNOW_SHADE.darkened(0.08))
	far_done()
	_fields()
	# The creek, shallow and shining, with the boats that still fit in it.
	var from := int(s.cols * 0.74)
	for y in range(hz + 2, hz + 11):
		var v := float(y - hz) / 9.0
		var x0 := from - int(20.0 * sin(PI * v))
		box(x0, y, s.cols - x0, 1, Color(0.60, 0.80, 0.86).lerp(SEA, 0.35 * v))
	for k in 5:
		var x := from + 16 + k * int(s.cols * 0.045)
		box(x, hz + 6, 9, 2, [Color(0.80, 0.34, 0.26), FRAME, Color(0.24, 0.48, 0.60)][k % 3].lerp(haze, 0.15))
		box(x + 4, hz - 7 + k % 2 * 3, 1, 13, Color(0.46, 0.36, 0.28).lerp(haze, 0.2))
	box(from + 8, hz + 9, 44, 1, Color(0.56, 0.46, 0.36))


## Hedges round every plot rather than windbreaks, with an oak left in one now and then.
func _belts(deep: int) -> void:
	var tones := leaves(true)
	for row: Array in [[0.13, 2], [0.27, 3], [0.46, 4]]:
		var base := s.horizon + int(deep * float(row[0]))
		var r: int = row[1]
		var x := 0
		while x < s.cols:
			if sin(x * 0.019 + r * 2.1) + 0.4 * sin(x * 0.07) > -0.55:
				tree(x, base, r, 0, tones, x % 3)
				if s.roll(x, r, 970) < 0.06:
					tree(x, base, r * 3, r * 2, tones, x % 3)
			x += r + 1


## Fruit trees, close and dark, between the houses and the bright strips.
func backdrop() -> void:
	var g := s.ground
	var snow := season == "winter"
	var shade_of: Array[Color] = []
	for c in leaves():
		shade_of.append(c.darkened(0.58 if season == "autumn" else 0.46) if not snow else c)
	for x in s.cols:
		box(x, g - 4 - int(2.0 * grain(x / 2, 3)), 1, 6, turf_tone.darkened(0.30) if not snow else SNOW_SHADE)
	for b in s.buildings:
		var x := int(b["x"]) - 6
		while x < int(b["x"]) + int(b["w"]) + 9:
			tree(x, g - 3, 11 + int(s.roll(x, 765) * 5.0), 6, shade_of, x % 3)
			x += 11


# --- the co-operative ------------------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var wide := s.cols >= 420
	var wx := cx + 72
	if wide:
		for leg in [wx - 7, wx + 6]:
			box(leg, g - 48, 2, 48, STEEL.darkened(0.2))
		for i in 44:
			dot(wx - 6 + i * 12 / 44, g - 47 + i, STEEL)
			dot(wx + 6 - i * 12 / 44, g - 47 + i, STEEL.darkened(0.15))
		cylinder(wx - 11, g - 66, 23, 18, Color(0.36, 0.60, 0.60))
		box(wx - 12, g - 49, 25, 2, STEEL.darkened(0.25))
		for i in 6:
			box(wx - 12 + i * 2, g - 67 - i, 25 - i * 4, 1, Color(0.62, 0.36, 0.26).lightened(0.05 * i) if season != "winter" else SNOW)
	# The warehouse: ribbed tin under a barrel roof, its name along the front.
	var left := cx - 22
	for dx in range(-40, 41):
		var rise := int(roundf(15.0 * sqrt(maxf(0.0, 1.0 - dx * dx / 1681.0))))
		box(cx + 16 + dx, g - 30 - rise, 1, rise + 1, tinted(Color(0.70, 0.40, 0.30), turned((dx + 40.0) / 80.0)))
		if season == "winter" and absi(dx) < 30:
			box(cx + 16 + dx, g - 31 - rise, 1, 2, SNOW)
	box(left, g - 30, 76, 30, TIN)
	for k in range(left, left + 76, 3):
		box(k, g - 30, 1, 30, TIN.darkened(0.12))
	box(left + 69, g - 30, 7, 30, TIN.darkened(0.24))
	box(left - 1, g - 31, 78, 2, TIN.lightened(0.35))
	for i in 20:
		shade(left + int(s.roll(i, 770) * 74.0), g - 29, 1, 4 + int(s.roll(i, 771) * 18.0), RUST, 0.35)
	box(left + 15, g - 28, 43, 8, Color(0.22, 0.42, 0.40))
	RegionDetails.text(img, left + 18, g - 26, "TRANS COOP", ink(FRAME), 1.0)
	box(cx + 4, g - 18, 26, 18, Color(0.17, 0.16, 0.17))
	if s.works_running:
		glow(cx + 5, g - 17, 24, 11, RegionBake.LIT.darkened(0.35))
		box(cx + 7, g - 11, 15, 8, Color(0.30, 0.50, 0.62))
		box(cx + 22, g - 9, 6, 6, Color(0.80, 0.42, 0.22))
		box(cx + 24, g - 8, 3, 3, GLASS_SKY)
		for wheel in [8, 16, 23]:
			box(cx + wheel, g - 4, 4, 4, TYRE)
	box(cx - 36, g - 8, 15, 8, Color(0.76, 0.72, 0.64))         # the dock and its sacks
	box(cx - 36, g - 9, 15, 1, Color(0.90, 0.86, 0.78))
	for k in 5:
		box(cx - 35 + (k % 3) * 4 + k / 3 * 2, g - 12 - k / 3 * 3, 4, 3, Color(0.84, 0.74, 0.54).darkened(0.06 * (k % 2)))
	if not wide:
		return
	# The aid office and the tents.
	var ox := cx - 58
	box(ox, g - 15, 20, 15, FRAME)
	box(ox + 16, g - 15, 4, 15, FRAME.darkened(0.16))
	box(ox, g - 6, 20, 2, AID)
	box(ox - 1, g - 17, 22, 2, AID.darkened(0.15) if season != "winter" else SNOW)
	pane(ox + 3, g - 13, 77)
	box(ox + 11, g - 12, 5, 12, AID.darkened(0.3))
	box(ox + 1, g - 40, 1, 24, STEEL.lightened(0.3))
	box(ox + 2, g - 40, 10, 7, AID)
	box(ox + 5, g - 38, 4, 3, FRAME)
	for tx in [cx - 96, cx - 78]:
		_tent(tx, g)


func _tent(x: int, base: int) -> void:
	for i in 13:
		var half := (i + 1) * 9 / 13
		box(x + 9 - half, base - 13 + i, half, 1, CANVAS)
		box(x + 9, base - 13 + i, half, 1, CANVAS.darkened(0.20))
	for i in 7:
		box(x + 9 - i / 2, base - 7 + i, i / 2 * 2 + 1, 1, Color(0.24, 0.22, 0.22))
		glow(x + 9 - i / 2, base - 7 + i, i / 2 * 2 + 1, 1, RegionBake.LIT.darkened(0.18))
	box(x + 2, base - 5, 4, 2, AID)
	box(x + 9, base - 15, 1, 3, STEEL)
	if season == "winter":
		for i in 8:
			box(x + 9 - (i + 1) * 9 / 13, base - 14 + i, 2, 1, SNOW)


# --- the hay meadow ------------------------------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var tones: Array[Color] = [Color(0.50, 0.65, 0.29), Color(0.34, 0.50, 0.21), Color(0.70, 0.78, 0.40)]
	if season == "autumn":
		tones = [Color(0.72, 0.64, 0.36), Color(0.56, 0.48, 0.25), Color(0.86, 0.77, 0.48)]
	if snow:
		tones = [SNOW, SNOW_SHADE, Color(0.76, 0.70, 0.58)]
	box(0, top, s.cols, 6, tones[1])
	tufts(top + 5, s.h, tones, 1.5)
	# The wall: field stones, no mortar, a gap where somebody has been through.
	var stone := Color(0.70, 0.67, 0.61)
	for x in range(0, s.cols, 7):
		if x > s.cols * 0.46 and x < s.cols * 0.50:
			continue
		for k in 2:
			var w := 5 + int(s.roll(x, k, 980) * 3.0)
			var c := stone.darkened(0.22 * s.roll(x, k, 981)).lerp(Color(0.62, 0.66, 0.48), 0.25 * s.roll(x, k, 982))
			box(x + k * 3, top + 5 - k * 4, w, 4, c)
			box(x + k * 3, top + 5 - k * 4, w, 1, c.lightened(0.28) if not snow or k == 0 else SNOW)
			box(x + k * 3 + w - 1, top + 5 - k * 4, 1, 4, c.darkened(0.30))
	if snow:
		return
	var deep := s.h - top
	if season == "autumn":
		for i in int(s.cols / 110) + 1:                        # cocks of hay
			_haycock(int((i + 0.2 + 0.6 * s.roll(i, 983)) * 110.0), s.h - 5 - int(s.roll(i, 984) * 6.0), 11 + int(s.roll(i, 985) * 5.0))
		return
	var petals: Array[Color] = [Color(0.90, 0.20, 0.15), Color(0.90, 0.20, 0.15), Color(0.33, 0.45, 0.85), Color(0.98, 0.96, 0.90), Color(0.98, 0.80, 0.22)]
	for i in int(s.cols * 1.1):
		var v := grain(i, 111)
		var x := int(grain(i, 112) * s.cols)
		var drift := sin(x * 0.021) + 0.6 * sin(x * 0.053 + 2.0)      # poppies come in drifts
		if drift < -0.45 + 0.5 * grain(i, 113):
			continue
		var y := top + 10 + int(v * (deep - 13))
		var r := 1 + int(v * 3.4)
		var c := petals[int(grain(i, 114) * 5.0) % 5]
		box(x + r / 2, y, 1, 3 + r * 2, tones[1])
		if r == 1:
			box(x, y - 1, 2, 1, c)
			continue
		for k in r + 1:
			var half := int(roundf(sin(PI * (k + 0.8) / (r + 1.6)) * r * 0.85))
			box(x + r / 2 - half, y - r + k, half * 2 + 1, 1, c.lightened(0.16) if k == 0 else (c.darkened(0.18) if k == r else c))
		dot(x + r / 2, y - r / 2, Color(0.16, 0.12, 0.14) if c.r > 0.8 and c.g < 0.4 else Color(0.96, 0.78, 0.24))


func _haycock(x: int, foot: int, r: int) -> void:
	for y in r * 2:
		var u := float(y) / (r * 2)
		var half := int(r * sqrt(sin(PI * 0.5 * minf(1.0, u + 0.08))))
		for dx in range(-half, half + 1):
			var k := turned((dx + half + 0.5) / (half * 2 + 1.0)) - 0.22 * grain(x + dx, y + 7)
			dot(x + dx, foot - r * 2 + y, tinted(Color(0.92, 0.78, 0.44), k))
	box(x, foot - r * 2 - 4, 1, 5, BARK)
