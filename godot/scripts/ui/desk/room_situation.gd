class_name RoomSituation
extends RefCounted

## The situation desk's room: the cabinet crisis room at night. A large wall
## screen carries a thin-line map of the country with a pulsing marker for
## every open situation; status boards flank it with live readouts, the Prime
## Minister stands before it pointing with aides at hand, rows of duty
## officers sit at consoles running back toward the screen, a wall clock
## turns, and a small red lamp blinks above the screen while something must
## be decided this month.
##
## data: markers (one {seed, urgent} per pending situation, at most eight),
## urgent (true when any situation is due this month).

const SCREEN := Rect2(160, 52, 320, 166)
const FLOOR := 226.0
const VANISH := Vector2(320, 120)
## Console rows, far to near: desk-top y and how large things read there.
const ROWS := [[260.0, 0.72], [312.0, 0.96], [376.0, 1.24]]
const BOARDS := [Rect2(12, 66, 130, 152), Rect2(498, 66, 130, 152)]
const CLOCK := Vector2(78, 44)

## A crisis room under the ministry: petrol-green panelling, a brown carpet, the
## screens the only bright things in it. No window, so no day or night.
const WALL := Color(0.36, 0.52, 0.54)
const PANELLING := Color(0.20, 0.34, 0.36)
const CARPET := Color(0.34, 0.24, 0.19)
const SHADOW := Color(0.07, 0.11, 0.12)
const UNLIT := Color(0.12, 0.18, 0.20)
const GLASS := Color(0.07, 0.14, 0.26)
const GRID := Color(0.16, 0.28, 0.42)
const TRACE := Color(0.88, 0.85, 0.74)
const CONSOLE := Color(0.56, 0.54, 0.46)
const SCREEN_GLOW := Color(0.22, 0.32, 0.46)
const UNIFORMS := [Color(0.50, 0.46, 0.36), Color(0.66, 0.64, 0.58), Color(0.36, 0.38, 0.27), Color(0.56, 0.50, 0.38)]
const LAND := Color(0.14, 0.34, 0.36)

