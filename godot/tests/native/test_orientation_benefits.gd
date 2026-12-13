extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


static func _pays(state: GameState) -> Array:
	return state.modifiers.filter(func(m: Modifier) -> bool: return m.id.begins_with(OrientationBenefits.PREFIX))


static func _find(state: GameState, id: String) -> Modifier:
	for m in state.modifiers:
		if m.id == id:
			return m
	return null


func _test_the_opening_pays_nothing(t) -> void:
	var state := Leaders._state()
	for id in ["isf_programme", "concert_application"]:
		t.truth(state.foreign.reached.has(id), "sanity: %s is held at the start" % id)
		t.equal(OrientationBenefits.pays(id), {}, "and pays nothing, so the opening calibration does not move")
	OrientationBenefits.monthly(state)
	t.equal(_pays(state).size(), 0, "a neutral government is paid nothing")
	t.equal(OrientationBenefits.security(state), 0.0, "and gets no guarantee")
	t.truth(not StabilitySim.stability_breakdown(state).has("Foreign security"), "so no stability term appears")


func _test_a_step_pays_in_markets_and_aid(t) -> void:
	var state := Leaders._state()
	state.foreign.reached["union_member"] = state.turn
	OrientationBenefits.monthly(state)
	var markets := _find(state, "pays:union_member:markets")
	var aid := _find(state, "pays:union_member:aid")
	t.truth(markets != null and markets.target == "gdp_growth" and markets.portfolio == "Foreign Affairs" and markets.institutional, "membership opens markets, through Foreign Affairs")
	t.near(markets.magnitude, float(OrientationBenefits.pays("union_member")["markets"]), 1e-12, "at the stated rate")
	t.truth(markets.holds_forever(), "for as long as it holds")
	t.truth(aid != null and aid.target == "budget_revenue", "and brings aid as revenue")
	t.near(aid.magnitude, state.country.economy.gdp * float(OrientationBenefits.pays("union_member")["aid"]), 1e-9, "a share of GDP")
	var count := _pays(state).size()
	OrientationBenefits.monthly(state)
	t.equal(_pays(state).size(), count, "running again adds nothing")
	state.country.economy.gdp *= 1.1
	OrientationBenefits.monthly(state)
	t.near(_find(state, "pays:union_member:aid").magnitude, state.country.economy.gdp * float(OrientationBenefits.pays("union_member")["aid"]), 1e-9, "aid follows the size of the economy")
	state.foreign.reached.erase("union_member")
	OrientationBenefits.monthly(state)
	t.equal(_pays(state).size(), 0, "leaving the step ends what it paid")


func _test_security_steadies_the_state(t) -> void:
	var state := Leaders._state()
	var base := StabilitySim.stability_breakdown(state)
	state.foreign.reached["meridian_guarantee"] = state.turn
	t.near(OrientationBenefits.security(state), float(OrientationBenefits.pays("meridian_guarantee")["security"]), 1e-12, "a guarantee pays in security")
	var after := StabilitySim.stability_breakdown(state)
	t.near(float(after["Foreign security"]), OrientationBenefits.security(state), 1e-12, "as its own stability term")
	t.equal(after.size(), base.size() + 1, "and nothing else changes")


func _test_an_overloaded_ministry_delivers_less(t) -> void:
	var state := Leaders._state()
	state.foreign.reached["union_member"] = state.turn
	OrientationBenefits.monthly(state)
	MinistriesSim.ensure_ministries(state)
	state.ministries["Foreign Affairs"].delivery = 1.0
	var full := EconomySim._modifiers_sum(state, "gdp_growth")
	state.ministries["Foreign Affairs"].delivery = 0.5
	var slow := EconomySim._modifiers_sum(state, "gdp_growth")
	t.truth(slow < full, "the same step pays less through a swamped ministry (%.5f < %.5f)" % [slow, full])


func _test_the_close_pays_them(t) -> void:
	var state := Leaders._state()
	state.foreign.reached["concert_agreement"] = state.turn
	state.foreign.reached["union_observer"] = state.turn
	ForeignSim.monthly(state)
	t.truth(_find(state, "pays:concert_agreement:aid") != null and _find(state, "pays:union_observer:aid") != null, "ForeignSim.monthly books each step's pay")
	var loaded := GameState.from_dict(state.to_dict())
	t.equal(_pays(loaded).size(), _pays(state).size(), "and a save keeps them")


func _test_every_paying_step_is_a_real_milestone_with_known_kinds(t) -> void:
	for id in ForeignSim.milestone_ids():
		var p := OrientationBenefits.pays(id)
		for key in p:
			t.truth(String(key) in ["markets", "aid", "security"], "%s pays in a known kind (%s)" % [id, key])
			t.truth(float(p[key]) > 0.0 and float(p[key]) <= (0.05 if String(key) == "security" else 0.01), "%s %s is a small positive rate" % [id, key])
		if bool(ForeignSim.milestone(id).get("starts_reached", false)):
			t.equal(p, {}, "%s is held at the start and pays nothing" % id)


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_opening_pays_nothing(t)
	_test_a_step_pays_in_markets_and_aid(t)
	_test_security_steadies_the_state(t)
	_test_an_overloaded_ministry_delivers_less(t)
	_test_the_close_pays_them(t)
	_test_every_paying_step_is_a_real_milestone_with_known_kinds(t)
	quit(t.finish())
