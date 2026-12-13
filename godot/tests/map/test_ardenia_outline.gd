extends SceneTree

## The baked domestic map takes Ardenia's shape from the Lorvaury export's own
## cells and keeps as many of the established region
## borders as the town siting allows, with the rest named.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
## The borders recorded for the twelve regions.
const ESTABLISHED := [
	"anera|karsen", "anera|orvena", "anera|vashtera", "anera|vetrenka", "darev|kostrel",
	"darev|zavost", "karsen|vashtera", "karsen|zavost", "kelvet|lower_kesla", "kelvet|orvena",
	"kelvet|sela", "kostrel|mining_basin", "kostrel|sela", "kostrel|zavost", "lower_kesla|orvena",
	"lower_kesla|sela", "mining_basin|sela", "orvena|sela", "orvena|vashtera", "orvena|vetrenka",
	"sela|vashtera", "sela|zavost", "vashtera|zavost",
]
## Established borders the Lorvaury siting cannot keep without corridor
## regions: Karsen sits between the capital and Zavost; Sela's town lies west
## of the Kesla while Kostrel holds the far south-east; Lower Kesla's band
## along the estuary separates Sela from Kelvet's coast.
const NOT_HELD := ["kelvet|sela", "kostrel|sela", "vashtera|zavost"]
## Borders the new geography adds: Karsen's town is on the river with Sela's
## band across it, and the Mining Basin reaches Zavost and Lower Kesla.
const ADDED := ["karsen|sela", "lower_kesla|mining_basin", "mining_basin|zavost"]
## Ardenia's land is the export's: low country (cells of height 20-36, under
## about 100 m) of tropical seasonal forest and savanna. Fields round the
## twelve towns take much of the forest cells, so a fifth stays wooded.
const MIN_FOREST_SHARE := 0.2
const ASPECT_TOLERANCE := 0.03
## The baked Vetrenka share against the export's (about 0.108; the painted
## map's was 0.117 with a 40% band).
const SHARE_TOLERANCE := 0.05
## Probe distances off the ceasefire line, in baked pixels.
const CEASEFIRE_OFFSETS := [2.5, 4.0]


func _initialize() -> void:
	var t = TestSupportScript.new()
	var geo := MapGeometry.load_world()
	var regions := Image.load_from_file(ProjectSettings.globalize_path("res://data/map/baked/region_ids.png"))
	regions.convert(Image.FORMAT_R8)
	var counts := {}
	for b in regions.get_data():
		if b < geo.region_ids.size():
			counts[b] = int(counts.get(b, 0)) + 1
	for i in geo.region_ids.size():
		t.truth(counts.has(i), "%s is present in the baked map" % geo.region_ids[i])
	for id in geo.region_ids:
		t.equal(MapBaker.region_at_map(regions, geo, geo.seeds[id]), id, "%s's town lies inside %s" % [id, id])
	var pairs: Array = MapBaker.adjacent_pairs(regions, geo).keys()
	pairs.sort()
	var expected: Array = ESTABLISHED.filter(func(p: String) -> bool: return not NOT_HELD.has(p))
	expected.append_array(ADDED)
	expected.sort()
	t.equal(pairs, expected, "the region borders are the established ones, less the three the siting cannot keep, plus three new")
	var kept := ESTABLISHED.filter(func(p: String) -> bool: return pairs.has(p)).size()
	t.equal(kept, ESTABLISHED.size() - NOT_HELD.size(), "%d of the %d established borders hold" % [kept, ESTABLISHED.size()])
	for p in NOT_HELD:
		t.truth(not pairs.has(p), "%s is named as not held, and is not" % p)
	var box := Rect2i()
	var first := true
	var bytes := regions.get_data()
	for i in bytes.size():
		if bytes[i] < geo.region_ids.size():
			var p := Vector2i(i % regions.get_width(), i / regions.get_width())
			box = Rect2i(p, Vector2i.ONE) if first else box.expand(p)
			first = false
	var aspect := float(box.size.x) / box.size.y
	var reference := _source_aspect()
	t.truth(absf(aspect / reference - 1.0) <= ASPECT_TOLERANCE, "the land box has the export's Ardenia+Vetrenka aspect (%.3f vs %.3f)" % [aspect, reference])
	_check_tile_grid(t, geo, aspect)
	_check_ceasefire_sides(t, geo, regions)
	var land := 0
	for i in counts:
		land += int(counts[i])
	var share := float(counts.get(geo.region_ids.find("vetrenka"), 0)) / maxi(land, 1)
	var want := _source_vetrenka_share()
	t.truth(absf(share / want - 1.0) <= SHARE_TOLERANCE, "Vetrenka holds its share of the export's land (%.4f vs %.4f)" % [share, want])
	quit(t.finish())


