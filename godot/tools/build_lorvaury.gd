extends SceneTree

## Builds both maps' geography from the Lorvaury export (Azgaar, seed
## 447853945, one mile per map unit). The export is checked against its SHA-256 and is
## the only source of coastlines, relief, biomes and rivers;
## data/map/lorvaury/world-ownership.csv is the only source of political
## ownership. The world and domestic maps are two views of the same cells:
## WorldProjection maps drawing units (miles) to both.
##
## Writes:
## - assets/maps/world_ids.png: each country's mask colour, water clear.
## - data/map/baked/world_cells.png: terrain kind per CELL_PX world pixels.
## - data/map/baked/world_nations.png: country index per NATION_PX pixels.
## - data/map/world_countries.json: label points (key order kept: it is the index).
## - data/map/lorvaury/domestic.json: every cell round the domestic frame
##   (polygon in u/v, height, biome, owner), the triangles between their
##   centres, and the rivers. MapBaker bakes the domestic map from it.
## - data/map/ardenia_world.json: towns, routes, the Kesla and the ceasefire
##   line, from the export and data/map/lorvaury/domestic_plan.json.
## - data/map/baked/surrounds.png: terrain kind per tile of the domestic grid
##   and AsciiTerrain.PAD round it, so the map goes on past its frame.
## Then run tools/bake_map.gd, tools/bake_nations.gd and --import.
## The 35 MB export stays outside the repository: with it present the build refreshes
## data/map/lorvaury/source_extract.json from it, and without it
## the build rebuilds from that extraction.
## Run: --headless --path godot --script res://tools/build_lorvaury.gd -- [--source=PATH]

const SOURCE_SHA256 := "0f7d19c98ef6cab7a7025528ed570645fd339e4f7cb63400044f9341bf220b7b"
const DEFAULT_SOURCE := ""  # pass --source=PATH to refresh from the full export
const OWNERSHIP := "res://data/map/lorvaury/world-ownership.csv"
## The export cut to what the build reads (written from the export, committed).
const EXTRACT := "res://data/map/lorvaury/source_extract.json"
const ANCHORS := "res://data/map/lorvaury/domestic-anchors.csv"
const PLAN := "res://data/map/lorvaury/domestic_plan.json"
const COUNTRIES := "res://data/map/world_countries.json"
const OUT_IDS := "res://assets/maps/world_ids.png"
const OUT_CELLS := "res://data/map/baked/world_cells.png"
const OUT_NATIONS := "res://data/map/baked/world_nations.png"
const OUT_DOMESTIC := "res://data/map/lorvaury/domestic.json"
const OUT_SURROUNDS := "res://data/map/baked/surrounds.png"
const OUT_GEO := "res://data/map/ardenia_world.json"
const WATER_BELOW := 20
const KESLA := 57
const KESLA_MOUTH_WATER := 12560
## The regions in their established index order (region_ids.png values).
const REGION_ORDER: Array[String] = ["vetrenka", "anera", "karsen", "orvena", "vashtera", "kelvet", "sela",
	"zavost", "darev", "kostrel", "lower_kesla", "mining_basin"]
## Rivers drawn on the world: this discharge or more (and always the Kesla).
const WORLD_RIVER_DISCHARGE := 250
## Labels moved off the deepest cell, in painting pixels, so that no name
## touches another and every country is named at the fit view: Borynia's,
## Veldoria's and Vetrenka's evenly above Ardenia's, Solheim's above Valcourt's.
const LABEL_NUDGE := {"borynia": Vector2(0, -12), "veldoria": Vector2(0, -23), "vetrenka": Vector2(-5, 8),
	"solheim": Vector2(10, -33), "valcourt": Vector2(0, 24)}
## Cells kept round the domestic frame, in miles.
const DOMESTIC_MARGIN := 8.0
## World terrain kinds (TileArt.KINDS).
const DEEP := 0
const SEA := 1
const SHALLOWS := 2
const SAND := 3
const GRASS := 4
const FALLOW := 6
const FOREST := 7
const HILLS := 8
const MOUNTAIN := 9
const SNOW := 10
const RIVER := 11

var _cells: Array = []
var _verts: Array = []
var _owner := {}
var _lake := {}


