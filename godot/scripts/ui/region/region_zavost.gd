class_name RegionZavost
extends RegionTown

## Zavost, the works (`lore/geography.json`: steel, railway rolling stock,
## nitrogen, the trade unions; Duvinsk grew up at its gate).
##
##   behind   another works in the brown air, its own stacks and tanks
##   subject  the steelworks: three banded chimneys over the rolling hall, a
##            cooling tower, the blast furnace with its stoves and skip hoist
##   street   brick tenements and flats for the shifts, the union's hall
##   front    the marshalling yard, wagons of coil and coke for somebody else
##
## With the works stopped the hall is dark, the stacks smoke no more and the
## wagons are empty.

const BRICK := Color(0.70, 0.36, 0.27)
const PLATE := Color(0.50, 0.55, 0.60)
const FURNACE := Color(0.52, 0.30, 0.24)
const BLAZE := Color(1.0, 0.58, 0.20)


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [BRICK, Color(0.82, 0.62, 0.42), Color(0.62, 0.34, 0.28), Color(0.86, 0.76, 0.58), Color(0.76, 0.46, 0.34)]
	trims = [Color(0.24, 0.30, 0.36), Color(0.36, 0.24, 0.20), Color(0.20, 0.38, 0.40), Color(0.50, 0.20, 0.16)]
	roofs = [Color(0.40, 0.42, 0.46), Color(0.46, 0.30, 0.26), Color(0.36, 0.38, 0.42), Color(0.50, 0.48, 0.46)]
	hall_wall = Color(0.80, 0.44, 0.34)
	hall_roof = Color(0.40, 0.42, 0.46)
	path_tone = Color(0.66, 0.62, 0.57)
	tar_tone = Color(0.41, 0.40, 0.42)
	turf_tone = Color(0.50, 0.55, 0.29)
	haze = Color(0.84, 0.79, 0.68)
	city = true
	widest = 56


func bands() -> void:
	s.horizon = int(s.h * 0.46)
	s.ground = int(s.h * 0.69)
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.road_h = maxi(14, int(s.h * 0.095))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.landmark = "works"
	s.landmark_x = int(s.cols * (0.60 if wide else 0.70))
	s.signs.append(Vector2i(s.landmark_x - 88, s.landmark_x - 28))           # STEEL, DUVINSK
	var right := 190 if s.cols >= 700 else (98 if wide else 60)
	var yard: Array[Vector2i] = [Vector2i(s.landmark_x - (92 if wide else 76), s.landmark_x + right)]
	street(4, int(s.cols * 0.20) if wide else 4, s.cols * 0.3, yard)
	for k in 3:
		var x := s.landmark_x - 40 + k * 22
		s.chimneys.append({"x": x + 4, "y": s.ground - 114, "kind": "stack"})
		s.beacons.append(Vector2i(x + 3, s.ground - 112))


func lot(k: int, r: float, near: bool) -> Dictionary:
	if r < 0.34:
		return {"w": 52, "h": 52, "kind": RegionScene.Build.BLOCK, "storeys": 4}
	if r < 0.52:
		return {"w": 46, "h": 26, "kind": RegionScene.Build.WAREHOUSE, "storeys": 1}
	return {"w": 40 + int(s.roll(k, 744) * 2.0) * 6, "h": 43, "kind": RegionScene.Build.TOWNHOUSE, "storeys": 3, "shop": near and s.roll(k, 745) < 0.6}


func gap(k: int, _near: bool) -> int:
	return 3 if s.roll(k, 743) < 0.6 else 14


# --- the country the works has made ------------------------------------------------------

