extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


func _errors(state: GameState) -> Array:
	return Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("initiative"))


func _test_the_catalogue_describes_every_kind(t) -> void:
	for kind in InitiativeSim.KINDS:
		var s := InitiativeSim.spec(kind)
		t.truth(s.has("label") and s.has("blurb") and s.has("group"), "%s has words" % kind)
		t.truth(int(s.get("months", 0)) >= 1 and float(s.get("load", 0.0)) > 0.0 and float(s.get("load", 0.0)) <= 0.25, "%s has a clock and a load" % kind)
	t.truth(InitiativeSim.spec("nonsense").is_empty(), "an unknown kind has no spec")
	t.equal(int(InitiativeSim.spec("sanction", "lift")["months"]), 1, "terms override the kind's months")
	t.near(float(InitiativeSim.spec("sanction", "sanction")["load"]), 0.14, 1e-9, "and its load")
	t.equal(int(InitiativeSim.spec("bloc", "union_leave")["months"]), 1, "a bloc step has its own clock")
	for step in OrientationActions.VERBS:
		if step != "isf_renegotiate":
			t.truth(int(InitiativeSim.spec("bloc", step).get("months", 0)) >= 1, "%s can be negotiated" % step)
	for terms in ["reforms", "political", "ports", "plain"]:
		t.truth(InitiativeSim.spec("aid", terms).has("effects"), "aid on %s terms says what it asks" % terms)
	for key in ["started", "done_improve", "fell_through", "cancelled", "lapsed", "loyalty_note", "no_minister", "load_text", "overload_text"]:
		t.truth(InitiativeSim.line(key) != key, "the line '%s' is written" % key)


func _test_a_row_round_trips(t) -> void:
	var state := Leaders._state()
	var row := InitiativeSim.new_row(state, "trade", "", "veldoria")
	t.equal(row["kind"], "trade", "the row names its kind")
	t.equal(int(row["months"]), 6, "its months come from the catalogue")
	t.near(float(row["load"]), 0.16, 1e-9, "and its load")
	row["progress"] = 2.5
	row["pace_sum"] = 2.5
	row["ticks"] = 3
	state.foreign.initiatives.append(row)
	var loaded := GameState.from_dict(state.to_dict())
	t.truth(loaded != null, "the state loads")
	t.equal(loaded.foreign.initiatives, state.foreign.initiatives, "a running initiative survives a save")
	t.equal(_errors(loaded), [], "and is valid")


func _test_an_old_save_has_none(t) -> void:
	var data := Leaders._state().to_dict()
	(data["foreign"] as Dictionary).erase("initiatives")
	var loaded := GameState.from_dict(data)
	t.truth(loaded != null and loaded.foreign.initiatives.is_empty(), "a save from before initiatives loads with none")
	t.equal(ForeignState.from_dict({"initiatives": "nonsense"}), null, "a malformed list is refused")


func _test_the_validator_holds_the_line(t) -> void:
	var state := Leaders._state()
	state.foreign.initiatives.append(InitiativeSim.new_row(state, "improve", "", "veldoria"))
	t.equal(_errors(state), [], "a sane row passes")
	var bad_kind := Leaders._state()
	var row := InitiativeSim.new_row(bad_kind, "improve", "", "veldoria")
	row["kind"] = "bribery"
	bad_kind.foreign.initiatives.append(row)
	t.truth(not _errors(bad_kind).is_empty(), "an unknown kind is invalid")
	var bad_country := Leaders._state()
	bad_country.foreign.initiatives.append(InitiativeSim.new_row(bad_country, "improve", "", "atlantis"))
	t.truth(not _errors(bad_country).is_empty(), "an unknown country is invalid")
	var overrun := Leaders._state()
	var late := InitiativeSim.new_row(overrun, "improve", "", "veldoria")
	late["progress"] = 9.0
	overrun.foreign.initiatives.append(late)
	t.truth(not _errors(overrun).is_empty(), "a clock past its end is invalid")
	var out := Leaders._state()
	out.foreign.initiatives.append(InitiativeSim.new_row(out, "improve", "", "veldoria"))
	out.player.in_government = false
	t.truth(not _errors(out).is_empty(), "nothing runs out of office")
	var isf := Leaders._state()
	isf.foreign.initiatives.append(InitiativeSim.new_row(isf, "isf", "", InitiativeSim.ISF_ID))
	t.equal(_errors(isf), [], "the ISF is a valid counterpart")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_catalogue_describes_every_kind(t)
	_test_a_row_round_trips(t)
	_test_an_old_save_has_none(t)
	_test_the_validator_holds_the_line(t)
	quit(t.finish())
