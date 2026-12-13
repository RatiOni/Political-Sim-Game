extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


static func _state() -> GameState:
	var state := Leaders._state()
	for seat in state.foreign.leaders:
		state.foreign.leaders[seat]["trust"] = 0.6
	return state


static func _run_months(state: GameState, months: int) -> Array[String]:
	var notes: Array[String] = []
	for _m in range(months):
		state.turn += 1
		notes.append_array(InitiativeSim.monthly(state))
	return notes


static func _share(state: GameState, power: String) -> float:
	return float(state.foreign.influence[state.country.id][power])


static func _set_relation(state: GameState, id: String, score: float) -> void:
	(state.country.relations[id] as Country.BilateralRelation).score = score
	(state.world_country(id).relations[state.country.id] as Country.BilateralRelation).score = score


## A loan always costs the nationalist right what DiplomacyActions says it does.
static func _loan_hit(f: Faction) -> float:
	return float(DiplomacyActions.FX["loan_nationalist_loyalty"]) if f.ideology != null and f.ideology.social < -0.3 else 0.0


func _test_each_lender_names_its_conditions(t) -> void:
	var state := _state()
	t.equal(InitiativeSim.aid_terms_for(state, "aldermark"), "reforms", "a Concert state asks for reforms")
	t.equal(InitiativeSim.aid_terms_for(state, "krasova"), "political", "Krasova asks for political terms")
	t.equal(InitiativeSim.aid_terms_for(state, "hanlin"), "ports", "Hanlin asks for ports and resources")
	var plain := state.world.filter(func(c: Country) -> bool: return InitiativeSim.aid_terms_for(state, c.id) == "plain")
	t.truth(not plain.is_empty(), "everyone else lends with no conditions")
	var r := InitiativeSim.start(state, "aid", "aldermark")
	t.truth(r.get("ok", false), "aid starts with no terms named")
	t.equal(String(state.foreign.initiatives[0]["terms"]), "reforms", "and the lender's terms are written on the row")


func _test_reform_conditions_cost_labour_and_buy_a_cheaper_loan(t) -> void:
	var state := _state()
	var reform := EffectBundle.resolve_faction(state, "@reform")
	var labour := EffectBundle.resolve_faction(state, "@labour")
	reform.loyalty = 0.0
	labour.loyalty = 0.0
	_set_relation(state, "aldermark", 0.0)
	var loans := state.country.economy.loans.size()
	var other := state.world_country("aldermark")
	var cheap := float(DiplomacyActions._loan_terms(state, other, InitiativeSim.loan_extra(state, "aldermark", "reforms"))["rate"])
	var plain := float(DiplomacyActions._loan_terms(state, other, InitiativeSim.loan_extra(state, "aldermark", "plain"))["rate"])
	t.truth(cheap < plain, "reform conditions buy a cheaper rate (%.4f < %.4f)" % [cheap, plain])
	InitiativeSim.start(state, "aid", "aldermark")
	_run_months(state, 4)
	t.equal(state.country.economy.loans.size(), loans + 1, "after four months the loan is made")
	t.near(float(state.country.economy.loans[-1]["rate"]), cheap, 1e-9, "at the quoted rate")
	t.near(reform.loyalty, 0.03 + _loan_hit(reform), 1e-9, "reformers approve")
	t.near(labour.loyalty, -0.04 + _loan_hit(labour), 1e-9, "labour does not")
	t.near(float(state.foreign.leaders["concert"]["trust"]), 0.6 + LeaderSim.VERB_TRUST["foreign_loan"] + float(InitiativeSim.spec("aid", "reforms")["trust_extra"]), 1e-9, "and the lender's trust rises by the loan and the conditions")
	t.truth(not InitiativeSim.start(state, "aid", "aldermark").get("ok", true), "a second loan from the same lender is refused while one is repaid")


func _test_political_terms_and_port_deals_differ(t) -> void:
	var state := _state()
	var nationalist := EffectBundle.resolve_faction(state, "@nationalist")
	var reform := EffectBundle.resolve_faction(state, "@reform")
	nationalist.loyalty = 0.0
	reform.loyalty = 0.0
	var plain_amount := float(DiplomacyActions._loan_terms(state, state.world_country("krasova"))["amount"])
	t.truth(InitiativeSim.start(state, "aid", "krasova").get("ok", false), "Krasova will lend to a government it trusts")
	_run_months(state, 4)
	t.near(float(state.country.economy.loans[-1]["principal"]), plain_amount * 1.3, 1e-6, "it lends a third more")
	t.near(nationalist.loyalty, 0.05 + _loan_hit(nationalist), 1e-9, "nationalists approve")
	t.near(reform.loyalty, -0.05 + _loan_hit(reform), 1e-9, "reformers do not")
	var hanlin := _state()
	var before := (hanlin.country.relations["hanlin"] as Country.BilateralRelation).trade_volume
	InitiativeSim.start(hanlin, "aid", "hanlin")
	_run_months(hanlin, 4)
	t.truth((hanlin.country.relations["hanlin"] as Country.BilateralRelation).trade_volume >= before + 299.0, "a port deal opens Hanlin's trade")