func country() -> void:
	var hz := s.horizon
	var g := s.ground
	RegionBake.gradient(img, 0, hz, s.cols, g, ink(Color(0.68, 0.68, 0.46) if season != "winter" else SNOW_SHADE), ink(turf_tone.darkened(0.15) if season != "winter" else SNOW), 6)
	# The nitrogen works on the skyline.
	var far := Color(0.60, 0.58, 0.58).lerp(haze, 0.45)
	for k in 9:
		var x := int(s.cols * (0.02 + 0.045 * k))
		if k in [2, 5, 6]:
			shaft(x + 4, hz - 34 - k * 2, hz + 3, 1.5, 2.5, far)
			glow(x + 4, hz - 35 - k * 2, 1, 1, RegionBake.ALARM)
		elif k in [1, 7]:
			dome(x + 8, hz + 3, 9, far.lightened(0.15))
		else:
			box(x, hz - 8 - k, 20, 11 + k, far.darkened(0.04 * (k % 3)))
			for wx in range(x + 2, x + 18, 4):
				for row in range(hz - 5 - k, hz + 1, 4):
					box(wx, row, 2, 1, far.darkened(0.26))
				glow(wx, hz - 5 - k, 2, 1, RegionBake.LIT.darkened(0.3))
	for k in 4:
		pylon(int(s.cols * (0.44 + 0.15 * k)), hz + 6, 30, far.darkened(0.12))
	estate(hz + 8, 12, 24, haze, 0.52, 3, 0.36)
	forest(hz + 12, 4, leaves(true), 0.45, 5)
	roofscape(g - 14, 10, 20, walls, roofs, haze, 0.34, 7, 0.6)
	forest(g - 3, 7, leaves(), 0.62, 8)


# --- the works -------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var live := s.works_running
	if s.cols >= 700:
		_furnace(cx + 132, g, live)
	if s.cols >= 420:
		_cooling(cx + 66, g, live)
	for k in 3:
		_chimney(cx - 40 + k * 22, g)
	_hall(cx - 72, g, 110, live)
	# The wall and the gate the shifts come through.
	var x1 := cx + (186 if s.cols >= 700 else (94 if s.cols >= 420 else 56))
	for x in range(cx - 66, x1, 11):
		box(x, g - 9, 10, 9, Color(0.74, 0.70, 0.64).darkened(0.06 * s.roll(x, 775)))
		box(x, g - 10, 10, 1, Color(0.90, 0.86, 0.78) if season != "winter" else SNOW)
		box(x + 10, g - 10, 1, 10, Color(0.42, 0.39, 0.37))
	for px in [cx - 88, cx - 70]:
		box(px, g - 22, 5, 22, BRICK)
		box(px + 3, g - 22, 2, 22, BRICK.darkened(0.25))
		box(px - 1, g - 24, 7, 2, FRAME.darkened(0.1))
	box(cx - 88, g - 32, 23, 8, Color(0.22, 0.30, 0.38))
	RegionDetails.text(img, cx - 86, g - 30, "STEEL", ink(Color(0.98, 0.88, 0.62)), 1.0)


func _chimney(x: int, g: int) -> void:
	shaft(x + 4, g - 112, g, 3.6, 6.4, Color(0.80, 0.70, 0.62))
	for y in [g - 110, g - 98, g - 86]:
		shaft(x + 4, y, y + 6, 3.7, 4.0, Color(0.78, 0.28, 0.20))
	box(x, g - 113, 9, 2, Color(0.30, 0.26, 0.25))


