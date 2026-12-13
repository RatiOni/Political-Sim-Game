class_name MapLines
extends RefCounted

const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const BORDERS_PATH := "res://data/map/baked/borders.json"
## Trunk routes that hug the Kesla are drawn this many tiles off the water.
const BANK_TILES := 2.5
const RIVER_REACH := 6.0
## Rail signal lamps at night: one every this many quarter-tiles of line.
const RAIL_LAMP_PERIOD := 10.0


static func canvas_size(tile_px: int) -> Vector2i:
	return TileBaker.GRID * tile_px


static func _blank(tile_px: int) -> Image:
	var size := canvas_size(tile_px)
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


## Vetrenka endings after which the ceasefire line no longer exists: the
## state holds the region again, or a settlement replaced the front.
const FRONT_GONE := ["retaken", "settled"]


static func front_stands(vetrenka_status: String) -> bool:
	return not FRONT_GONE.has(vetrenka_status)


static func build(tiles: Dictionary, geo: MapGeometry, palette: PackedColorArray, tile_px: int = TileBaker.TILE, front: bool = true) -> Image:
	var img := _blank(tile_px)
	var foreign := func(r: int) -> bool: return r == MapBaker.FOREIGN_REGION
	_internal_borders(img, palette[MapPalette.ROCK_LIGHT] * Color(1, 1, 1, 0.65), tile_px)
	# The frontier follows the traced national outline, not the tile steps;
	# only its land stretches are drawn (the coast is the sea's own edge).
	var s := tile_px / 4.0
	var none := func(_p: Vector2) -> bool: return false
	for run in frontier(tiles, foreign):
		var line := _pxs(run, tile_px)
		_stroke(img, line, 1.2 * s, palette[MapPalette.GOLD_DARK], 0.0, 0.0, none)
		_stroke(img, line, 0.6 * s, palette[MapPalette.GOLD], 0.0, 0.0, none)
	if front:
		_ceasefire(img, geo.ceasefire, palette[MapPalette.CEASEFIRE], tile_px, palette[MapPalette.INK])
	return img


static var _national := PackedVector2Array()


## The traced national outline, normalised to the map (borders.json).
static func national() -> PackedVector2Array:
	if _national.is_empty():
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(BORDERS_PATH))
		if doc is Dictionary and not (doc.get("national", []) as Array).is_empty():
			for p in doc["national"][0]:
				_national.append(Vector2(float(p[0]), float(p[1])))
	return _national


## The land stretches of the national outline: runs of points within a tile
## and a half of foreign ground.
static func frontier(tiles: Dictionary, foreign: Callable) -> Array[PackedVector2Array]:
	var runs: Array[PackedVector2Array] = []
	var run := PackedVector2Array()
	var grid := Vector2(TileBaker.GRID)
	for p in national():
		var cell := Vector2i((p * grid).floor())
		var near := false
		for d in [Vector2i.ZERO] + AROUND:
			near = near or foreign.call(TileBaker.region_at_tile(tiles, cell + d))
		if near:
			run.append(p)
		elif run.size() > 1:
			runs.append(run)
			run = PackedVector2Array()
		else:
			run.clear()
	if run.size() > 1:
		runs.append(run)
	return runs


