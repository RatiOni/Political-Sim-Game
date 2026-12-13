extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(role: String) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": 424242})
	state.rng = SimRng.from_seed(424242)
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	for seat in state.foreign.leaders:
		state.foreign.leaders[seat]["trust"] = 0.5
	return state


static func _ruling(state: GameState) -> Faction:
	for f in state.country.factions:
		if f.id == state.ruling_faction_id:
			return f
	return null


func _test_out_of_office_only_a_meeting_is_open(t) -> void:
	var state := _state("opposition")
	t.truth(not state.player.in_government, "sanity: the player is in opposition")
	for kind in ["improve", "trade", "aid", "guarantee", "play_off"]:
		var r := InitiativeSim.start(state, kind, "veldoria")
		t.truth(not r.get("ok", true) and String(r["error"]) == InitiativeSim.line("government_only"), "%s belongs to the government" % kind)
	var r := InitiativeSim.start(state, "meet", "veldoria")
	t.truth(r.get("ok", false), "but a leader can be met")
	t.equal(state.foreign.initiatives.size(), 0, "a meeting takes no time and loads no ministry")
	t.truth(String(r["message"]).contains(String(state.foreign.leaders["veldoria"]["name"])), "the message names the leader (%s)" % r["message"])


func _test_a_meeting_builds_trust_that_carries_into_office(t) -> void:
	var state := _state("opposition")
	var veldoria := state.world_country("veldoria")
	(veldoria.relations["krasova"] as Country.BilateralRelation).score = -0.8
	(veldoria.relations["ozmara"] as Country.BilateralRelation).score = 0.8
	var f := state.foreign.leaders
	var shares := (state.foreign.influence["ardenia"] as Dictionary).duplicate()
	var summit: Variant = state.campaign_meta.get("last_summit_turn", -999)
	InitiativeSim.start(state, "meet", "veldoria")
	t.near(float(f["veldoria"]["trust"]), 0.5 + InitiativeSim.OPPOSITION_MEET_TRUST, 1e-9, "the leader trusts the opposition leader more")
	t.near(float(f["krasova"]["trust"]), 0.5 - InitiativeSim.OPPOSITION_MEET_TRUST * LeaderSim.RIVAL_SHARE, 1e-9, "their rival less")
	t.near(float(f["ozmara"]["trust"]), 0.5 + InitiativeSim.OPPOSITION_MEET_TRUST * LeaderSim.ALLY_SHARE, 1e-9, "their ally a little more")
	t.equal(state.foreign.influence["ardenia"], shares, "the state's orientation is not the opposition's to move")
	t.equal(state.campaign_meta.get("last_summit_turn", -999), summit, "and no state summit is held")
	var again := InitiativeSim.start(state, "meet", "veldoria")
	t.truth(not again.get("ok", true) and String(again["error"]) == InitiativeSim.line("cooldown_meet", {"leader": LeaderSim.for_country(state, "veldoria")["name"], "months": InitiativeSim.MEET_COOLDOWN}), "the same leader is not met twice at once (%s)" % again.get("error", ""))
	t.truth(InitiativeSim.start(state, "meet", "ozmara").get("ok", false), "but another can be")
	state.turn += InitiativeSim.MEET_COOLDOWN
	t.truth(InitiativeSim.start(state, "meet", "veldoria").get("ok", false), "and the first again after the cooldown")
	var trust := float(f["veldoria"]["trust"])
	OppositionSim.take_office(state)
	t.truth(state.player.in_government, "sanity: the player takes office")
	t.equal(float(f["veldoria"]["trust"]), trust, "the trust is still there")
	t.truth(InitiativeSim.start(state, "improve", "veldoria").get("ok", false), "and the state's initiatives are open")


func _test_a_country_with_no_leader_cannot_be_met(t) -> void:
	var state := _state("opposition")
	var unseated := state.world.filter(func(c: Country) -> bool: return LeaderSim.for_country(state, c.id).is_empty())
	t.truth(not unseated.is_empty(), "sanity: some countries have no seated leader")
	var r := InitiativeSim.start(state, "meet", unseated[0].id)
	t.truth(not r.get("ok", true) and String(r["error"]) == InitiativeSim.line("no_leader", {"country": unseated[0].name}), "there is no one to meet (%s)" % r.get("error", ""))