## The rolling hall: saw-tooth roof, one long strip of glass at the height the
## life layer flashes its welders (ground - 30).
func _hall(x: int, g: int, w: int, live: bool) -> void:
	box(x, g - 40, w, 40, PLATE)
	for i in range(x, x + w, 3):
		box(i, g - 40, 1, 40, PLATE.darkened(0.10))
	box(x + w - 6, g - 40, 6, 40, PLATE.darkened(0.24))
	box(x, g - 20, w, 1, PLATE.darkened(0.25))
	for tooth in range(x, x + w - 8, 18):
		for i in 9:
			box(tooth + i * 2, g - 41 - i, 18 - i * 2, 1, PLATE.darkened(0.18) if season != "winter" or i < 6 else SNOW)
		box(tooth + 16, g - 49, 2, 9, GLASS)
		if live:
			glow(tooth + 16, g - 49, 2, 9, RegionBake.LIT.darkened(0.1))
	box(x + 3, g - 32, w - 8, 10, PLATE.darkened(0.35))
	for wx in range(x + 6, x + w - 8, 7):
		box(wx, g - 30, 4, 6, GLASS)
		box(wx, g - 30, 4, 1, GLASS_SKY)
		if live and s.roll(wx, 772) < 0.8:
			glow(wx, g - 30, 4, 6, RegionBake.LIT.darkened(0.12))
	for i in 40:                                     # years of rust under the gutters
		var rx := x + int(s.roll(i, 770) * w)
		shade(rx, g - 40, 1, 4 + int(s.roll(i, 771) * 22.0), RUST, 0.40)
	box(x + w - 34, g - 19, 22, 19, Color(0.16, 0.14, 0.15))
	if live:                                         # the pour, seen through the doors
		box(x + w - 28, g - 13, 10, 4, BLAZE)
		box(x + w - 26, g - 9, 6, 9, BLAZE.lightened(0.3))
		glow(x + w - 28, g - 13, 10, 4, BLAZE)
		glow(x + w - 26, g - 9, 6, 9, Color(1.0, 0.86, 0.45))
	RegionDetails.text(img, x + 16, g - 18, "DUVINSK", ink(FRAME.darkened(0.05)), 0.9)


func _cooling(cx: int, g: int, live: bool) -> void:
	shaft(cx, g - 86, g, 20.0, 27.0, Color(0.80, 0.77, 0.71), 9.0)
	box(cx - 20, g - 87, 40, 2, Color(0.92, 0.89, 0.82))
	box(cx - 18, g - 85, 36, 2, Color(0.40, 0.38, 0.38))
	for i in 12:
		shade(cx - 18 + int(s.roll(i, 776) * 34.0), g - 82, 1, 10 + int(s.roll(i, 777) * 40.0), Color(0.45, 0.40, 0.36), 0.25)
	if live:                                         # steam standing on its mouth
		var rounds: Array[Vector3] = [Vector3(-9, 4, 9), Vector3(4, 2, 11), Vector3(14, -5, 10), Vector3(0, -9, 10), Vector3(20, -14, 8)]
		var white := Color(0.97, 0.96, 0.93)
		for y in range(-26, 10):
			for x in range(-20, 32):
				var best := -9.0
				for r in rounds:
					var d := Vector2(x - r.x, y - r.y) / r.z
					if d.length_squared() < 1.0:
						best = maxf(best, -d.x * 0.4 - d.y * 0.7)
				if best > -8.0:
					dot(cx + x, g - 94 + y, white if best > 0.15 else (white.darkened(0.08) if best > -0.25 else white.darkened(0.18)))


