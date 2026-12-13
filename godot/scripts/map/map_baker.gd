class_name MapBaker
extends RefCounted

const RESOLUTION := Vector2i(1344, 800)
const MAX_HEIGHT_M := 1800.0
const SEA_REGION := 255
const FOREIGN_REGION := 254
const SEED := 1993
const BORDER_SMOOTHING_PASSES := 4
const MIN_SHARED_BORDER_PIXELS := 8
const CHAIN_REACH_HALF_PIXELS := 3
const MIN_CHAIN_POINTS := 6
const BORDER_SAMPLE_STEP := 4
# Internal borders are resampled every three tiles (24 boundary pixels)
# before smoothing, so the curve follows the border's course, not its tile steps.
const INTERNAL_SAMPLE_STEP := 24
const NATIONAL_FRAGMENT_SHARE := 0.05


static func _noise(frequency: float, octaves: int, seed_offset: int, type := FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = SEED + seed_offset
	n.noise_type = type
	n.frequency = frequency
	n.fractal_octaves = octaves
	return n

# The domestic map is baked from the Lorvaury export's own cells
# (data/map/lorvaury/domestic.json, written by tools/build_lorvaury.gd): the
# coast, the frontier and Vetrenka's footprint are those cells' polygons, so
# the world map, drawn from the same cells, agrees with it exactly. Height is
# the export's cell heights interpolated across the triangles between cell
# centres, and each pixel keeps its cell's biome for the land cover.
const SOURCE := "res://data/map/lorvaury/domestic.json"
const WATER := 0
const FOREIGN := 1
const HOME := 2
const SEPARATIST := 3
## Azgaar heights: land from 20; a cell's height in feet is (h - 18)^2.
const LAND_FROM := 20.0
const FEET := 0.3048

static var _ground := PackedByteArray()
static var _biome := PackedByteArray()
static var _h := PackedFloat32Array()


static func _load_source() -> void:
	if not _ground.is_empty():
		return
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	var n := RESOLUTION.x * RESOLUTION.y
	var cells: Array = doc["cells"]
	var at := PackedInt32Array()
	at.resize(n)
	at.fill(-1)
	var heights := PackedFloat32Array()
	var centres := PackedVector2Array()
	for k in cells.size():
		var c: Dictionary = cells[k]
		var poly := PackedVector2Array()
		for p: Array in c["poly"]:
			poly.append(Vector2(float(p[0]), float(p[1])) * Vector2(RESOLUTION))
		_fill_cell(poly, k, at)
		heights.append(float(c["h"]))
		var centre: Array = c["centre"]
		centres.append(Vector2(float(centre[0]), float(centre[1])) * Vector2(RESOLUTION))
	var ground := PackedByteArray()
	var biome := PackedByteArray()
	var h := PackedFloat32Array()
	ground.resize(n)
	biome.resize(n)
	h.resize(n)
	h.fill(NAN)
	for t: Array in doc["triangles"]:
		_fill_triangle(h, [centres[int(t[0])], centres[int(t[1])], centres[int(t[2])]],
			Vector3(heights[int(t[0])], heights[int(t[1])], heights[int(t[2])]))
	for i in n:
		var k := at[i]
		if k < 0:
			h[i] = 0.0 if is_nan(h[i]) else h[i]
			continue
		var owner := String(cells[k]["owner"])
		ground[i] = WATER if owner == "" else (SEPARATIST if owner == "vetrenka" else (HOME if owner == "ardenia" else FOREIGN))
		biome[i] = int(cells[k]["biome"])
		if is_nan(h[i]):
			h[i] = heights[k]
	_ground = ground
	_biome = biome
	_h = h


## Scanline fill of one cell polygon (baked pixels, centres at +0.5).
static func _fill_cell(poly: PackedVector2Array, value: int, buf: PackedInt32Array) -> void:
	var top := INF
	var bottom := -INF
	for p in poly:
		top = minf(top, p.y)
		bottom = maxf(bottom, p.y)
	for y in range(maxi(0, ceili(top - 0.5)), mini(RESOLUTION.y - 1, floori(bottom - 0.5)) + 1):
		var yc := y + 0.5
		var xs: Array[float] = []
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(0, ceili(xs[k] - 0.5)), mini(RESOLUTION.x - 1, floori(xs[k + 1] - 0.5)) + 1):
				buf[y * RESOLUTION.x + x] = value


