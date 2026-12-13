extends SceneTree

## Male names once had female faces. Every minister
## carries a gender that matches the first name, survives a save, and reaches
## the rows the portraits are drawn from.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _state(role: String) -> GameState:
	return GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})


func _test_candidates_match_their_names(t) -> void:
	var state := _state("government")
	var seen := {"f": 0, "m": 0}
	for i in 60:
		var m := CabinetActions.generate_candidate(state, "Economy", state.country.factions[0], false)
		var first := m.name.get_slice(" ", 0)
		var list: Array = Minister.FEMALE_FIRST_NAMES if m.gender == "f" else Minister.MALE_FIRST_NAMES
		t.truth(m.gender in ["f", "m"] and first in list, "%s is drawn from the %s list" % [m.name, m.gender])
		seen[m.gender] += 1
	t.truth(seen["f"] > 0 and seen["m"] > 0, "both lists are drawn from")


func _test_saves_keep_or_infer_it(t) -> void:
	var m := Minister.from_dict({"id": "x", "name": "Pavel Voss", "gender": "f"})
	t.equal(m.gender, "f", "a saved gender is kept, even against the name")
	t.equal(Minister.from_dict(m.to_dict()).gender, "f", "and survives a round trip")
	t.equal(Minister.from_dict({"id": "y", "name": "Katarina Haan"}).gender, "f", "an old save reads a woman's name as f")
	t.equal(Minister.from_dict({"id": "z", "name": "Stefan Haan"}).gender, "m", "and a man's name as m")


func _test_rows_carry_it(t) -> void:
	var gov := _state("government")
	for m in gov.ministers:
		var row := CabinetActions._minister_row(gov, m)
		t.equal(row["gender"], m.gender, "the cabinet row for %s carries its gender" % m.name)
		t.equal(m.gender, Minister.gender_of(m.name), "the opening minister %s has a gender from the start" % m.name)
	t.truth(not gov.ministers.is_empty(), "a new government has ministers to check")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_candidates_match_their_names(t)
	_test_saves_keep_or_infer_it(t)
	_test_rows_carry_it(t)
	quit(t.finish())
