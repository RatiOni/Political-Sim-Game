extends RefCounted
## The player's office, painted for `DeskView`: the night window over the
## capital, a bookcase the laws fill, framed front pages and brass plaques on
## the right-hand wall, and on the desk what else the player's decisions left
## behind. `layout` gives every object its place; the screen lays its hover
## spots on the same rects. Furniture that is always there is kept plain, so
## nothing in the empty room reads as an achievement.
##
## data: slots ([{object, rect}] from `layout`), glint (ids new on this visit).

## Where each kind stands, in the room's 640 x 420 space.
const SHELVES := Rect2(30, 58, 162, 235)
const BOOK := Vector2(11, 47)
const FRONTS := Rect2(428, 28, 192, 152)
const PLAQUES := Rect2(524, 218, 112, 78)
const FLAGS := Rect2(394, 266, 120, 38)
const LAMP_AT := Rect2(256, 268, 20, 36)
const FILE_AT := Rect2(310, 292, 44, 16)
const MAP_AT := Rect2(262, 194, 116, 56)

const NIGHT := Color(0.07, 0.09, 0.17)
const HAZE := Color(0.12, 0.15, 0.26)
const CURTAIN := Color(0.30, 0.10, 0.12)
const BRASS := Color(0.72, 0.56, 0.24)
const GILT := Color(0.86, 0.70, 0.32)
const SHADE := Color(0.22, 0.36, 0.26)
const LAND := Color(0.52, 0.52, 0.36)
const LOST := Color(0.56, 0.40, 0.30)
## The country as the map draws it: Vetrenka in the west, the rest, and the line
## between them, in one set of units (MAP_FROM is their top left corner).
const MAP_FROM := Vector2(315, 207)
const MAP_SIZE := Vector2(983, 661)
const VETRENKA: Array[Vector2] = [
	Vector2(512, 207), Vector2(570, 216), Vector2(586, 232), Vector2(547, 265), Vector2(556, 290), Vector2(560, 340), Vector2(562, 440),
	Vector2(535, 512), Vector2(430, 525), Vector2(427, 490), Vector2(445, 445), Vector2(430, 405), Vector2(380, 385), Vector2(315, 328),
	Vector2(360, 303), Vector2(415, 290), Vector2(487, 236),
]
const MAINLAND: Array[Vector2] = [
	Vector2(597, 270), Vector2(622, 308), Vector2(690, 300), Vector2(735, 340), Vector2(800, 355), Vector2(833, 335), Vector2(880, 358),
	Vector2(940, 365), Vector2(1015, 347), Vector2(1140, 350), Vector2(1148, 380), Vector2(1205, 347), Vector2(1242, 362), Vector2(1297, 420),
	Vector2(1285, 470), Vector2(1240, 482), Vector2(1257, 545), Vector2(1235, 560), Vector2(1230, 590), Vector2(1190, 630), Vector2(1160, 640),
	Vector2(1165, 715), Vector2(1080, 755), Vector2(1010, 785), Vector2(950, 835), Vector2(895, 822), Vector2(882, 867), Vector2(850, 867),
	Vector2(840, 830), Vector2(790, 835), Vector2(700, 825), Vector2(650, 795), Vector2(572, 790), Vector2(560, 830), Vector2(530, 838),
	Vector2(485, 765), Vector2(428, 735), Vector2(450, 625), Vector2(430, 525), Vector2(535, 512), Vector2(562, 440), Vector2(560, 340),
	Vector2(556, 290),
]
const SEAM: Array[Vector2] = [
	Vector2(556, 290), Vector2(560, 340), Vector2(562, 440), Vector2(535, 512), Vector2(430, 525),
]
const LEATHER := [Color(0.40, 0.13, 0.12), Color(0.14, 0.27, 0.21), Color(0.15, 0.20, 0.36),
	Color(0.46, 0.33, 0.13), Color(0.30, 0.20, 0.14)]
## The glint on a new object: from when, how long, and the stagger between.
const GLINT_FROM := 0.35
const GLINT_FOR := 1.1
const GLINT_STEP := 0.08

static var _picture: Texture2D