func _initialize() -> void:
	var source := DEFAULT_SOURCE
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source="):
			source = arg.trim_prefix("--source=")
	# With the export at hand (and its SHA-256 right), refresh the committed
	# extraction from it; without it, build from the extraction alone. Either
	# way the build reads only the extraction, so both give the same bytes.
	if FileAccess.file_exists(source):
		var digest := _sha256(source)
		if digest != SOURCE_SHA256:
			push_error("Lorvaury export %s has SHA-256 %s, expected %s" % [source, digest, SOURCE_SHA256])
			quit(1)
			return
		if not _write_extract(source):
			quit(1)
			return
		print("lorvaury: extraction refreshed from the export")
	elif not FileAccess.file_exists(EXTRACT):
		push_error("neither the Lorvaury export (%s) nor its extraction (%s) is here" % [source, EXTRACT])
		quit(1)
		return
	var rivers := _read_extract()
	if rivers.is_empty():
		quit(1)
		return
	for line in FileAccess.get_file_as_string(OWNERSHIP).split("\n").slice(1):
		var parts := line.strip_edges().split(",")
		if parts.size() == 2:
			_owner[int(parts[0])] = parts[1]
	var countries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COUNTRIES))
	var ids: Array = countries.keys()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	_build_world(countries, ids, rivers)
	print("lorvaury: world written")
	_build_domestic(plan, rivers)
	_build_surrounds(rivers)
	print("lorvaury: %d cells, %d owned land cells" % [_cells.size(), _owner.size()])
	quit(0)


## The export, cut to what the build reads: each cell's vertex ring,
## neighbours, centre, height, biome and feature; each vertex's position and
## its three cells; the lake features; each river's cells and discharge.
## Coordinates keep four decimals (under a thousandth of a mile).
func _write_extract(source: String) -> bool:
	# Generated names carry some unpaired UTF-16 surrogate escapes, which
	# Godot's parser refuses; names are not read, so they are blanked.
	var surrogate := RegEx.create_from_string("\\\\u[dD][89a-fA-F][0-9a-fA-F]{2}")
	var parsed: Variant = JSON.parse_string(surrogate.sub(FileAccess.get_file_as_string(source), "?", true))
	if not parsed is Dictionary:
		push_error("the Lorvaury export did not parse")
		return false
	var pack: Dictionary = parsed["pack"]
	var cells := []
	for c: Dictionary in pack["cells"]:
		var p: Array = c["p"]
		cells.append([c["v"], c["c"], [snappedf(float(p[0]), 0.0001), snappedf(float(p[1]), 0.0001)], int(c["h"]), int(c["biome"]), int(c["f"])])
	var verts := []
	for v: Dictionary in pack["vertices"]:
		var p: Array = v["p"]
		verts.append([[snappedf(float(p[0]), 0.0001), snappedf(float(p[1]), 0.0001)], v["c"]])
	var lakes := []
	for f in pack["features"]:
		if f is Dictionary and String(f.get("type", "")) == "lake":
			lakes.append(int(f["i"]))
	var rivers := []
	for r: Dictionary in pack["rivers"]:
		rivers.append({"i": int(r["i"]), "discharge": float(r.get("discharge", 0.0)), "cells": r["cells"]})
	var file := FileAccess.open(EXTRACT, FileAccess.WRITE)
	file.store_string(JSON.stringify({"source": "Lorvaury Full 2026-11-22-10-06.json", "source_sha256": SOURCE_SHA256,
		"cell_fields": ["v", "c", "p", "h", "biome", "f"], "vertex_fields": ["p", "c"],
		"cells": cells, "vertices": verts, "lakes": lakes, "rivers": rivers}, "", false))
	file.close()
	return true


## Reads the extraction back into the export's shapes; returns the rivers
## (empty when the extraction is not the stated export's).
func _read_extract() -> Array:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXTRACT))
	if String(doc.get("source_sha256", "")) != SOURCE_SHA256:
		push_error("the Lorvaury extraction is not from the stated export")
		return []
	for row: Array in doc["cells"]:
		_cells.append({"v": row[0], "c": row[1], "p": row[2], "h": row[3], "biome": row[4], "f": row[5]})
	for row: Array in doc["vertices"]:
		_verts.append({"p": row[0], "c": row[1]})
	for i in doc["lakes"]:
		_lake[int(i)] = true
	return doc["rivers"]


