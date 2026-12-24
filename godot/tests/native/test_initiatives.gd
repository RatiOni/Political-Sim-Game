extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")

## veldoria's rival is krasova and its ally is ozmara, all three fixed seats.
static func _state() -> GameState:
	var state := Leaders._state()
	var veldoria := state.world_country("veldoria")
	(veldoria.relations["krasova"] as Country.BilateralRelation).score = -0.8
	(veldoria.relations["ozmara"] as Country.BilateralRelation).score = 0.8
	for seat in ["veldoria", "krasova", "ozmara", "hanlin", "concert"]:
		state.foreign.leaders[seat]["trust"] = 0.5
	return state


static func _score(state: GameState, id: String) -> float:
	return (state.country.relations[id] as Country.BilateralRelation).score


static func _run_months(state: GameState, months: int) -> Array[String]:
	var notes: Array[String] = []
	for _m in range(months):
		state.turn += 1
		notes.append_array(InitiativeSim.monthly(state))
	return notes


func _test_start_refuses_and_accepts(t) -> void:
	var state := _state()
	t.truth(not InitiativeSim.start(state, "bribery", "veldoria").get("ok", true), "an unknown kind is refused")
	t.truth(not InitiativeSim.start(state, "improve", "atlantis").get("ok", true), "an unknown country is refused")
	var r := InitiativeSim.start(state, "improve", "veldoria")
	t.truth(r.get("ok", false), "improving relations starts")
	t.equal(state.foreign.initiatives.size(), 1, "and is running")
	t.truth(String(r["message"]).contains(state.world_country("veldoria").name), "the message names the country")
	t.truth(not InitiativeSim.start(state, "improve", "veldoria").get("ok", true), "the same work twice is refused")
	t.truth(InitiativeSim.start(state, "improve", "ozmara").get("ok", false), "but the same kind against another country is fine")
	var none := _state()
	var rng0 := none.rng.to_dict()
	InitiativeSim.start(none, "trade", "hanlin")
	_run_months(none, 6)
	t.equal(none.rng.to_dict(), rng0, "an initiative draws nothing from state.rng")


func _test_improve_builds_over_months_and_pays_in_trust(t) -> void:
	var state := _state()
	_set_relation(state, "veldoria", 0.0)
	var other := state.world_country("veldoria")
	var before := _score(state, "veldoria")
	var boost := DiplomacyActions.outreach_boost(state, other) * InitiativeSim.IMPROVE_BOOST_SCALE
	InitiativeSim.start(state, "improve", "veldoria")
	_run_months(state, 1)
	t.truth(_score(state, "veldoria") > before and _score(state, "veldoria") < before + boost, "after one month relations are partly warmer")
	t.equal(state.foreign.initiatives.size(), 1, "and it is still running")
	var notes := _run_months(state, 3)
	t.near(_score(state, "veldoria") - before, boost, 1e-9, "after four months the whole boost has landed")
	t.equal(state.foreign.initiatives.size(), 0, "and the row is gone")
	t.truth(notes.any(func(n: String) -> bool: return n.contains(other.name)), "the finish is reported")
	var f := state.foreign.leaders
	var step := InitiativeSim.IMPROVE_TRUST_A_MONTH * 4.0
	t.near(float(f["veldoria"]["trust"]), 0.5 + step, 1e-9, "the leader trusts you more")
	t.near(float(f["krasova"]["trust"]), 0.5 - step * LeaderSim.RIVAL_SHARE, 1e-9, "their rival trusts you less")
	t.near(float(f["ozmara"]["trust"]), 0.5 + step * LeaderSim.ALLY_SHARE, 1e-9, "their ally trusts you a little more")


func _test_an_overloaded_ministry_slows_every_row(t) -> void:
	var state := _state()
	for kind in ["bloc", "bloc", "trade", "trade", "aid", "aid", "guarantee", "guarantee"]:
		state.foreign.initiatives.append(InitiativeSim.new_row(state, kind, "", state.world[state.foreign.initiatives.size()].id))
	InitiativeSim.start(state, "improve", "veldoria")
	var speed := InitiativeSim.pace(state)
	t.truth(speed < 1.0, "sanity: the ministry is over capacity (%.2f)" % speed)
	var row: Dictionary = state.foreign.initiatives[-1]
	InitiativeSim.monthly(state)
	t.near(float(row["progress"]), speed, 1e-9, "a row advances by the pace, not by a whole month")
	t.equal(int(row["ticks"]), 1, "and counts its ticks")
	var calm := _state()
	InitiativeSim.start(calm, "improve", "veldoria")
	InitiativeSim.monthly(calm)
	t.near(float(calm.foreign.initiatives[0]["progress"]), 1.0, 1e-9, "under capacity a row advances a whole month")