## Blast furnace, three stoves, the hoist that feeds its throat, a gas flare.
func _furnace(cx: int, g: int, live: bool) -> void:
	for k in 3:
		cylinder(cx + 22 + k * 12, g - 66, 11, 66, Color(0.62, 0.58, 0.56))
		dome(cx + 27 + k * 12, g - 66, 5, Color(0.62, 0.58, 0.56))
		box(cx + 22 + k * 12, g - 44, 11, 2, RUST)
		box(cx + 22 + k * 12, g - 24, 11, 2, RUST)
	shaft(cx, g - 88, g - 58, 6.0, 13.0, FURNACE)
	shaft(cx, g - 58, g - 30, 13.0, 9.0, FURNACE.lightened(0.06))
	box(cx - 14, g - 30, 30, 30, FURNACE.darkened(0.25))
	for y in [g - 88, g - 74, g - 58, g - 44, g - 30]:
		box(cx - 16, y, 33, 1, STEEL.lightened(0.25))
		for x in range(cx - 16, cx + 18, 4):
			box(x, y - 3, 1, 3, STEEL)
	for lx in [cx - 16, cx + 15]:
		box(lx, g - 90, 2, 90, STEEL.darkened(0.25))
	box(cx - 4, g - 102, 9, 14, FURNACE.darkened(0.1))
	box(cx - 7, g - 104, 15, 2, STEEL)
	for i in 18:                                     # the downcomer to the stoves
		box(cx + 5 + i, g - 98 + i * 2, 3, 3, RUST.lightened(0.08))
	for i in 62:                                     # the skip hoist
		box(cx - 8 - i * 3 / 5, g - 96 + i * 3 / 2, 2, 3, STEEL.lightened(0.05))
		if i % 6 == 0:
			box(cx - 8 - i * 3 / 5, g - 93 + i * 3 / 2, 1, 8, STEEL.darkened(0.3))
	if live:
		box(cx - 8, g - 12, 17, 12, Color(0.18, 0.12, 0.11))
		box(cx - 5, g - 5, 24, 3, BLAZE)
		glow(cx - 8, g - 12, 17, 12, BLAZE.darkened(0.35))
		glow(cx - 5, g - 5, 24, 3, Color(1.0, 0.88, 0.45))
		flare(cx + 64, g - 97, 13)
	box(cx + 64, g - 96, 2, 96, STEEL.darkened(0.15))


# --- the yard in front -------------------------------------------------------------------------

func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var cinder := Color(0.42, 0.38, 0.36) if not snow else SNOW_SHADE
	RegionBake.gradient(img, 0, top, s.cols, s.h, ink(cinder.lightened(0.08)), ink(cinder.darkened(0.28)), 5)
	for x in s.cols:
		if grain(x, 71) < 0.5:
			var h := 1 + int(grain(x, 72) * 4.0)
			box(x, top + 3 - h, 1, h, (turf_tone if not snow else SNOW).darkened(0.2 * grain(x, 73)))
	var deep := s.h - top
	rails(top + 7)
	rails(top + deep - 9)
	# Two rakes on the near road, one on the far, with room to see past them.
	var coke := Color(0.16, 0.16, 0.18)
	var empty := Color(0.30, 0.24, 0.22)
	var rake: Array = [["loco", Color(0.20, 0.42, 0.36)], ["hopper", Color(0.46, 0.30, 0.24)], ["hopper", Color(0.46, 0.30, 0.24)], ["flat", Color(0.36, 0.40, 0.44)], ["flat", Color(0.36, 0.40, 0.44)], ["tank", Color(0.86, 0.74, 0.40)], ["tank", Color(0.72, 0.74, 0.74)], ["box", Color(0.60, 0.30, 0.22)]]
	var x := int(s.cols * 0.40)
	for k in 5:
		x += wagon(x, top + 11, ["box", "box", "tank", "hopper", "box"][k], [Color(0.44, 0.34, 0.28), Color(0.34, 0.42, 0.40), Color(0.60, 0.60, 0.58)][k % 3], coke if s.works_running else empty)
	x = int(s.cols * 0.03)
	for piece: Array in rake:
		if x > s.cols * 0.52:
			break
		x += wagon(x, s.h - 5, piece[0], piece[1], coke if s.works_running else empty)
	x = int(s.cols * 0.70)
	for k in 9:
		if x > s.cols:
			break
		x += wagon(x, s.h - 5, "hopper" if k % 3 else "flat", Color(0.52, 0.30, 0.24) if k % 3 else Color(0.32, 0.38, 0.44), coke if s.works_running else empty)
	for sx in [int(s.cols * 0.36), int(s.cols * 0.64)]:            # signals
		box(sx, top - 6, 1, deep - 2, STEEL.darkened(0.3))
		box(sx - 1, top - 10, 4, 8, TYRE)
		box(sx, top - 9, 2, 2, Color(0.86, 0.22, 0.18))
		glow(sx, top - 9, 2, 2, Color(1.0, 0.30, 0.22))
