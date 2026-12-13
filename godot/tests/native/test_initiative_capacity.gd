extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")

## The four everyday initiatives add 0.56 on top of ordinary administration (0.40).
const EVERYDAY := ["improve", "trade", "aid", "guarantee"]


static func _run(state: GameState, kinds: Array) -> void:
	var ids: Array = state.world.map(func(c: Country) -> String: return c.id)
	for i in kinds.size():
		state.foreign.initiatives.append(InitiativeSim.new_row(state, String(kinds[i]), "", String(ids[i])))


static func _load(state: GameState) -> float:
	return float(MinistryGate.load_of(state, "Foreign Affairs")["load"])


static func _minister(state: GameState, competence: float, loyalty: float) -> Minister:
	var m := InitiativeSim.minister(state)
	m.competence = competence
	m.loyalty = loyalty
	return m


func _test_running_rows_add_workload(t) -> void:
	var state := Leaders._state()
	var before := float(MinistriesSim.workload_breakdown(state, "Foreign Affairs").get("initiatives", 0.0))
	t.equal(before, 0.0, "no line while nothing runs")
	_run(state, ["improve", "trade"])
	var breakdown := MinistriesSim.workload_breakdown(state, "Foreign Affairs")
	t.near(float(breakdown["initiatives"]), 0.26, 1e-9, "running rows add their loads")
	t.near(InitiativeSim.running_load(state), 0.26, 1e-9, "and running_load reads the same")
	var other := MinistriesSim.workload_breakdown(state, "Interior")
	t.truth(not other.has("initiatives"), "no other ministry carries it")


func _test_pace_slows_only_over_capacity(t) -> void:
	var calm := Leaders._state()
	_run(calm, ["improve"])
	t.equal(InitiativeSim.pace(calm), 1.0, "under capacity every row runs at full pace")
	var swamped := Leaders._state()
	_run(swamped, ["bloc", "bloc", "trade", "trade", "aid", "aid", "guarantee", "guarantee", "improve", "improve"])
	t.truth(_load(swamped) > 1.0, "sanity: ten initiatives overload the ministry (%.2f)" % _load(swamped))
	var pace := InitiativeSim.pace(swamped)
	t.truth(pace < 1.0 and pace >= InitiativeSim.MIN_PACE, "over capacity every row slows, never below the floor (%.2f)" % pace)
	var after := InitiativeSim.capacity_after(calm, 0.9)
	t.truth(float(after["load"]) > 1.0 and float(after["pace"]) < 1.0, "the hover can ask what one more would do")
	t.equal(float(InitiativeSim.capacity_after(calm, 0.0)["pace"]), 1.0, "adding nothing keeps the pace")


func _test_calibration_funded_competent_runs_about_four(t) -> void:
	var state := Leaders._state()
	_run(state, EVERYDAY)
	t.truth(_load(state) <= 1.0, "a funded ministry under its default minister carries the four everyday initiatives (%.2f)" % _load(state))
	_run(state, ["bloc"])
	t.truth(_load(state) > 1.0, "and a fifth tips it over (%.2f)" % _load(state))
	var able := Leaders._state()
	_minister(able, 0.96, 0.9)
	_run(able, EVERYDAY)
	_run(able, ["bloc"])
	t.truth(_load(able) <= 1.0, "a competent, loyal minister carries five (%.2f)" % _load(able))


func _test_calibration_starved_runs_one(t) -> void:
	var state := Leaders._state()
	MinistriesSim.ensure_ministries(state) # the baseline is the funding before the cut
	state.active_budget.allocations["foreign_affairs"] = float(state.active_budget.allocations["foreign_affairs"]) * 0.6
	_run(state, ["improve"])
	t.truth(_load(state) <= 1.0, "a starved ministry carries one initiative (%.2f)" % _load(state))
	_run(state, ["trade"])
	t.truth(_load(state) > 1.0, "and not a second (%.2f)" % _load(state))


func _test_loyalty_lowers_capacity_and_the_page_says_so(t) -> void:
	var loyal := Leaders._state()
	_minister(loyal, 0.9, 1.0)
	t.equal(InitiativeSim.loyalty_note(loyal), "", "a fully loyal minister costs nothing and the page is silent")
	var cold := Leaders._state()
	var m := _minister(cold, 0.9, 0.2)
	var lost := InitiativeSim.loyalty_cost(cold)
	t.truth(lost > 0.03, "a cold minister costs capacity (%.3f)" % lost)
	var note := InitiativeSim.loyalty_note(cold)
	t.truth(note.contains(m.name) and note.contains("20%") and note.contains("%d%%" % roundi(lost * 100.0)), "the note names the minister, the loyalty and the cost (%s)" % note)
	var cap_loyal := float(MinistriesSim.preview(loyal, "Foreign Affairs")["capacity"])
	var cap_cold := float(MinistriesSim.preview(cold, "Foreign Affairs")["capacity"])
	t.truth(cap_cold < cap_loyal, "and the ministry really has less capacity")
	var vacant := Leaders._state()
	vacant.ministers = vacant.ministers.filter(func(x: Minister) -> bool: return x.portfolio != "Foreign Affairs")
	t.equal(InitiativeSim.loyalty_note(vacant), InitiativeSim.line("no_minister"), "no minister says so")


func _test_the_model_has_its_contract(t) -> void:
	var state := Leaders._state()
	_run(state, ["improve", "trade"])
	var model := InitiativeSim.capacity_model(state)
	for key in ["load", "workload", "capacity", "initiatives_load", "pace", "overloaded", "funding_ratio", "running_count", "minister", "loyalty_note", "text", "breakdown"]:
		t.truth(model.has(key), "the model has %s" % key)
	t.equal(int(model["running_count"]), 2, "it counts the rows")
	t.near(float(model["load"]), _load(state), 1e-9, "its load is the gate's")
	t.truth(not bool(model["overloaded"]) and String(model["text"]).contains("%d%%" % roundi(_load(state) * 100.0)), "the sentence states the load")
	t.truth((model["breakdown"] as Array).any(func(r: Dictionary) -> bool: return r["label"] == "Initiatives" and absf(float(r["value"]) - 0.26) < 1e-9), "the breakdown shows the initiatives line")
	var over := Leaders._state()
	_run(over, ["bloc", "bloc", "trade", "trade", "aid", "aid", "guarantee", "guarantee", "improve", "improve"])
	var swamped := InitiativeSim.capacity_model(over)
	t.truth(bool(swamped["overloaded"]) and String(swamped["text"]).contains("speed"), "an overloaded ministry says every initiative slows")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_running_rows_add_workload(t)
	_test_pace_slows_only_over_capacity(t)
	_test_calibration_funded_competent_runs_about_four(t)
	_test_calibration_starved_runs_one(t)
	_test_loyalty_lowers_capacity_and_the_page_says_so(t)
	_test_the_model_has_its_contract(t)
	quit(t.finish())