## Linear interpolation of three cell heights across their triangle.
static func _fill_triangle(h: PackedFloat32Array, p: Array, values: Vector3) -> void:
	var a: Vector2 = p[0]
	var b: Vector2 = p[1]
	var c: Vector2 = p[2]
	var area := (b - a).cross(c - a)
	if absf(area) < 1e-6:
		return
	for y in range(maxi(0, floori(minf(a.y, minf(b.y, c.y)))), mini(RESOLUTION.y - 1, ceili(maxf(a.y, maxf(b.y, c.y)))) + 1):
		for x in range(maxi(0, floori(minf(a.x, minf(b.x, c.x)))), mini(RESOLUTION.x - 1, ceili(maxf(a.x, maxf(b.x, c.x)))) + 1):
			var q := Vector2(x + 0.5, y + 0.5)
			var wa := (b - q).cross(c - q) / area
			var wb := (c - q).cross(a - q) / area
			var wc := 1.0 - wa - wb
			if wa >= -1e-4 and wb >= -1e-4 and wc >= -1e-4:
				h[y * RESOLUTION.x + x] = wa * values.x + wb * values.y + wc * values.z


static func _pixel(u: float, v: float) -> int:
	_load_source()
	return clampi(int(v * RESOLUTION.y), 0, RESOLUTION.y - 1) * RESOLUTION.x + clampi(int(u * RESOLUTION.x), 0, RESOLUTION.x - 1)


## WATER, FOREIGN, HOME (Ardenia) or SEPARATIST (Vetrenka) at a map point.
static func ground_at(u: float, v: float) -> int:
	# The index first: it loads the source, and `_ground` is read before it.
	var i := _pixel(u, v)
	return _ground[i]


static func biome_at(u: float, v: float) -> int:
	var i := _pixel(u, v)
	return _biome[i]


static func is_sea(u: float, v: float, _warp := 0.0) -> bool:
	return ground_at(u, v) == WATER


static func is_ardenia(u: float, v: float, _warp := 0.0) -> bool:
	return ground_at(u, v) >= HOME


static func is_vetrenka(u: float, v: float) -> bool:
	return ground_at(u, v) == SEPARATIST


## Metres above sea (below, negative) from the export's heights, with a little
## grain so flat lowland still shades.
static func bake_height(_geo: MapGeometry) -> Image:
	_load_source()
	var img := Image.create_empty(RESOLUTION.x, RESOLUTION.y, false, Image.FORMAT_RF)
	var grain := _noise(0.02, 3, 2)
	for y in RESOLUTION.y:
		for x in RESOLUTION.x:
			var i := y * RESOLUTION.x + x
			var m := -40.0 - maxf(0.0, LAND_FROM - _h[i]) * 25.0
			if _ground[i] != WATER:
				m = maxf(1.0, pow(maxf(_h[i] - 18.0, 1.0), 2.0) * FEET + grain.get_noise_2d(x, y) * 6.0)
			img.set_pixel(x, y, Color(m, 0, 0))
	return img