## Either side of every ceasefire segment, a few baked pixels off the line:
## Vetrenka on one side, Anera or Orvena on the other. The region border is the
## line itself, not a rounding of it.
func _check_ceasefire_sides(t, geo: MapGeometry, regions: Image) -> void:
	var px := 1.0 / float(MapBaker.RESOLUTION.x)
	var straddle := 0
	var probes := 0
	var other := {}
	var one_side := 0
	for i in geo.ceasefire.size() - 1:
		var a: Vector2 = geo.ceasefire[i]
		var b: Vector2 = geo.ceasefire[i + 1]
		var mid := (a + b) / 2.0
		var n := (b - a).orthogonal().normalized() * px
		for off: float in CEASEFIRE_OFFSETS:
			var left := MapBaker.region_at_map(regions, geo, mid + n * off)
			var right := MapBaker.region_at_map(regions, geo, mid - n * off)
			probes += 1
			if (left == "vetrenka") != (right == "vetrenka"):
				straddle += 1
				other[right if left == "vetrenka" else left] = true
		# The other branch: two probes on the same side do not straddle.
		var near := MapBaker.region_at_map(regions, geo, mid + n * float(CEASEFIRE_OFFSETS[0]))
		var far := MapBaker.region_at_map(regions, geo, mid + n * float(CEASEFIRE_OFFSETS[1]))
		one_side += 1 if (near == "vetrenka") == (far == "vetrenka") else 0
	t.truth(probes > 0 and straddle == probes, "every ceasefire probe has Vetrenka on exactly one side (%d of %d)" % [straddle, probes])
	var others: Array = other.keys()
	others.sort()
	t.equal(others, ["anera", "orvena"], "and Anera or Orvena on the other")
	t.equal(one_side, geo.ceasefire.size() - 1, "while two probes on the same side agree")


## Vetrenka's share of Ardenia and Vetrenka's land, from the export's cell
## polygons (any linear scale; the register's areas truncate each cell).
func _source_vetrenka_share() -> float:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapBaker.SOURCE))
	var area := {"ardenia": 0.0, "vetrenka": 0.0}
	for c: Dictionary in doc["cells"]:
		var owner := String(c["owner"])
		if not area.has(owner) or bool(c["lake"]) or int(c["h"]) < 20:
			continue
		var ring: Array = c["poly"]
		var sum := 0.0
		for k in ring.size():
			var p: Array = ring[k]
			var q: Array = ring[(k + 1) % ring.size()]
			sum += float(p[0]) * float(q[1]) - float(q[0]) * float(p[1])
		area[owner] += absf(sum) / 2.0
	return area["vetrenka"] / maxf(area["ardenia"] + area["vetrenka"], 0.0001)


## The drawn map is the tile grid, not the bake: its land mask keeps the
## bake's aspect, and the land reads as the export's low tropical country.
func _check_tile_grid(t, geo: MapGeometry, baked_aspect: float) -> void:
	var tiles := TileBaker.load_tiles()
	var kinds: PackedByteArray = tiles["kinds"]
	var box := Rect2i()
	var land := 0
	var tally := {}
	for y in TileBaker.GRID.y:
		for x in TileBaker.GRID.x:
			if TileBaker.region_at_tile(tiles, Vector2i(x, y)) >= geo.region_ids.size():
				continue
			box = Rect2i(x, y, 1, 1) if land == 0 else box.expand(Vector2i(x + 1, y + 1))
			land += 1
			var kind := TileArt.KINDS[kinds[y * TileBaker.GRID.x + x]]
			tally[kind] = int(tally.get(kind, 0)) + 1
	var aspect := float(box.size.x) / box.size.y
	t.truth(absf(aspect / baked_aspect - 1.0) <= ASPECT_TOLERANCE, "the drawn tile grid keeps the bake's land aspect (%.3f vs %.3f)" % [aspect, baked_aspect])
	t.equal(int(tally.get("mountain", 0)) + int(tally.get("snow", 0)), 0, "no mountains: the export's Ardenia is low country")
	var forest := float(tally.get("forest", 0)) / maxi(land, 1)
	t.truth(forest >= MIN_FOREST_SHARE, "its seasonal forest covers at least a fifth of the land (%.0f%%)" % (forest * 100.0))
	t.truth(int(tally.get("fallow", 0)) > 0 and int(tally.get("grass", 0)) > 0, "and its savanna reads as open grass and dry fallow (%d, %d tiles)" % [tally.get("grass", 0), tally.get("fallow", 0)])


## Ardenia and Vetrenka's polygons in the export, measured in miles (the
## domestic pixels are square in miles, so this is the bake's aspect too).
func _source_aspect() -> float:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapBaker.SOURCE))
	var box := Rect2()
	var first := true
	for c: Dictionary in doc["cells"]:
		if not String(c["owner"]) in ["ardenia", "vetrenka"]:
			continue
		for p: Array in c["poly"]:
			var at := Vector2(float(p[0]), float(p[1])) * WorldProjection.FRAME.size
			box = Rect2(at, Vector2.ZERO) if first else box.expand(at)
			first = false
	return box.size.x / box.size.y