static func _sha256(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "unreadable"
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while not file.eof_reached():
		ctx.update(file.get_buffer(1 << 20))
	return ctx.finish().hex_encode()


func _is_land(i: int) -> bool:
	return i >= 0 and i < _cells.size() and int(_cells[i]["h"]) >= WATER_BELOW


func _centre(i: int) -> Vector2:
	var p: Array = _cells[i]["p"]
	return Vector2(float(p[0]), float(p[1]))


func _polygon(i: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in _cells[i]["v"]:
		var p: Array = _verts[int(v)]["p"]
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


# --- World ---------------------------------------------------------------

func _build_world(countries: Dictionary, ids: Array, rivers: Array) -> void:
	var size := WorldProjection.WORLD_SIZE
	var at := PackedInt32Array()
	at.resize(size.x * size.y)
	at.fill(-1)
	for i in _cells.size():
		var poly := PackedVector2Array()
		for p in _polygon(i):
			poly.append(WorldProjection.drawing_to_world(p))
		_fill(poly, i, at, size)
	var index_of := {}
	for k in ids.size():
		index_of[String(ids[k])] = k + 1
	var mask := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var i := at[y * size.x + x]
			if _is_land(i):
				mask.set_pixel(x, y, Color.html(String(countries[_owner[i]]["colour"])))
	mask.save_png(ProjectSettings.globalize_path(OUT_IDS))
	_world_cells(at, size, rivers)
	var small := size / WorldMap.NATION_PX
	var nations := PackedByteArray()
	nations.resize(small.x * small.y)
	for y in small.y:
		for x in small.x:
			var i := at[(y * WorldMap.NATION_PX + 1) * size.x + x * WorldMap.NATION_PX + 1]
			nations[y * small.x + x] = int(index_of[_owner[i]]) if _is_land(i) else 0
	Image.create_from_data(small.x, small.y, false, Image.FORMAT_L8, nations).save_png(ProjectSettings.globalize_path(OUT_NATIONS))
	_write_labels(countries, ids)


## Scanline fill of one polygon (world pixels, pixel centres at +0.5).
static func _fill(poly: PackedVector2Array, value: int, buf: PackedInt32Array, size: Vector2i) -> void:
	var top := INF
	var bottom := -INF
	for p in poly:
		top = minf(top, p.y)
		bottom = maxf(bottom, p.y)
	for y in range(maxi(0, ceili(top - 0.5)), mini(size.y - 1, floori(bottom - 0.5)) + 1):
		var yc := y + 0.5
		var xs: Array[float] = []
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(0, ceili(xs[k] - 0.5)), mini(size.x - 1, floori(xs[k + 1] - 0.5)) + 1):
				buf[y * size.x + x] = value


## Terrain kind of one land cell: relief first, then the export's biome.
func _land_kind(i: int) -> int:
	var h := int(_cells[i]["h"])
	if h >= 75:
		return SNOW
	if h >= 58:
		return MOUNTAIN
	if h >= 45:
		return HILLS
	match int(_cells[i]["biome"]):
		1, 2:
			return SAND
		3, 10:
			return FALLOW
		4, 12:
			return GRASS
		11:
			return SNOW
	return FOREST


func _world_cells(at: PackedInt32Array, size: Vector2i, rivers: Array) -> void:
	var px := WorldMap.CELL_PX
	var grid := size / px
	var kinds := PackedByteArray()
	kinds.resize(grid.x * grid.y)
	var lakes := {}
	for gy in grid.y:
		for gx in grid.x:
			var i := at[(gy * px + px / 2) * size.x + gx * px + px / 2]
			var k := gy * grid.x + gx
			if _is_land(i):
				kinds[k] = _land_kind(i)
			elif i >= 0 and _lake.has(int(_cells[i]["f"])):
				kinds[k] = SHALLOWS
				lakes[k] = true
			else:
				kinds[k] = SEA
	for r: Dictionary in rivers:
		if int(r["i"]) != KESLA and float(r.get("discharge", 0.0)) < WORLD_RIVER_DISCHARGE:
			continue
		var line := PackedVector2Array()
		for c in r["cells"]:
			if int(c) >= 0 and int(c) < _cells.size():
				line.append(WorldProjection.drawing_to_world(_centre(int(c))) / px)
		for s in line.size() - 1:
			var steps := int(ceil(line[s].distance_to(line[s + 1]) * 2.0)) + 1
			for t in steps + 1:
				var cell := Vector2i(line[s].lerp(line[s + 1], float(t) / steps).floor())
				var k := cell.y * grid.x + cell.x
				if cell.x >= 0 and cell.y >= 0 and cell.x < grid.x and cell.y < grid.y and kinds[k] > SHALLOWS:
					kinds[k] = RIVER
	_depths(kinds, grid, lakes)
	var data := PackedByteArray()
	data.resize(grid.x * grid.y * 4)
	for k in grid.x * grid.y:
		data[k * 4] = kinds[k]
		data[k * 4 + 1] = TileBaker.cell_hash(Vector2i(k % grid.x, k / grid.x)) % 256
		data[k * 4 + 3] = 255
	Image.create_from_data(grid.x, grid.y, false, Image.FORMAT_RGBA8, data).save_png(ProjectSettings.globalize_path(OUT_CELLS))


## Sea next to land is shallow, a few cells out it is open sea, beyond deep.
## Lakes stay shallows.
static func _depths(kinds: PackedByteArray, grid: Vector2i, lakes: Dictionary) -> void:
	var dist := PackedInt32Array()
	dist.resize(kinds.size())
	var queue: Array[int] = []
	for k in kinds.size():
		if kinds[k] == SEA:
			dist[k] = -1
		else:
			queue.append(k)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var x := k % grid.x
		for j in [k - 1 if x > 0 else -1, k + 1 if x < grid.x - 1 else -1, k - grid.x, k + grid.x]:
			if j >= 0 and j < kinds.size() and dist[j] == -1:
				dist[j] = dist[k] + 1
				queue.append(j)
	for k in kinds.size():
		if kinds[k] == SEA and not lakes.has(k):
			kinds[k] = SHALLOWS if dist[k] <= 1 else (SEA if dist[k] <= 5 else DEEP)


## Each country's label sits on its deepest interior cell (farthest, in
## cell steps, from any other owner or water), so it lands on its main body.
func _write_labels(countries: Dictionary, ids: Array) -> void:
	var depth := {}
	var queue: Array[int] = []
	for i: int in _owner:
		for n in _cells[i]["c"]:
			if not _is_land(int(n)) or _owner.get(int(n), "") != _owner[i]:
				depth[i] = 0
				queue.append(i)
				break
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for n in _cells[i]["c"]:
			var j := int(n)
			if _is_land(j) and not depth.has(j) and _owner.get(j, "") == _owner[i]:
				depth[j] = int(depth[i]) + 1
				queue.append(j)
	var best := {}
	for i: int in _owner:
		var id: String = _owner[i]
		var d := int(depth.get(i, 0))
		if not best.has(id) or d > int(best[id][1]) or (d == int(best[id][1]) and i < int(best[id][0])):
			best[id] = [i, d]
	_paint(countries, ids)
	var lines := PackedStringArray()
	for id in ids:
		var entry: Dictionary = countries[id]
		var p := WorldProjection.drawing_to_world(_centre(int(best[id][0]))).round()
		var label: Vector2 = p + LABEL_NUDGE.get(id, Vector2.ZERO)
		entry["label"] = [int(label.x), int(label.y)]
		entry["seed"] = [int(p.x), int(p.y)]
		entry.erase("extra_seeds")
		lines.append("\t\"%s\": %s" % [id, JSON.stringify(entry, "", true)])
	var file := FileAccess.open(COUNTRIES, FileAccess.WRITE)
	file.store_string("{\n%s\n}\n" % ",\n".join(lines))
	file.close()


## The political view's paints read apart across every land border (as
## test_political_colours measures them): a country keeps its paint unless a
## neighbour painted before it, or Ardenia, is too close; then it takes the
## first colour of the existing palette that is clear of all of them. The
## most-bordered countries are painted first.
const PAINT_APART := 0.25


func _paint(countries: Dictionary, ids: Array) -> void:
	var near := {}
	for i: int in _owner:
		for n in _cells[i]["c"]:
			var other: String = _owner.get(int(n), "")
			if other != "" and other != _owner[i] and not (near.get(_owner[i], []) as Array).has(other):
				near[_owner[i]] = near.get(_owner[i], []) + [other]
	var palette: Array[Color] = []
	for id in ids:
		var c := Color.html(String(countries[id]["paint"]))
		if not palette.has(c):
			palette.append(c)
	var order: Array = ids.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return (near.get(a, []) as Array).size() > (near.get(b, []) as Array).size())
	var ardenia := Color.html(String(countries["ardenia"]["paint"]))
	var done := {"ardenia": true}
	for id: String in order:
		if id == "ardenia":
			continue
		var taken: Array[Color] = [ardenia]
		for other in near.get(id, []):
			if done.has(other):
				taken.append(Color.html(String(countries[other]["paint"])))
		var clear := func(c: Color) -> bool:
			return taken.all(func(o: Color) -> bool: return Vector3(c.r - o.r, c.g - o.g, c.b - o.b).length() >= PAINT_APART)
		if not clear.call(Color.html(String(countries[id]["paint"]))):
			for c in palette:
				if clear.call(c):
					countries[id]["paint"] = "#" + c.to_html(false)
					break
		done[id] = true