## Which ground counts as home, at `per_tile` samples per tile (L8, 255 at
## home): the tile flags, except that land near the frontier follows the
## traced national outline, so the dimmed foreign ground meets Ardenia along
## a curve instead of tile steps. Water keeps its tile's flag.
static func home_mask(tiles: Dictionary, per_tile: int = 4) -> Image:
	var grid := TileBaker.GRID
	var w := grid.x * per_tile
	var h := grid.y * per_tile
	var kinds: PackedByteArray = tiles["kinds"]
	var home := PackedByteArray()
	var land := PackedByteArray()
	home.resize(grid.x * grid.y)
	land.resize(grid.x * grid.y)
	for y in grid.y:
		for x in grid.x:
			var i := y * grid.x + x
			home[i] = 0 if TileBaker.region_at_tile(tiles, Vector2i(x, y)) == MapBaker.FOREIGN_REGION else 1
			land[i] = 0 if kinds[i] <= MapDetails.KIND_SHALLOWS or kinds[i] == MapDetails.KIND_RIVER else 1
	# Land cells within two tiles of land with the other flag follow the outline.
	var edge := PackedByteArray()
	edge.resize(grid.x * grid.y)
	for y in grid.y:
		for x in grid.x:
			var i := y * grid.x + x
			if land[i] == 0:
				continue
			for dy in range(maxi(y - 2, 0), mini(y + 3, grid.y)):
				for dx in range(maxi(x - 2, 0), mini(x + 3, grid.x)):
					var j := dy * grid.x + dx
					if land[j] == 1 and home[j] != home[i]:
						edge[i] = 1
	# Scanline crossings of the outline at each sample row's centre.
	var rows: Array = []
	for _r in h:
		rows.append([])
	var ring := national()
	var scale := Vector2(w, h)
	for k in ring.size():
		var a := ring[k] * scale
		var b := ring[(k + 1) % ring.size()] * scale
		if is_equal_approx(a.y, b.y):
			continue
		for py in range(maxi(ceili(minf(a.y, b.y) - 0.5), 0), mini(ceili(maxf(a.y, b.y) - 0.5), h)):
			rows[py].append(a.x + (py + 0.5 - a.y) * (b.x - a.x) / (b.y - a.y))
	var data := PackedByteArray()
	data.resize(w * h)
	for py in h:
		var xs: Array = rows[py]
		xs.sort()
		var span := 0
		for px in w:
			while span < xs.size() and xs[span] <= px + 0.5:
				span += 1
			var i := (py / per_tile) * grid.x + px / per_tile
			var at_home := (span % 2 == 1) if edge[i] == 1 else home[i] == 1
			data[py * w + px] = 255 if at_home else 0
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, data)


## A curve through every point (Catmull-Rom), so routes bend instead of
## kinking at each waypoint.
static func smooth(points: PackedVector2Array, steps: int = 8) -> PackedVector2Array:
	var n := points.size()
	if n < 3:
		return points
	var out := PackedVector2Array()
	for i in n - 1:
		# Centripetal timing (square root of each span) keeps uneven spans
		# from overshooting into loops.
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 2, n - 1)]
		var span := maxf(sqrt(points[i].distance_to(points[i + 1])), 0.0001)
		var lead := maxf(sqrt(before.distance_to(points[i])), 0.0001)
		var tail := maxf(sqrt(points[i + 1].distance_to(after)), 0.0001)
		for k in steps:
			out.append(points[i].cubic_interpolate_in_time(points[i + 1], before, after, float(k) / steps, span, -lead, span + tail))
	out.append(points[n - 1])
	return out


static var _internal_chains: Array = []


## Internal borders are the traced, smoothed chains from the bake, drawn as a
## soft dashed line: they flow the way the painting's borders do instead of
## stepping along tile edges.
static func _internal_borders(img: Image, colour: Color, tile_px: int) -> void:
	if _internal_chains.is_empty():
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(BORDERS_PATH))
		if doc is Dictionary:
			for chain in doc.get("internal", []):
				var line := PackedVector2Array()
				for p in chain:
					line.append(Vector2(float(p[0]), float(p[1])))
				_internal_chains.append(line)
	var s := tile_px / 4.0
	var none := func(_p: Vector2) -> bool: return false
	for line: PackedVector2Array in _internal_chains:
		_stroke(img, _pxs(line, tile_px), 0.5 * s, colour, 3.0 * s, 4.0 * s, none)


