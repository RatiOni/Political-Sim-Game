class_name RegionDarev
extends RegionTown

## Darev, the frontier (`lore/geography.json`: dry market towns on military
## roads, the compressor station and pipeline at Azren, the garrison and the
## caravan market at Meradin).
##
##   behind   dry grass to the edge of the world, thorn trees, the compressor
##            station and its flare
##   subject  the garrison: a watchtower over a wall and wire, lorries, a hangar
##   street   flat-roofed houses of mud and lime with bright doors; the market
##            under its awnings
##   front    the pipeline itself, running the length of the picture

const DUST := Color(0.86, 0.72, 0.46)
const LIME := Color(0.95, 0.90, 0.80)
const OLIVE := Color(0.42, 0.47, 0.32)
const PIPE := Color(0.74, 0.78, 0.80)
const THORN: Array[Color] = [Color(0.24, 0.30, 0.17), Color(0.36, 0.42, 0.21), Color(0.50, 0.55, 0.27), Color(0.67, 0.68, 0.36)]


func _init(picture: Image, scene: RegionScene, at_night: bool) -> void:
	super(picture, scene, at_night)
	walls = [LIME, Color(0.88, 0.70, 0.48), Color(0.80, 0.58, 0.40), Color(0.93, 0.82, 0.62), Color(0.76, 0.80, 0.76)]
	trims = [Color(0.12, 0.50, 0.58), Color(0.16, 0.42, 0.60), Color(0.62, 0.26, 0.18), Color(0.22, 0.50, 0.38)]
	roofs = [Color(0.74, 0.58, 0.40), Color(0.66, 0.50, 0.36), Color(0.60, 0.62, 0.62), Color(0.70, 0.54, 0.38)]
	hall_wall = Color(0.93, 0.82, 0.62)
	hall_roof = Color(0.52, 0.60, 0.58)
	path_tone = Color(0.90, 0.78, 0.54)
	tar_tone = Color(0.55, 0.51, 0.47)
	earth_tone = Color(0.66, 0.50, 0.32)
	turf_tone = Color(0.72, 0.65, 0.34)
	haze = Color(0.90, 0.85, 0.70)
	widest = 48


func bands() -> void:
	s.horizon = int(s.h * 0.44)
	s.ground = int(s.h * 0.69)
	s.road_top = s.ground + maxi(5, int(s.h * 0.035))
	s.road_h = maxi(14, int(s.h * 0.095))
	s.front = s.road_top + s.road_h


func layout() -> void:
	var wide := s.cols >= 420
	s.landmark = "watchtower"
	s.landmark_x = int(s.cols * (0.32 if wide else 0.70))
	s.searchlight_at = Vector2i(s.landmark_x - 3, s.ground - 62)
	s.signs.append(Vector2i(s.landmark_x - 50, s.landmark_x - 28))           # HALT
	var post: Array[Vector2i] = [Vector2i(s.landmark_x - (78 if wide else 34), s.landmark_x + (96 if wide else 34))]
	if s.cols >= 600:
		post.append(Vector2i(int(s.cols * 0.66), int(s.cols * 0.66) + 104))       # the market
	street(6, int(s.cols * 0.52) if wide else 6, s.cols * 0.16, post)


func lot(k: int, r: float, near: bool) -> Dictionary:
	if near and r < 0.4:
		return {"w": 32, "h": 19, "kind": RegionScene.Build.SHOP, "storeys": 1}
	if r < 0.14:
		return {"w": 42, "h": 40, "kind": RegionScene.Build.BLOCK, "storeys": 3}
	var tall := s.roll(k, 744) < 0.3
	return {"w": 26 + int(s.roll(k, 742) * 13.0), "h": 29 if tall else 18, "kind": RegionScene.Build.TOWNHOUSE if tall else RegionScene.Build.COTTAGE,
		"storeys": 2 if tall else 1, "roof": "flat"}


func gap(k: int, near: bool) -> int:
	return 4 if near else 9 + int(s.roll(k, 743) * 14.0)


# --- the dry country -----------------------------------------------------------------------------

func _thorn(far: float = 0.0) -> Array[Color]:
	var out: Array[Color] = []
	for c in (THORN if season in ["spring", "summer"] else leaves()):
		out.append(c.lerp(haze, far))
	return out