# --- Domestic ------------------------------------------------------------

func _uv(p: Vector2) -> Array:
	var uv := WorldProjection.drawing_to_domestic(p)
	return [snappedf(uv.x, 0.00001), snappedf(uv.y, 0.00001)]


func _build_domestic(plan: Dictionary, rivers: Array) -> void:
	var keep := WorldProjection.FRAME.grow(DOMESTIC_MARGIN)
	var local := {}
	var cells := []
	for i in _cells.size():
		var poly := _polygon(i)
		var box := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			box = box.expand(p)
		if not box.intersects(keep):
			continue
		local[i] = cells.size()
		var ring := []
		for p in poly:
			ring.append(_uv(p))
		cells.append({"id": i, "poly": ring, "centre": _uv(_centre(i)), "h": int(_cells[i]["h"]),
			"biome": int(_cells[i]["biome"]), "owner": String(_owner.get(i, "")),
			"lake": not _is_land(i) and _lake.has(int(_cells[i]["f"]))})
	var triangles := []
	for v: Dictionary in _verts:
		var c: Array = v["c"]
		if c.size() == 3 and local.has(int(c[0])) and local.has(int(c[1])) and local.has(int(c[2])):
			triangles.append([local[int(c[0])], local[int(c[1])], local[int(c[2])]])
	var river_lines := []
	var kesla := []
	for r: Dictionary in rivers:
		var line := []
		for c in r["cells"]:
			var j := int(c)
			if j >= 0 and j < _cells.size() and keep.has_point(_centre(j)):
				line.append(_uv(_centre(j)))
		if line.size() < 2:
			continue
		if int(r["i"]) == KESLA:
			kesla = line
		else:
			river_lines.append({"id": int(r["i"]), "discharge": float(r.get("discharge", 0.0)), "points": line})
	var out := FileAccess.open(OUT_DOMESTIC, FileAccess.WRITE)
	out.store_string(JSON.stringify({"frame": [WorldProjection.FRAME.position.x, WorldProjection.FRAME.position.y,
		WorldProjection.FRAME.size.x, WorldProjection.FRAME.size.y], "cells": cells, "triangles": triangles}))
	out.close()
	_write_geo(plan, kesla, river_lines)