func _test_a_lender_must_trust_you(t) -> void:
	var state := _state()
	state.foreign.leaders["krasova"]["trust"] = 0.1
	var r := InitiativeSim.start(state, "aid", "krasova")
	t.truth(not r.get("ok", true) and String(r["error"]).contains("trust"), "a distrustful lender refuses (%s)" % r.get("error", ""))


func _test_bloc_steps_follow_membership(t) -> void:
	var state := _state()
	var solheim := InitiativeSim.bloc_steps_for(state, "solheim")
	t.truth("concert_agreement" in solheim and "meridian_partnership" in solheim, "Solheim, anchor of both, offers both tracks (%s)" % [solheim])
	t.truth(not ("concert_application" in solheim), "a step already held is not offered")
	var krasova := InitiativeSim.bloc_steps_for(state, "krasova")
	t.equal(krasova, ["union_observer", "union_member"] as Array[String], "Krasova offers the Union's steps, and no exit while Ardenia is outside")
	state.foreign.reached["union_observer"] = state.turn
	t.truth("union_leave" in InitiativeSim.bloc_steps_for(state, "krasova"), "an observer can leave")
	var outside := state.world.filter(func(c: Country) -> bool: return InitiativeSim.bloc_steps_for(state, c.id).is_empty())
	t.truth(not outside.is_empty(), "a country in no bloc offers none")
	var r := InitiativeSim.start(state, "bloc", outside[0].id, "union_member")
	t.truth(not r.get("ok", true), "a step from the wrong country is refused (%s)" % r.get("error", ""))


func _test_a_bloc_step_takes_months_and_moves_the_sphere(t) -> void:
	var state := _state()
	var columbria := _share(state, "columbria")
	var krasova_rel := (state.country.relations["krasova"] as Country.BilateralRelation).score
	t.truth(InitiativeSim.start(state, "bloc", "solheim", "meridian_partnership").get("ok", false), "the partnership talks start")
	t.truth(not InitiativeSim.start(state, "bloc", "krasova", "union_observer").get("ok", true), "only one bloc negotiation at a time")
	_run_months(state, 3)
	t.truth(not state.foreign.reached.has("meridian_partnership"), "three months in nothing is signed")
	_run_months(state, 1)
	t.truth(state.foreign.reached.has("meridian_partnership"), "after four the partnership stands")
	t.near(_share(state, "columbria") - columbria, InitiativeSim.BLOC_SHIFT["meridian_partnership"][1], 1e-9, "Columbria's hold on Ardenia rises by the stated amount")
	t.truth((state.country.relations["krasova"] as Country.BilateralRelation).score < krasova_rel, "Krasova notices")
	t.near(float(state.foreign.leaders["columbria"]["trust"]), 0.6 + LeaderSim.ORIENTATION_TRUST["meridian_partnership"]["columbria"], 1e-9, "and Columbria's leader trusts you more")
	var rows := InitiativeSim.trust_rows(state, "bloc", "union_member", "krasova")
	t.equal(rows.size(), 2, "the hover lists the two leaders a Union step moves")
	var observer := InitiativeSim.start(state, "bloc", "krasova", "union_member")
	t.truth(not observer.get("ok", true), "membership needs observer status first (%s)" % observer.get("error", ""))


func _test_the_isf_can_be_renegotiated_only_when_suspended(t) -> void:
	var state := _state()
	var r := InitiativeSim.start(state, "isf", InitiativeSim.ISF_ID)
	t.truth(not r.get("ok", true) and String(r["error"]).contains("not suspended"), "a running programme has nothing to renegotiate (%s)" % r.get("error", ""))
	state.foreign.isf["suspended"] = true
	t.truth(InitiativeSim.start(state, "isf", InitiativeSim.ISF_ID).get("ok", false), "a suspended programme can be renegotiated")
	_run_months(state, 1)
	t.equal(Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("initiative")), [], "the ISF row is valid while it runs")
	t.truth(bool(state.foreign.isf["suspended"]), "and the programme is still suspended")
	_run_months(state, 1)
	t.truth(not bool(state.foreign.isf["suspended"]), "after two months the suspension lifts")
	t.truth(float(state.foreign.isf["disbursed"]) > 0.0, "and the held tranche is released")