func country() -> void:
	var hz := s.horizon
	var g := s.ground
	var snow := season == "winter"
	var straw := DUST if season != "spring" else Color(0.70, 0.73, 0.40)
	var far := (haze.lerp(straw, 0.45) if not snow else SNOW_SHADE)
	RegionBake.gradient(img, 0, hz, s.cols, g, ink(far), ink(straw.darkened(0.06) if not snow else SNOW), 7)
	for x in s.cols:                                         # a rim of low mesquite
		box(x, hz - 1 - int(1.6 * grain(x / 4, 7)), 1, 2, Color(0.62, 0.64, 0.46).lerp(haze, 0.4) if not snow else SNOW_SHADE.darkened(0.06))
	# Bands of bare earth and taller grass, closer together with distance.
	var deep := g - hz
	for i in 90:
		var v := s.roll(i, 910)
		var y := hz + 2 + int(v * v * (deep - 3))
		var long := 8 + int(70.0 * float(y - hz) / deep * (0.4 + s.roll(i, 912)))
		var c := Color(0.80, 0.60, 0.38) if i % 3 == 0 else Color(0.76, 0.66, 0.34)
		if snow:
			c = SNOW_SHADE if i % 2 else Color(0.80, 0.74, 0.62)
		box(int(s.roll(i, 911) * s.cols) - long / 2, y, long, 1 + (y - hz) / 16, c.lerp(haze, 0.45 * (1.0 - float(y - hz) / deep)))
	for i in int(s.cols * 0.9):
		var y := hz + 4 + int(grain(i, 74) * (deep - 5))
		var h := 1 + (y - hz) / 12
		box(int(grain(i, 75) * s.cols), y - h, 1, h, straw.lightened(0.18) if i % 2 else straw.darkened(0.20))
	# The compressor station, and the masts that march out to it.
	var ax := int(s.cols * 0.86)
	var iron := Color(0.70, 0.74, 0.74).lerp(haze, 0.32)
	for k in 5:
		pylon(int(s.cols * (0.46 + 0.09 * k)), hz + 3, 16 + k * 2, iron.darkened(0.30))
	for k in 3:
		cylinder(ax - 30 + k * 13, hz - 7, 11, 11, iron)
		box(ax - 30 + k * 13, hz - 8, 11, 1, iron.lightened(0.3))
	box(ax + 12, hz - 11, 24, 15, iron.darkened(0.06))
	for wx in range(ax + 14, ax + 34, 5):
		box(wx, hz - 8, 3, 2, GLASS.lerp(haze, 0.3))
		glow(wx, hz - 8, 3, 2, RegionBake.LIT.darkened(0.2))
	for k in 2:
		shaft(ax + 42 + k * 9, hz - 26 + k * 4, hz + 4, 1.6, 2.4, iron)
	box(ax + 62, hz - 30, 1, 34, iron.darkened(0.25))
	flare(ax + 62, hz - 31, 9)
	# Thorn trees, each as large as it is near.
	for i in int(s.cols / 34):
		var v := s.roll(i, 913)
		var y := hz + 4 + int(v * deep * 0.52)
		var tall := 5 + int(v * 24.0)
		acacia(int((i + 0.15 + 0.7 * s.roll(i, 914)) * 34.0), y, tall, _thorn(0.42 * (1.0 - v)))


# --- the garrison ----------------------------------------------------------------------------------

func landmark() -> void:
	var g := s.ground
	var cx := s.landmark_x
	var wide := s.cols >= 420
	var x0 := cx - (74 if wide else 30)
	var x1 := cx + (92 if wide else 30)
	if wide:
		_hangar(cx + 52, g)
		# The barracks, long and low.
		box(cx - 66, g - 24, 46, 24, LIME.darkened(0.04))
		box(cx - 24, g - 24, 4, 24, LIME.darkened(0.2))
		roof(cx - 66, g - 24, 46, 7, 3, Color(0.60, 0.40, 0.30), 4)
		for wx in range(cx - 61, cx - 26, 9):
			pane(wx, g - 20, wx * 31, Color(0.36, 0.50, 0.40))
	_tower(cx, g)
	# Wall, wire, gate.
	for x in range(x0, x1, 12):
		if wide and x + 12 > cx + 14 and x < cx + 34:
			continue
		box(x, g - 11, 12, 11, Color(0.86, 0.80, 0.68).darkened(0.05 * s.roll(x, 775)))
		box(x, g - 12, 12, 1, FRAME if season != "winter" else SNOW)
		box(x + 11, g - 12, 1, 12, Color(0.55, 0.49, 0.40))
		box(x + 5, g - 16, 1, 4, STEEL.darkened(0.2))
	for x in range(x0, x1):
		if wide and x > cx + 13 and x < cx + 35:
			continue
		dot(x, g - 15 - (x % 4) / 2, STEEL.darkened(0.25))
		dot(x, g - 13 - ((x + 2) % 4) / 2, STEEL.darkened(0.1))
	if not wide:
		return
	_truck(cx + 38, g - 1)
	for i in 20:
		box(cx + 14 + i, g - 9, 1, 2, Color(0.82, 0.24, 0.20) if (i / 4) % 2 else FRAME)
	box(cx + 12, g - 13, 3, 13, STEEL.darkened(0.25))
	box(cx - 50, g - 9, 21, 8, OLIVE)
	RegionDetails.text(img, cx - 47, g - 7, "HALT", ink(FRAME), 1.0)