## The country as the map draws it: the national border (`baked/borders.json`),
## the Kesla, the Vetrenka ceasefire line and the twelve towns
## (`ardenia_world.json`), each normalised to the border's own box.
const OUTLINE := [
	Vector2(0.202, 0.000), Vector2(0.170, 0.072), Vector2(0.122, 0.101), Vector2(0.076, 0.157), Vector2(0.040, 0.171), Vector2(0.017, 0.163), Vector2(0.000, 0.181), Vector2(0.019, 0.222), Vector2(0.050, 0.239), Vector2(0.072, 0.238), Vector2(0.096, 0.260), Vector2(0.133, 0.330), Vector2(0.132, 0.383), Vector2(0.109, 0.429), Vector2(0.115, 0.489), Vector2(0.165, 0.600), Vector2(0.156, 0.634), Vector2(0.131, 0.647), Vector2(0.114, 0.796), Vector2(0.160, 0.839), Vector2(0.170, 0.894), Vector2(0.192, 0.899), Vector2(0.191, 0.925), Vector2(0.209, 0.935), Vector2(0.214, 0.960), Vector2(0.240, 0.953), Vector2(0.260, 0.885), Vector2(0.283, 0.881), Vector2(0.288, 0.910), Vector2(0.302, 0.917), Vector2(0.356, 0.889), Vector2(0.388, 0.900), Vector2(0.410, 0.949), Vector2(0.483, 0.944), Vector2(0.532, 0.954), Vector2(0.545, 0.999), Vector2(0.575, 0.997), Vector2(0.593, 0.928), Vector2(0.649, 0.947), Vector2(0.663, 0.933), Vector2(0.668, 0.886), Vector2(0.704, 0.873), Vector2(0.713, 0.849), Vector2(0.751, 0.824), Vector2(0.779, 0.827), Vector2(0.819, 0.754), Vector2(0.847, 0.784), Vector2(0.880, 0.770), Vector2(0.871, 0.718), Vector2(0.851, 0.697), Vector2(0.863, 0.642), Vector2(0.892, 0.643), Vector2(0.909, 0.581), Vector2(0.935, 0.595), Vector2(0.938, 0.535), Vector2(0.960, 0.513), Vector2(0.941, 0.451), Vector2(0.957, 0.405), Vector2(0.986, 0.399), Vector2(1.000, 0.340), Vector2(0.984, 0.292), Vector2(0.942, 0.262), Vector2(0.943, 0.232), Vector2(0.902, 0.211), Vector2(0.846, 0.261), Vector2(0.836, 0.220), Vector2(0.825, 0.216), Vector2(0.791, 0.214), Vector2(0.780, 0.234), Vector2(0.744, 0.238), Vector2(0.711, 0.209), Vector2(0.701, 0.225), Vector2(0.665, 0.222), Vector2(0.650, 0.241), Vector2(0.629, 0.224), Vector2(0.607, 0.229), Vector2(0.580, 0.197), Vector2(0.557, 0.222), Vector2(0.526, 0.190), Vector2(0.504, 0.225), Vector2(0.458, 0.198), Vector2(0.431, 0.204), Vector2(0.403, 0.148), Vector2(0.382, 0.139), Vector2(0.322, 0.161), Vector2(0.287, 0.094), Vector2(0.245, 0.126), Vector2(0.235, 0.085), Vector2(0.275, 0.033), Vector2(0.259, 0.011), Vector2(0.226, 0.027),
]
const RIVER := [Vector2(0.955, 0.656), Vector2(0.893, 0.604), Vector2(0.826, 0.606), Vector2(0.819, 0.589), Vector2(0.759, 0.576), Vector2(0.720, 0.533), Vector2(0.648, 0.578), Vector2(0.609, 0.572), Vector2(0.584, 0.491), Vector2(0.552, 0.499), Vector2(0.510, 0.546), Vector2(0.526, 0.587), Vector2(0.478, 0.669), Vector2(0.530, 0.728), Vector2(0.483, 0.972)]
## The ceasefire line, drawn dashed across the north-west.
const LINE := [Vector2(0.245, 0.128), Vector2(0.247, 0.400), Vector2(0.220, 0.464), Vector2(0.170, 0.464), Vector2(0.117, 0.480)]
## Vashtera first, then Vetrenka, Anera, Karsen, Selvara, Brodets, Tavri, Sela, Haldovo, Duvinsk, Darev, Rovets.
const CITIES := [Vector2(0.510, 0.546), Vector2(0.104, 0.175), Vector2(0.363, 0.312), Vector2(0.720, 0.533), Vector2(0.192, 0.637), Vector2(0.511, 0.815), Vector2(0.498, 0.924), Vector2(0.424, 0.700), Vector2(0.757, 0.718), Vector2(0.765, 0.359), Vector2(0.902, 0.423), Vector2(0.893, 0.604)]
## Where a marker may sit: beside a town, never on it. A situation keeps its own by seed.
const SITES := [
	Vector2(0.34, 0.36), Vector2(0.74, 0.40), Vector2(0.86, 0.46), Vector2(0.45, 0.74),
	Vector2(0.72, 0.68), Vector2(0.24, 0.66), Vector2(0.68, 0.50), Vector2(0.55, 0.60),
]


## What the room shows, read from the app snapshot.
static func data_from(snapshot: Dictionary) -> Dictionary:
	var rows: Variant = snapshot.get("situations", [])
	if not (rows is Array) or rows.is_empty():
		rows = snapshot.get("decisions", [])
	var markers: Array = []
	var urgent := false
	if rows is Array:
		for row in rows:
			if not (row is Dictionary) or markers.size() >= SITES.size():
				continue
			var due := int(row["days_left"]) <= 3 if row.has("days_left") else int(row.get("months_left", 1)) <= 0
			urgent = urgent or due
			markers.append({"seed": absi(str(row.get("event_id", markers.size())).hash()), "urgent": due})
	return {"markers": markers, "urgent": urgent}


