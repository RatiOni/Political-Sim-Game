class_name RegionLegacy
extends RefCounted

## What a finished regional programme leaves on the street, and the empty plots
## waiting for it. A town opens with a few plots nobody has built on (a concrete
## shell, a fenced yard of rubble, a shut kiosk). Each programme that runs to
## its end takes the next plot for its building; the one running now shows as a
## building site that rises month by month. The buildings are the map's own
## (`ProgrammeSites.BUILDING`), so the clinic on the map is the clinic in the
## street. A plot is `W` wide whatever stands on it, so nothing else moves.

const W := 42
const WHITE := Color(0.95, 0.94, 0.90)
const RED := Color(0.80, 0.22, 0.18)
const BRICK := Color(0.68, 0.36, 0.26)
const STONE := Color(0.86, 0.82, 0.72)
const OLIVE := Color(0.40, 0.44, 0.28)
const BLUE := Color(0.20, 0.36, 0.58)
const SLAB := Color(0.70, 0.69, 0.66)
const TIMBER := Color(0.62, 0.47, 0.32)
const SIGN_LIT := Color(1.0, 0.90, 0.62)
## Plots by panel width: none where the frame holds only a hall and a landmark.
# Three plots at most, so a fourth kind of finished programme leaves no
# building (its development still shows). Make houses give way to it if campaigns
# turn out to finish more than three kinds in one region.
const PLOTS := [[640, 3], [420, 2]]
## Which plot comes where: every fourth place on the street, from the second.
const EVERY := 4
const FIRST := 2


static func plots(cols: int) -> int:
	for step: Array in PLOTS:
		if cols >= int(step[0]):
			return int(step[1])
	return 0


## Plot `i` as a street entry: what stands on it, by the scene's figures.
static func plot(s: RegionScene, i: int) -> Dictionary:
	var use := ""
	if i < s.legacies.size():
		use = s.legacies[i]
	elif i == s.legacies.size() and s.site != "":
		use = "site"
	return {"w": W, "h": 8, "kind": RegionScene.Build.LOT, "storeys": 1, "use": use, "slot": i}


## True where a plot holds a building and not open ground.
static func built(b: Dictionary) -> bool:
	return int(b["kind"]) == RegionScene.Build.LOT and not String(b.get("use", "")) in ["", "site"]


static func paint(p: RegionTown, b: Dictionary) -> void:
	var x := int(b["x"])
	match String(b.get("use", "")):
		"site": _site(p, x)
		"clinic": _clinic(p, x)
		"school": _school(p, x)
		"housing": _housing(p, x)
		"university": _university(p, x)
		"office": _office(p, x)
		"factory": _factory(p, x)
		"works": _bus_station(p, x)
		"customs": _customs(p, x)
		"barracks": _barracks(p, x)
		"survey": _land_office(p, x)
		"port": _harbour_office(p, x)
		"depot": _halt(p, x)
		"pylon": _substation(p, x)
		"watchtower": _border_post(p, x)
		"academy": _academy(p, x)
		_: _vacant(p, x, int(b.get("slot", 0)))


# --- nothing built yet -----------------------------------------------------------------

## Open ground, by what the town can keep up: weeds and rubble where it has run
## down, mown and planted where it has been done up.
static func _vacant(p: RegionTown, x: int, slot: int) -> void:
	var s := p.s
	var g := s.ground
	var snow := p.season == "winter"
	var earth := p.earth_tone.lightened(0.12) if not snow else RegionPaint.SNOW_SHADE
	var grass := p.turf_tone if not snow else RegionPaint.SNOW
	p.box(x, g - 2, W, 2, earth if s.polish < 0.4 else grass)
	match slot % 3:
		0:
			if s.polish < 0.4:
				_shell(p, x)
			else:
				_finished(p, x)
		1: _yard(p, x, earth, grass)
		_: _kiosk(p, x)
	if s.polish >= 0.4 or snow:
		return
	for i in int(6 + 26 * s.wear):                         # what grows where nobody mows
		var wx := x + 1 + int(s.roll(x, i, 901) * (W - 2))
		var h := 1 + int(s.roll(x, i, 902) * (2.0 + 5.0 * s.wear))
		p.box(wx, g - h, 1, h, p.turf_tone.darkened(0.10 + 0.30 * s.roll(x, i, 903)))