## The tower: the sentry's cabin floor is at `searchlight_at`, where the life
## layer stands him and starts his beam.
func _tower(cx: int, g: int) -> void:
	var top := s.searchlight_at.y
	var wood := Color(0.52, 0.40, 0.28)
	for i in g - top:
		var half := 9 + i / 9
		for x: int in [cx - half, cx + half - 2]:
			box(x, top + i, 3, 1, wood if x < cx else wood.darkened(0.25))
	for row in range(0, g - top - 12, 16):
		var half := 9 + row / 9
		box(cx - half, top + row, half * 2, 2, wood.darkened(0.10))
		for i in 16:
			dot(cx - half + 1 + i * (half * 2) / 16, top + row + i, wood.darkened(0.2))
			dot(cx + half - 1 - i * (half * 2) / 16, top + row + i, wood.darkened(0.3))
	for y in range(top + 2, g - 12, 3):
		box(cx - 2, y, 4, 1, wood.lightened(0.18))
	box(cx - 15, top, 31, 2, wood.darkened(0.25))
	box(cx - 14, top - 6, 29, 6, wood)
	for x in range(cx - 14, cx + 15, 4):
		box(x, top - 6, 1, 6, wood.darkened(0.2))
	for x: int in [cx - 14, cx + 12]:
		box(x, top - 17, 3, 11, wood.darkened(0.12))
	for i in 7:
		box(cx - 18 + i, top - 18 - i, 37 - i * 2, 1, OLIVE.lightened(0.12 - 0.03 * i) if season != "winter" else SNOW)
	box(cx + 6, top - 11, 5, 5, STEEL.lightened(0.3))
	glow(cx + 6, top - 11, 5, 5, Color(1.0, 0.96, 0.78))
	box(cx, top - 34, 1, 10, STEEL)
	box(cx - 2, top - 28, 5, 4, STEEL.darkened(0.2))        # the searchlight on its bracket
	glow(cx - 1, top - 27, 3, 2, Color(1.0, 0.96, 0.78))


func _hangar(cx: int, g: int) -> void:
	for x in range(-27, 28):
		var up := int(33.0 * sqrt(1.0 - x * x / 784.0))
		var u := (x + 27.0) / 55.0
		box(cx + x, g - up, 1, up, tinted(OLIVE.lightened(0.22), turned(u)))
		if season == "winter" and absi(x) < 18:
			box(cx + x, g - up - 1, 1, 2, SNOW)
	for x in range(-19, 20):
		var up := int(25.0 * sqrt(1.0 - x * x / 420.0))
		box(cx + x, g - up, 1, up, Color(0.20, 0.20, 0.18))
	box(cx - 12, g - 16, 25, 9, OLIVE.darkened(0.15))
	glow(cx - 10, g - 20, 21, 1, RegionBake.LIT)


func _truck(x: int, base: int) -> void:
	box(x, base - 15, 22, 12, OLIVE.lightened(0.12))
	for i in range(x + 3, x + 22, 5):
		box(i, base - 15, 1, 11, OLIVE.darkened(0.14))
	box(x + 22, base - 12, 8, 9, OLIVE)
	box(x + 25, base - 11, 4, 4, GLASS_SKY)
	for wheel in [2, 10, 23]:
		box(x + wheel, base - 4, 5, 5, TYRE)
		dot(x + wheel + 2, base - 2, STEEL)


# --- the market and the pipe ----------------------------------------------------------------------------