static func paint(v: DeskView, t: float, d: Dictionary) -> void:
	var urgent := bool(d.get("urgent", false))
	v.ceiling(VANISH, PANELLING.darkened(0.45), PANELLING.darkened(0.25), DeskView.METAL.darkened(0.3), 64.0)
	_ceiling(v, t)
	_wall(v)
	for i in BOARDS.size():
		_board(v, t, BOARDS[i], i)
	_clock(v, t)
	_screen(v, t, d.get("markers", []))
	_alarm(v, t, urgent)
	_floor(v)
	_command(v, t)
	for r in ROWS.size():
		_console_row(v, t, r)
	_foreground(v, t)
	_near_floor(v)
	# No window: the room is always half dark, lit by its screens.
	v.dusk(0.7, true)
	var cold := Color(0.72, 0.90, 1.0)
	v.light(SCREEN.get_center() + Vector2(0, 20), Vector2(300, 180), 0.8, cold)
	for b: Rect2 in BOARDS:
		v.light(b.get_center(), Vector2(120, 130), 0.7, cold)
	v.light(Vector2(v.right - 36, 388), Vector2(90, 50), 0.9)


# --- architecture -----------------------------------------------------------

static func _ceiling(v: DeskView, t: float) -> void:
	v.rect(v.left, 0, v.right - v.left, 34, PANELLING.darkened(0.45))
	# Ceiling lights in perspective: three rows of panels, breathing softly.
	for row in 3:
		var y := 4.0 + row * 9.0
		var w := 18.0 + row * 6.0
		var gap := 64.0 + row * 14.0
		var breathe := 0.86 + 0.14 * sin(t * 0.5 + row * 1.3)
		var lamp := DeskView.PAPER.darkened(0.35 - row * 0.1) * Color(breathe, breathe, breathe)
		var first := int(floorf((v.left - 320.0) / gap)) - 1
		for i in range(first, first + int((v.right - v.left) / gap) + 3):
			var x := 320.0 + i * gap - w * 0.5
			v.rect(x, y, w, 3, lamp)
	# Two cable trays along the wall head, with hangers and a sagging bundle.
	for y in [30.0, 36.0]:
		v.line(Vector2(v.left, y), Vector2(v.right, y), DeskView.METAL.darkened(0.25), 2.0)
	for x in range(int(v.left) + 6, int(v.right), 26):
		v.line(Vector2(x, 23), Vector2(x, 36), DeskView.METAL.darkened(0.45), 1.5)
	for k in range(int(floorf(v.left / 52.0)), int(ceilf(v.right / 52.0)) + 1):
		var a := Vector2(k * 52.0, 38)
		var b := Vector2(k * 52.0 + 52.0, 38)
		var mid := (a + b) * 0.5 + Vector2(0, 5)
		v.line(a, mid, DeskView.STONE.darkened(0.45), 1.5)
		v.line(mid, b, DeskView.STONE.darkened(0.45), 1.5)


static func _wall(v: DeskView) -> void:
	v.rect(v.left, 38, v.right - v.left, FLOOR - 38, PANELLING)
	# Acoustic panelling in a fine grid.
	for x in range(int(v.left), int(v.right), 32):
		v.line(Vector2(x, 42), Vector2(x, FLOOR - 4), WALL.darkened(0.25), 1.5)
	for y in [104.0, 166.0]:
		v.line(Vector2(v.left, y), Vector2(v.right, y), WALL.darkened(0.25), 1.5)
	# The skirting and a rail of conduit just above it.
	v.rect(v.left, FLOOR - 6, v.right - v.left, 6, WALL.darkened(0.1))
	v.line(Vector2(v.left, FLOOR - 10), Vector2(v.right, FLOOR - 10), DeskView.METAL.darkened(0.35), 1.5)


static func _floor(v: DeskView) -> void:
	v.rect(v.left, FLOOR, v.right - v.left, 420 - FLOOR, CARPET)
	# Floor tiles in perspective: rows close up toward the wall, seams run
	# to the vanishing point above the screen.
	var y := FLOOR
	var step := 6.0
	while y < 420.0:
		v.line(Vector2(v.left, y), Vector2(v.right, y), CARPET.darkened(0.25), 1.5)
		y += step
		step *= 1.32
	for k in range(-14, 15):
		var bottom := Vector2(320 + k * 64.0, 420)
		var top := VANISH.lerp(bottom, (FLOOR - VANISH.y) / (420.0 - VANISH.y))
		v.line(top, bottom, CARPET.darkened(0.25), 1.5)


