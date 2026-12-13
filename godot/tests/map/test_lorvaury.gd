extends SceneTree

## Both maps are Lorvaury, the Azgaar export, checked against its own tables:
## - every country's area and land borders on the world mask match
##   country-register.csv;
## - every town anchor lies on its owner on the world map and in its region on
##   the domestic map;
## - the two maps agree tile for tile at the Vetrenka headland, the
##   north-western Veldorian shore, the Kesla mouth and the eastern frontier;
## - 100 source units are 100 miles on both maps and on their distance bars;
## - the Kesla runs from Karsen past Vashtera and Brodets to Tavri and the sea.

const T = preload("res://scripts/native/testing/test_support.gd")
const REGISTER := "res://data/map/lorvaury/country-register.csv"
const ANCHORS := "res://data/map/lorvaury/domestic-anchors.csv"
## The register sums the export's cell-area field, which truncates each cell
## to whole square miles: the drawn polygons hold half a square mile more per
## cell on average (Ardenia and Vetrenka: 5,090 + 126 = 5,216). Rasterising at
## WORLD_SCALE pixels a mile then moves an area by under 1%.
const AREA_TOLERANCE := 0.01
const TRUNCATED_PER_CELL := 0.5
## Where the brief asks the two maps to agree (u/v boxes on the domestic frame).
const PROBES := {
	"the Vetrenka headland": Rect2(0.12, 0.08, 0.22, 0.30),
	"the north-western Veldorian shore": Rect2(0.26, 0.0, 0.30, 0.16),
	"the Kesla mouth": Rect2(0.42, 0.78, 0.16, 0.14),
	"the eastern land borders": Rect2(0.80, 0.25, 0.20, 0.45),
}
## Tile centres sampled on both maps: only those within a fraction of a mile
## of a coast or frontier can read differently (the world mask is 2.3 px a mile).
const AGREEMENT := 0.97
## Ardenia and Vetrenka: the register's 5,090 sq mi plus the truncation on 252 cells.
const HOME_MILES := 5090.0 + 0.5 * 252


func _initialize() -> void:
	var t := T.new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA))
	var ids: Array = data.keys()
	var mask := Image.load_from_file(ProjectSettings.globalize_path("res://assets/maps/world_ids.png"))
	mask.convert(Image.FORMAT_RGBA8)
	var owner_of := {}
	for id in ids:
		owner_of[Color.html(String(data[id]["colour"])).to_rgba32()] = String(id)
	var register := _register()
	_test_register(t, mask, owner_of, register)
	var geo := MapGeometry.load_world()
	var regions := Image.load_from_file(ProjectSettings.globalize_path("res://data/map/baked/region_ids.png"))
	regions.convert(Image.FORMAT_R8)
	_test_anchors(t, mask, owner_of, geo, regions)
	_test_agreement(t, mask, owner_of, geo, regions)
	_test_distances(t, geo)
	_test_kesla(t, mask, geo, regions)
	quit(t.finish())


func _register() -> Dictionary:
	var out := {}
	for line in FileAccess.get_file_as_string(REGISTER).split("\n").slice(1):
		var p := line.strip_edges().split(",")
		if p.size() == 5:
			var borders: Array = Array(p[4].split("|", false))
			borders.sort()
			out[p[0]] = {"cells": int(p[1]), "area": float(p[2]), "borders": borders}
	return out


static func _owner(mask: Image, owner_of: Dictionary, world: Vector2) -> String:
	var px := Vector2i(world.floor())
	if not Rect2i(Vector2i.ZERO, mask.get_size()).has_point(px):
		return ""
	var c := mask.get_pixelv(px)
	return "" if c.a8 == 0 else String(owner_of.get(c.to_rgba32(), "?"))


func _test_register(t, mask: Image, owner_of: Dictionary, register: Dictionary) -> void:
	t.equal(register.size(), 32, "the register lists 32 countries")
	t.equal(owner_of.size(), 32, "and the world has the same 32")
	var pixels := {}
	var touch := {}
	var w := mask.get_width()
	var data := mask.get_data()
	for y in mask.get_height() - 1:
		for x in w - 1:
			var i := y * w + x
			if data[i * 4 + 3] == 0:
				continue
			var a := data.decode_u32(i * 4)
			pixels[a] = int(pixels.get(a, 0)) + 1
			for j in [i + 1, i + w]:
				if data[j * 4 + 3] != 0 and data.decode_u32(j * 4) != a:
					var b := data.decode_u32(j * 4)
					touch[[mini(a, b), maxi(a, b)]] = true
	var by_key := {}
	for c: int in owner_of:
		# decode_u32 reads RGBA bytes little-endian; to_rgba32 packs R high.
		var col := Color.hex(c)
		by_key[(col.a8 << 24) | (col.b8 << 16) | (col.g8 << 8) | col.r8] = owner_of[c]
	var borders := {}
	for pair: Array in touch:
		var a: String = by_key[pair[0]]
		var b: String = by_key[pair[1]]
		borders[a] = borders.get(a, []) + [b]
		borders[b] = borders.get(b, []) + [a]
	var px_per_sq_mile := WorldProjection.WORLD_SCALE * WorldProjection.WORLD_SCALE
	for k: int in by_key:
		var id: String = by_key[k]
		var area := float(pixels.get(k, 0)) / px_per_sq_mile
		var want: float = float(register[id]["area"]) + TRUNCATED_PER_CELL * int(register[id]["cells"])
		t.truth(absf(area / want - 1.0) <= AREA_TOLERANCE, "%s's world area is the register's (%.0f vs %.0f sq mi)" % [id, area, want])
		var mine: Array = borders.get(id, [])
		mine.sort()
		t.equal(mine, register[id]["borders"], "%s has the register's land borders" % id)
	var home := float(pixels.get(_key_of(by_key, "ardenia"), 0) + pixels.get(_key_of(by_key, "vetrenka"), 0)) / px_per_sq_mile
	t.truth(absf(home / HOME_MILES - 1.0) <= AREA_TOLERANCE, "Ardenia and Vetrenka cover %.0f sq mi on the world map (%.0f)" % [HOME_MILES, home])