## [{"object", "rect"}] for every object. Shelf and wall grids shrink their
## cells rather than run out of room.
static func layout(objects: Array) -> Array:
	var kinds := {}
	for o in objects:
		(kinds.get_or_add(o["kind"], []) as Array).append(o)
	var out: Array = []
	_grid(out, kinds.get("book", []), SHELVES, BOOK)
	_grid(out, kinds.get("front", []), FRONTS, Vector2(64, 76))
	_grid(out, kinds.get("plaque", []), PLAQUES, Vector2(28, 26))
	# One row, whatever their number: a second would hang in the air over the desk.
	var flags: Array = kinds.get("flag", [])
	var flag := Vector2(24, 38) * minf(1.0, FLAGS.size.x / (24.0 * maxi(1, flags.size())))
	for i in flags.size():
		out.append({"object": flags[i], "rect": Rect2(FLAGS.position.x + i * flag.x, FLAGS.end.y - flag.y, flag.x, flag.y)})
	for single in [["lamp", LAMP_AT], ["vasca", FILE_AT], ["vetrenka", MAP_AT]]:
		for o in kinds.get(single[0], []):
			out.append({"object": o, "rect": single[1]})
	return out


static func _grid(out: Array, items: Array, area: Rect2, cell: Vector2) -> void:
	if items.is_empty():
		return
	var c := cell
	while floori(area.size.x / c.x) * floori(area.size.y / c.y) < items.size():
		c *= 0.92
	var columns := floori(area.size.x / c.x)
	for i in items.size():
		var at := Vector2(i % columns, floori(float(i) / columns))
		out.append({"object": items[i], "rect": Rect2(area.position + at * c, c)})


static func paint(v: DeskView, t: float, d: Dictionary) -> void:
	var slots: Array = d.get("slots", [])
	var row := BOOK.y
	for slot in slots:
		if slot["object"]["kind"] == "book":
			row = (slot["rect"] as Rect2).size.y
			break
	_walls(v)
	_window(v, t)
	_floor(v)
	_bookcase(v, row)
	_desk(v, t)
	for slot in slots:
		var o: Dictionary = slot["object"]
		var r: Rect2 = slot["rect"]
		match String(o["kind"]):
			"book": _book(v, r, o)
			"front": _front_page(v, r, o)
			"plaque": _plaque(v, r)
			"flag": _flag(v, r, o)
			"lamp": _miners_lamp(v, r, t)
			"vasca": _case_file(v, r, o)
			"vetrenka": _line_map(v, r, o)
	_glint(v, t, slots, d.get("glint", {}))
	# It is always evening here: the reading lamp on the desk, a picture light over the
	# front pages and the brass, one on the bookcase.
	v.dusk(0.62, true)
	v.light(Vector2(232, 290), Vector2(190, 130), 1.0)
	v.light(FLAGS.get_center(), Vector2(130, 60), 0.6)
	v.light(Vector2(524, 100), Vector2(190, 150), 0.9)
	v.light(PLAQUES.get_center(), Vector2(110, 70), 0.5)
	v.light(Vector2(111, 130), Vector2(150, 190), 0.7)
	v.light(MAP_AT.get_center(), Vector2(110, 60), 0.5)


static func _box(v: DeskView, r: Rect2, c: Color) -> void:
	v.rect(r.position.x, r.position.y, r.size.x, r.size.y, c)


static func _picture_into(v: DeskView, texture: Texture2D, r: Rect2) -> void:
	v.draw_texture_rect(texture, Rect2(v.at(r.position), v.at(r.end) - v.at(r.position)), false)


# --- the room -----------------------------------------------------------

static func _walls(v: DeskView) -> void:
	var w := v.right - v.left
	v.rect(v.left, v.top, w, v.bottom - v.top, DeskView.WALL)
	v.rect(v.left, v.top, w, 12.0 - v.top, DeskView.INK.lerp(DeskView.WALL, 0.45))
	v.rect(v.left, 12, w, 3, DeskView.STONE.darkened(0.2))        # cornice
	var x := floorf(v.left / 22.0) * 22.0
	while x < v.right:
		v.rect(x, 16, 2, 192, DeskView.WALL.lightened(0.05))      # paper stripes
		x += 22.0
	v.rect(v.left, 210, w, 90, DeskView.WOOD.darkened(0.3))       # wainscot
	v.rect(v.left, 208, w, 4, DeskView.WOOD.lightened(0.15))      # chair rail
	x = floorf(v.left / 56.0) * 56.0
	while x < v.right:
		v.rect(x + 8, 222, 40, 68, DeskView.WOOD.darkened(0.18))
		v.rect(x + 8, 222, 40, 2, DeskView.WOOD.darkened(0.55))
		v.rect(x + 8, 222, 2, 68, DeskView.WOOD.darkened(0.55))
		x += 56.0