# --- the wall screen ---------------------------------------------------------

static func _screen(v: DeskView, t: float, markers: Array) -> void:
	var s := SCREEN
	v.rect(s.position.x - 6, s.position.y - 6, s.size.x + 12, s.size.y + 12, CONSOLE.darkened(0.3))
	v.rect(s.position.x - 2, s.position.y - 2, s.size.x + 4, s.size.y + 4, DeskView.METAL)
	v.rect(s.position.x, s.position.y, s.size.x, s.size.y, GLASS)
	v.accent(s.position.x, s.position.y, s.size.x, s.size.y)   # the wall screen
	# A grid with a degree scale along the edges.
	for k in range(1, 12):
		var gx := s.position.x + k * s.size.x / 12.0
		v.line(Vector2(gx, s.position.y + 14), Vector2(gx, s.end.y - 2), GRID, 1.5)
		v.rect(gx - 1, s.end.y - 6, 2, 4, GRID.lightened(0.3))
	for k in range(1, 6):
		var gy := s.position.y + 14 + k * (s.size.y - 14) / 6.0
		v.line(Vector2(s.position.x + 2, gy), Vector2(s.end.x - 2, gy), GRID, 1.5)
		v.rect(s.position.x + 2, gy - 1, 4, 2, GRID.lightened(0.3))
	# Header strip: title cells and a running count.
	v.line(Vector2(s.position.x, s.position.y + 12), Vector2(s.end.x, s.position.y + 12), DeskView.METAL.darkened(0.2), 1.5)
	for k in 9:
		v.rect(s.position.x + 6 + k * 7, s.position.y + 4, 5, 4, TRACE.darkened(0.25))
	for k in 6:
		var on := int(t * 2.0 + k) % 7 != 0
		v.rect(s.end.x - 52 + k * 8, s.position.y + 4, 5, 4, DeskView.LAMP.darkened(0.15) if on else GRID)
	# The country: outline in a bright trace, regions, river, cities.
	var n := OUTLINE.size()
	var land := PackedVector2Array()
	for p: Vector2 in OUTLINE:
		land.append(_on_map(p))
	v.poly(land, LAND)
	for i in n:
		v.line(_on_map(OUTLINE[i]), _on_map(OUTLINE[(i + 1) % n]), TRACE, 2.0)
	for i in RIVER.size() - 1:
		v.line(_on_map(RIVER[i]), _on_map(RIVER[i + 1]), GRID.lightened(0.45), 1.5)
	for i in LINE.size() - 1:
		_dashed(v, _on_map(LINE[i]), _on_map(LINE[i + 1]), DeskView.LAMP.darkened(0.2), 4)
	for c in CITIES:
		var p := _on_map(c)
		v.rect(p.x - 1.5, p.y - 1.5, 3, 3, TRACE)
	var capital := _on_map(CITIES[0])
	v.line(capital + Vector2(-4, -4), capital + Vector2(4, -4), TRACE, 1.5)
	v.line(capital + Vector2(-4, 4), capital + Vector2(4, 4), TRACE, 1.5)
	# A scan line sweeping slowly down the screen.
	var sweep := s.position.y + 14 + fmod(t * 7.0, s.size.y - 16)
	v.line(Vector2(s.position.x + 2, sweep), Vector2(s.end.x - 2, sweep), GRID.lightened(0.2), 1.5)
	_markers(v, t, markers)


