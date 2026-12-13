extends SceneTree

## Cities agree between lore and map: every lore city
## is drawn, as a city or a named town; the towns that grow with development
## take names vetted by hand, none of them a lore place or a country,
## nor one of the seven it replaced for sounding like one.

const T = preload("res://scripts/native/testing/test_support.gd")
const GEOGRAPHY := "res://data/native/lore/geography.json"
const RETIRED := ["Morva", "Kosta", "Kalin", "Zelin", "Ilova", "Velmo", "Rudny"]


func _initialize() -> void:
	var t := T.new()
	var lore: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GEOGRAPHY))
	var drawn := {}
	for city in MapGeometry.load_world().cities:
		drawn[String(city["name"])] = true
	for town in MapDetails.TOWNS:
		drawn[String(town["name"])] = true
	var lore_names := {}
	for city in lore.get("cities", []):
		var names := String(city["name"]).split(" / ")
		for name in names:
			lore_names[name] = true
		t.truth(Array(names).any(func(n: String) -> bool: return drawn.has(n)), "lore city %s is on the map" % city["name"])
	t.truth(not lore_names.is_empty(), "the lore lists cities")
	var countries := {}
	for id in (JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA)) as Dictionary):
		countries[String(id).capitalize()] = true
	for name in GrowthLayers.NEW_TOWN_NAMES:
		t.truth(not lore_names.has(name) and not drawn.has(name), "%s is no lore city or drawn town" % name)
		t.truth(not countries.has(name), "%s is no country" % name)
		t.truth(not RETIRED.has(name), "%s is not a retired name" % name)
	t.equal(GrowthLayers.NEW_TOWN_NAMES.size(), 20, "twenty names, one per hamlet slot as before")
	quit(t.finish())