func _test_a_slow_finish_loses_effect(t) -> void:
	var full := _state()
	var slow := _state()
	var row_full := InitiativeSim.new_row(full, "meet", "", "veldoria")
	row_full["pace_sum"] = 2.0
	row_full["ticks"] = 2
	var row_slow := InitiativeSim.new_row(slow, "meet", "", "veldoria")
	row_slow["pace_sum"] = 1.0
	row_slow["ticks"] = 2
	var a0 := _score(full, "veldoria")
	var b0 := _score(slow, "veldoria")
	InitiativeSim._finish(full, row_full)
	InitiativeSim._finish(slow, row_slow)
	var gain_full := _score(full, "veldoria") - a0
	var gain_slow := _score(slow, "veldoria") - b0
	t.near(gain_slow, gain_full * 0.5, 1e-9, "half the pace gives half the relation")
	var trust_full := float(full.foreign.leaders["veldoria"]["trust"]) - 0.5
	var trust_slow := float(slow.foreign.leaders["veldoria"]["trust"]) - 0.5
	t.near(trust_slow, trust_full * 0.5, 1e-9, "and half the trust")


func _test_a_meeting_is_a_summit(t) -> void:
	var state := _state()
	t.truth(InitiativeSim.start(state, "meet", "veldoria").get("ok", false), "a meeting starts")
	var notes := _run_months(state, 1)
	t.equal(state.foreign.initiatives.size(), 0, "it takes a month")
	t.near(float(state.foreign.leaders["veldoria"]["trust"]), 0.5 + LeaderSim.VERB_TRUST["hold_summit"], 1e-9, "trust jumps")
	t.equal(int(state.campaign_meta["last_summit_turn"]), state.turn, "and the summit calendar is full")
	t.truth(not notes.is_empty(), "the finish is reported")
	t.truth(not InitiativeSim.start(state, "meet", "ozmara").get("ok", true), "another summit waits for the calendar")


func _test_trade_signs_a_treaty_and_pulls_towards_the_partner(t) -> void:
	var state := _state()
	var shares_before := float(state.foreign.influence["ardenia"]["hanlin"])
	t.truth(InitiativeSim.start(state, "trade", "hanlin").get("ok", false), "a trade agreement starts")
	_run_months(state, 5)
	t.equal(state.foreign.initiatives.size(), 1, "five months in it is still being negotiated")
	t.truth(not DiplomacySim.has_treaty(state, "hanlin", "trade"), "with nothing signed")
	_run_months(state, 1)
	t.truth(DiplomacySim.has_treaty(state, "hanlin", "trade"), "after six it is signed")
	t.truth(state.modifiers.any(func(m: Modifier) -> bool: return m.source.contains("Trade Agreement") and m.target == "gdp_growth"), "with its growth benefit")
	t.near(float(state.foreign.influence["ardenia"]["hanlin"]) - shares_before, InitiativeSim.SHIFT["trade"], 1e-9, "and Hanlin's hold on Ardenia rises by the stated amount")
	t.truth(not InitiativeSim.start(state, "trade", "hanlin").get("ok", true), "a second pact is refused")


func _test_a_guarantee_alarms_rivals(t) -> void:
	var state := _state()
	_set_relation(state, "veldoria", 0.6)
	var stability := state.stability_value
	t.truth(InitiativeSim.start(state, "guarantee", "veldoria").get("ok", false), "a guarantee starts with trust enough")
	_run_months(state, 5)
	t.truth(DiplomacySim.has_treaty(state, "veldoria", "defense"), "after five months the pact stands")
	t.truth(state.stability_value > stability, "and steadies the government")
	t.truth(float(state.foreign.leaders["krasova"]["trust"]) < 0.5, "their rival takes it as a provocation")
	var cold := _state()
	_set_relation(cold, "veldoria", 0.1)
	t.truth(not InitiativeSim.start(cold, "guarantee", "veldoria").get("ok", true), "without trust the pact is refused")