static func _key_of(by_key: Dictionary, id: String) -> int:
	for k: int in by_key:
		if by_key[k] == id:
			return k
	return 0


func _anchors() -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(ANCHORS).split("\n").slice(1):
		var p := line.strip_edges().split(",")
		if p.size() >= 5:
			out.append({"region": p[0], "town": p[1], "at": Vector2(float(p[3]), float(p[4]))})
	return out


func _test_anchors(t, mask: Image, owner_of: Dictionary, geo: MapGeometry, regions: Image) -> void:
	var anchors := _anchors()
	t.equal(anchors.size(), 13, "the plan sites 13 towns")
	for a: Dictionary in anchors:
		var country := "vetrenka" if a["region"] == "vetrenka" else "ardenia"
		t.equal(_owner(mask, owner_of, WorldProjection.drawing_to_world(a["at"])), country, "%s is %s on the world map" % [a["town"], country])
		var uv := WorldProjection.drawing_to_domestic(a["at"])
		t.equal(MapBaker.region_at_map(regions, geo, uv), String(a["region"]), "%s is in %s on the domestic map" % [a["town"], a["region"]])
	for c in geo.cities:
		var found := false
		for a: Dictionary in anchors:
			found = found or (a["town"] == c["name"] and WorldProjection.drawing_to_domestic(a["at"]).distance_to(c["point"]) < 1e-4)
		t.truth(found, "%s stands on its anchor" % c["name"])
	var ostrena := geo.towns.filter(func(x: Dictionary) -> bool: return x["name"] == "Ostrena")
	t.truth(ostrena.size() == 1 and MapBaker.region_at_map(regions, geo, ostrena[0]["point"]) == "vetrenka", "Ostrena, Jiraz's harbour, is in Vetrenka")


## What each map shows at a domestic point: water, foreign, ardenia or vetrenka.
static func _domestic_class(regions: Image, geo: MapGeometry, uv: Vector2) -> String:
	var px := Vector2i(clampi(int(uv.x * regions.get_width()), 0, regions.get_width() - 1), clampi(int(uv.y * regions.get_height()), 0, regions.get_height() - 1))
	var index := MapBaker.index_at(regions, px)
	if index == MapBaker.SEA_REGION:
		return ""
	if index == MapBaker.FOREIGN_REGION:
		return "foreign"
	return "vetrenka" if geo.region_ids[index] == "vetrenka" else "ardenia"


static func _world_class(mask: Image, owner_of: Dictionary, uv: Vector2) -> String:
	var id := _owner(mask, owner_of, WorldProjection.to_world(uv))
	return id if id in ["", "ardenia", "vetrenka"] else "foreign"