# Internal borders are not drawn between the regions; they are what is left
# over when each region grows outward across the country it can actually
# administer. Crossing a ridge, a river or the ceasefire line is expensive, so
# the places where two growths meet are the ridgelines, the Kesla and the
# front — which is where real provincial borders sit.
const COARSE := 4
const RIDGE_COST := 14.0
const RIVER_COST := 9.0
const FRONT_COST := 26.0
# The wander field is deliberately LOW frequency and strong. High-frequency
# noise averages out along a Dijkstra path and leaves the boundary straight;
# only broad cheap valleys and broad expensive country bend it.
const WANDER := 2.4
const WANDER_FREQUENCY := 0.005
const BORDER_CROOK := 5.0
# The crook displaces by up to five coarse cells, which is two and a half
# tiles. At the old 0.024 that was a jog every five tiles — at the drawn scale
# that is per-tile jitter, not a jog. Broad enough and the eye reads one crook.
const CROOK_FREQUENCY := 0.007
# A coarse cell is half a tile, so a 3x3 majority cannot see a one-tile step at
# all. Radius two spans two and a half tiles: it shaves single-cell protrusions
# and notches and collapses runs of alternating single steps into one longer,
# regular step — a line rather than a sawtooth. The region is a broad blob, so
# there is no narrow neck for the wider kernel to bite through.
const MAJORITY_RADIUS := 2
const MAJORITY_PASSES := 3
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
# Eight-way travel. Four-way growth meets along axis-aligned staircases — the
# L1 metric's equidistance locus — which is exactly the gridded look we are
# trying to lose. The country is broad east-to-west, so an east-west step
# carries less political reach than a north-south one.
const TRAVEL: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]
const TRAVEL_COST: Array[float] = [1.25, 1.25, 1.0, 1.0, 1.60, 1.60, 1.60, 1.60]


static func bake_regions(geo: MapGeometry, height: Image) -> Image:
	var gw := RESOLUTION.x / COARSE
	var gh := RESOLUTION.y / COARSE
	var grown := _grow_regions(geo, height, gw, gh)
	var owner := _crook(grown, gw, gh)
	# The crook never moves a town out of its own region: the block round
	# each seed keeps the seed's region.
	for i in geo.region_ids.size():
		var seed: Vector2 = geo.seeds[geo.region_ids[i]]
		var c := Vector2i(clampi(int(seed.x * gw), 1, gw - 2), clampi(int(seed.y * gh), 1, gh - 2))
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				owner[(c.y + dy) * gw + c.x + dx] = i
				grown[(c.y + dy) * gw + c.x + dx] = i
	# Vetrenka is its own cells, exactly: the ceasefire line and the fill are
	# one boundary. Every other Ardenian pixel takes its grown region.
	var vetrenka := geo.region_ids.find("vetrenka")
	var data := PackedByteArray()
	data.resize(RESOLUTION.x * RESOLUTION.y)
	for y in RESOLUTION.y:
		var v := (y + 0.5) / RESOLUTION.y
		for x in RESOLUTION.x:
			var u := (x + 0.5) / RESOLUTION.x
			var ground := ground_at(u, v)
			var index := SEA_REGION
			if ground == FOREIGN:
				index = FOREIGN_REGION
			elif ground == SEPARATIST:
				index = vetrenka
			elif ground == HOME:
				index = owner[(y / COARSE) * gw + (x / COARSE)]
				if index == vetrenka or index >= geo.region_ids.size():
					index = grown[(y / COARSE) * gw + (x / COARSE)]
			data[y * RESOLUTION.x + x] = index
	var img := Image.create_from_data(RESOLUTION.x, RESOLUTION.y, false, Image.FORMAT_R8, data)
	var towns := {}
	for i in geo.region_ids.size():
		var seed: Vector2 = geo.seeds[geo.region_ids[i]]
		towns[i] = clampi(int(seed.y * RESOLUTION.y), 0, RESOLUTION.y - 1) * RESOLUTION.x + clampi(int(seed.x * RESOLUTION.x), 0, RESOLUTION.x - 1)
	return _absorb_fragments(img, geo.region_ids.size(), towns)


static func _crook(owner: PackedByteArray, gw: int, gh: int) -> PackedByteArray:
	# Terrain growth gives the border the right route; this displacement gives
	# it the small crooks and jogs a surveyed-then-argued-over line actually
	# has. It moves only where the internal map is read, never the coast or the
	# frontier. A majority pass afterwards removes any cell left stranded, so
	# no boundary speckles at tile size.
	var crook_u := _noise(CROOK_FREQUENCY, 2, 11)
	var crook_v := _noise(CROOK_FREQUENCY, 2, 13)
	var out := PackedByteArray()
	out.resize(owner.size())
	for gy in gh:
		for gx in gw:
			var x := gx * COARSE
			var y := gy * COARSE
			var sx := clampi(gx + int(crook_u.get_noise_2d(x, y) * BORDER_CROOK), 0, gw - 1)
			var sy := clampi(gy + int(crook_v.get_noise_2d(x, y) * BORDER_CROOK), 0, gh - 1)
			out[gy * gw + gx] = owner[sy * gw + sx]
	for pass_index in MAJORITY_PASSES:
		out = _majority(out, gw, gh)
	return out