func trees() -> void:
	super()
	if s.cols < 600:
		return
	var g := s.ground
	var from := int(s.cols * 0.66) + 6
	var cloths: Array[Color] = [Color(0.82, 0.28, 0.20), Color(0.16, 0.50, 0.56), Color(0.94, 0.70, 0.24), Color(0.52, 0.26, 0.40), Color(0.24, 0.52, 0.36)]
	for back: int in [1, 0]:
		for k in 4 - back:
			var x := from + k * 23 + back * 11
			var foot := g + 2 - back * 8
			var c := cloths[(k + back * 2) % 5]
			for px: int in [x, x + 19]:
				box(px, foot - 17, 1, 17, Color(0.42, 0.30, 0.20))
			if s.trouble < 0.7:
				box(x + 1, foot - 6, 18, 6, Color(0.62, 0.44, 0.28))
				for i in range(x + 2, x + 18, 3):               # melons, peppers, sacks
					box(i, foot - 8, 3, 2, [Color(0.36, 0.56, 0.24), Color(0.86, 0.30, 0.18), Color(0.93, 0.68, 0.22)][int(s.roll(i, 920) * 3.0)])
				glow(x + 9, foot - 14, 2, 2, RegionBake.LIT)
			for i in 23:
				var hang := foot - 19 - int(3.0 * sin(PI * i / 22.0))
				box(x - 2 + i, hang, 1, 5, c if (i / 3) % 2 == 0 else FRAME)
				if i % 3 == 1:
					dot(x - 2 + i, hang + 5, c.darkened(0.15))
	var cart := from + 94                                       # and a camel, which has walked here
	var hide := Color(0.76, 0.56, 0.34)
	box(cart, g - 13, 13, 6, hide)
	box(cart + 4, g - 16, 5, 3, hide.lightened(0.1))
	for lx: int in [cart + 1, cart + 3, cart + 9, cart + 11]:
		box(lx, g - 7, 1, 9, hide.darkened(0.2))
	for i in 7:
		box(cart + 12 + i / 2, g - 11 - i, 2, 2, hide)
	box(cart + 15, g - 19, 5, 3, hide.lightened(0.06))


func front() -> void:
	var top := s.front
	var snow := season == "winter"
	var ground_tones: Array[Color] = [DUST.darkened(0.10), Color(0.62, 0.54, 0.26), Color(0.92, 0.80, 0.48)]
	if season == "spring":
		ground_tones = [Color(0.66, 0.66, 0.36), Color(0.44, 0.54, 0.24), Color(0.78, 0.76, 0.40)]
	if snow:
		ground_tones = [SNOW, Color(0.70, 0.62, 0.48), SNOW_SHADE]
	tufts(top, s.h, ground_tones, 0.7)
	var y := top + maxi(7, int((s.h - top) * 0.34))
	shade(0, y + 14, s.cols, 4, Color(0.34, 0.26, 0.18), 0.38)
	var bend := int(s.cols * 0.44)
	for x in range(8, s.cols, 46):
		if x > bend - 12 and x < bend + 50:
			continue
		box(x, y - 2, 9, 19, Color(0.80, 0.76, 0.68))
		box(x + 6, y - 2, 3, 19, Color(0.60, 0.56, 0.50))
	_pipe(0, bend, y)
	_pipe(bend + 38, s.cols, y)
	# The loop that lets the line lengthen in the heat goes up and over.
	for side: int in [bend, bend + 28]:
		for i in 10:
			box(side + i, y - 20, 1, 31, tinted(PIPE, turned((i + 0.5) / 10.0)))
	_pipe(bend, bend + 38, y - 22)
	for x in range(70, s.cols, 138):                              # joints, and a valve now and then
		box(x, y - 2, 4, 14, PIPE.darkened(0.30))
		box(x + 1, y - 2, 1, 14, PIPE.lightened(0.2))
	for at: float in [0.20, 0.74]:
		var vx := int(s.cols * at)
		box(vx - 1, y - 9, 3, 8, Color(0.36, 0.38, 0.40))
		for i in 11:
			box(vx - 5 + i, y - 12 - int(2.0 * sin(PI * i / 10.0)), 1, 2, Color(0.82, 0.24, 0.18))
		box(vx - 5, y - 11, 11, 1, Color(0.62, 0.16, 0.14))
	signpost(int(s.cols * 0.60), y + 16, 26, "GAS", Color(0.96, 0.78, 0.24), Color(0.16, 0.14, 0.12))
	for i in int(s.cols / 30):                                     # grass in front of it all
		var x := int(s.roll(i, 921) * s.cols)
		for k in 7:
			var h := 3 + int(s.roll(i, k, 922) * 6.0)
			box(x + k * 2 - 6 , s.h - h, 1, h, ground_tones[1 + k % 2])


func _pipe(x0: int, x1: int, y: int) -> void:
	for i in 10:
		var c := tinted(PIPE, 1.22 - 0.075 * i) if i > 0 else PIPE.lightened(0.45)
		box(x0, y + i, x1 - x0, 1, c if season != "winter" or i > 0 else SNOW)
	for x in range(x0 + 5, x1, 23):
		box(x, y + 1, 1, 9, PIPE.darkened(0.16))
