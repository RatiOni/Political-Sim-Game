class_name MapDetails
extends RefCounted

## Presentation-only detail layered over the baked map: the lesser towns, the
## secondary road net, harbours, the export's lesser rivers, marsh, and the
## terrain dressing (woodland density, field patchwork) that turns flat kind
## fields into countryside. Sites come from data/map/ardenia_world.json
## (tools/build_lorvaury.gd places them on the export's cells). Nothing here
## feeds the simulation or the baked tiles; it only changes what is drawn.

const KIND_SEA := 1
const KIND_SHALLOWS := 2
const KIND_GRASS := 4
const KIND_FARM := 5
const KIND_FALLOW := 6
const KIND_FOREST := 7
const KIND_HILLS := 8
const KIND_RIVER := 11
const LAND_KINDS: Array[int] = [3, 4, 5, 6, 7, 8]
## Lesser rivers drawn across the land: this export discharge or more.
const RIVER_DISCHARGE := 40.0

static var _geo := MapGeometry.load_world()
## Lesser towns. `coast` snaps the point onto the shore so a port really sits on the water.
static var TOWNS: Array[Dictionary] = _geo.towns
## Ports on the existing city list (by name).
const HARBOUR_CITIES: Array[String] = ["Tavri", "Selvara"]
## Secondary roads: the country's ordinary road net between the trunk routes.
static var ROADS: Array[PackedVector2Array] = _geo.byroads
## The export's lesser rivers in the frame (the Kesla is drawn on its own).
static var RIVERS: Array[PackedVector2Array] = _rivers()
## Water bodies [centre, radius in tiles]: the export has no lakes in this frame.
static var LAKES: Array = _shapes("lakes")
## Reed marsh, and protected woodland kept whole: [centre, radius in tiles].
static var MARSHES: Array = _shapes("marshes")
static var PARKS: Array = _shapes("parks")
## Old fortresses.
static var FORTS: Array[Vector2] = _points("forts")
## Union apartment belts and industrial estates: [centre, building variant, reach in tiles].
static var ESTATES: Array = _estates()


static func _rivers() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for r in _geo.rivers:
		if float(r["discharge"]) >= RIVER_DISCHARGE:
			out.append(r["points"])
	return out


static func _shapes(key: String) -> Array:
	var out: Array = []
	for row: Array in _geo.details.get(key, []):
		out.append([Vector2(float(row[0]), float(row[1])), Vector2(float(row[2]), float(row[3]))])
	return out


