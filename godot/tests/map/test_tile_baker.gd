extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const WATER := ["deep_sea", "sea", "shallows"]
const LOWER_LAND_ROW := 60


func _initialize() -> void:
	var t = TestSupportScript.new()
	var geo := MapGeometry.load_world()
	var height: Image = load("res://data/map/baked/height.exr").get_image()
	var regions: Image = load("res://data/map/baked/region_ids.png").get_image()
	var data := TileBaker.bake(height, regions, geo)
	var again := TileBaker.bake(height, regions, geo)
	t.equal(data["kinds"], again["kinds"], "two bakes give identical kinds")
	t.equal(data["variants"], again["variants"], "two bakes give identical variants")
	t.equal(data["regions"], again["regions"], "two bakes give identical regions")

	var cells := TileBaker.GRID.x * TileBaker.GRID.y
	t.equal(data["grid"], [168, 100], "the grid is 168 by 100")
	t.equal(data["kinds"].size(), cells, "one kind per tile")
	t.equal(data["regions"].size(), cells, "one region per tile")
	t.equal(data["variants"].size(), cells, "one variant per tile")

	var kinds: PackedByteArray = data["kinds"]
	var invalid := 0
	for k in kinds:
		if k >= TileArt.KINDS.size():
			invalid += 1
	t.equal(invalid, 0, "every kind index is valid")
	for v in data["variants"]:
		if v >= TileArt.VARIANTS:
			invalid += 1
	t.equal(invalid, 0, "every variant index is valid")

	for c in geo.cities:
		var cell := Vector2i(Vector2(c["point"]) * Vector2(TileBaker.GRID))
		t.equal(TileBaker.region_at_tile(data, cell), geo.region_ids.find(c["region"]), "%s's tile is in %s" % [c["name"], c["region"]])
		t.truth(_kind(data, cell) not in WATER, "%s's tile is land" % c["name"])

	var snow_top := 0
	var snow_low := 0
	var shallows_bad := 0
	var sand_bad := 0
	var land := 0
	var counts := {}
	for y in TileBaker.GRID.y:
		for x in TileBaker.GRID.x:
			var kind := _kind(data, Vector2i(x, y))
			counts[kind] = counts.get(kind, 0) + 1
			if kind not in WATER:
				land += 1
			if kind == "snow":
				if y < TileBaker.GRID.y / 4:
					snow_top += 1
				if y >= LOWER_LAND_ROW:
					snow_low += 1
			if kind == "shallows" and not _open_sea_within(data, x, y, 4) and not _open_sea_by_water(data, Vector2i(x, y), INLET_REACH):
				shallows_bad += 1
			if kind == "sand" and not _touches(data, x, y, ["shallows"]):
				sand_bad += 1
	t.equal(snow_top + snow_low, 0, "no snow: the frame is the export's lowland")
	t.equal(shallows_bad, 0, "every shallows tile lies within 4 tiles of open sea, or up an inlet that reaches it (the Tavri estuary, the Selvara bay)")
	t.equal(sand_bad, 0, "every sand tile neighbours shallows")
	_check_inlet_rule(t)

	var forest: float = counts.get("forest", 0) / float(land)
	var farm: float = counts.get("farm", 0) / float(land)
	var high: float = (counts.get("mountain", 0) + counts.get("snow", 0)) / float(land)
	t.truth(forest >= 0.10 and forest <= 0.30, "forest share %.3f is 0.10-0.30" % forest)
	t.truth(farm >= 0.06 and farm <= 0.25, "farm share %.3f is 0.06-0.25" % farm)
	t.equal(high, 0.0, "and no mountains (the export's Ardenia stands under about 100 m)")

	var wrong := 0
	for cell in TileBaker.line_tiles(geo.kesla):
		# The Kesla comes in from Merova beyond the frame's eastern edge.
		if not TileBaker.in_grid(cell):
			continue
		var kind := _kind(data, cell)
		if kind != "river" and kind not in WATER:
			wrong += 1
	t.equal(wrong, 0, "the Kesla is river wherever it is not sea")

	t.equal(TileBaker.load_tiles("res://data/map/baked/missing_tiles.json"), {}, "a missing tile file loads as empty")
	var path := "user://tiles_test.json"
	TileBaker.save(data, path)
	var loaded := TileBaker.load_tiles(path)
	t.equal(loaded["kinds"], data["kinds"], "saved kinds round-trip")
	t.equal(loaded["regions"], data["regions"], "saved regions round-trip")
	t.equal(loaded["variants"], data["variants"], "saved variants round-trip")
	DirAccess.remove_absolute(path)
	t.equal(TileBaker.region_at_tile(data, Vector2i(-1, 0)), MapBaker.SEA_REGION, "left of the grid is sea")
	t.equal(TileBaker.region_at_tile(data, TileBaker.GRID), MapBaker.SEA_REGION, "past the grid is sea")
	t.equal(TileBaker.region_at_tile({"regions": PackedByteArray([1, 2])}, Vector2i(5, 5)), MapBaker.SEA_REGION, "a short array is sea")
	t.equal(TileBaker.region_at_tile({}, Vector2i(0, 0)), MapBaker.SEA_REGION, "empty data is sea")
	var temp := "user://tiles_bad.json"
	var truncated := {"grid": data["grid"], "kinds": data["kinds"].slice(0, 100), "regions": data["regions"], "variants": data["variants"]}
	TileBaker.save(truncated, temp)
	t.equal(TileBaker.load_tiles(temp), {}, "truncated kinds load as empty")
	TileBaker.save({"grid": [10, 10], "kinds": data["kinds"], "regions": data["regions"], "variants": data["variants"]}, temp)
	t.equal(TileBaker.load_tiles(temp), {}, "a wrong grid loads as empty")
	var bad_kinds: PackedByteArray = data["kinds"].duplicate()
	bad_kinds[0] = TileArt.KINDS.size()
	TileBaker.save({"grid": data["grid"], "kinds": bad_kinds, "regions": data["regions"], "variants": data["variants"]}, temp)
	t.equal(TileBaker.load_tiles(temp), {}, "an out-of-range kind loads as empty")
	DirAccess.remove_absolute(temp)
	t.equal(TileBaker.save(data, "user://"), false, "saving to a directory fails")
	t.equal(TileBaker.save(data, "user://tiles_ok.json"), true, "saving to a file succeeds")
	DirAccess.remove_absolute("user://tiles_ok.json")
	var committed := TileBaker.load_tiles()
	t.equal(committed.get("kinds", PackedByteArray()), data["kinds"], "the committed tiles match a fresh bake")
	quit(t.finish())