static func _markers(v: DeskView, t: float, markers: Array) -> void:
	var used: Array[int] = []
	for m in markers:
		var seed := int(m.get("seed", 0))
		var site := seed % SITES.size()
		while used.has(site) and used.size() < SITES.size():
			site = (site + 1) % SITES.size()   # two situations never share a marker
		used.append(site)
		var at := _on_map(SITES[site])
		var urgent := bool(m.get("urgent", false))
		var tone := DeskView.ALARM if urgent else DeskView.LAMP
		var pulse := fmod(t * 0.5 + (seed % 97) / 97.0, 1.0)
		var r := 5.0 + pulse * 10.0
		var ring := tone.darkened(0.25 + 0.6 * pulse)
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.line(at + c * r, at + c * r - Vector2(c.x * 3, 0), ring, 1.5)
			v.line(at + c * r, at + c * r - Vector2(0, c.y * 3), ring, 1.5)
		v.rect(at.x - 4.5, at.y - 4.5, 9, 9, SHADOW)
		v.rect(at.x - 3.5, at.y - 3.5, 7, 7, tone)
		# A callout: leader line to a small block of data rows.
		var side := 1.0 if at.x < SCREEN.end.x - 70 else -1.0
		var tag := at + Vector2(side * 14, -10)
		v.line(at + Vector2(side * 3, -3), tag, tone.darkened(0.3), 1.5)
		var tx := tag.x if side > 0 else tag.x - 26
		v.rect(tx, tag.y - 4, 26, 2, tone.darkened(0.1))
		v.rect(tx, tag.y, 18 + (seed % 7), 1.5, TRACE.darkened(0.3))


static func _on_map(p: Vector2) -> Vector2:
	var area := Rect2(SCREEN.position + Vector2(56, 22), Vector2(SCREEN.size.x - 112, SCREEN.size.y - 32))
	return area.position + p * area.size


static func _dashed(v: DeskView, a: Vector2, b: Vector2, c: Color, dashes: int) -> void:
	for k in dashes:
		v.line(a.lerp(b, k / float(dashes)), a.lerp(b, (k + 0.5) / float(dashes)), c, 1.5)


static func _alarm(v: DeskView, t: float, urgent: bool) -> void:
	# The alarm lamp's housing over the screen; lit about once a second.
	var c := Vector2(320, 40)
	v.rect(c.x - 7, c.y - 3, 14, 7, CONSOLE)
	v.rect(c.x - 4, c.y - 1, 8, 4, DeskView.ALARM if urgent and fmod(t, 1.0) < 0.5 else UNLIT)


# --- boards and the clock ----------------------------------------------------

static func _board(v: DeskView, t: float, b: Rect2, which: int) -> void:
	v.rect(b.position.x - 3, b.position.y - 3, b.size.x + 6, b.size.y + 6, CONSOLE.darkened(0.3))
	v.rect(b.position.x, b.position.y, b.size.x, b.size.y, SHADOW)
	var x0 := b.position.x + 6
	var w := b.size.x - 12
	# 1. Meters: horizontal bars easing toward slowly drifting values.
	for k in 6:
		var y := b.position.y + 8 + k * 7.0
		var level := 0.5 + 0.35 * sin(t * 0.12 + k * 1.7 + which * 2.3)
		v.rect(x0, y, 4, 3, TRACE.darkened(0.4))
		v.rect(x0 + 8, y, (w - 8) * level, 3, DeskView.PAPER.darkened(0.35) if k % 3 else DeskView.LAMP.darkened(0.2))
	# 2. A grid of status lamps, a few changing.
	var gy := b.position.y + 56
	v.line(Vector2(x0, gy - 4), Vector2(x0 + w, gy - 4), DeskView.METAL.darkened(0.35), 1.5)
	for k in 24:
		var cx := x0 + (k % 8) * (w / 8.0)
		var cy := gy + floorf(k / 8.0) * 8
		var lit := sin(t * 0.2 + k * 1.31 + which * 4.1) > 0.25
		v.rect(cx, cy, 8, 4, DeskView.LAMP.darkened(0.25) if lit else UNLIT)
	# 3. A trace that scrolls slowly left.
	var ty := b.position.y + 108.0
	v.line(Vector2(x0, ty - 16), Vector2(x0 + w, ty - 16), DeskView.METAL.darkened(0.35), 1.5)
	v.line(Vector2(x0, ty + 10), Vector2(x0 + w, ty + 10), GRID, 1.5)
	var prev := Vector2.ZERO
	for k in 25:
		var u := k / 24.0
		var phase := u * 9.0 + t * 0.6 + which * 3.0
		var p := Vector2(x0 + u * w, ty - sin(phase) * 5.0 - sin(phase * 2.7) * 3.0)
		if k > 0:
			v.line(prev, p, TRACE.darkened(0.15), 1.5)
		prev = p
	# 4. Teleprinter rows, the newest line growing.
	for k in 3:
		var y := b.position.y + 126 + k * 8.0
		var span := w * (0.45 + 0.4 * absf(sin(k * 2.1 + which)))
		if k == 2:
			span = w * fmod(t * 0.08 + which * 0.4, 1.0)
		v.rect(x0, y, span, 2, DeskView.PAPER.darkened(0.45))