func _test_agreement(t, mask: Image, owner_of: Dictionary, geo: MapGeometry, regions: Image) -> void:
	var boxes := PROBES.duplicate()
	boxes["the whole frame"] = Rect2(0, 0, 1, 1)
	for name: String in boxes:
		var box: Rect2 = boxes[name]
		var same := 0
		var total := 0
		var kinds := {}
		for ty in TileBaker.GRID.y:
			for tx in TileBaker.GRID.x:
				var uv := (Vector2(tx, ty) + Vector2(0.5, 0.5)) / Vector2(TileBaker.GRID)
				if not box.has_point(uv):
					continue
				var d := _domestic_class(regions, geo, uv)
				total += 1
				kinds[d] = true
				same += 1 if d == _world_class(mask, owner_of, uv) else 0
		t.truth(total > 0 and float(same) / total >= AGREEMENT, "the two maps agree at %s (%d of %d tiles)" % [name, same, total])
		if name != "the whole frame":
			t.truth(kinds.size() >= 2, "and %s holds a coast or a frontier to agree on (%s)" % [name, kinds.keys()])
	# The ceasefire line is Vetrenka's own edge: just either side of each
	# segment the domestic map reads Vetrenka and Ardenia.
	var crossings := 0
	for i in geo.ceasefire.size() - 1:
		var a := geo.ceasefire[i]
		var b := geo.ceasefire[i + 1]
		var mid := (a + b) / 2.0
		var n := Vector2(b - a).orthogonal().normalized() * 0.004
		var sides := [_domestic_class(regions, geo, mid + n), _domestic_class(regions, geo, mid - n)]
		crossings += 1 if sides.has("vetrenka") and sides.has("ardenia") else 0
	t.truth(crossings >= geo.ceasefire.size() - 3, "the ceasefire line is Vetrenka's edge with Ardenia (%d of %d segments)" % [crossings, geo.ceasefire.size() - 1])
	var vetrenka := 0
	var home := 0
	for b in regions.get_data():
		if b < geo.region_ids.size():
			home += 1
			vetrenka += 1 if geo.region_ids[b] == "vetrenka" else 0
	var px_mile := float(regions.get_width()) / WorldProjection.FRAME.size.x
	var miles := home / (px_mile * px_mile)
	t.truth(absf(miles / HOME_MILES - 1.0) <= AREA_TOLERANCE, "the domestic map holds the same %.0f sq mi (%.0f)" % [HOME_MILES, miles])
	t.near(float(vetrenka) / home, 549.0 / 5090.0, 0.01, "Vetrenka is its 549 sq mi of it (%.3f)" % (float(vetrenka) / home))


func _test_distances(t, geo: MapGeometry) -> void:
	t.near(WorldProjection.WORLD_SCALE * WorldProjection.DRAWING.x, float(WorldProjection.WORLD_SIZE.x), 1e-6, "the world map is the whole drawing")
	var a := Vector2(800.0, 300.0)
	var b := a + Vector2(100.0, 0.0)
	t.near(WorldProjection.drawing_to_world(a).distance_to(WorldProjection.drawing_to_world(b)), 100.0 * WorldProjection.WORLD_SCALE, 1e-4,
		"100 source units are 100 miles of world pixels")
	var tiles := (WorldProjection.drawing_to_domestic(b) - WorldProjection.drawing_to_domestic(a)) * Vector2(TileBaker.GRID)
	t.near(tiles.length() * WorldProjection.miles_per_tile(), 100.0, 1e-4, "and 100 miles of domestic tiles (%.1f tiles)" % tiles.length())
	var down := (WorldProjection.drawing_to_domestic(a + Vector2(0, 100)) - WorldProjection.drawing_to_domestic(a)) * Vector2(TileBaker.GRID)
	t.near(down.length(), tiles.length(), 1e-3, "the domestic tiles are square in miles")
	# Two anchors the export puts a known distance apart, read back off both maps.
	var karsen := Vector2(881.17, 295.36)
	var vashtera := Vector2(857.0, 296.41)
	var source := karsen.distance_to(vashtera)
	var domestic := Vector2.ZERO
	for c in geo.cities:
		if c["name"] == "Karsen":
			domestic += Vector2(c["point"])
		elif c["name"] == "Vashtera":
			domestic -= Vector2(c["point"])
	t.near((domestic * WorldProjection.FRAME.size).length(), source, 0.01, "Karsen to Vashtera reads %.1f miles on the domestic map" % source)
	for px_per_mile in [0.15, 0.6, 2.3, 8.0, 30.0]:
		var miles := ScaleBar.miles_for(px_per_mile)
		t.truth(miles * px_per_mile <= ScaleBar.TARGET_PX, "the distance bar fits its corner at %.2f px a mile (%d mi)" % [px_per_mile, miles])
		var next := ScaleBar.STEPS.find(miles) + 1
		t.truth(next >= ScaleBar.STEPS.size() or ScaleBar.STEPS[next] * px_per_mile > ScaleBar.TARGET_PX, "and is the longest round distance that does")


func _test_kesla(t, mask: Image, geo: MapGeometry, regions: Image) -> void:
	var order := []
	for town in ["Karsen", "Vashtera", "Brodets", "Tavri"]:
		var at := Vector2.ZERO
		for c in geo.cities:
			if c["name"] == town:
				at = c["point"]
		var best := -1
		for i in geo.kesla.size():
			if geo.kesla[i].distance_to(at) < 1e-4:
				best = i
		t.truth(best >= 0, "the Kesla passes %s" % town)
		order.append(best)
	var sorted := order.duplicate()
	sorted.sort()
	t.equal(order, sorted, "downstream: Karsen, Vashtera, Brodets, Tavri")
	var mouth := geo.kesla[geo.kesla.size() - 1]
	t.equal(_domestic_class(regions, geo, mouth), "", "it ends in the sea on the domestic map")
	t.equal(_owner(mask, {}, WorldProjection.to_world(mouth)), "", "and on the world map")
	var tavri: Vector2 = geo.kesla[order[3]]
	t.equal(_domestic_class(regions, geo, tavri), "ardenia", "Tavri is the last Ardenian land on it")
	var upstream := geo.kesla[0]
	t.truth(upstream.x > 0.9, "and it comes in from Merova in the east (u %.2f)" % upstream.x)
