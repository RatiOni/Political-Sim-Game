extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")


const KEYS := ["crises", "crisis_log", "crisis_seq", "crisis_heat", "crisis_cooled", "defections", "defection_count", "defected_turn", "offer_streak"]


func _errors(state: GameState) -> Array:
	return Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("crisis") or e.contains("crises") or e.contains("defection"))


static func _slice(data: Dictionary) -> Dictionary:
	var out := {}
	for key in KEYS:
		out[key] = data[key]
	return out


func _test_a_fresh_campaign_is_empty_and_valid(t) -> void:
	var state := Fixture.state()
	var f := state.foreign
	t.equal([f.crises, f.crisis_log, f.defections], [[], [], []], "no crises, history or defections at the start")
	t.equal([f.crisis_seq, f.defection_count], [0, 0], "and no counts")
	t.equal(f.crisis_heat, {}, "no heat")
	t.equal(_errors(state), [], "and the state is valid")


func _test_everything_round_trips_through_json(t) -> void:
	var state := Fixture.state()
	var f := state.foreign
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["path"] = ["border", "war"]
	row["months"] = 2
	row["backs"] = {"krasova": "a", "kalvia": "b"}
	row["announced"] = ["krasova:a"]
	row["player_side"] = "b"
	row["approach"] = "sent"
	row["asker"] = {"country_id": "kalvia", "side": "b"}
	row["touched"] = true
	row["voiced"] = ["wire", "statement"]
	row["last_statement"] = {"speaker": "Ana Moreau", "text": "We stand with Marisca."}
	f.crisis_log.append({"id": "crisis:0", "kind": "trade", "path": ["trade"], "a": "haravan", "b": "turaz",
		"started_turn": 8, "ended_turn": 13, "outcome": "draw", "winner": "", "loser": "", "player_side": "",
		"touched": false, "approach": "", "voiced": ["wire"]})
	f.crisis_heat["drevnia|marisca"] = 0.4
	f.crisis_cooled["haravan|turaz"] = 13
	f.defections.append(Fixture.defection("kalvia", "concert", "krasova", "coup"))
	f.defection_count = 1
	f.defected_turn["kalvia"] = 30
	f.offer_streak["nordhaven"] = 2
	var back := ForeignState.from_dict(JSON.parse_string(JSON.stringify(f.to_dict())))
	t.truth(back != null, "a saved ledger loads")
	t.equal(_slice(back.to_dict()), _slice(f.to_dict()), "and the slice 4 ledgers come back exactly (ints stay ints)")
	t.equal(back.crises[0]["asker"], {"country_id": "kalvia", "side": "b"}, "including who asked the player")


func _test_an_old_save_reads_as_empty(t) -> void:
	var state := Fixture.state()
	var data := state.foreign.to_dict()
	for key in KEYS:
		data.erase(key)
	var back := ForeignState.from_dict(data)
	t.truth(back != null and back.crises.is_empty() and back.defections.is_empty() and back.crisis_seq == 0, "a save from before slice 4 loads with nothing in them")
	var broken := state.foreign.to_dict()
	broken["crises"] = "not a list"
	t.equal(ForeignState.from_dict(broken), null, "a malformed list is refused")


func _test_the_validator_accepts_good_rows_and_names_bad_ones(t) -> void:
	var state := Fixture.state()
	var row := Fixture.open(state, "border", "drevnia", "marisca")
	t.equal(_errors(state), [], "a good open crisis is valid")
	row["kind"] = "siege"
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("unknown kind")), "an unknown kind is named")
	row["kind"] = "border"
	row["b"] = "drevnia"
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("impossible parties")), "a crisis against itself is named")
	row["b"] = "krasova"
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("impossible parties")), "a great power cannot be a party")
	row["b"] = "marisca"
	row["backs"] = {"krasova": "c"}
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("backer on no side")), "a backer on no side is named")
	row["backs"] = {}
	row["player_side"] = "x"
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("player side")), "a player side that is neither is named")
	row["player_side"] = ""
	Fixture.open(state, "trade", "solheim", "drevnia")
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("two crises")), "a country in two crises is named")
	state.foreign.crises.pop_back()
	for i in range(ForeignState.MAX_OPEN_CRISES):
		Fixture.open(state, "trade", "haravan%d" % i, "turaz%d" % i)
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("too many")), "more than three open crises is named")


func _test_the_validator_checks_history_and_defections(t) -> void:
	var state := Fixture.state()
	state.foreign.defections.append(Fixture.defection("kalvia", "concert", "krasova"))
	state.foreign.defection_count = 1
	t.equal(_errors(state), [], "a good defection is valid")
	state.foreign.defections[0]["to"] = "concert"
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("defection")), "a defection to the same sphere is named")
	state.foreign.defections[0]["to"] = "krasova"
	state.foreign.defections[0]["country_id"] = "aldermark"
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("defection")), "a great power cannot defect")
	state.foreign.defections[0]["country_id"] = "kalvia"
	state.foreign.defection_count = 0
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("defection count")), "a count below the rows is named")
	state.foreign.defection_count = 1
	state.foreign.crisis_heat["a|b"] = -0.2
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("crisis heat")), "negative heat is named")
	state.foreign.crisis_heat.clear()
	state.foreign.crisis_log.append({"id": "crisis:0", "outcome": "stalemate"})
	t.truth(_errors(state).any(func(e: String) -> bool: return e.contains("crisis log")), "an unknown outcome is named")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_fresh_campaign_is_empty_and_valid(t)
	_test_everything_round_trips_through_json(t)
	_test_an_old_save_reads_as_empty(t)
	_test_the_validator_accepts_good_rows_and_names_bad_ones(t)
	_test_the_validator_checks_history_and_defections(t)
	quit(t.finish())