## A tall window over the capital at night, the assembly's dome among the roofs.
static func _window(v: DeskView, t: float) -> void:
	var frame := DeskView.WOOD.darkened(0.1)
	v.rect(242, 28, 156, 150, frame)
	v.rect(248, 34, 144, 142, NIGHT)
	v.rect(248, 108, 144, 30, NIGHT.lerp(HAZE, 0.5))
	v.rect(248, 138, 144, 38, HAZE)
	for k in 14:
		var p := Vector2(252.0 + fposmod(k * 53.0, 136.0), 38.0 + fposmod(k * 29.0, 58.0))
		var twinkle := 0.75 + 0.25 * sin(t * 0.8 + k)
		v.rect(p.x, p.y, 2, 2, Color(0.55, 0.58, 0.66) * Color(twinkle, twinkle, twinkle))
	v.disc(Vector2(364, 60), 10, Color(0.84, 0.87, 0.90))          # a crescent moon
	v.disc(Vector2(369, 56), 9, NIGHT)
	var roof := DeskView.INK.lerp(NIGHT, 0.4)
	var blocks: Array = [Rect2(248, 128, 24, 48), Rect2(272, 116, 14, 60), Rect2(286, 134, 22, 42),
		Rect2(308, 140, 32, 36), Rect2(340, 124, 16, 52), Rect2(356, 138, 18, 38), Rect2(374, 118, 18, 58)]
	for b: Rect2 in blocks:
		_box(v, b, roof)
	v.disc(Vector2(324, 140), 12, roof)
	v.rect(323, 116, 2, 14, roof)
	var n := 0
	for b: Rect2 in blocks:
		var wx := b.position.x + 4.0
		while wx < b.end.x - 4.0:
			var wy := b.position.y + 6.0
			while wy < b.end.y - 4.0:
				n += 1
				if (n * 7) % 5 < 2:
					v.rect(wx, wy, 3, 3, DeskView.LAMP.darkened(0.25))
				wy += 8.0
			wx += 7.0
	v.accent(248, 34, 144, 142)
	v.rect(318, 34, 4, 142, frame)                                  # mullions
	v.rect(248, 86, 144, 4, frame)
	v.rect(236, 176, 168, 7, DeskView.WOOD.lightened(0.18))         # sill
	for x: float in [224.0, 396.0]:
		v.rect(x, 22, 20, 164, CURTAIN)
		v.rect(x + 5, 22, 3, 164, CURTAIN.darkened(0.3))
		v.rect(x + 13, 22, 3, 164, CURTAIN.lightened(0.12))
		v.rect(x - 1, 120, 22, 4, GILT.darkened(0.25))              # tie-back
	v.rect(220, 18, 200, 4, BRASS.darkened(0.2))                    # rod


static func _floor(v: DeskView) -> void:
	var w := v.right - v.left
	v.rect(v.left, 300, w, v.bottom - 300.0, DeskView.WOOD.darkened(0.42))
	var y := 300.0
	var depth := 10.0
	var row := 0
	while y < v.bottom:
		v.rect(v.left, y, w, 2, DeskView.WOOD.darkened(0.68))
		var x := floorf(v.left / 64.0) * 64.0 + (row % 2) * 32.0
		while x < v.right:
			v.rect(x, y, 2, depth, DeskView.WOOD.darkened(0.6))
			x += 64.0
		y += depth
		depth *= 1.25
		row += 1
	v.poly(PackedVector2Array([Vector2(196, 334), Vector2(520, 334), Vector2(556, 410), Vector2(160, 410)]), CURTAIN.darkened(0.3))
	v.poly(PackedVector2Array([Vector2(208, 340), Vector2(508, 340), Vector2(538, 404), Vector2(178, 404)]), CURTAIN.darkened(0.05))