static func _points(key: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for row: Array in _geo.details.get(key, []):
		out.append(Vector2(float(row[0]), float(row[1])))
	return out


static func _estates() -> Array:
	var out: Array = []
	for row: Array in _geo.details.get("estates", []):
		var reach := Vector2i(int(row[3]), int(row[4])) if row.size() > 4 else Vector2i(3, 2)
		out.append([Vector2(float(row[0]), float(row[1])), int(row[2]), reach])
	return out


## Every estate plot, water or not: cell -> building variant.
static func estate_plots() -> Dictionary:
	var out := {}
	for estate in ESTATES:
		var centre := cell_of(estate[0])
		var reach: Vector2i = estate[2]
		for dy in range(-reach.y, reach.y + 1):
			for dx in range(-reach.x, reach.x + 1):
				if dx != 0 and (dx + dy) % 2 == 0:
					out[centre + Vector2i(dx, dy)] = int(estate[1])
	return out

const VILLAGE_SPACING := 5
const VILLAGE_CLEARANCE := 5.0
const VILLAGE_SHARE := 0.22


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i((p * Vector2(TileBaker.GRID)).floor())


static func kind_at(tiles: Dictionary, cell: Vector2i) -> int:
	if not TileBaker.in_grid(cell):
		return 0
	return (tiles["kinds"] as PackedByteArray)[cell.y * TileBaker.GRID.x + cell.x]


static func is_home(tiles: Dictionary, cell: Vector2i) -> bool:
	return TileBaker.region_at_tile(tiles, cell) < MapBaker.FOREIGN_REGION


static func is_water(kind: int) -> bool:
	return kind <= KIND_SHALLOWS or kind == KIND_RIVER


## The nearest home land cell touching the sea, as a map point at its centre.
static func coast_snap(tiles: Dictionary, p: Vector2) -> Vector2:
	var start := cell_of(p)
	var best := start
	var best_d := INF
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var c := start + Vector2i(dx, dy)
			if not is_home(tiles, c) or is_water(kind_at(tiles, c)):
				continue
			var shore := false
			for side in TileBaker.SIDES:
				shore = shore or (TileBaker.in_grid(c + side) and kind_at(tiles, c + side) <= KIND_SHALLOWS)
			var d := Vector2(dx, dy).length_squared()
			if shore and d < best_d:
				best_d = d
				best = c
	return (Vector2(best) + Vector2(0.46, 0.49)) / Vector2(TileBaker.GRID)


## Seaward direction from a shore point (unit vector, tile space).
static func seaward(tiles: Dictionary, p: Vector2) -> Vector2:
	var start := cell_of(p)
	var sum := Vector2.ZERO
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var c := start + Vector2i(dx, dy)
			if TileBaker.in_grid(c) and kind_at(tiles, c) <= KIND_SHALLOWS:
				sum += Vector2(dx, dy).normalized() if dx != 0 or dy != 0 else Vector2.ZERO
	return sum.normalized() if sum != Vector2.ZERO else Vector2.LEFT


static func towns(tiles: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for town in TOWNS:
		var point: Vector2 = town["point"]
		if town.get("coast", false):
			point = coast_snap(tiles, point)
		out.append({"name": String(town["name"]), "point": point, "harbour": bool(town.get("harbour", false))})
	return out


## Every harbour on the map: [shore point, seaward unit vector].
static func harbours(tiles: Dictionary, geo: MapGeometry) -> Array:
	var out: Array = []
	for city in geo.cities:
		if HARBOUR_CITIES.has(String(city["name"])):
			var shore := coast_snap(tiles, city["point"])
			out.append([shore, seaward(tiles, shore)])
	for town in towns(tiles):
		if town["harbour"]:
			out.append([town["point"], seaward(tiles, town["point"])])
	return out


## Small unnamed villages: a deterministic scatter over open home land,
## clear of the named places so they read as countryside texture.
static func villages(tiles: Dictionary, geo: MapGeometry) -> PackedVector2Array:
	var places: Array[Vector2] = []
	for city in geo.cities:
		places.append(Vector2(city["point"]) * Vector2(TileBaker.GRID))
	for town in TOWNS:
		places.append(Vector2(town["point"]) * Vector2(TileBaker.GRID))
	var streams := river_cells()
	var out := PackedVector2Array()
	for by in range(0, TileBaker.GRID.y, VILLAGE_SPACING):
		for bx in range(0, TileBaker.GRID.x, VILLAGE_SPACING):
			var block := Vector2i(bx, by)
			if float(TileBaker.cell_hash(block, 31)) / TileBaker.HASH_MASK > VILLAGE_SHARE:
				continue
			var h := TileBaker.cell_hash(block, 37)
			var cell := block + Vector2i(1 + h % (VILLAGE_SPACING - 2), 1 + (h / 7) % (VILLAGE_SPACING - 2))
			var kind := kind_at(tiles, cell)
			if not is_home(tiles, cell) or not (kind in [KIND_GRASS, KIND_FARM, KIND_FALLOW, KIND_HILLS]):
				continue
			var clear := true
			for p in places:
				clear = clear and p.distance_to(Vector2(cell)) > VILLAGE_CLEARANCE
			if clear and not _in_any(Vector2(cell), LAKES) and not _in_any(Vector2(cell), MARSHES) and not streams.has(cell):
				out.append((Vector2(cell) + Vector2(0.46, 0.49)) / Vector2(TileBaker.GRID))
	return out


## Every cell the lesser rivers run through.
static func river_cells() -> Dictionary:
	var out := {}
	for river in RIVERS:
		for cell in TileBaker.line_tiles(PackedVector2Array(river)):
			out[cell] = true
	return out


static func _in_ellipse(cell: Vector2, centre: Vector2, radius: Vector2) -> float:
	var c := centre * Vector2(TileBaker.GRID)
	var d := (cell + Vector2(0.46, 0.49) - c) / radius
	return d.length()


static func _in_any(cell: Vector2, shapes: Array) -> bool:
	for shape in shapes:
		if _in_ellipse(cell, shape[0], shape[1]) <= 1.0:
			return true
	return false


## Reed marsh: open pools among the reeds, so nothing is built there.
static func in_marsh(cell: Vector2i) -> bool:
	return _in_any(Vector2(cell), MARSHES)


## Dress the shader's data image (R kind, G variant) in place. `offset` is
## where grid cell (0, 0) sits in the image.
static func dress(image: Image, tiles: Dictionary, offset: Vector2i) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.075
	var grid := TileBaker.GRID
	var streams := river_cells()
	for y in grid.y:
		for x in grid.x:
			var cell := Vector2i(x, y)
			if not is_home(tiles, cell):
				continue
			var kind := kind_at(tiles, cell)
			var out := kind
			var variant := -1
			var h := float(TileBaker.cell_hash(cell, 53)) / TileBaker.HASH_MASK
			var region := TileBaker.region_at_tile(tiles, cell)
			if kind == KIND_FOREST:
				# Thin the fringes: woods get denser toward their hearts.
				if _neighbours(tiles, cell, KIND_FOREST) < 6 and h < 0.45:
					out = KIND_GRASS if h < 0.3 else KIND_HILLS
			elif kind == KIND_GRASS:
				var n := noise.get_noise_2d(x, y)
				if n > 0.18 or (n > 0.10 and h < 0.4):
					out = KIND_FOREST
			elif kind == KIND_FARM:
				# Field patchwork: staggered blocks of crop, green crop and fallow.
				var block := Vector2i(floori((x + (y / 2) % 2 * 2) / 3.0), y / 2)
				var pick := float(TileBaker.cell_hash(block, 61)) / TileBaker.HASH_MASK
				if pick < 0.14:
					out = KIND_FALLOW
				elif pick < 0.60:
					out = KIND_GRASS
				else:
					variant = 40 if pick < 0.62 else 230
			if kind in LAND_KINDS and _shape_depth(Vector2(cell), PARKS) <= 1.0 and kind != KIND_FARM:
				# Protected woods stay whole: no thinned fringe, no clearings.
				out = KIND_FOREST
			# Regional land use: open grain plain, dry eastern steppe, and
			# orchard rows south of the industrial corridor.
			if out != KIND_FOREST and kind in [KIND_GRASS, KIND_FARM, KIND_FALLOW, KIND_HILLS] and _shape_depth(Vector2(cell), PARKS) > 1.0:
				var plot := Vector2i(x / 4, y / 3)
				var land_use := float(TileBaker.cell_hash(plot, 71)) / TileBaker.HASH_MASK
				if region == 6: # Sela, stable authored region order
					out = KIND_FARM if land_use > 0.42 else KIND_GRASS
				elif region == 8: # Darev rain shadow
					out = KIND_FALLOW if land_use > 0.65 else KIND_HILLS
				elif region == 9: # Kostrel orchard plots and open pasture
					out = KIND_FARM if land_use > 0.58 else KIND_GRASS
					variant = 230
				elif region == 10: # Lower Kesla: floodplain meadow between field blocks
					out = KIND_FARM if land_use > 0.5 else KIND_GRASS
				elif region == 11: # Southern Mining Basin: worked-out scrub and spoil
					out = KIND_FALLOW if land_use > 0.45 else KIND_HILLS
			# Hedgerows and small copses break up agricultural basins without
			# replacing the broad regional land-use pattern with random speckle.
			if out in [KIND_GRASS, KIND_FARM] and noise.get_noise_2d(x, y) > 0.25:
				out = KIND_FOREST
			if streams.has(cell) and not is_water(kind):
				# A lesser river runs down from the heights, so it cuts
				# mountain and snow as well as the lowland it reaches.
				out = KIND_RIVER
			elif kind in LAND_KINDS:
				var lake := _shape_depth(Vector2(cell), LAKES)
				if lake <= 1.0:
					out = KIND_SEA if lake < 0.6 else KIND_SHALLOWS
				elif _shape_depth(Vector2(cell), MARSHES) <= 1.0:
					out = KIND_SHALLOWS if h < 0.42 else (KIND_GRASS if h < 0.8 else KIND_FALLOW)
			if out == kind and variant < 0:
				continue
			var c := image.get_pixelv(cell + offset)
			c.r8 = out
			if variant >= 0:
				c.g8 = variant
			image.set_pixelv(cell + offset, c)
	# Union apartment belts and industrial estates, kept clear of water.
	var plots := estate_plots()
	for at: Vector2i in plots:
		if not is_home(tiles, at) or is_water(kind_at(tiles, at)):
			continue
		var c := image.get_pixelv(at + offset)
		if is_water(c.r8):
			continue
		c.b8 = plots[at]
		image.set_pixelv(at + offset, c)


static func _shape_depth(cell: Vector2, shapes: Array) -> float:
	var best := INF
	for shape in shapes:
		best = minf(best, _in_ellipse(cell, shape[0], shape[1]))
	return best


static func _neighbours(tiles: Dictionary, cell: Vector2i, kind: int) -> int:
	var n := 0
	for d in MapLines.AROUND:
		n += 1 if kind_at(tiles, cell + d) == kind else 0
	return n