## The ground in and round the domestic frame, one tile a pixel, by the tile
## baker's own rules, so woods and coasts run on across the frame's edge.
## Everything out there is lowland (463 m at most), so relief is left out.
func _build_surrounds(rivers: Array) -> void:
	var size := TileBaker.GRID + AsciiTerrain.PAD * 2
	var at := PackedInt32Array()
	at.resize(size.x * size.y)
	at.fill(-1)
	# The tile baker reads a tile at its fifth of eight pixels, a sixteenth
	# of a tile past the centre `_fill` reads.
	var shift := Vector2(AsciiTerrain.PAD) - Vector2.ONE / 16.0
	for i in _cells.size():
		var poly := PackedVector2Array()
		for p in _polygon(i):
			poly.append(WorldProjection.drawing_to_domestic(p) * Vector2(TileBaker.GRID) + shift)
		_fill(poly, i, at, size)
	var noise := TileBaker.cover_noise()
	var kinds: Array[String] = []
	var low := PackedByteArray()
	for k in at.size():
		var i := at[k]
		var tile := Vector2i(k % size.x, k / size.x) - AsciiTerrain.PAD
		var land := _is_land(i)
		kinds.append(TileBaker.lowland_kind(int(_cells[i]["biome"]), noise, tile.x, tile.y) if land else "sea")
		var metres := pow(float(_cells[i]["h"]) - 18.0, 2.0) * MapBaker.FEET if land else 0.0
		low.append(1 if metres < TileBaker.SAND_HEIGHT * MapBaker.MAX_HEIGHT_M else 0)
	TileBaker.add_coast(kinds, low, size)
	for r: Dictionary in rivers:
		if int(r["i"]) != KESLA and float(r.get("discharge", 0.0)) < MapDetails.RIVER_DISCHARGE:
			continue
		var line := PackedVector2Array()
		for c in r["cells"]:
			if int(c) >= 0 and int(c) < _cells.size():
				line.append(WorldProjection.drawing_to_domestic(_centre(int(c))))
		for tile in TileBaker.line_tiles(line):
			var p := tile + AsciiTerrain.PAD
			if TileBaker.in_grid(p, size) and _is_land(at[p.y * size.x + p.x]):
				kinds[p.y * size.x + p.x] = "river"
	var data := PackedByteArray()
	for kind in kinds:
		data.append(TileArt.KINDS.find(kind))
	Image.create_from_data(size.x, size.y, false, Image.FORMAT_L8, data).save_png(ProjectSettings.globalize_path(OUT_SURROUNDS))


