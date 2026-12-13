extends SceneTree

## MapBaker bakes the domestic map from the Lorvaury export's cells
## (data/map/lorvaury/domestic.json): relief from the export's heights, the
## towns in their regions, closed outlines and smooth borders. Which regions
## border which is test_ardenia_outline's.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
## The export's Ardenian cells stand at heights 20-36: (h - 18)^2 feet, so a
## few metres to about 100 m, plus the bake's few metres of grain.
const LOWLAND_CEILING_M := 120.0
## The regions on the sea, from the export's coast: the same three as the
## established canon (Lower Kesla reaches the estuary through Kelvet).
const COASTAL := ["kelvet", "orvena", "vetrenka"]


func _initialize() -> void:
	var t = TestSupportScript.new()
	var geo := MapGeometry.load_world()
	var height := MapBaker.bake_height(geo)
	t.equal(Vector2i(height.get_width(), height.get_height()), MapBaker.RESOLUTION, "the heightmap is the baked resolution")
	t.equal(MapBaker.bake_height(geo).get_data(), height.get_data(), "baking is deterministic")

	var highest := 0.0
	var wet := 0
	var wrong_sea := 0
	for y in range(0, MapBaker.RESOLUTION.y, 4):
		for x in range(0, MapBaker.RESOLUTION.x, 4):
			var m := height.get_pixel(x, y).r
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(MapBaker.RESOLUTION)
			if MapBaker.is_sea(uv.x, uv.y):
				wet += 1
				wrong_sea += 1 if m >= 0.0 else 0
			elif MapBaker.is_ardenia(uv.x, uv.y):
				highest = maxf(highest, m)
				wrong_sea += 1 if m <= 0.0 else 0
	t.truth(wet > 0 and wrong_sea == 0, "the sea lies below sea level and the land above it (%d wrong)" % wrong_sea)
	t.truth(highest > 30.0 and highest <= LOWLAND_CEILING_M, "Ardenia is the export's lowland, highest %.0f m" % highest)
	t.truth(_at(height, geo, "Haldovo") > _at(height, geo, "Tavri") + 20.0, "the Haldovo rise stands above the Kesla mouth (%.0f m vs %.0f m)" % [_at(height, geo, "Haldovo"), _at(height, geo, "Tavri")])

	var regions := MapBaker.bake_regions(geo, height)
	for id in geo.region_ids:
		t.equal(MapBaker.region_at_map(regions, geo, geo.seeds[id]), id, "%s's seed lies inside %s" % [id, id])
	for c in geo.cities:
		t.equal(MapBaker.region_at_map(regions, geo, c["point"]), c["region"], "%s lies in %s" % [c["name"], c["region"]])
	t.equal(MapBaker.region_at_map(regions, geo, geo.kesla[geo.kesla.size() - 1]), "", "the sea at the Kesla mouth belongs to no region")
	for id in geo.region_ids:
		t.truth(_is_contiguous(regions, geo.region_ids.find(id)), "%s is one connected territory" % id)

	var borders := MapBaker.trace_borders(regions, geo)
	t.truth(borders["national"].size() >= 1, "the national border is traced")
	t.truth(borders["internal"].size() >= 8, "every internal border is traced")
	t.truth(borders["ceasefire"].size() >= 1, "the ceasefire line is traced separately from ordinary borders")
	var line: PackedVector2Array = borders["national"][0]
	t.truth(line[0].distance_to(line[line.size() - 1]) < 0.01, "the national border closes on itself")
	t.truth(_max_turn(line) < deg_to_rad(80.0), "borders are smooth curves, not pixel staircases")

	var outlines := MapBaker.trace_outlines(regions, geo)
	t.equal(outlines.size(), geo.region_ids.size(), "every region has an outline")
	t.equal(geo.region_ids.size(), 12, "twelve regions: the ten plus Lower Kesla and the Southern Mining Basin")
	for id in geo.region_ids:
		var ring: PackedVector2Array = outlines.get(id, PackedVector2Array())
		t.truth(ring.size() > 3 and ring[0] == ring[ring.size() - 1], "%s's outline is a closed ring" % id)
		t.truth(Geometry2D.is_point_in_polygon(geo.seeds[id], ring), "%s's seed lies inside its outline" % id)

	t.equal(_coastal(regions, geo), COASTAL, "only Vetrenka, Orvena and Kelvet touch the sea")
	quit(t.finish())


static func _coastal(regions: Image, geo: MapGeometry) -> Array:
	var data := regions.get_data()
	var w := MapBaker.RESOLUTION.x
	var found := {}
	for y in range(1, MapBaker.RESOLUTION.y - 1):
		for x in range(1, w - 1):
			var a := data[y * w + x]
			if a >= geo.region_ids.size():
				continue
			for q in [y * w + x + 1, y * w + x - 1, (y + 1) * w + x, (y - 1) * w + x]:
				if data[q] == MapBaker.SEA_REGION:
					found[geo.region_ids[a]] = true
	var out := found.keys()
	out.sort()
	return out


static func _max_row(img: Image, y: int) -> float:
	var best := -INF
	for x in img.get_width():
		best = maxf(best, img.get_pixel(x, y).r)
	return best


static func _is_contiguous(img: Image, index: int) -> bool:
	var start := Vector2i(-1, -1)
	var count := 0
	for y in img.get_height():
		for x in img.get_width():
			if int(round(img.get_pixel(x, y).r * 255.0)) == index:
				count += 1
				if start.x < 0:
					start = Vector2i(x, y)
	if count == 0:
		return false
	var seen := {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height() or seen.has(q):
				continue
			if int(round(img.get_pixel(q.x, q.y).r * 255.0)) == index:
				seen[q] = true
				stack.append(q)
	return seen.size() == count


static func _max_turn(line: PackedVector2Array) -> float:
	var worst := 0.0
	for i in range(1, line.size() - 1):
		var a := (line[i] - line[i - 1]).normalized()
		var b := (line[i + 1] - line[i]).normalized()
		worst = maxf(worst, absf(a.angle_to(b)) if a != Vector2.ZERO and b != Vector2.ZERO else 0.0)
	return absf(worst)


static func _at(height: Image, geo: MapGeometry, town: String) -> float:
	for c in geo.cities:
		if c["name"] == town:
			return height.get_pixelv(Vector2i(Vector2(c["point"]) * Vector2(MapBaker.RESOLUTION))).r
	return NAN