static func _majority(owner: PackedByteArray, gw: int, gh: int) -> PackedByteArray:
	var out := owner.duplicate()
	var r := MAJORITY_RADIUS
	for gy in range(r, gh - r):
		for gx in range(r, gw - r):
			var i := gy * gw + gx
			var votes := {}
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var who := owner[(gy + dy) * gw + gx + dx]
					votes[who] = int(votes.get(who, 0)) + 1
			var best := owner[i]
			for who: int in votes:
				if votes[who] > votes[best] or (votes[who] == votes[best] and who < best):
					best = who
			out[i] = best
	return out


static func _travel_cost(geo: MapGeometry, height: Image, gw: int, gh: int) -> PackedFloat32Array:
	var cost := PackedFloat32Array()
	cost.resize(gw * gh)
	var grain := _noise(WANDER_FREQUENCY, 2, 31)
	for gy in gh:
		for gx in gw:
			var x := gx * COARSE + COARSE / 2
			var y := gy * COARSE + COARSE / 2
			var u := float(x) / RESOLUTION.x
			var v := float(y) / RESOLUTION.y
			if not is_ardenia(u, v):
				cost[gy * gw + gx] = -1.0
				continue
			var elevation := clampf(height.get_pixel(x, y).r / MAX_HEIGHT_M, 0.0, 1.0)
			cost[gy * gw + gx] = 1.0 + elevation * elevation * RIDGE_COST \
				+ (grain.get_noise_2d(x, y) + 1.0) * WANDER
	_add_barrier(cost, upper_kesla(geo), gw, gh, RIVER_COST)
	_add_barrier(cost, geo.ceasefire, gw, gh, FRONT_COST)
	return cost


static func _add_barrier(cost: PackedFloat32Array, line: PackedVector2Array, gw: int, gh: int, extra: float) -> void:
	for s in line.size() - 1:
		var a := line[s] * Vector2(gw, gh)
		var b := line[s + 1] * Vector2(gw, gh)
		var steps := int(ceil(a.distance_to(b) * 2.0)) + 1
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			# A one-cell barrier is stepped over diagonally and ignored, so the
			# band is three cells wide.
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var c := Vector2i(p.round()) + Vector2i(dx, dy)
					if c.x >= 0 and c.y >= 0 and c.x < gw and c.y < gh and cost[c.y * gw + c.x] > 0.0:
						cost[c.y * gw + c.x] = maxf(cost[c.y * gw + c.x], 1.0 + extra)


## Where the Kesla reaches the capital (the Lani bend at Vashtera): the index
## of its nearest point.
static func _capital_index(geo: MapGeometry) -> int:
	var capital := Vector2.ZERO
	for c in geo.cities:
		if c["capital"]:
			capital = c["point"]
	var best := 0
	for i in geo.kesla.size():
		if geo.kesla[i].distance_to(capital) < geo.kesla[best].distance_to(capital):
			best = i
	return best


## The Kesla below the capital: its floodplain reach, down to the estuary.
static func lower_kesla(geo: MapGeometry) -> PackedVector2Array:
	return geo.kesla.slice(_capital_index(geo))


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


static func _polyline_distance(p: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, _segment_distance(p, line[i], line[i + 1]))
	return best


## The Kesla from where it enters Ardenia down to the capital. Only this reach
## divides regions: below the capital both banks are one country, Lower Kesla.
static func upper_kesla(geo: MapGeometry) -> PackedVector2Array:
	return geo.kesla.slice(0, _capital_index(geo) + 1)