## Everything built across the land: rail, the Zovar pipeline, the road net,
## bridges where they cross the Kesla, harbours and the scatter of villages.
## Drawn as true polylines (a dark casing under a light core) so they read
## over the character grid at every zoom. `tiles` adds the coast-dependent
## detail (harbours, villages) when given.
static func routes(geo: MapGeometry, palette: PackedColorArray, tile_px: int = TileBaker.TILE, covered: Dictionary = {}, locked_rails: Dictionary = {}, tiles: Dictionary = {}) -> Image:
	var img := _blank(tile_px)
	var s := tile_px / 4.0
	var dusk := palette[MapPalette.GRASS] != MapPalette.DAY[MapPalette.GRASS]
	# Growth upgrades the trunk routes cell by cell (`covered`): an improved
	# road loses its dirt-brown edge for a dark kerb, a highway brightens, and
	# a barricade breaks the line. Cells are looked up on the route's own
	# geometry even where the drawing bows away from the river.
	var state := func(p: Vector2) -> String: return String(covered.get(Vector2i((p / tile_px).floor()), ""))
	var plain := func(p: Vector2) -> bool: return state.call(p) != ""
	var laid := func(p: Vector2) -> bool: return state.call(p) == "" or state.call(p) == "barricade"
	var barred := func(p: Vector2) -> bool: return state.call(p) == "barricade"
	var unpaved := func(p: Vector2) -> bool: return not state.call(p).begins_with("paved")
	var none := func(_p: Vector2) -> bool: return false
	var pale := palette[MapPalette.WALL]
	var ties := palette[MapPalette.SNOW_SHADE]
	if not tiles.is_empty():
		for v in MapDetails.villages(tiles, geo):
			var at := _px(v, tile_px)
			_dab(img, at, 1.4 * s, palette[MapPalette.INK], none)
			_dab(img, at, 0.8 * s, _tone(Color8(196, 170, 120), dusk), none)
	# The pipeline first: everything else crosses over it.
	var amber := _tone(Color8(236, 150, 48), dusk)
	for route in geo.routes:
		if route["kind"] == "pipeline":
			var line := _pxs(smooth(route["points"]), tile_px)
			_stroke(img, line, 1.2 * s, palette[MapPalette.INK], 0.0, 0.0, none)
			_stroke(img, line, 0.6 * s, amber, 4.0 * s, 6.0 * s, none)
			for p in route["points"]:
				_dab(img, _px(p, tile_px), 1.8 * s, palette[MapPalette.INK], none)
				_dab(img, _px(p, tile_px), 1.0 * s, amber, none)
	# Lower Kesla's levees: earth banks a little back from both shores of the
	# floodplain reach. Rail and roads are drawn after, so they cross them.
	var earth := _tone(Color8(150, 126, 84), dusk)
	for side in [-1.0, 1.0]:
		var bank := _pxs(levee(geo, side), tile_px)
		if bank.size() > 1:
			_stroke(img, bank, 0.9 * s, palette[MapPalette.INK], 0.0, 0.0, none)
			_stroke(img, bank, 0.45 * s, earth, 0.0, 0.0, none)
	var crossings: Array = []
	for i in geo.routes.size():
		var route: Dictionary = geo.routes[i]
		if route["kind"] != "rail" or locked_rails.has(i):
			continue
		var bowed := _off_river(smooth(route["points"]), geo, -1.0)
		var line := _pxs(bowed[0], tile_px)
		var base := _pxs(bowed[1], tile_px)
		_ticks(img, line, 1.8 * s, palette[MapPalette.RAIL], 4.0 * s, plain, base)
		_ticks(img, line, 1.8 * s, palette[MapPalette.INK], 4.0 * s, laid, base)
		_stroke(img, line, 1.2 * s, palette[MapPalette.RAIL], 0.0, 0.0, plain, base)
		_stroke(img, line, 1.2 * s, palette[MapPalette.INK], 0.0, 0.0, laid, base)
		_stroke(img, line, 0.5 * s, ties, 3.0 * s, 6.0 * s, barred, base)
		if dusk:
			# Lit rail (visual polish item 7): signal lamps along every open line.
			_lamps(img, line, RAIL_LAMP_PERIOD * s, 0.7 * s, palette[MapPalette.LIT], barred, base)
		for c in _crossings(line, geo, tile_px, 1.3 * s):
			_bridge(img, c[0], c[1], c[2], pale, palette[MapPalette.INK], s)
	# Bridges follow their road, so rail closures never touch road pixels.
	for road in MapDetails.ROADS:
		var line := _pxs(smooth(PackedVector2Array(road)), tile_px)
		_stroke(img, line, 1.0 * s, palette[MapPalette.INK], 0.0, 0.0, none)
		_stroke(img, line, 0.5 * s, _tone(Color8(176, 150, 104), dusk), 0.0, 0.0, none)
		crossings.append_array(_crossings(line, geo, tile_px, 1.0 * s))
	for route in geo.routes:
		if route["kind"] != "road":
			continue
		var bowed := _off_river(smooth(route["points"]), geo, 1.0)
		var line := _pxs(bowed[0], tile_px)
		var base := _pxs(bowed[1], tile_px)
		_stroke(img, line, 1.3 * s, palette[MapPalette.ROAD], 0.0, 0.0, plain, base)
		_stroke(img, line, 1.5 * s, palette[MapPalette.INK], 0.0, 0.0, laid, base)
		_stroke(img, line, 0.5 * s, _tone(Color8(214, 188, 132), dusk), 0.0, 0.0, barred, base)
		_stroke(img, line, 0.7 * s, _tone(Color8(240, 226, 190), dusk), 0.0, 0.0, unpaved, base)
		crossings.append_array(_crossings(line, geo, tile_px, 1.4 * s))
	for c in crossings:
		_bridge(img, c[0], c[1], c[2], pale, palette[MapPalette.INK], s)
	if not tiles.is_empty():
		for harbour in MapDetails.harbours(tiles, geo):
			_harbour(img, _px(harbour[0], tile_px), harbour[1], pale, palette[MapPalette.INK], s)
	for fort in MapDetails.FORTS:
		_fort(img, _px(fort, tile_px), pale, palette[MapPalette.INK], s)
	return img