func _anchors() -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(ANCHORS).split("\n").slice(1):
		var parts := line.strip_edges().split(",")
		if parts.size() >= 3:
			out.append({"region": parts[0], "town": parts[1], "cell": int(parts[2])})
	return out


func _write_geo(plan: Dictionary, kesla: Array, rivers: Array) -> void:
	var seats := {}
	var cities := []
	var town_cell := {}
	for a: Dictionary in _anchors():
		var cell: int = a["cell"]
		town_cell[String(a["town"])] = cell
		# Ostrena is Vetrenka's harbour town, not its regional seat.
		if String(a["town"]) == "Ostrena":
			continue
		seats[a["region"]] = _uv(_centre(cell))
		cities.append({"name": a["town"], "region": a["region"], "point": _uv(_centre(cell)),
			"capital": String(a["town"]) == String(plan["capital"])})
	# Key order is the baked region index (MapBaker, the region tests and
	# MapDetails read it): the established order, new regions last.
	var regions := {}
	for id in REGION_ORDER:
		regions[id] = seats[id]
	for t: Dictionary in plan.get("towns", []):
		town_cell[String(t["name"])] = int(t["cell"])
	var routes := []
	for r: Dictionary in plan["routes"]:
		routes.append({"kind": r["kind"], "points": _route(r["via"], town_cell, bool(r.get("any_land", false)))})
	var towns := []
	for t: Dictionary in plan.get("towns", []):
		var row := t.duplicate()
		row["point"] = _uv(_centre(int(t["cell"])))
		row.erase("cell")
		towns.append(row)
	var byroads := []
	for via: Array in plan.get("byroads", []):
		byroads.append(_route(via, town_cell, false))
	var details := {}
	for key in plan.get("details", {}):
		var shapes := []
		for s: Array in plan["details"][key]:
			# [site, rx, ry] or [site, value]; a site is a source cell id or a
			# drawing point [x, y] in miles. Written as [u, v, rest...].
			var site: Vector2 = Vector2(float(s[0][0]), float(s[0][1])) if s[0] is Array else _centre(int(s[0]))
			shapes.append(_uv(site) + s.slice(1))
		details[key] = shapes
	var mouth: Array = _uv(_centre(KESLA_MOUTH_WATER))
	if kesla.is_empty() or kesla[-1] != mouth:
		kesla.append(mouth)
	var geo := {
		"source": "Lorvaury export, seed 447853945 (tools/build_lorvaury.gd)",
		"frame_miles": [WorldProjection.FRAME.size.x, WorldProjection.FRAME.size.y],
		"extent_m": [snappedf(WorldProjection.FRAME.size.x * WorldProjection.METRES_PER_MILE, 1.0),
			snappedf(WorldProjection.FRAME.size.y * WorldProjection.METRES_PER_MILE, 1.0)],
		"regions": regions, "weights": plan.get("weights", {}), "anchors": _anchor_points(plan.get("anchors", {})),
		"cities": cities, "routes": routes, "ceasefire": _ceasefire(), "kesla": kesla, "rivers": rivers,
		"towns": towns, "byroads": byroads, "details": details,
	}
	var file := FileAccess.open(OUT_GEO, FileAccess.WRITE)
	file.store_string(JSON.stringify(geo, "  ", false))
	file.close()