static func _grow_regions(geo: MapGeometry, height: Image, gw: int, gh: int) -> PackedByteArray:
	var cost := _travel_cost(geo, height, gw, gh)
	var count := geo.region_ids.size()
	var vetrenka := geo.region_ids.find("vetrenka")
	var inside: Array[bool] = []
	inside.resize(gw * gh)
	for i in gw * gh:
		inside[i] = vetrenka >= 0 and is_vetrenka(((i % gw) * COARSE + COARSE / 2.0) / RESOLUTION.x, ((i / gw) * COARSE + COARSE / 2.0) / RESOLUTION.y)
	var owner := PackedByteArray()
	var best := PackedFloat32Array()
	owner.resize(gw * gh)
	best.resize(gw * gh)
	for i in gw * gh:
		owner[i] = 255
		best[i] = INF
	var heap_cost := PackedFloat32Array()
	var heap_cell := PackedInt32Array()
	for i in count:
		# A long region (the Sela's plain, the coastal tail) grows from its seed
		# and from any extra anchors along its length, so it keeps its shape.
		var starts: Array = [geo.seeds[geo.region_ids[i]]]
		starts.append_array(geo.anchors.get(geo.region_ids[i], []))
		for s: Vector2 in starts:
			var c := Vector2i(clampi(int(s.x * gw), 0, gw - 1), clampi(int(s.y * gh), 0, gh - 1))
			var index := c.y * gw + c.x
			best[index] = 0.0
			owner[index] = i
			_heap_push(heap_cost, heap_cell, 0.0, index * 16 + i)
	while not heap_cell.is_empty():
		var top := _heap_pop(heap_cost, heap_cell)
		var d: float = top[0]
		var cell: int = top[1] / 16
		var who: int = top[1] % 16
		if d > best[cell] or owner[cell] != who:
			continue
		var cx := cell % gw
		var cy := cell / gw
		var pace: float = 1.0 / float(geo.weights.get(geo.region_ids[who], 1.0))
		for k in TRAVEL.size():
			var step: Vector2i = TRAVEL[k]
			var nx := cx + step.x
			var ny := cy + step.y
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var n := ny * gw + nx
			if cost[n] < 0.0:
				continue
			if vetrenka >= 0 and (who == vetrenka) != inside[n]:
				continue
			var nd: float = d + cost[n] * TRAVEL_COST[k] * pace
			if nd < best[n]:
				best[n] = nd
				owner[n] = who
				_heap_push(heap_cost, heap_cell, nd, n * 16 + who)
	_fill_unclaimed(owner, cost, gw, gh, count)
	return owner


static func _fill_unclaimed(owner: PackedByteArray, cost: PackedFloat32Array, gw: int, gh: int, count: int) -> void:
	# Coarse cells the growth never reached (an isolated sliver cut off by the
	# coast warp) take the label of the nearest cell that was reached, so no
	# full-resolution Ardenian pixel is left without a region.
	var queue := PackedInt32Array()
	for i in gw * gh:
		if owner[i] < count:
			queue.append(i)
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		var px := p % gw
		for step: Vector2i in SIDES:
			var nx := px + step.x
			var ny := p / gw + step.y
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var n := ny * gw + nx
			if owner[n] >= count:
				owner[n] = owner[p]
				queue.append(n)


static func _heap_push(keys: PackedFloat32Array, values: PackedInt32Array, key: float, value: int) -> void:
	keys.append(key)
	values.append(value)
	var i := keys.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if keys[parent] <= keys[i]:
			break
		_heap_swap(keys, values, i, parent)
		i = parent


static func _heap_pop(keys: PackedFloat32Array, values: PackedInt32Array) -> Array:
	var out := [keys[0], values[0]]
	var last := keys.size() - 1
	_heap_swap(keys, values, 0, last)
	keys.remove_at(last)
	values.remove_at(last)
	var i := 0
	while true:
		var small := i
		for child in [i * 2 + 1, i * 2 + 2]:
			if child < keys.size() and keys[child] < keys[small]:
				small = child
		if small == i:
			break
		_heap_swap(keys, values, i, small)
		i = small
	return out