static func _tone(c: Color, dusk: bool) -> Color:
	return Color(c.r * 0.55, c.g * 0.52, c.b * 0.72) if dusk else c


## Where Lower Kesla's levees run (u/v): the Kesla's floodplain reach between
## LEVEE_FROM and LEVEE_TO (v), set back LEVEE_OFFSET tiles on `side`.
const LEVEE_FROM := 0.60
const LEVEE_TO := 0.745
const LEVEE_OFFSET := 1.6


static func levee(geo: MapGeometry, side: float) -> PackedVector2Array:
	var reach := PackedVector2Array()
	for p in smooth(MapBaker.lower_kesla(geo)):
		if p.y >= LEVEE_FROM and p.y <= LEVEE_TO:
			reach.append(p)
	var out := PackedVector2Array()
	var step := Vector2(LEVEE_OFFSET, LEVEE_OFFSET) / Vector2(TileBaker.GRID)
	for i in reach.size():
		var along := (reach[mini(i + 1, reach.size() - 1)] - reach[maxi(i - 1, 0)]) * Vector2(TileBaker.GRID)
		if along.length() < 0.0001:
			continue
		var normal := Vector2(-along.y, along.x).normalized()
		out.append(reach[i] + normal * step * side)
	return out


static func _px(p: Vector2, tile_px: int) -> Vector2:
	return p * Vector2(TileBaker.GRID * tile_px)


static func _pxs(points: PackedVector2Array, tile_px: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(_px(p, tile_px))
	return out


## Trunk routes that run beside the Kesla are pushed onto one bank (`side`
## +1 or -1 of the river's flow), easing back in to the towns that sit on the
## water, so road, rail and river stay three separate lines. Returns
## [drawn points, the matching points on the route's own line].
static func _off_river(points: PackedVector2Array, geo: MapGeometry, side: float) -> Array:
	var grid := Vector2(TileBaker.GRID)
	var river := PackedVector2Array()
	for k in geo.kesla:
		river.append(k * grid)
	var towns: Array[Vector2] = []
	for city in geo.cities:
		towns.append(Vector2(city["point"]) * grid)
	var out := PackedVector2Array()
	var base := PackedVector2Array()
	var shared := 0
	for p in points:
		for k in geo.kesla:
			shared += 1 if k.distance_to(p) < 0.004 else 0
	if shared < 2:
		# Only the routes laid along the river itself move; the rest
		# simply cross it.
		return [points, points]
	for i in points.size() - 1:
		var a := points[i] * grid
		var b := points[i + 1] * grid
		var n := maxi(1, ceili(a.distance_to(b)))
		for k in n + (1 if i == points.size() - 2 else 0):
			var p := a.lerp(b, float(k) / n)
			base.append(p / grid)
			out.append(_bank(p, river, towns, side) / grid)
	return [out, base]


static func _bank(p: Vector2, river: PackedVector2Array, towns: Array[Vector2], side: float) -> Vector2:
	var best_d := INF
	var q := Vector2.ZERO
	var normal := Vector2.ZERO
	for j in river.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, river[j], river[j + 1])
		if c.distance_to(p) < best_d:
			best_d = c.distance_to(p)
			q = c
			normal = (river[j + 1] - river[j]).normalized().orthogonal() * side
	var depth := (p - q).dot(normal)
	if depth >= BANK_TILES or best_d > RIVER_REACH:
		return p
	var near := INF
	for t in towns:
		near = minf(near, t.distance_to(p))
	var ease := clampf((near - 1.0) / 4.0, 0.0, 1.0)
	var fade := 1.0 - smoothstep(BANK_TILES, RIVER_REACH, best_d)
	return p + normal * (BANK_TILES - depth) * ease * fade