## The Union's unfinished block: two floors of frame, the rods still out of it.
static func _shell(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	var c := SLAB.darkened(0.12 * p.s.wear)
	for storey in 2:
		var y := g - 13 - storey * 13
		p.box(x + 4, y, 34, 2, c.lightened(0.12))
		p.box(x + 4, y + 2, 34, 1, c.darkened(0.30))
		for col in 4:
			p.box(x + 5 + col * 10, y + 2, 3, 11, c)
			p.box(x + 7 + col * 10, y + 2, 1, 11, c.darkened(0.28))
		p.shade(x + 8, y + 3, 27, 10, Color(0.20, 0.22, 0.30), 0.30)
	for col in 4:                                           # rods
		p.box(x + 6 + col * 10, g - 31, 1, 5, RegionKit.RUST)
	p.box(x + 16, g - 11, 9, 8, BRICK.lightened(0.08))     # a pallet of bricks nobody came back for
	p.box(x + 16, g - 11, 9, 1, BRICK.lightened(0.3))
	for i in int(8 * p.s.wear):
		p.box(x + 5 + int(p.s.roll(x, i, 905) * 30.0), g - 12 - int(p.s.roll(x, i, 906) * 16.0), 1, 3, c.darkened(0.25))
	p.fence(x + 1, x + W - 1, g, 7, TIMBER.darkened(0.15), 6)


## The same block once the town could afford to finish it: walls, glass, people in.
static func _finished(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	var wall := Color(0.86, 0.80, 0.70)
	p.box(x + 4, g - 29, 34, 29, wall)
	p.box(x + 34, g - 29, 4, 29, wall.darkened(0.15))
	p.box(x + 3, g - 31, 36, 2, WHITE if p.season != "winter" else RegionPaint.SNOW)
	p.box(x + 4, g - 4, 34, 4, wall.darkened(0.30))
	_lights(p, x + 7, g - 26, 4, 3, Vector2i(8, 8))
	p.box(x + 19, g - 8, 4, 8, Color(0.30, 0.24, 0.20))


## A fenced plot: a heap and a wreck, or a lawn, a bench and a young tree.
static func _yard(p: RegionTown, x: int, earth: Color, grass: Color) -> void:
	var s := p.s
	var g := s.ground
	if s.polish >= 0.4:
		p.box(x + 2, g - 3, W - 4, 3, grass)
		p.tree(x + 11, g - 2, 7, 8, RegionPaint.BLOSSOM if p.season == "spring" else p.leaves(), x % 3)
		p.box(x + 23, g - 5, 11, 1, TIMBER)                 # a bench
		p.box(x + 23, g - 8, 11, 1, TIMBER.lightened(0.2))
		for leg in [x + 24, x + 32]:
			p.box(leg, g - 7, 1, 7, RegionKit.STEEL)
		if p.season in ["spring", "summer"]:
			for i in 9:
				p.dot(x + 20 + i * 2, g - 1 - i % 2, [RED, Color(0.98, 0.82, 0.20), WHITE][i % 3])
		return
	for i in 26:                                            # the heap
		var u := s.roll(x, i, 911)
		var up := int(9.0 * sin(PI * u))
		p.box(x + 4 + int(u * 22.0), g - 1 - int(s.roll(x, i, 912) * up), 3, 2, [SLAB, BRICK, earth.darkened(0.2)][i % 3])
	if s.wear > 0.3:                                        # a car on blocks
		p.box(x + 25, g - 6, 14, 4, RegionKit.RUST.lerp(Color(0.42, 0.50, 0.52), 0.5))
		p.box(x + 28, g - 9, 7, 3, RegionKit.RUST.lerp(Color(0.42, 0.50, 0.52), 0.3))
		p.box(x + 29, g - 8, 5, 2, RegionPaint.GLASS)
		p.box(x + 26, g - 2, 3, 2, SLAB.darkened(0.2))
		p.box(x + 35, g - 2, 3, 2, SLAB.darkened(0.2))
	p.fence(x + 1, x + W - 1, g, 6, TIMBER.darkened(0.25 * s.wear), 5 if s.wear < 0.5 else 9)


## A kiosk: shuttered and written on, or open under its awning.
static func _kiosk(p: RegionTown, x: int) -> void:
	var s := p.s
	var g := s.ground
	var open := s.wear < 0.35
	var body := Color(0.30, 0.50, 0.56) if open else Color(0.44, 0.50, 0.50)
	p.box(x + 10, g - 15, 22, 15, body)
	p.box(x + 28, g - 15, 4, 15, body.darkened(0.2))
	p.box(x + 9, g - 17, 24, 2, body.lightened(0.25) if p.season != "winter" else RegionPaint.SNOW)
	if open:
		p.box(x + 12, g - 11, 14, 6, RegionPaint.GLASS)
		p.glow(x + 12, g - 11, 14, 6, SIGN_LIT)
		for k in 6:
			p.box(x + 9 + k * 4, g - 14, 4, 3, RED if k % 2 else WHITE)
		for k in 4:
			p.box(x + 13 + k * 3, g - 7, 2, 2, [RED, Color(0.98, 0.82, 0.20), Color(0.36, 0.60, 0.30), WHITE][k])
	else:
		for k in 6:                                         # the shutter, and a name sprayed on it
			p.box(x + 12, g - 11 + k, 14, 1, SLAB.darkened(0.10 + 0.08 * (k % 2)))
		for k in 9:
			p.dot(x + 13 + k + (k % 3), g - 8 - (k * 7) % 3, RED.darkened(0.1))
	if s.polish >= 0.4:
		p.tree(x + 4, g - 1, 4, 6, p.leaves(), 1)


## How high the running site's frame stands: a floor more as the months pass.
static func site_height(s: RegionScene) -> int:
	return 12 + 11 * site_floors(s)


static func site_floors(s: RegionScene) -> int:
	return 1 + mini(2, int(s.site_progress * 3.0))   # `RegionView` repaints on the same thirds


## The running programme's building going up: a frame that gains a floor as the
## months pass, in scaffolding, behind a hoarding.
static func _site(p: RegionTown, x: int) -> void:
	var s := p.s
	var g := s.ground
	var floors := site_floors(s)
	var pole := Color(0.78, 0.60, 0.26)
	for storey in floors:
		var y := g - 12 - storey * 11
		p.box(x + 6, y, 30, 11, BRICK.lightened(0.10) if storey < floors - 1 else SLAB)
		p.box(x + 6, y, 30, 1, SLAB.lightened(0.15))
		for k in 3:
			p.box(x + 10 + k * 9, y + 3, 5, 6, Color(0.20, 0.22, 0.28))
	var top := g - site_height(s)
	for px in [x + 4, x + 15, x + 26, x + 37]:              # scaffolding to the top, a lift above
		p.box(px, top - 4, 1, g - top + 4, pole)
	for y in range(g - 6, top - 5, -7):
		p.box(x + 4, y, 34, 1, pole.darkened(0.2))
		p.box(x + 4, y + 1, 34, 1, TIMBER.darkened(0.1))
	p.box(x + 20, top - 16, 2, 16, pole.darkened(0.15))
	p.box(x + 12, top - 16, 22, 1, pole)
	p.box(x + 31, top - 15, 1, 7, RegionKit.STEEL)
	p.box(x + 29, top - 8, 5, 3, BRICK)
	for k in 7:                                             # the hoarding
		p.box(x + k * 6, g - 7, 6, 7, [Color(0.86, 0.66, 0.24), WHITE][k % 2])
	p.box(x, g - 7, W, 1, Color(0.36, 0.30, 0.22))
	p.box(x + 34, g - 12, 6, 5, Color(0.90, 0.56, 0.16))    # a mixer
	p.box(x + 35, g - 14, 4, 2, RegionKit.STEEL)
	p.glow(x + 19, top - 18, 4, 2, Color(1.0, 0.35, 0.25))


# --- what the programmes leave ---------------------------------------------------------

static func _van(p: RegionTown, x: int, foot: int, body: Color, stripe: Color) -> void:
	p.shade(x, foot - 1, 14, 2, Color(0.20, 0.20, 0.30), 0.35)
	p.box(x, foot - 9, 9, 8, body)
	p.box(x, foot - 9, 9, 1, body.darkened(0.28))            # so that a white one shows against snow
	p.box(x, foot - 9, 1, 8, body.darkened(0.28))
	p.box(x + 9, foot - 7, 4, 6, body.darkened(0.06))
	p.box(x + 9, foot - 7, 3, 3, RegionPaint.GLASS)
	p.box(x, foot - 5, 13, 1, stripe)
	for wheel in [x + 2, x + 9]:
		p.box(wheel, foot - 2, 3, 2, RegionKit.TYRE)


## Small square windows in rows, some lit after dark.
static func _lights(p: RegionTown, x: int, top: int, across: int, down: int, pitch: Vector2i) -> void:
	for row in down:
		for col in across:
			var wx := x + col * pitch.x
			var wy := top + row * pitch.y
			p.box(wx, wy, 3, 4, RegionPaint.GLASS)
			p.dot(wx, wy, RegionPaint.GLASS_SKY)
			if p.s.roll(wx, wy, 921) < 0.55 - p.s.trouble * 0.3:
				p.glow(wx, wy, 3, 4, RegionBake.LIT.darkened(0.25 * p.s.roll(wx, wy, 922)))


## White walls, a cross over the door, the ambulance outside.
static func _clinic(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 27, 21, WHITE, Color(0.56, 0.70, 0.70))
	p.roof(x + 1, g - 21, 27, 6, 5, Color(0.34, 0.52, 0.50), 4)
	p.pane(x + 4, g - 15, x)
	p.pane(x + 21, g - 15, x + 1)
	p.box(x + 12, g - 12, 6, 12, Color(0.28, 0.46, 0.44))
	p.box(x + 10, g - 22, 10, 9, WHITE)
	p.box(x + 14, g - 21, 2, 7, RED)
	p.box(x + 12, g - 19, 6, 2, RED)
	p.glow(x + 10, g - 22, 10, 9, SIGN_LIT)
	p.glow(x + 14, g - 21, 2, 7, RED.lightened(0.2))
	p.glow(x + 12, g - 19, 6, 2, RED.lightened(0.2))
	_van(p, x + 29, g + 1, WHITE, RED)


## A long schoolhouse under its bell, the yard fenced.
static func _school(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 40, 19, Color(0.93, 0.78, 0.52), Color(0.60, 0.44, 0.34))
	p.roof(x + 1, g - 19, 40, 7, 6, Color(0.62, 0.27, 0.20), 4)
	for wx in [x + 4, x + 12, x + 28, x + 36]:
		p.pane(wx, g - 14, wx)
	p.box(x + 19, g - 13, 6, 13, Color(0.34, 0.24, 0.18))
	p.box(x + 18, g - 14, 8, 1, WHITE)
	p.box(x + 19, g - 34, 6, 9, WHITE)                      # the bell turret
	p.box(x + 20, g - 32, 4, 5, Color(0.22, 0.20, 0.22))
	p.box(x + 21, g - 31, 2, 3, Color(0.90, 0.70, 0.26))
	for k in 4:
		p.box(x + 18 + k, g - 35 - k, 8 - k * 2, 1, Color(0.62, 0.27, 0.20).darkened(0.1) if p.season != "winter" else RegionPaint.SNOW)


## Two new blocks of flats, painted, with people in them.
static func _housing(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	for k in 2:
		var bx := x + 1 + k * 21
		var wall: Color = [Color(0.94, 0.88, 0.72), Color(0.78, 0.86, 0.88)][k]
		p.box(bx, g - 44, 19, 44, wall)
		p.box(bx + 16, g - 44, 3, 44, wall.darkened(0.16))
		p.box(bx - 1, g - 45, 21, 2, WHITE if p.season != "winter" else RegionPaint.SNOW)
		p.box(bx, g - 4, 19, 4, wall.darkened(0.30))
		_lights(p, bx + 2, g - 41, 3, 5, Vector2i(5, 8))
		for row in 5:                                       # a balcony to each flat
			p.box(bx + 1, g - 36 + row * 8, 15, 1, wall.darkened(0.24))
		p.box(bx + 7, g - 8, 4, 8, Color(0.30, 0.24, 0.20))


## The university: steps, columns and a small dome.
static func _university(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 40, 25, STONE, STONE.darkened(0.22))
	for wx in [x + 3, x + 35]:
		p.hall_window(wx, g - 20, 4, 12, p.s.trouble < RegionScene.BARRICADE)
	p.box(x + 9, g - 23, 24, 23, STONE.darkened(0.26))
	for k in 4:
		p.column(x + 10 + k * 7, g - 23, 21, WHITE)
	p.box(x + 18, g - 13, 6, 11, Color(0.34, 0.22, 0.14))
	p.pediment(x + 21, g - 23, 26, 6, STONE.lightened(0.08))
	p.box(x + 15, g - 33, 13, 4, STONE)
	p.dome(x + 21, g - 33, 7, Color(0.36, 0.58, 0.52))
	for st in 2:
		p.box(x + 8 - st, g - 2 + st, 26 + st * 2, 1, STONE.lightened(0.10 - 0.10 * st))


## The state's regional office: three floors, a plate by the door, a flag.
static func _office(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	var wall := Color(0.80, 0.84, 0.86)
	p.box(x + 3, g - 36, 34, 36, wall)
	p.box(x + 33, g - 36, 4, 36, wall.darkened(0.16))
	p.box(x + 2, g - 38, 36, 2, WHITE if p.season != "winter" else RegionPaint.SNOW)
	p.box(x + 3, g - 4, 34, 4, wall.darkened(0.32))
	for row in 3:
		for col in 3:
			if row < 2 or col != 1:
				p.pane(x + 6 + col * 11, g - 33 + row * 11, x + row * 3 + col)
	p.box(x + 17, g - 12, 6, 12, BLUE.darkened(0.2))
	p.box(x + 16, g - 13, 8, 1, WHITE)
	p.box(x + 25, g - 10, 4, 5, Color(0.84, 0.66, 0.24))    # the plate
	p.box(x + 20, g - 50, 1, 12, RegionKit.STEEL.lightened(0.3))
	p.box(x + 21, g - 50, 7, 4, Color(0.95, 0.62, 0.15))


## A workshop under a saw-tooth roof; its stack smokes while there is work.
static func _factory(p: RegionTown, x: int) -> void:
	var s := p.s
	var g := s.ground
	var idle := s.unemployment > ProgrammeSites.FACTORY_IDLE
	var wall := BRICK if not idle else BRICK.lerp(Color(0.52, 0.48, 0.46), 0.5)
	p.box(x + 1, g - 18, 32, 18, wall)
	p.box(x + 29, g - 18, 4, 18, wall.darkened(0.18))
	for k in 4:                                             # the saw teeth
		for i in 7:
			p.box(x + 1 + k * 8, g - 19 - i, 8 - i, 1, Color(0.42, 0.46, 0.50).lightened(0.03 * i))
		p.box(x + 1 + k * 8, g - 25, 1, 7, RegionPaint.GLASS_SKY if not idle else RegionPaint.GLASS)
	for k in 3:
		p.box(x + 4 + k * 9, g - 13, 5, 6, RegionPaint.GLASS if not idle else Color(0.50, 0.38, 0.25))
		if not idle:
			p.glow(x + 4 + k * 9, g - 13, 5, 6, RegionBake.LIT)
	p.box(x + 14, g - 6, 6, 6, Color(0.20, 0.20, 0.22))
	p.box(x + 35, g - 42, 4, 42, wall.darkened(0.10))       # the stack
	p.box(x + 38, g - 42, 1, 42, wall.darkened(0.34))
	p.box(x + 35, g - 40, 4, 3, WHITE if not idle else SLAB)
	if not idle and p.night:
		s.chimneys.append({"x": x + 36, "y": g - 44, "kind": "house"})


## Public works: the bus station the new road runs to.
static func _bus_station(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p.box(x + 2, g - 16, 38, 2, Color(0.90, 0.72, 0.26))
	p.box(x + 2, g - 14, 38, 1, Color(0.58, 0.44, 0.16))
	for px in [x + 4, x + 20, x + 37]:
		p.box(px, g - 14, 2, 14, RegionKit.STEEL)
	p.box(x + 6, g - 12, 13, 9, RegionPaint.GLASS_SKY.lerp(WHITE, 0.3))
	p.box(x + 6, g - 12, 13, 1, RegionKit.STEEL)
	p.box(x + 23, g - 5, 12, 1, TIMBER)
	p.box(x + 23, g - 8, 12, 1, TIMBER.lightened(0.2))
	p.box(x + 24, g - 5, 1, 5, RegionKit.STEEL)
	p.box(x + 33, g - 5, 1, 5, RegionKit.STEEL)
	p.box(x + 14, g - 23, 14, 7, BLUE)
	RegionDetails.text(p.img, x + 16, g - 22, "BUS", p.ink(WHITE), 1.0)
	p.glow(x + 3, g - 14, 36, 1, SIGN_LIT)


## The customs house, its barrier down across the yard.
static func _customs(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 24, 22, Color(0.84, 0.86, 0.80), BLUE.darkened(0.1))
	p.roof(x + 1, g - 22, 24, 5, 4, BLUE, 4)
	p.box(x + 1, g - 12, 24, 2, BLUE)
	p.pane(x + 4, g - 20, x)
	p.pane(x + 15, g - 20, x + 1)
	p.box(x + 9, g - 10, 6, 10, BLUE.darkened(0.3))
	p.box(x + 27, g - 9, 2, 9, WHITE)
	for k in 6:
		p.box(x + 27 + k * 2, g - 9, 2, 2, RED if k % 2 else WHITE)
	p.glow(x + 27, g - 11, 2, 2, Color(1.0, 0.30, 0.22))


## Barracks: a long hut behind sandbags, the colours over it.
static func _barracks(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p.box(x + 2, g - 15, 38, 15, OLIVE)
	p.box(x + 36, g - 15, 4, 15, OLIVE.darkened(0.2))
	p.roof(x + 2, g - 15, 38, 5, 4, OLIVE.darkened(0.25), 4)
	for k in 4:
		p.box(x + 5 + k * 9, g - 11, 4, 4, RegionPaint.GLASS)
		p.glow(x + 5 + k * 9, g - 11, 4, 4, RegionBake.LIT.darkened(0.2))
	for row in 2:
		for k in 7 - row:
			p.box(x + 1 + k * 6 + row * 3, g - 3 - row * 3, 5, 3, Color(0.70, 0.62, 0.44).darkened(0.10 * ((k + row) % 2)))
	p.box(x + 6, g - 34, 1, 16, RegionKit.STEEL.lightened(0.3))
	p.box(x + 7, g - 34, 7, 4, Color(0.95, 0.62, 0.15))


## The land office, a ranging pole and the instrument in its yard.
static func _land_office(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 22, 16, TIMBER.lightened(0.25), TIMBER.darkened(0.2))
	p.roof(x + 1, g - 16, 22, 5, 4, Color(0.36, 0.48, 0.42), 4)
	p.pane(x + 4, g - 13, x)
	p.box(x + 13, g - 11, 5, 11, Color(0.30, 0.22, 0.16))
	p.box(x + 4, g - 25, 18, 7, WHITE)
	RegionDetails.text(p.img, x + 6, g - 24, "LAND", p.ink(BLUE.darkened(0.2)), 1.0)
	for k in 6:                                             # the pole
		p.box(x + 28, g - 18 + k * 3, 1, 3, RED if k % 2 else WHITE)
	for leg in [-2, 0, 2]:                                  # the tripod
		for i in 7:
			p.dot(x + 35 + leg * i / 6, g - 7 + i, TIMBER.darkened(0.2))
	p.box(x + 34, g - 9, 3, 2, Color(0.90, 0.72, 0.26))
	for stone in [x + 26, x + 40]:
		p.box(stone, g - 3, 2, 3, WHITE)


## The harbour master's office, boxes stacked beside it.
static func _harbour_office(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 20, 24, WHITE, BLUE)
	p.box(x + 1, g - 26, 20, 2, BLUE)
	p.pane(x + 3, g - 21, x)
	p.pane(x + 13, g - 21, x + 1)
	p.box(x + 8, g - 10, 5, 10, BLUE.darkened(0.2))
	p.box(x + 10, g - 40, 1, 14, RegionKit.STEEL.lightened(0.3))
	for k in 3:
		p.box(x + 11, g - 39 + k * 3, 4, 2, [RED, WHITE, Color(0.98, 0.82, 0.20)][k])
	p.containers(x + 23, g, 1, 3, x)


## A halt on the new branch: the station hut, a signal, a van on the siding.
static func _halt(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 20, 17, Color(0.90, 0.80, 0.60), BRICK.darkened(0.1))
	p.roof(x - 1, g - 17, 24, 5, 3, Color(0.40, 0.42, 0.46), 4)
	p.pane(x + 3, g - 13, x)
	p.box(x + 12, g - 11, 5, 11, Color(0.30, 0.34, 0.30))
	p.box(x + 8, g - 21, 5, 5, WHITE)                       # the clock
	p.dot(x + 10, g - 19, Color(0.12, 0.12, 0.14))
	p.glow(x + 8, g - 21, 5, 5, SIGN_LIT)
	p.box(x + 21, g - 2, 21, 1, RegionKit.STEEL.lightened(0.3))
	for k in 5:
		p.box(x + 22 + k * 4, g - 1, 2, 1, TIMBER.darkened(0.3))
	p.wagon(x + 24, g - 2, "box", Color(0.50, 0.32, 0.26))
	p.box(x + 23, g - 24, 1, 22, RegionKit.STEEL)
	p.box(x + 24, g - 24, 5, 2, RED)
	p.glow(x + 22, g - 21, 3, 2, Color(0.30, 1.0, 0.45))


## The substation: transformers behind a fence, the line coming in on a mast.
static func _substation(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p.pylon(x + 30, g, 42, RegionKit.STEEL.darkened(0.1))
	for k in 2:
		var tx := x + 4 + k * 11
		p.box(tx, g - 12, 8, 12, Color(0.52, 0.58, 0.60))
		p.box(tx + 6, g - 12, 2, 12, Color(0.40, 0.46, 0.48))
		for i in 3:
			p.box(tx + 1 + i * 2, g - 16, 1, 4, WHITE)
			p.dot(tx + 1 + i * 2, g - 17, RegionKit.STEEL)
	p.box(x + 3, g - 19, 20, 1, RegionKit.STEEL.darkened(0.2))
	p.fence(x + 1, x + W - 1, g, 8, RegionKit.STEEL.lightened(0.15), 4)
	p.box(x + 18, g - 8, 5, 4, Color(0.98, 0.82, 0.20))     # the warning plate
	p.dot(x + 20, g - 6, Color(0.12, 0.12, 0.14))
	p.glow(x + 29, g - 44, 3, 2, Color(1.0, 0.35, 0.25))


## A frontier post: the tower, the booth, the bar across the road in.
static func _border_post(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	for leg in [x + 6, x + 16]:
		p.box(leg, g - 26, 1, 26, TIMBER.darkened(0.3))
	for i in 5:
		p.box(x + 6 + i * 2, g - 5 - i * 4, 2, 1, TIMBER.darkened(0.2))
	p.box(x + 3, g - 34, 17, 8, TIMBER)
	p.box(x + 5, g - 32, 13, 3, Color(0.16, 0.18, 0.20))
	p.box(x + 2, g - 37, 19, 3, OLIVE.darkened(0.2) if p.season != "winter" else RegionPaint.SNOW)
	p.glow(x + 9, g - 31, 4, 2, SIGN_LIT)
	p.box(x + 24, g - 13, 9, 13, Color(0.84, 0.86, 0.80))
	p.box(x + 24, g - 15, 10, 2, OLIVE)
	p.box(x + 26, g - 10, 4, 4, RegionPaint.GLASS)
	p.glow(x + 26, g - 10, 4, 4, RegionBake.LIT)
	for k in 5:
		p.box(x + 32 + k * 2, g - 8, 2, 2, RED if k % 2 else WHITE)


## The police academy: a pennant, a blue door, a blue lamp.
static func _academy(p: RegionTown, x: int) -> void:
	var g := p.s.ground
	p._plaster(x + 1, 40, 22, Color(0.90, 0.88, 0.80), BLUE.darkened(0.15))
	p.roof(x + 1, g - 22, 40, 6, 5, BLUE.darkened(0.1), 4)
	for wx in [x + 4, x + 12, x + 28, x + 36]:
		p.pane(wx, g - 17, wx)
	p.box(x + 19, g - 13, 6, 13, BLUE)
	p.box(x + 18, g - 14, 8, 1, WHITE)
	p.box(x + 26, g - 13, 2, 3, BLUE.lightened(0.3))
	p.glow(x + 26, g - 13, 2, 3, Color(0.45, 0.65, 1.0))
	p.box(x + 21, g - 40, 1, 12, RegionKit.STEEL.lightened(0.3))
	for i in 5:
		p.box(x + 22, g - 40 + i, 6 - i, 1, BLUE.lightened(0.15))
