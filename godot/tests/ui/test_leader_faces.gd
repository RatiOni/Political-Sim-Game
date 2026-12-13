extends SceneTree

## Leaders' busts match their gender and no two share a face: every office-holder
## and successor in the world, seeded as LeaderSim seats them.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	state.rng = SimRng.from_seed(424242)
	LeaderSim.ensure(state)
	var people := {}
	for c in state.world:
		var row: Dictionary = LeaderSim.catalog().get(c.id, {})
		people["%s:%s" % [c.id, c.leader_name]] = String(row.get("gender", "m"))
		for s in row.get("successors", []):
			people["%s:%s" % [c.id, s[0]]] = String(s[1])
	var seats := LeaderSim.read_model(state)
	t.truth(seats.size() >= LeaderSim.FIXED_SEATS.size(), "the seats are filled")
	for seat in seats:
		t.equal(people.get(seat["portrait_seed"], ""), seat["gender"], "%s is seeded and gendered as listed" % seat["name"])

	var faces := {}
	for person_seed in people:
		var gender: String = people[person_seed]
		var hair := String(PortraitGen.features(person_seed, gender)["hair_style"])
		t.truth(hair in (PortraitGen.FEMALE_HAIR if gender == "f" else PortraitGen.MALE_HAIR), "%s has hair that matches" % person_seed)
		faces[PortraitGen.generate(person_seed, MapModes.SPHERE_COLOURS["concert"], gender).get_data()] = true
	t.truth("long" not in PortraitGen.MALE_HAIR and "bald" not in PortraitGen.FEMALE_HAIR, "the two hair lists differ")
	t.truth(people.values().has("f") and people.values().has("m"), "both genders are present")
	t.equal(faces.size(), people.size(), "no two leaders share a face")
	quit(t.finish())