static func _bookcase(v: DeskView, row: float) -> void:
	v.rect(18, 38, 186, 8, DeskView.WOOD.lightened(0.16))           # crown
	v.rect(22, 46, 178, 258, DeskView.WOOD.darkened(0.1))
	v.rect(28, 52, 166, 244, DeskView.WOOD.darkened(0.66))          # the dark back
	var y := SHELVES.position.y + row
	while y <= SHELVES.end.y + 0.5:
		v.rect(28, y, 166, 5, DeskView.WOOD.darkened(0.05))
		v.rect(28, y, 166, 2, DeskView.WOOD.lightened(0.28))
		y += row
	# On top: a globe and a plain vase.
	v.rect(50, 34, 20, 4, BRASS.darkened(0.3))
	v.disc(Vector2(60, 24), 10, DeskView.METAL.darkened(0.25))
	v.disc(Vector2(57, 21), 4, LAND.darkened(0.2))
	v.disc(Vector2(64, 28), 3, LAND.darkened(0.2))
	v.poly(PackedVector2Array([Vector2(154, 38), Vector2(170, 38), Vector2(166, 24), Vector2(168, 18), Vector2(156, 18), Vector2(158, 24)]), DeskView.STONE.lightened(0.05))


## The desk, its chair, the green lamp and the telephone: the plain things.
static func _desk(v: DeskView, t: float) -> void:
	var wood := DeskView.WOOD
	v.rect(298, 256, 48, 52, DeskView.CHAIR)                        # chair behind
	v.rect(304, 262, 36, 38, CURTAIN.darkened(0.2))
	v.rect(200, 304, 316, 12, wood.lightened(0.2))                  # top
	v.rect(200, 304, 316, 2, wood.lightened(0.45))
	v.rect(208, 316, 300, 66, wood)
	v.rect(208, 316, 300, 3, wood.darkened(0.45))
	for x: float in [216.0, 314.0, 412.0]:
		v.rect(x, 324, 88, 48, wood.darkened(0.2))
		v.rect(x, 324, 88, 2, wood.darkened(0.5))
		v.rect(x + 40, 344, 8, 4, BRASS)
	for x: float in [212.0, 492.0]:
		v.rect(x, 382, 12, 18, wood.darkened(0.45))
	var pulse := 0.92 + 0.08 * sin(t * 0.7)                         # reading lamp
	v.rect(214, 300, 24, 4, BRASS.darkened(0.2))
	v.rect(224, 270, 4, 30, BRASS)
	v.poly(PackedVector2Array([Vector2(204, 272), Vector2(248, 272), Vector2(240, 256), Vector2(212, 256)]), SHADE.lightened(0.15))
	v.rect(212, 256, 28, 2, SHADE.lightened(0.4))
	v.rect(206, 272, 40, 4, DeskView.LAMP * Color(pulse, pulse, pulse))
	v.rect(204, 304, 56, 3, DeskView.LAMP.darkened(0.45))           # its pool
	v.rect(282, 296, 22, 8, DeskView.INK)                           # telephone
	v.rect(280, 292, 26, 4, DeskView.INK.lightened(0.15))
	v.rect(360, 300, 30, 5, DeskView.STONE.darkened(0.3))           # blotter
	v.rect(364, 298, 22, 4, DeskView.PAPER.darkened(0.15))


# --- the objects --------------------------------------------------------

## A bound law: leather, gilt bands, its colour and height fixed by the law.
static func _book(v: DeskView, r: Rect2, o: Dictionary) -> void:
	var h := absi(String(o["id"]).hash())
	var tone: Color = LEATHER[h % LEATHER.size()]
	var height := r.size.y * (0.68 + 0.05 * ((h >> 3) % 5))
	var b := Rect2(r.position.x + 1.0, r.end.y - height, r.size.x - 2.0, height)
	_box(v, b, tone)
	v.rect(b.position.x, b.position.y, 2, b.size.y, tone.lightened(0.22))
	v.rect(b.position.x, b.position.y + b.size.y * 0.14, b.size.x, 2, GILT)
	v.rect(b.position.x, b.position.y + b.size.y * 0.78, b.size.x, 2, GILT)
	v.rect(b.position.x + b.size.x * 0.25, b.position.y + b.size.y * 0.34, b.size.x * 0.55, b.size.y * 0.16, GILT.darkened(0.3))