func _test_playing_powers_off_needs_a_contested_state_and_a_lever(t) -> void:
	var state := _state()
	t.equal(InitiativeSim.play_off_pair(state), ["concert", "krasova"], "Ardenia starts contested between the Concert and Krasova")
	t.equal(InitiativeSim.play_off_lever(state, "krasova"), "concert", "against Krasova the lever is the Concert")
	t.equal(InitiativeSim.play_off_lever(state, "hanlin"), "", "Hanlin is not one of the two")
	var wrong := InitiativeSim.start(state, "play_off", "hanlin")
	t.truth(not wrong.get("ok", true), "a third power cannot be played (%s)" % wrong.get("error", ""))
	state.foreign.influence["ardenia"] = {"concert": 0.7, "columbria": 0.05, "krasova": 0.05, "hanlin": 0.05}
	var aligned := InitiativeSim.start(state, "play_off", "krasova")
	t.truth(not aligned.get("ok", true) and String(aligned["error"]) == InitiativeSim.line("not_contested"), "only while contested (%s)" % aligned.get("error", ""))


func _test_a_play_off_pays_when_the_lever_trusts_you(t) -> void:
	var state := _state()
	var concert := _share(state, "concert")
	var krasova := _share(state, "krasova")
	var krasova_trust := float(state.foreign.leaders["krasova"]["trust"])
	var revenue := state.modifiers.size()
	t.truth(InitiativeSim.start(state, "play_off", "krasova").get("ok", false), "it starts")
	_run_months(state, 3)
	t.near(_share(state, "concert") - concert, InitiativeSim.PLAY_OFF_SHIFT, 1e-9, "both powers raise their hold on Ardenia: the Concert")
	t.near(_share(state, "krasova") - krasova, InitiativeSim.PLAY_OFF_SHIFT, 1e-9, "and Krasova")
	t.near(float(state.foreign.leaders["krasova"]["trust"]) - krasova_trust, InitiativeSim.PLAY_OFF_WIN_TRUST, 1e-9, "the target's leader is pleased to be courted")
	t.equal(state.modifiers.size(), revenue + 1, "an aid grant is booked")
	var grant: Modifier = state.modifiers[-1]
	t.truth(grant.target == "budget_revenue" and grant.magnitude > 0.0 and grant.hold_duration == InitiativeSim.PLAY_OFF_MONTHS - 1, "for a year")
	t.truth(not InitiativeSim.start(state, "play_off", "krasova").get("ok", true), "and it cannot be repeated at once")
	state.turn += InitiativeSim.PLAY_OFF_COOLDOWN
	t.truth(InitiativeSim.start(state, "play_off", "krasova").get("ok", false), "but can after a year")


func _test_a_play_off_backfires_when_the_lever_does_not_trust_you(t) -> void:
	var state := _state()
	state.foreign.leaders["concert"]["trust"] = InitiativeSim.PLAY_OFF_TRUST - 0.1
	var concert := _share(state, "concert")
	var before := float(state.foreign.leaders["krasova"]["trust"])
	var grants := state.modifiers.size()
	InitiativeSim.start(state, "play_off", "krasova")
	_run_months(state, 3)
	t.near(float(state.foreign.leaders["krasova"]["trust"]) - before, InitiativeSim.PLAY_OFF_FAIL_TRUST, 1e-9, "the target saw through it")
	t.equal(_share(state, "concert"), concert, "no hold moves")
	t.equal(state.modifiers.size(), grants, "and no aid arrives")
	t.truth(not InitiativeSim.play_off_works(state, "krasova"), "the hover can say so beforehand")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_each_lender_names_its_conditions(t)
	_test_reform_conditions_cost_labour_and_buy_a_cheaper_loan(t)
	_test_political_terms_and_port_deals_differ(t)
	_test_a_lender_must_trust_you(t)
	_test_bloc_steps_follow_membership(t)
	_test_a_bloc_step_takes_months_and_moves_the_sphere(t)
	_test_the_isf_can_be_renegotiated_only_when_suspended(t)
	_test_playing_powers_off_needs_a_contested_state_and_a_lever(t)
	_test_a_play_off_pays_when_the_lever_trusts_you(t)
	_test_a_play_off_backfires_when_the_lever_does_not_trust_you(t)
	quit(t.finish())
