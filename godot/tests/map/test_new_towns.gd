extends SceneTree

## New towns appearing (living map): a hamlet that grows
## TOWN_PAST thousand people past its founding becomes a named town of more
## houses; a region that shrinks back loses the name. The growth step itself
## is read from GrowthLayers, not restated.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var first := GrowthLayers.HAMLET_FIRST_POPULATION
	var hamlet := (first + GrowthLayers.TOWN_PAST - 1.0) * GrowthLayers.POPULATION_RATIO
	var town := (first + GrowthLayers.TOWN_PAST) * GrowthLayers.POPULATION_RATIO
	t.equal(GrowthLayers._hamlet_houses(hamlet, 0), GrowthLayers.HAMLET_HOUSES, "just short of a town it is a full hamlet")
	t.truth(GrowthLayers._hamlet_houses(town, 0) > GrowthLayers.HAMLET_HOUSES, "past the line it grows beyond a hamlet")
	t.equal(GrowthLayers._hamlet_houses((first + 10000.0) * GrowthLayers.POPULATION_RATIO, 0), GrowthLayers.TOWN_HOUSES, "and stops at a town's size")

	var tiles := TileBaker.load_tiles()
	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var geo: MapGeometry = map._geo
	var id: String = geo.region_ids[0]
	var small := GrowthLayers.new_towns([{"id": id, "population": hamlet}], geo, tiles)
	var grown := GrowthLayers.new_towns([{"id": id, "population": town}], geo, tiles)
	t.equal(small.size(), 0, "a region of hamlets names no new town")
	t.equal(grown.size(), 1, "one more step of people names one")
	t.truth(grown[0]["name"] in GrowthLayers.NEW_TOWN_NAMES and grown[0]["point"] is Vector2, "with a name from the list and a place on the map")
	var site: Vector2i = GrowthLayers.hamlet_sites(0, geo, tiles)[0]
	t.truth((Vector2(site) + Vector2(0.5, 0.5)) / Vector2(TileBaker.GRID) == grown[0]["point"], "at the hamlet it grew from")
	var rebels := GrowthLayers.new_towns([{"id": id, "population": town, "control": "separatist"}], geo, tiles)
	t.equal(rebels.size(), 0, "separatist ground names no towns")

	map.apply_snapshot([{"id": id, "population": town}], "")
	var labelled := map._labels.towns.any(func(entry: Dictionary) -> bool: return entry["name"] == grown[0]["name"])
	t.truth(labelled, "the map labels the new town")
	map.apply_snapshot([{"id": id, "population": hamlet}], "")
	labelled = map._labels.towns.any(func(entry: Dictionary) -> bool: return entry["name"] == grown[0]["name"])
	t.truth(not labelled, "and drops the name when the region shrinks back")
	quit(t.finish())