func _test_losing_office_lapses_every_initiative(t) -> void:
	var state := _state("government")
	InitiativeSim.start(state, "improve", "veldoria")
	InitiativeSim.start(state, "trade", "hanlin")
	t.equal(state.foreign.initiatives.size(), 2, "sanity: two are running")
	OppositionSim.leave_office(state)
	t.equal(state.foreign.initiatives.size(), 0, "a change of power ends them")
	t.truth(Agenda.lines(state).any(func(l: String) -> bool: return l == InitiativeSim.line("lapsed", {"count": 2})), "and says so")
	t.equal(Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("initiative")), [], "the state is valid out of office")
	t.equal(InitiativeSim.lapse_all(state), 0, "lapsing nothing is quiet")


func _test_the_sitting_government_follows_its_ideology(t) -> void:
	var nationalist := _state("opposition")
	_ruling(nationalist).ideology.social = -0.8
	nationalist.turn = 3
	(nationalist.country.relations["krasova"] as Country.BilateralRelation).score = -0.5
	var krasova := float(nationalist.foreign.influence["ardenia"]["krasova"])
	var concert := float(nationalist.foreign.influence["ardenia"]["concert"])
	var rel_k := (nationalist.country.relations["krasova"] as Country.BilateralRelation).score
	var rel_c := (nationalist.country.relations["aldermark"] as Country.BilateralRelation).score
	t.equal(GovernmentForeign.lean_of(nationalist), "nationalist", "a nationalist government is read as one")
	GovernmentForeign.monthly(nationalist)
	t.near(float(nationalist.foreign.influence["ardenia"]["krasova"]) - krasova, GovernmentForeign.IMPROVE_SHIFT, 1e-9, "it draws Ardenia towards Krasova")
	t.near(float(nationalist.foreign.influence["ardenia"]["concert"]) - concert, GovernmentForeign.COOL_SHIFT, 1e-9, "and away from the Concert")
	t.near((nationalist.country.relations["krasova"] as Country.BilateralRelation).score - rel_k, GovernmentForeign.IMPROVE_RELATION, 1e-9, "relations with Krasova warm")
	t.near((nationalist.country.relations["aldermark"] as Country.BilateralRelation).score - rel_c, GovernmentForeign.COOL_RELATION, 1e-9, "and with the Concert cool")
	var minister := InitiativeSim.minister(nationalist)
	var wire := Agenda.world_lines(nationalist)
	t.equal(wire.size(), 2, "both moves are on the wire")
	t.truth(wire.all(func(l: String) -> bool: return l.contains(minister.name)), "under the foreign minister's name")
	var liberal := _state("opposition")
	_ruling(liberal).ideology.social = 0.8
	t.equal(GovernmentForeign.lean_of(liberal), "liberal", "a liberal one is read as one")
	liberal.turn = 3
	var concert_l := float(liberal.foreign.influence["ardenia"]["concert"])
	GovernmentForeign.monthly(liberal)
	t.near(float(liberal.foreign.influence["ardenia"]["concert"]) - concert_l, GovernmentForeign.IMPROVE_SHIFT, 1e-9, "it draws Ardenia towards the Concert")
	var centrist := _state("opposition")
	_ruling(centrist).ideology.social = 0.0
	centrist.turn = 3
	GovernmentForeign.monthly(centrist)
	t.equal(Agenda.world_lines(centrist).size(), 1, "a centrist government makes one move, towards Hanlin")


func _test_the_government_moves_every_third_month_and_only_out_of_office(t) -> void:
	var state := _state("opposition")
	state.turn = 4
	GovernmentForeign.monthly(state)
	t.equal(Agenda.world_lines(state).size(), 0, "not in an off month")
	var governing := _state("government")
	governing.turn = 3
	GovernmentForeign.monthly(governing)
	t.equal(Agenda.world_lines(governing).size(), 0, "and never while the player governs")
	var drawn := _state("opposition")
	drawn.turn = 3
	var rng0 := drawn.rng.to_dict()
	GovernmentForeign.monthly(drawn)
	t.equal(drawn.rng.to_dict(), rng0, "it draws nothing from state.rng")


func _test_the_close_runs_both(t) -> void:
	var state := _state("opposition")
	state.turn = 2
	NativeGameScript.next_month(state)
	t.equal(state.turn, 3, "sanity: the month closed on a third month")
	t.truth(not Agenda.world_lines(state).is_empty() or not state.monthly_news.is_empty(), "the close ran the government's foreign policy")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_out_of_office_only_a_meeting_is_open(t)
	_test_a_meeting_builds_trust_that_carries_into_office(t)
	_test_a_country_with_no_leader_cannot_be_met(t)
	_test_losing_office_lapses_every_initiative(t)
	_test_the_sitting_government_follows_its_ideology(t)
	_test_the_government_moves_every_third_month_and_only_out_of_office(t)
	_test_the_close_runs_both(t)
	quit(t.finish())