static func _clock(v: DeskView, t: float) -> void:
	var c := CLOCK
	v.disc(c, 15, DeskView.METAL.darkened(0.2))
	v.disc(c, 13, DeskView.PAPER.darkened(0.15))
	for k in 12:
		var a := TAU * k / 12.0
		var dir := Vector2(cos(a), sin(a))
		v.line(c + dir * 9.5, c + dir * 12.0, SHADOW, 1.5)
	v.clock_hands(c, 9.5, SHADOW)
	# A date counter on the right, its last digit ticking.
	for k in 6:
		var on := k < 5 or int(t * 0.5) % 2 == 0
		v.rect(546 + k * 9, 42, 6, 9, DeskView.LAMP.darkened(0.2) if on else UNLIT)


# --- people and consoles ------------------------------------------------------

static func _command(v: DeskView, t: float) -> void:
	# The Prime Minister before the screen, pointing at it, aides at hand.
	var lean := 0.8 * sin(t * 0.3)
	v.figure(176 + lean, 252, Color(0.70, 0.68, 0.62), "point", t, 40.0, DeskView.SKIN)
	v.figure(146, 252, Color(0.26, 0.28, 0.36), "stand", t, 37.0, DeskView.SKIN)
	v.figure(124, 254, Color(0.36, 0.34, 0.32), "stand", t, 36.0, DeskView.SKIN)
	var walk := 0.5 - 0.5 * cos(t * 0.2)
	v.figure(430 + walk * 34.0, 252, DeskView.FIGURE.darkened(0.1), "walk", t * 0.6, 36.0)
	v.rect(434 + walk * 34.0 + 6, 228, 6, 8, DeskView.PAPER.darkened(0.1))   # a folder


## Half the width of the central aisle at height `y`, widening toward us.
static func _aisle(y: float) -> float:
	return 14.0 + (y - FLOOR) * 0.28


static func _console_row(v: DeskView, t: float, r: int) -> void:
	var y: float = ROWS[r][0]
	var s: float = ROWS[r][1]
	var gap := _aisle(y)
	var pitch := 46.0 * s
	for side in [-1.0, 1.0]:
		var inner: float = 320.0 + side * gap
		var outer: float = v.left - 10 if side < 0 else v.right + 10
		var x0: float = minf(inner, outer)
		var x1: float = maxf(inner, outer)
		# The long desk: a dark sloped face under a lit top edge.
		v.rect(x0, y - 4 * s, x1 - x0, 12 * s, CONSOLE.darkened(0.45))
		v.rect(x0, y - 4 * s, x1 - x0, 2.5 * s, DeskView.METAL.lightened(0.05))
		v.rect(x0, y + 8 * s, x1 - x0, 3 * s, SHADOW)
		# The monitors' cold light along the row.
		v.light(Vector2((maxf(x0, v.left) + minf(x1, v.right)) * 0.5, y - 12 * s), Vector2((x1 - x0) * 0.62, 46 * s), 0.75, Color(0.72, 0.90, 1.0))
		# Monitors, then the officers in front of them, stepping out from the aisle.
		var k := 0
		var x: float = inner + side * pitch * 0.55
		while (side < 0 and x > v.left - 20) or (side > 0 and x < v.right + 20):
			_station(v, t, x, y, s, r * 31 + k * (1 if side > 0 else 7))
			x += side * pitch
			k += 1