static func _heap_swap(keys: PackedFloat32Array, values: PackedInt32Array, a: int, b: int) -> void:
	var k := keys[a]
	var v := values[a]
	keys[a] = keys[b]
	values[a] = values[b]
	keys[b] = k
	values[b] = v


static func _components(data: PackedByteArray, region_count: int) -> Array[PackedInt32Array]:
	var w := RESOLUTION.x
	var h := RESOLUTION.y
	var seen := PackedByteArray()
	seen.resize(w * h)
	var found: Array[PackedInt32Array] = []
	for start in w * h:
		if seen[start] or data[start] >= region_count:
			continue
		var members := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < members.size():
			var p := members[head]
			head += 1
			var x := p % w
			for q in [p - 1 if x > 0 else -1, p + 1 if x < w - 1 else -1, p - w, p + w]:
				if q >= 0 and q < w * h and not seen[q] and data[q] == data[start]:
					seen[q] = 1
					members.append(q)
		found.append(members)
	return found


## A region's body is the piece holding its town (`towns`: region index ->
## pixel), or its largest piece; other pieces join the neighbour they touch most.
static func _absorb_fragments(img: Image, region_count: int, towns: Dictionary = {}) -> Image:
	var data := img.get_data()
	var w := RESOLUTION.x
	var largest := {}
	var components := _components(data, region_count)
	for members in components:
		var index := data[members[0]]
		if members.size() > largest.get(index, PackedInt32Array()).size():
			largest[index] = members
	for members in components:
		var index := data[members[0]]
		if towns.has(index) and members.has(int(towns[index])):
			largest[index] = members
	for members in components:
		var index := data[members[0]]
		if largest[index] == members:
			continue
		var votes := {}
		for p in members:
			for q in [p - 1, p + 1, p - w, p + w]:
				if q >= 0 and q < data.size() and data[q] != index and data[q] < region_count:
					votes[data[q]] = int(votes.get(data[q], 0)) + 1
		var winner := index
		for candidate in votes:
			if winner == index or votes[candidate] > votes[winner]:
				winner = candidate
		if winner == index:
			# An island of the region's own (the export's islands carry their
			# owners): it touches no other region, so it stays the region's.
			continue
		for p in members:
			data[p] = winner
	return Image.create_from_data(RESOLUTION.x, RESOLUTION.y, false, Image.FORMAT_R8, data)


static func index_at(regions: Image, pixel: Vector2i) -> int:
	return int(round(regions.get_pixelv(pixel).r * 255.0))


static func region_at_map(regions: Image, geo: MapGeometry, p: Vector2) -> String:
	var px := Vector2i(clampi(int(p.x * RESOLUTION.x), 0, RESOLUTION.x - 1), clampi(int(p.y * RESOLUTION.y), 0, RESOLUTION.y - 1))
	var index := index_at(regions, px)
	return geo.region_ids[index] if index < geo.region_ids.size() else ""


static func _boundary_edges(regions: Image) -> Dictionary:
	var data := regions.get_data()
	var w := RESOLUTION.x
	var edges := {}
	for y in RESOLUTION.y - 1:
		for x in w - 1:
			var a := data[y * w + x]
			for q in [Vector2i(x + 1, y), Vector2i(x, y + 1)]:
				var b := data[q.y * w + q.x]
				if a == b:
					continue
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not edges.has(key):
					edges[key] = []
				edges[key].append((Vector2(x, y) + Vector2(q) + Vector2.ONE) * 0.5 / Vector2(RESOLUTION))
	return edges


static func trace_borders(regions: Image, geo: MapGeometry) -> Dictionary:
	var vetrenka := geo.region_ids.find("vetrenka")
	var national_points := PackedVector2Array()
	var internal: Array = []
	var ceasefire: Array = []
	var edges := _boundary_edges(regions)
	for key: Vector2i in edges:
		var inside := key.y < geo.region_ids.size()
		if key == Vector2i(FOREIGN_REGION, SEA_REGION):
			continue
		if not inside:
			national_points.append_array(PackedVector2Array(edges[key]))
			continue
		for line in _chain(PackedVector2Array(edges[key])):
			var smooth := _smooth(line, INTERNAL_SAMPLE_STEP)
			if key.x == vetrenka or key.y == vetrenka:
				ceasefire.append(smooth)
			else:
				internal.append(smooth)
	return {"national": [_join_national(_chain(national_points))], "internal": internal, "ceasefire": ceasefire}