## Bridges: every place a drawn route crosses the Kesla or a lesser river,
## away from the towns that sit on the water (their own markers cover the
## crossing there).
static func _crossings(line: PackedVector2Array, geo: MapGeometry, tile_px: int, half: float) -> Array:
	var out: Array = []
	var clear := 2.5 * tile_px
	var waters: Array = [geo.kesla]
	waters.append_array(MapDetails.RIVERS)
	for water in waters:
		var river := _pxs(PackedVector2Array(water), tile_px)
		for i in line.size() - 1:
			for j in river.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(line[i], line[i + 1], river[j], river[j + 1])
				if hit == null:
					continue
				var near_town := false
				for city in geo.cities:
					near_town = near_town or _px(city["point"], tile_px).distance_to(hit) < clear
				if not near_town:
					out.append([hit, (line[i + 1] - line[i]).normalized(), half])
	return out


static func _bridge(img: Image, at: Vector2, along: Vector2, half: float, deck: Color, ink: Color, s: float) -> void:
	var across := along.orthogonal()
	var reach := 3.5 * s
	var side := half + 1.0 * s
	# Two parapets with a dark edge outside each: a bridge reads as "=".
	for k in range(-int(reach * 2), int(reach * 2) + 1):
		var p := at + along * (k / 2.0)
		for edge in [-1.0, 1.0]:
			_put(img, p + across * edge * (side + 1.0), ink)
			_put(img, p + across * edge * side, deck)


static func _harbour(img: Image, shore: Vector2, sea: Vector2, deck: Color, ink: Color, s: float) -> void:
	var tip := shore + sea * 7.0 * s
	var head := sea.orthogonal()
	var pier := PackedVector2Array([shore, tip])
	var arm := PackedVector2Array([tip - head * 3.0 * s, tip + head * 3.0 * s])
	var mole := PackedVector2Array([shore + head * 5.0 * s, shore + head * 5.0 * s + sea * 4.0 * s - head * 1.5 * s])
	var none := func(_p: Vector2) -> bool: return false
	for line in [pier, arm, mole]:
		_stroke(img, line, 1.2 * s, ink, 0.0, 0.0, none)
	for line in [pier, arm, mole]:
		_stroke(img, line, 0.5 * s, deck, 0.0, 0.0, none)
	# The harbour light.
	_dab(img, tip + sea * 2.5 * s, 1.0 * s, Color8(255, 220, 96), none)


## An old fortress: a square keep with a corner tower on each angle.
static func _fort(img: Image, at: Vector2, wall: Color, ink: Color, s: float) -> void:
	var none := func(_p: Vector2) -> bool: return false
	var half := 2.2 * s
	var ring := PackedVector2Array([at + Vector2(-half, -half), at + Vector2(half, -half), at + Vector2(half, half), at + Vector2(-half, half), at + Vector2(-half, -half)])
	_stroke(img, ring, 1.0 * s, ink, 0.0, 0.0, none)
	_stroke(img, ring, 0.45 * s, wall, 0.0, 0.0, none)
	for corner in ring.slice(0, 4):
		_dab(img, corner, 1.3 * s, ink, none)
		_dab(img, corner, 0.8 * s, wall, none)


static func _put(img: Image, p: Vector2, colour: Color) -> void:
	var at := Vector2i(p.floor())
	if at.x >= 0 and at.y >= 0 and at.x < img.get_width() and at.y < img.get_height():
		img.set_pixelv(at, colour)


## A filled disk of radius `r` pixels around `p` (at least the pixel itself).
static func _dab(img: Image, p: Vector2, r: float, colour: Color, skip: Callable, probe: Variant = null) -> void:
	if skip.call(p if probe == null else probe):
		return
	if r < 0.75:
		_put(img, p, colour)
		return
	for y in range(floori(p.y - r), ceili(p.y + r) + 1):
		for x in range(floori(p.x - r), ceili(p.x + r) + 1):
			if Vector2(x + 0.5, y + 0.5).distance_squared_to(p) <= r * r:
				_put(img, Vector2(x, y), colour)


