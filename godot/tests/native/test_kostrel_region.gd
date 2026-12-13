extends SceneTree

## Kostrel, the tenth region, end to end: a map region with its canon borders,
## a sim region with households and party support, a line in an election's
## regional breakdown, and population shares that still sum to one.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_map(t)
	_test_sim(t)
	quit(t.finish())


func _test_map(t) -> void:
	var geo := MapGeometry.load_world()
	t.truth(geo.region_ids.has("kostrel"), "the world file defines Kostrel")
	var rovets: Array = geo.cities.filter(func(c: Dictionary) -> bool: return c["name"] == "Rovets")
	t.equal(rovets.size(), 1, "Rovets is a city on the map")
	t.equal(String(rovets[0]["region"]) if not rovets.is_empty() else "", "kostrel", "and it is Kostrel's city")
	var regions := Image.load_from_file(ProjectSettings.globalize_path("res://data/map/baked/region_ids.png"))
	regions.convert(Image.FORMAT_R8)
	var pairs := MapBaker.adjacent_pairs(regions, geo)
	var kostrel_pairs: Array = pairs.keys().filter(func(p: String) -> bool: return p.split("|").has("kostrel"))
	kostrel_pairs.sort()
	# Lorvaury (22 Nov 2026): the canon kostrel|sela border is not held (Sela's
	# town lies west of the Kesla; see test_ardenia_outline's NOT_HELD).
	t.equal(kostrel_pairs, ["darev|kostrel", "kostrel|mining_basin", "kostrel|zavost"], "the baked map gives Kostrel its borders: Darev, Zavost and the Mining Basin")
	t.truth(not pairs.has("darev|sela"), "Kostrel now stands between the Sela and Darev")
	t.equal(MapBaker.region_at_map(regions, geo, geo.seeds["kostrel"]), "kostrel", "Kostrel's seed lies inside it")
	# Rovets holds the south-eastern frontier where the Kesla comes in from
	# Merova: the first town on the river, and Kostrel touches the frontier.
	var first := ""
	var first_at := INF
	for c in geo.cities:
		for i in geo.kesla.size():
			if geo.kesla[i].distance_to(c["point"]) < 1e-4 and i < first_at:
				first_at = i
				first = c["name"]
	t.equal(first, "Rovets", "Rovets is the first town on the Kesla from Merova")
	var foreign := false
	var data := regions.get_data()
	var w := regions.get_width()
	var k := geo.region_ids.find("kostrel")
	for i in range(w, data.size() - w):
		if data[i] == k and (data[i + 1] == MapBaker.FOREIGN_REGION or data[i - w] == MapBaker.FOREIGN_REGION or data[i + w] == MapBaker.FOREIGN_REGION):
			foreign = true
			break
	t.truth(foreign, "and Kostrel is on the frontier")
	t.truth(geo.seeds["mining_basin"].x < geo.seeds["kostrel"].x, "the Mining Basin lies west of Kostrel")


func _test_sim(t) -> void:
	var content := ContentRepository.load_all()
	var profiles: Dictionary = content["catalogs"]["regions_and_programs"]["region_profiles"]
	var total := 0.0
	for id in profiles:
		total += float(profiles[id]["population_weight"])
	t.near(total, 1.0, 1e-9, "authored population weights still sum to one")

	var state: GameState = GameFactory.new_campaign(content, {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	state.rng = SimRng.from_seed(424242)
	RegionsSim.ensure_region_states(state)
	HouseholdsSim.ensure_households(state)
	t.equal(state.regions.size(), 12, "a campaign seeds twelve regions")
	var kostrel: RegionState = state.regions.get("kostrel")
	t.truth(kostrel != null, "Kostrel is a sim region")
	if kostrel == null:
		return
	t.equal(kostrel.control, "state", "Kostrel is administered by the state")
	t.equal(kostrel.issue_id, "orchard_credit", "and has its own defining issue")
	var support := 0.0
	var top := ""
	for id in kostrel.party_support:
		support += float(kostrel.party_support[id])
	t.near(support, 1.0, 1e-6, "Kostrel's party support is a full distribution")
	t.truth(float(kostrel.party_support["agrarian_union"]) > float(state.regions["vashtera"].party_support["agrarian_union"]) * 3.0,
		"and it leans agrarian")
	var groups := 0
	var share := 0.0
	for key in state.households:
		var h: HouseholdGroupState = state.households[key]
		if h.region_id == "kostrel":
			groups += 1
			share += h.population_share
	t.equal(groups, 6, "Kostrel has six household groups")
	t.near(share, 1.0, 1e-6, "whose shares cover its people")
	var weights := 0.0
	for id in state.regions:
		weights += RegionsSim.population_weight(state, id)
	t.near(weights, 1.0, 1e-6, "live population shares sum to one")
	t.truth(RegionsSim.population_weight(state, "kostrel") > 0.0, "Kostrel has people")

	var result := Elections.hold(state, false)
	t.truth(result.regional_vote_share.has("kostrel"), "an election counts Kostrel's vote")
	t.truth(float(result.regional_turnout.get("kostrel", 0.0)) > 0.0, "and Kostrel turns out")
	var lines := "\n".join(Elections.report(state, result))
	t.truth(lines.contains("Kostrel —"), "the election report names Kostrel's winner")