## A framed front page: gilt when the election kept or gave office.
static func _front_page(v: DeskView, r: Rect2, o: Dictionary) -> void:
	var u := r.size.x / 64.0
	var f := r.grow(-3.0 * u)
	var rim := BRASS if o.get("won", false) else DeskView.METAL.darkened(0.15)
	_box(v, f, rim)
	v.rect(f.position.x, f.position.y, f.size.x, 2.0 * u, rim.lightened(0.3))
	var p := f.grow(-3.0 * u)
	_box(v, p, DeskView.PAPER)
	v.rect(p.position.x + 3 * u, p.position.y + 3 * u, p.size.x - 6 * u, 5 * u, DeskView.INK)
	v.rect(p.position.x + 7 * u, p.position.y + 10 * u, p.size.x - 14 * u, 3 * u, DeskView.INK.lerp(DeskView.PAPER, 0.25))
	var picture := Rect2(p.position + Vector2(3, 15) * u, Vector2(p.size.x - 6 * u, (p.size.x - 6 * u) * 0.5))
	_picture_into(v, _election_picture(), picture)
	var y := picture.end.y + 4 * u
	while y < p.end.y - 3 * u:
		v.rect(p.position.x + 3 * u, y, p.size.x * 0.40, 2 * u, DeskView.INK.lerp(DeskView.PAPER, 0.55))
		v.rect(p.position.x + p.size.x * 0.52, y, p.size.x * 0.40, 2 * u, DeskView.INK.lerp(DeskView.PAPER, 0.55))
		y += 5 * u


## The front page's own election picture, baked once.
static func _election_picture() -> Texture2D:
	if _picture == null:
		var cut := FrontPageCut.new()
		cut.set_story("election")
		_picture = ImageTexture.create_from_image(cut.picture())
		cut.free()
	return _picture


static func _plaque(v: DeskView, r: Rect2) -> void:
	var u := r.size.x / 28.0
	var p := r.grow_individual(-2 * u, -4 * u, -2 * u, -4 * u)
	_box(v, p, BRASS)
	v.rect(p.position.x, p.position.y, p.size.x, 2 * u, BRASS.lightened(0.35))
	v.rect(p.position.x, p.end.y - 2 * u, p.size.x, 2 * u, BRASS.darkened(0.45))
	v.rect(p.position.x + 5 * u, p.position.y + 6 * u, p.size.x - 10 * u, 2 * u, BRASS.darkened(0.55))
	v.rect(p.position.x + 7 * u, p.position.y + 10 * u, p.size.x - 14 * u, 2 * u, BRASS.darkened(0.55))
	for x: float in [p.position.x + 2 * u, p.end.x - 4 * u]:
		v.rect(x, p.position.y + 8 * u, 2 * u, 2 * u, BRASS.lightened(0.45))


## A desk flag of the other party to the treaty; a defence pact's pole is capped.
static func _flag(v: DeskView, r: Rect2, o: Dictionary) -> void:
	var u := r.size.x / 24.0
	var x := r.position.x + 3.0 * u
	v.rect(x - 2 * u, r.end.y - 4 * u, 8 * u, 4 * u, DeskView.METAL)
	v.rect(x, r.position.y + 3 * u, 2 * u, r.size.y - 5 * u, DeskView.METAL.lightened(0.35))
	if o.get("treaty", "") == "defense":
		v.disc(Vector2(x + u, r.position.y + 3 * u), 2.5 * u, GILT)
	var cloth := Rect2(Vector2(x + 2 * u, r.position.y + 4 * u), Vector2(18, 13) * u)
	var flag := FlagView.texture(String(o.get("country", "")))
	if flag == null:
		_box(v, cloth, DeskView.STONE)
	else:
		_picture_into(v, flag, cloth)


## The Haldovo miner's safety lamp, still lit.
static func _miners_lamp(v: DeskView, r: Rect2, t: float) -> void:
	var cx := r.position.x + r.size.x * 0.5
	var y := r.end.y
	var flicker := 0.85 + 0.15 * sin(t * 7.0) * sin(t * 2.3)
	v.rect(cx - 9, y - 9, 18, 9, BRASS.darkened(0.2))
	v.rect(cx - 9, y - 9, 18, 2, BRASS.lightened(0.25))
	v.rect(cx - 6, y - 20, 12, 11, Color(0.22, 0.25, 0.28))
	v.disc(Vector2(cx, y - 14), 4, DeskView.LAMP.darkened(0.15) * Color(flicker, flicker, flicker))
	v.rect(cx - 1, y - 19, 2, 5, DeskView.LAMP)
	for side: float in [-8.0, 6.0]:
		v.rect(cx + side, y - 22, 2, 13, BRASS)
	v.rect(cx - 8, y - 22, 16, 2, BRASS)
	v.rect(cx - 5, y - 30, 10, 8, BRASS.darkened(0.35))
	for k in 3:
		v.rect(cx - 3 + k * 3.0, y - 30, 1, 8, BRASS.darkened(0.6))
	v.rect(cx - 7, y - 32, 14, 2, BRASS)
	v.line(Vector2(cx - 5, y - 32), Vector2(cx, y - 36), BRASS, 2.0)
	v.line(Vector2(cx, y - 36), Vector2(cx + 5, y - 32), BRASS, 2.0)
	v.accent(cx - 6, y - 20, 12, 11)
	v.light(Vector2(cx, y - 14), Vector2(70, 46), 0.6 * flicker)