## A polyline of dabs; `period` > 0 dashes it with `on` pixels lit per period.
## `skip` is asked about the matching point on `base` when one is given.
static func _stroke(img: Image, line: PackedVector2Array, r: float, colour: Color, on: float, period: float, skip: Callable, base: PackedVector2Array = PackedVector2Array()) -> void:
	if base.is_empty():
		base = line
	# Coverage is gathered for the whole stroke first and laid down once, so
	# the soft edge stays soft where dabs overlap.
	var cover := {}
	var walked := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		var steps := maxi(1, ceili(length * 2.0))
		for k in steps + 1:
			var d := walked + length * k / steps
			if period > 0.0 and fmod(d, period) >= on:
				continue
			var t := float(k) / steps
			if not skip.call(base[i].lerp(base[i + 1], t)):
				_cover(cover, a.lerp(b, t), r)
		walked += length
	var w := img.get_width()
	var h := img.get_height()
	for at: Vector2i in cover:
		if at.x < 0 or at.y < 0 or at.x >= w or at.y >= h:
			continue
		var k: float = cover[at]
		img.set_pixelv(at, colour if k >= 0.99 else img.get_pixelv(at).blend(Color(colour, colour.a * k)))


## Pixel coverage of a disk of radius `r` around `p`, kept at its highest.
static func _cover(cover: Dictionary, p: Vector2, r: float) -> void:
	if r < 0.75:
		cover[Vector2i(p.floor())] = 1.0
		return
	for y in range(floori(p.y - r - 1.0), ceili(p.y + r + 1.0)):
		for x in range(floori(p.x - r - 1.0), ceili(p.x + r + 1.0)):
			var k := clampf(r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(p), 0.0, 1.0)
			if k > 0.0:
				var at := Vector2i(x, y)
				cover[at] = maxf(cover.get(at, 0.0), k)


## A lamp (a small lit disk) every `period` pixels along a line, half a period in.
static func _lamps(img: Image, line: PackedVector2Array, period: float, r: float, colour: Color, skip: Callable, base: PackedVector2Array) -> void:
	var walked := 0.0
	var next := period / 2.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		while next <= walked + length:
			var t := (next - walked) / maxf(length, 0.001)
			_dab(img, a.lerp(b, t), r, colour, skip, base[i].lerp(base[i + 1], t))
			next += period
		walked += length


## Short strokes across a line every `period` pixels (rail sleepers, wire).
static func _ticks(img: Image, line: PackedVector2Array, half: float, colour: Color, period: float, skip: Callable, base: PackedVector2Array = PackedVector2Array()) -> void:
	if base.is_empty():
		base = line
	var walked := 0.0
	var next := period / 2.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		var across := (b - a).normalized().orthogonal()
		while next <= walked + length:
			var t := (next - walked) / maxf(length, 0.001)
			var p := a.lerp(b, t)
			if not skip.call(base[i].lerp(base[i + 1], t)):
				for w in range(-int(half * 2), int(half * 2) + 1):
					_put(img, p + across * (w / 2.0), colour)
			next += period
		walked += length


## The ceasefire is a front, not a border: a dark band with red dashes and
## wire ticks, and a barrier wherever a road runs into it.
static func _ceasefire(img: Image, points: PackedVector2Array, colour: Color, tile_px: int, ink: Color) -> void:
	var s := tile_px / 4.0
	var line := _pxs(points, tile_px)
	var none := func(_p: Vector2) -> bool: return false
	_stroke(img, line, 1.8 * s, ink, 0.0, 0.0, none)
	_stroke(img, line, 0.9 * s, colour, 3.0 * s, 5.0 * s, none)
	_ticks(img, line, 1.6 * s, colour, 5.0 * s, none)
	for road in MapDetails.ROADS:
		var path := _pxs(PackedVector2Array(road), tile_px)
		for i in path.size() - 1:
			for j in line.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(path[i], path[i + 1], line[j], line[j + 1])
				if hit != null:
					_dab(img, hit, 2.8 * s, ink, none)
					_dab(img, hit, 1.8 * s, colour, none)
					_dab(img, hit, 0.7 * s, Color8(240, 236, 228), none)