## One duty station: a monitor glowing on the desk and its officer, seen from
## behind, silhouetted against the screen.
static func _station(v: DeskView, t: float, x: float, y: float, s: float, id: int) -> void:
	var mw := 22.0 * s
	var mh := 16.0 * s
	var top := y - 4 * s - mh
	v.rect(x - mw * 0.5, top, mw, mh, CONSOLE.lightened(0.05))
	v.rect(x - mw * 0.5 + 2, top + 2, mw - 4, mh - 5, SCREEN_GLOW)
	var flick := sin(t * 0.35 + id * 1.9) > -0.7
	for k in 3:
		var span := (mw - 8) * (0.35 + 0.55 * absf(sin(id * 0.7 + k * 1.3)))
		v.rect(x - mw * 0.5 + 4, top + 4 + k * 3.0 * s, span, 1.5, TRACE.darkened(0.1) if flick or k > 0 else GRID)
	v.rect(x + mw * 0.5 - 5, y - 7 * s, 2, 2, DeskView.LAMP if (id % 3) else DeskView.ALARM)
	# A mug or a stack of signals by the screen.
	if id % 4 == 1:
		v.rect(x - mw * 0.5 - 6 * s, y - 9 * s, 4 * s, 5 * s, DeskView.PAPER.darkened(0.2))
	elif id % 4 == 3:
		v.rect(x + mw * 0.5 + 2 * s, y - 6 * s, 8 * s, 2 * s, DeskView.PAPER)
	var shift := 1.0 if sin(t * 0.5 + id * 2.3) > 0.95 else 0.0
	var h := 34.0 * s
	var coat: Color = UNIFORMS[id % UNIFORMS.size()]
	v.figure(x - 2.0 * h / 18.0, y + 9.5 * s - shift, coat, "sit_back", t, h)


static func _foreground(v: DeskView, t: float) -> void:
	# Nearest us: a cable run along the floor, the duty desk's corner with a
	# telephone, a stack of papers and a lamp, and a runner crossing.
	v.rect(v.left, 404, v.right - v.left, 16, SHADOW)
	v.line(Vector2(v.left, 404), Vector2(v.right, 404), DeskView.METAL.darkened(0.2), 2.0)
	for x in range(int(v.left), int(v.right), 20):
		v.rect(x, 406, 10, 3, UNLIT)
	v.rect(v.right - 120, 396, 130, 24, CONSOLE.darkened(0.2))
	v.rect(v.right - 120, 396, 130, 2.5, DeskView.METAL.lightened(0.1))
	v.rect(v.right - 104, 388, 14, 8, DeskView.METAL.darkened(0.3))           # telephone
	v.rect(v.right - 106, 386, 18, 3, DeskView.METAL.darkened(0.1))
	for k in 4:
		v.rect(v.right - 80, 392 - k * 2.0, 18, 1.5, DeskView.PAPER.darkened(k * 0.05))
	var breathe := 0.86 + 0.14 * sin(t * 0.45)
	v.line(Vector2(v.right - 40, 396), Vector2(v.right - 34, 380), DeskView.METAL, 1.5)
	v.rect(v.right - 40, 378, 10, 4, DeskView.LAMP * Color(breathe, breathe, breathe))
	var cross := 0.5 - 0.5 * cos(t * 0.16)
	v.figure(300 + cross * 30.0, 404, DeskView.FIGURE.darkened(0.3), "walk", t * 0.5, 44.0)


## Below the core picture on a tall frame: the floor runs on toward us past
## the cable run, and the duty desk's corner comes down to it.
static func _near_floor(v: DeskView) -> void:
	if v.bottom <= 420.0:
		return
	var h := v.bottom - 420.0
	v.rect(v.left, 420, v.right - v.left, h, CARPET.darkened(0.2))
	var y := 428.0
	var step := 22.0
	while y < v.bottom:
		v.line(Vector2(v.left, y), Vector2(v.right, y), DeskView.STONE.darkened(0.55), 1.5)
		y += step
		step *= 1.32
	for k in range(-14, 15):
		var at_420 := Vector2(320 + k * 64.0, 420)
		var far := VANISH.lerp(at_420, (v.bottom - VANISH.y) / (420.0 - VANISH.y))
		v.line(at_420, far, DeskView.STONE.darkened(0.55), 1.5)
	v.rect(v.right - 120, 420, 130, h, CONSOLE.darkened(0.35))
	v.rect(v.right - 112, 426, 44, minf(h - 10.0, 26.0), CONSOLE.darkened(0.15))
	v.rect(v.right - 96, 426 + minf(h - 10.0, 26.0) * 0.5 - 1.0, 12, 2, DeskView.METAL)