func _test_sanction_condemn_and_lift(t) -> void:
	var state := _state()
	_set_relation(state, "veldoria", -0.5)
	t.truth(InitiativeSim.start(state, "sanction", "veldoria", "condemn").get("ok", false), "condemning starts")
	_run_months(state, 1)
	t.truth(float(state.foreign.leaders["veldoria"]["trust"]) < 0.5, "the target's leader takes it badly")
	t.truth(not InitiativeSim.start(state, "sanction", "veldoria", "lift").get("ok", true), "lifting what is not in force is refused")
	t.truth(InitiativeSim.start(state, "sanction", "veldoria", "sanction").get("ok", false), "sanctions start")
	_run_months(state, 3)
	t.truth((state.country.relations["veldoria"] as Country.BilateralRelation).sanctioned, "after three months the sanctions bite")
	t.truth(InitiativeSim.start(state, "sanction", "veldoria", "lift").get("ok", false), "now they can be lifted")
	_run_months(state, 1)
	t.truth(not (state.country.relations["veldoria"] as Country.BilateralRelation).sanctioned, "and are")


func _test_withdraw_ends_a_treaty(t) -> void:
	var state := _state()
	DiplomacyActions.act(state, "trade_agreement", "hanlin")
	var treaty_id := String((state.country.relations["hanlin"] as Country.BilateralRelation).treaties[0]["id"])
	t.truth(not InitiativeSim.start(state, "withdraw", "hanlin", "no_such_treaty").get("ok", true), "an unknown treaty is refused")
	t.truth(InitiativeSim.start(state, "withdraw", "hanlin", treaty_id).get("ok", false), "tearing up a treaty starts")
	_run_months(state, 1)
	t.truth(not DiplomacySim.has_treaty(state, "hanlin", "trade"), "the treaty is gone")


func _test_cancel_frees_the_ministry(t) -> void:
	var state := _state()
	var id := String(InitiativeSim.start(state, "trade", "hanlin")["id"])
	var loaded := InitiativeSim.running_load(state)
	t.truth(loaded > 0.0, "sanity: it loads the ministry")
	t.truth(not InitiativeSim.cancel(state, "no:such:id:0").get("ok", true), "an unknown id is refused")
	t.truth(InitiativeSim.cancel(state, id).get("ok", false), "a running one can be called off")
	t.equal(InitiativeSim.running_load(state), 0.0, "and the load goes")
	t.truth(not DiplomacySim.has_treaty(state, "hanlin", "trade"), "with nothing signed")


func _test_a_run_is_valid_and_deterministic(t) -> void:
	var a := _state()
	var b := _state()
	for state in [a, b]:
		InitiativeSim.start(state, "improve", "veldoria")
		InitiativeSim.start(state, "trade", "hanlin")
		_run_months(state, 3)
	t.equal(a.foreign.to_dict(), b.foreign.to_dict(), "the same choices give the same ledger")
	var errors := Array(StateValidator.validate(a)).filter(func(e: String) -> bool: return e.contains("initiative"))
	t.equal(errors, [], "and the running rows are valid")


static func _set_relation(state: GameState, id: String, score: float) -> void:
	(state.country.relations[id] as Country.BilateralRelation).score = score
	(state.world_country(id).relations[state.country.id] as Country.BilateralRelation).score = score


## A save refuses more running rows than MAX_RUNNING, so the start has to.
func _test_no_more_run_than_a_save_holds(t) -> void:
	var state := _state()
	var refusal := ""
	for other: Country in state.world:
		var result := InitiativeSim.start(state, "improve", other.id)
		if not result.get("ok", false) and state.foreign.initiatives.size() >= InitiativeSim.MAX_RUNNING:
			refusal = String(result.get("error", ""))
	t.equal(state.foreign.initiatives.size(), InitiativeSim.MAX_RUNNING, "no more run than a save holds")
	t.equal(refusal, InitiativeSim.line("too_many", {"count": InitiativeSim.MAX_RUNNING}), "and the next is refused in words")
	t.truth(not Array(StateValidator.validate(state)).has("too many running initiatives"), "so the campaign still saves")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_no_more_run_than_a_save_holds(t)
	_test_start_refuses_and_accepts(t)
	_test_improve_builds_over_months_and_pays_in_trust(t)
	_test_an_overloaded_ministry_slows_every_row(t)
	_test_a_slow_finish_loses_effect(t)
	_test_a_meeting_is_a_summit(t)
	_test_trade_signs_a_treaty_and_pulls_towards_the_partner(t)
	_test_a_guarantee_alarms_rivals(t)
	_test_sanction_condemn_and_lift(t)
	_test_withdraw_ends_a_treaty(t)
	_test_cancel_frees_the_ministry(t)
	_test_a_run_is_valid_and_deterministic(t)
	quit(t.finish())