func _kind(data: Dictionary, cell: Vector2i) -> String:
	return TileArt.KINDS[data["kinds"][cell.y * TileBaker.GRID.x + cell.x]]


func _touches(data: Dictionary, x: int, y: int, names: Array) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = Vector2i(x, y) + d
		if n.x >= 0 and n.y >= 0 and n.x < TileBaker.GRID.x and n.y < TileBaker.GRID.y and _kind(data, n) in names:
			return true
	return false


func _open_sea_within(data: Dictionary, x: int, y: int, reach: int) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var n := Vector2i(x + dx, y + dy)
			if n.x >= 0 and n.y >= 0 and n.x < TileBaker.GRID.x and n.y < TileBaker.GRID.y and _kind(data, n) in ["sea", "deep_sea"]:
				return true
	return false


## How far up an inlet (the Kesla estuary, the Selvara bay) shallow water may
## run, in tiles of water, from open sea. Still no shallow pool inland.
const INLET_REACH := 20


## Both branches of the inlet allowance on a made-up grid of grass: a shallow
## pool cut off by land fails, an inlet joined to sea passes, and one longer
## than INLET_REACH fails.
func _check_inlet_rule(t) -> void:
	var grass := TileArt.KINDS.find("grass")
	var shallows := TileArt.KINDS.find("shallows")
	var sea := TileArt.KINDS.find("sea")
	var w := TileBaker.GRID.x
	var kinds := PackedByteArray()
	kinds.resize(w * TileBaker.GRID.y)
	kinds.fill(grass)
	kinds[50 * w + 40] = shallows
	for x in range(60, 70):
		kinds[50 * w + x] = shallows
	kinds[50 * w + 70] = sea
	for x in range(80, 80 + INLET_REACH + 5):
		kinds[70 * w + x] = shallows
	kinds[70 * w + 80 + INLET_REACH + 5] = sea
	var data := {"kinds": kinds}
	t.truth(not _open_sea_by_water(data, Vector2i(40, 50), INLET_REACH), "a shallow pool cut off by land is not an inlet")
	t.truth(_open_sea_by_water(data, Vector2i(60, 50), INLET_REACH), "an inlet ten tiles up from the sea is")
	t.truth(not _open_sea_by_water(data, Vector2i(80, 70), INLET_REACH), "one longer than the reach is not")


func _open_sea_by_water(data: Dictionary, start: Vector2i, reach: int) -> bool:
	var seen := {start: 0}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		# Water at the frame's edge runs on beyond it to the open sea.
		if _kind(data, c) in ["sea", "deep_sea"] or c.x == 0 or c.y == 0 or c.x == TileBaker.GRID.x - 1 or c.y == TileBaker.GRID.y - 1:
			return true
		if int(seen[c]) >= reach:
			continue
		for d in TileBaker.SIDES:
			var n: Vector2i = c + d
			if n.x >= 0 and n.y >= 0 and n.x < TileBaker.GRID.x and n.y < TileBaker.GRID.y and not seen.has(n) and _kind(data, n) in ["sea", "deep_sea", "shallows"]:
				seen[n] = int(seen[c]) + 1
				queue.append(n)
	return false