static func trace_outlines(regions: Image, geo: MapGeometry) -> Dictionary:
	var edges := _boundary_edges(regions)
	var out := {}
	for i in geo.region_ids.size():
		var points := PackedVector2Array()
		for key: Vector2i in edges:
			if key.x == i or key.y == i:
				points.append_array(PackedVector2Array(edges[key]))
		var longest := PackedVector2Array()
		for line in _chain(points):
			if line.size() > longest.size():
				longest = line
		var ring := _smooth(longest)
		ring.append(ring[0])
		out[geo.region_ids[i]] = ring
	return out


static func adjacent_pairs(regions: Image, geo: MapGeometry) -> Dictionary:
	var pairs := {}
	var edges := _boundary_edges(regions)
	for key: Vector2i in edges:
		if key.y < geo.region_ids.size() and edges[key].size() >= MIN_SHARED_BORDER_PIXELS:
			var names := [geo.region_ids[key.x], geo.region_ids[key.y]]
			names.sort()
			pairs["%s|%s" % names] = true
	return pairs


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p * Vector2(RESOLUTION) * 2.0).round())


static func _chain(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var grid := {}
	for p in points:
		grid[_cell(p)] = p
	var lines: Array[PackedVector2Array] = []
	while not grid.is_empty():
		var start: Vector2i = grid.keys()[0]
		var line := PackedVector2Array([grid[start]])
		grid.erase(start)
		var current := start
		while true:
			var next := Vector2i(-1, -1)
			var best := INF
			for dy in range(-CHAIN_REACH_HALF_PIXELS, CHAIN_REACH_HALF_PIXELS + 1):
				for dx in range(-CHAIN_REACH_HALF_PIXELS, CHAIN_REACH_HALF_PIXELS + 1):
					var c := current + Vector2i(dx, dy)
					var d := Vector2(dx, dy).length()
					if grid.has(c) and d < best:
						best = d
						next = c
			if next.x < 0:
				break
			line.append(grid[next])
			grid.erase(next)
			current = next
		if line.size() >= MIN_CHAIN_POINTS:
			lines.append(line)
	return lines


static func _smooth(line: PackedVector2Array, step: int = BORDER_SAMPLE_STEP) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, line.size() - 1, step):
		out.append(line[i])
	out.append(line[line.size() - 1])
	for pass_index in BORDER_SMOOTHING_PASSES:
		if out.size() < 3:
			return out
		var next := PackedVector2Array([out[0]])
		for i in out.size() - 1:
			next.append(out[i] * 0.75 + out[i + 1] * 0.25)
			next.append(out[i] * 0.25 + out[i + 1] * 0.75)
		next.append(out[out.size() - 1])
		out = next
	return out


static func _join_national(lines: Array) -> PackedVector2Array:
	var longest := 0
	for line: PackedVector2Array in lines:
		longest = maxi(longest, line.size())
	var remaining := lines.filter(func(line: PackedVector2Array) -> bool: return line.size() >= longest * NATIONAL_FRAGMENT_SHARE)
	var ring: PackedVector2Array = remaining.pop_back()
	while not remaining.is_empty():
		var tail := ring[ring.size() - 1]
		var best := 0
		var best_d := INF
		var flip := false
		for i in remaining.size():
			var seg: PackedVector2Array = remaining[i]
			if tail.distance_to(seg[0]) < best_d:
				best_d = tail.distance_to(seg[0])
				best = i
				flip = false
			if tail.distance_to(seg[seg.size() - 1]) < best_d:
				best_d = tail.distance_to(seg[seg.size() - 1])
				best = i
				flip = true
		var chosen: PackedVector2Array = remaining.pop_at(best)
		if flip:
			chosen.reverse()
		ring.append_array(chosen)
	ring.append(ring[0])
	return _smooth(ring)