## The Vasca case file: a photograph and a stamp, red while still open.
static func _case_file(v: DeskView, r: Rect2, o: Dictionary) -> void:
	var folder := Color(0.62, 0.50, 0.30)
	var p := r.position
	v.rect(p.x + 4, p.y, r.size.x - 10, 5, DeskView.PAPER)
	v.rect(p.x, p.y + 3, r.size.x, r.size.y - 3, folder)
	v.rect(p.x, p.y + 3, 16, 2, folder.lightened(0.2))
	v.rect(p.x + 5, p.y + 6, 9, 8, DeskView.PAPER.darkened(0.2))
	v.rect(p.x + 7, p.y + 8, 5, 6, DeskView.INK.lerp(folder, 0.3))
	var open: bool = o.get("status", "") == "unresolved"
	v.rect(p.x + 22, p.y + 7, 16, 5, DeskView.ALARM if open else DeskView.INK.lerp(folder, 0.35))


## The framed frontier map: how the Vetrenka line ended.
static func _line_map(v: DeskView, r: Rect2, o: Dictionary) -> void:
	_box(v, r, DeskView.WOOD.lightened(0.12))
	_box(v, r.grow(-3), BRASS.darkened(0.3))
	var p := r.grow(-5)
	_box(v, p, DeskView.PAPER)
	var scale := (p.size.y - 4.0) / MAP_SIZE.y
	var corner := p.get_center() - MAP_SIZE * scale * 0.5
	var at := func(tile: Vector2) -> Vector2: return corner + (tile - MAP_FROM) * scale
	var status := String(o.get("status", ""))
	v.poly(PackedVector2Array(MAINLAND.map(at)), LAND)
	v.poly(PackedVector2Array(VETRENKA.map(at)), LAND if status in ["settled", "retaken"] else LOST)
	var seam: Array = SEAM.map(at)
	match status:
		"settled":
			v.disc(at.call(Vector2(500, 400)), 4, GILT)
		"retaken":
			var pole: Vector2 = at.call(Vector2(470, 290))
			v.rect(pole.x, pole.y, 2, 12, DeskView.INK)
			v.rect(pole.x + 2, pole.y, 7, 5, DeskView.ALARM)
		"routed":
			for i in seam.size() - 1:
				v.line((seam[i] as Vector2) + Vector2(6, 0), (seam[i + 1] as Vector2) + Vector2(6, 0), DeskView.ALARM, 2.0)
		"partitioned":
			for i in seam.size() - 1:
				v.line(seam[i], seam[i + 1], DeskView.INK, 2.0)
		_:  # talks_failed, partitioned_contested
			var tone := DeskView.ALARM if status == "partitioned_contested" else DeskView.INK
			for i in seam.size() - 1:
				for k in 4:
					v.line((seam[i] as Vector2).lerp(seam[i + 1], k / 4.0), (seam[i] as Vector2).lerp(seam[i + 1], (k + 0.55) / 4.0), tone, 2.0)


## New objects catch the light once: a star crossing each, one after another.
static func _glint(v: DeskView, t: float, slots: Array, glint: Dictionary) -> void:
	if glint.is_empty():
		return
	var i := 0
	for slot in slots:
		if not glint.has(slot["object"]["id"]):
			continue
		var k := (t - GLINT_FROM - minf(i * GLINT_STEP, 1.0)) / GLINT_FOR
		i += 1
		if k < 0.0 or k > 1.0:
			continue
		var r: Rect2 = slot["rect"]
		var a := sin(k * PI)
		var p := r.position + r.size * Vector2(k, 1.0 - k)
		var reach := 3.0 + 5.0 * a
		var light := Color(1.0, 0.95, 0.75, a)
		v.rect(p.x - reach, p.y - 1.0, reach * 2.0, 2.0, light)
		v.rect(p.x - 1.0, p.y - reach, 2.0, reach * 2.0, light)
		v.rect(p.x - 2.0, p.y - 2.0, 4.0, 4.0, light)