func _anchor_points(anchors: Dictionary) -> Dictionary:
	var out := {}
	for id in anchors:
		var points := []
		# A source cell id, or a drawing point [x, y] in miles.
		for c in anchors[id]:
			points.append(_uv(Vector2(float(c[0]), float(c[1])) if c is Array else _centre(int(c))))
		out[id] = points
	return out


## A route through land cell centres between waypoints (town names or
## drawing points), shortest by distance. Home land only unless `any_land`.
func _route(via: Array, town_cell: Dictionary, any_land: bool) -> Array:
	var stops: Array[int] = []
	for w in via:
		stops.append(int(town_cell[w]) if w is String else _nearest_land(Vector2(float(w[0]), float(w[1]))))
	var out := []
	for s in stops.size() - 1:
		var path := _path(stops[s], stops[s + 1], any_land)
		for k in path.size():
			if out.is_empty() or k > 0:
				out.append(_uv(_centre(path[k])))
	return out


func _nearest_land(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in _cells.size():
		if _is_land(i) and _centre(i).distance_squared_to(p) < best_d:
			best_d = _centre(i).distance_squared_to(p)
			best = i
	return best


func _passable(i: int, any_land: bool) -> bool:
	return _is_land(i) and (any_land or String(_owner.get(i, "")) in ["ardenia", "vetrenka"])


func _path(from: int, to: int, any_land: bool) -> Array[int]:
	var best := {from: 0.0}
	var back := {}
	var open: Array = [[0.0, from]]
	while not open.is_empty():
		open.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var top: Array = open.pop_front()
		var i: int = top[1]
		if i == to:
			break
		if float(top[0]) > float(best[i]):
			continue
		for n in _cells[i]["c"]:
			var j := int(n)
			if not _passable(j, any_land) and j != to:
				continue
			var d := float(best[i]) + _centre(i).distance_to(_centre(j))
			if d < float(best.get(j, INF)):
				best[j] = d
				back[j] = i
				open.append([d, j])
	var path: Array[int] = [to]
	while path[-1] != from:
		if not back.has(path[-1]):
			push_error("no land route from cell %d to %d" % [from, to])
			return [from, to]
		path.append(int(back[path[-1]]))
	path.reverse()
	return path


## The ceasefire: the edges Vetrenka's cells share with Ardenia's, chained
## into one line in u/v (one source boundary for the line and the fill).
func _ceasefire() -> Array:
	var next := {}
	for i: int in _owner:
		if _owner[i] != "vetrenka":
			continue
		var ring: Array = _cells[i]["v"]
		for n in _cells[i]["c"]:
			if String(_owner.get(int(n), "")) != "ardenia":
				continue
			# JSON numbers arrive as floats: compare vertex ids as ints.
			var other := {}
			for w in _cells[int(n)]["v"]:
				other[int(w)] = true
			for k in ring.size():
				var a := int(ring[k])
				var b := int(ring[(k + 1) % ring.size()])
				if other.has(a) and other.has(b):
					next[a] = next.get(a, []) + [b]
					next[b] = next.get(b, []) + [a]
	var start := -1
	for v: int in next:
		if (next[v] as Array).size() == 1:
			start = v
			break
	if start < 0:
		push_error("the Vetrenka line has no end")
		return []
	var line := []
	var prev := -1
	var at := start
	while true:
		var p: Array = _verts[at]["p"]
		line.append(_uv(Vector2(float(p[0]), float(p[1]))))
		var step := -1
		for n: int in next[at]:
			if n != prev:
				step = n
				break
		if step < 0:
			break
		prev = at
		at = step
	if line.size() - 1 != _edge_count(next):
		push_error("the Vetrenka line is not one chain (%d of %d edges)" % [line.size() - 1, _edge_count(next)])
	return line


static func _edge_count(next: Dictionary) -> int:
	var n := 0
	for v in next:
		n += (next[v] as Array).size()
	return n / 2
