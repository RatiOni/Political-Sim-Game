extends SceneTree
## L10 "opposition as a game": claims that build, a follow-up situation, courted
## blocs in the confidence count, the government's counter, and their save.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const MOVE := "market_statement"


static func _state(role: String = "opposition", seed: int = 101010) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": seed})
	state.rng = SimRng.from_seed(seed)
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 120.0
	return state


static func _ruling_wing(state: GameState) -> Faction.Wing:
	var ruling := OppositionSim.ruling_party(state)
	return null if ruling == null or ruling.wings.is_empty() else ruling.wings[0]


func _test_a_claim_builds_and_decays(t) -> void:
	var state := _state()
	var signal_id := String(MonthlyMoves.definition(MOVE)["signal"])
	t.truth(bool(MonthlyMoves.take(state, MOVE, true)["ok"]), "a campaign move is taken out of office")
	t.near(float(state.opposition.claims[signal_id]["weight"]), OppositionSim.CLAIM_STEP, 1e-6, "it stakes a claim on its problem")
	OppositionSim.note_claim(state, signal_id)
	t.near(float(state.opposition.claims[signal_id]["weight"]), 2.0 * OppositionSim.CLAIM_STEP, 1e-6, "a second move on it builds the claim")
	for _i in range(8):
		OppositionSim.note_claim(state, signal_id)
	t.near(float(state.opposition.claims[signal_id]["weight"]), OppositionSim.CLAIM_CAP, 1e-6, "up to the cap")
	OppositionSim._decay_claims(state)
	t.near(float(state.opposition.claims[signal_id]["weight"]), OppositionSim.CLAIM_CAP - OppositionSim.CLAIM_DECAY, 1e-6,
		"a month without one decays it")
	state.opposition.claims[signal_id]["weight"] = OppositionSim.CLAIM_DECAY * 0.5
	OppositionSim._decay_claims(state)
	t.truth(not state.opposition.claims.has(signal_id), "and a spent claim is gone")
	var month := _state()
	month.turn = 1  # off the government's counter cadence
	month.opposition.claims = {signal_id: {"weight": 0.5, "last_turn": 0}}
	OppositionSim.monthly(month)
	t.near(float(month.opposition.claims[signal_id]["weight"]), 0.5 - OppositionSim.CLAIM_DECAY, 1e-6, "the monthly close is what decays it")
	var governing := _state("government")
	governing.player.political_capital = 120.0
	t.truth(bool(MonthlyMoves.take(governing, MOVE, true)["ok"]), "the same move in government")
	t.truth(governing.opposition.claims.is_empty(), "writes no claim")


func _test_the_claim_is_worth_its_problem(t) -> void:
	var state := _state()
	var signal_id := String(MonthlyMoves.definition(MOVE)["signal"])
	state.opposition.pledges.clear()
	t.near(OppositionSim.claim_edge(state), 0.0, 1e-9, "no claims, no edge")
	t.near(OppositionSim.electoral_edge(state), OppositionSim.EMPTY_PLATFORM_EDGE, 1e-9, "and the empty platform reads as today")
	state.opposition.claims[signal_id] = {"weight": 1.0, "last_turn": state.turn}
	state.country.economy.inflation = 0.12
	var high := float(MonthlyMoves.all_signals(state)[signal_id])
	var edge_high := OppositionSim.claim_edge(state)
	t.near(edge_high, high * OppositionSim.CLAIM_EDGE_SCALE, 1e-9, "the edge is weight x salience x scale")
	t.near(OppositionSim.electoral_edge(state),
		clampf(OppositionSim.EMPTY_PLATFORM_EDGE + edge_high, OppositionSim.EDGE_FLOOR, OppositionSim.EDGE_CEILING), 1e-9,
		"and the election reads it")
	state.country.economy.inflation = 0.03
	var low := float(MonthlyMoves.all_signals(state)[signal_id])
	t.truth(low < high, "the problem eases (%.3f -> %.3f)" % [high, low])
	t.truth(OppositionSim.claim_edge(state) < edge_high, "and the claim on it is worth less")


func _test_a_follow_up_arrives_after_its_parent(t) -> void:
	var event := EventsSim.event_by_id("government_policy_retreat")
	var follow := EventsSim.event_by_id("opposition_alternative_tested")
	t.truth(EventsSim.is_playable(follow), "the follow-up situation is playable")
	var state := _state()
	EventsSim.apply_option(state, event, EventsSim.option_by_id(event, "publish_alternative"), Situation.new(), false)
	t.truth(Agenda.has_kind(state, "follow_up", "event_id", "opposition_alternative_tested"), "publishing the alternative books its test")
	var other := _state()
	EventsSim.apply_option(other, event, EventsSim.option_by_id(event, "let_pass"), Situation.new(), false)
	t.truth(not Agenda.has_kind(other, "follow_up", "event_id", "opposition_alternative_tested"), "letting it pass does not")
	var strong := _state()
	strong.opposition.credibility = OppositionSim.ALTERNATIVE_BAR
	OppositionSim.run_event(strong, "opposition_alternative_holds")
	t.truth(strong.opposition.credibility > OppositionSim.ALTERNATIVE_BAR, "credible costings survive and pay")
	var weak := _state()
	weak.opposition.credibility = OppositionSim.ALTERNATIVE_BAR - 0.1
	OppositionSim.run_event(weak, "opposition_alternative_holds")
	t.truth(weak.opposition.credibility < OppositionSim.ALTERNATIVE_BAR - 0.1, "weak ones are exposed and cost")
	# A test that cannot land in time is dropped, not held for a later term.
	for late in [1, 2]:
		var waiting := _state()
		waiting.turn = 10
		waiting.scheduled_events.append({"event_id": "opposition_alternative_tested", "due_turn": 10 - late, "target_country_id": ""})
		EventsSim._schedule_follow_ups(waiting, [])
		t.equal(Agenda.has_kind(waiting, "follow_up", "event_id", "opposition_alternative_tested"), late == 1, "booked %d month(s) late" % late)


func _test_courting_a_bloc(t) -> void:
	var state := _state()
	var w := _ruling_wing(state)
	t.truth(w != null, "the ruling party has a bloc to court")
	if w == null:
		return
	CauseLedger.set_value(state, w, "loyalty", BlocLeaders.LOYAL_ABOVE, CauseLedger.cause("event", "event_effect"))
	var result := OppositionActions.court_bloc(state, w.id)
	t.truth(bool(result["ok"]) and bool(result["listens"]), "a bloc not firmly loyal listens")
	t.near(w.loyalty, BlocLeaders.LOYAL_ABOVE - OppositionActions.COURT_STEP, 1e-6, "its loyalty falls through the ledger")
	t.equal(String(state.opposition.courted[w.id]["favour"]), "owed", "and its leader owes a favour")
	t.truth(CauseLedger.gaps(state).is_empty(), "the ledger still adds up")
	t.truth(OppositionActions.court_reason(state, w.id) != "", "it cannot be courted again at once")
	var loyal_state := _state()
	var lw := _ruling_wing(loyal_state)
	var start := BlocLeaders.LOYAL_ABOVE + 0.1
	CauseLedger.set_value(loyal_state, lw, "loyalty", start, CauseLedger.cause("event", "event_effect"))
	var refused := OppositionActions.court_bloc(loyal_state, lw.id)
	t.truth(bool(refused["ok"]) and not bool(refused["listens"]), "a loyal bloc turns you down")
	t.near(lw.loyalty, start - OppositionActions.COURT_BACKLASH, 1e-6, "and closes ranks")
	t.equal(String(loyal_state.opposition.courted[lw.id]["favour"]), "", "owing nothing")
	CauseLedger.set_value(loyal_state, lw, "loyalty", ConfidenceSim.DEFECT_THRESHOLD, CauseLedger.cause("event", "event_effect"))
	t.truth(not OppositionSim.courted_votes_against(loyal_state, lw), "a bloc that turned you down never counts as courted")
	t.truth(OppositionSim.courted_leans(loyal_state, "any_bill").is_empty(), "nor leans your way on bills")
	var own := OppositionSim.own_party(state)
	if own != null and not own.wings.is_empty():
		t.truth(OppositionActions.court_reason(state, own.wings[0].id) != "", "your own party's blocs are not courted here")
	var governing := _state("government")
	t.truth(OppositionActions.court_reason(governing, w.id) != "", "courting belongs to opposition")


func _test_a_courted_bloc_in_the_confidence_count(t) -> void:
	var state := _state()
	var ruling := OppositionSim.ruling_party(state)
	var w := _ruling_wing(state)
	if w == null:
		t.truth(false, "the ruling party has a bloc")
		return
	var seats := int(ParliamentaryVote._split_seats(ruling.wings, ruling.seats).get(w.id, 0))
	t.truth(seats > 0, "the courted bloc holds seats (%d)" % seats)
	var before := ConfidenceSim.tally(state)
	state.opposition.courted[w.id] = {"last_turn": state.turn, "favour": "owed", "called_on": ""}  # it listened
	CauseLedger.set_value(state, w, "loyalty", ConfidenceSim.DEFECT_THRESHOLD + 0.05, CauseLedger.cause("event", "event_effect"))
	t.equal(ConfidenceSim.tally(state), before, "above the mark a courted bloc votes as today")
	t.truth(OppositionSim.courted_leans(state, "any_bill").is_empty(), "and leans as today on bills")
	CauseLedger.set_value(state, w, "loyalty", ConfidenceSim.DEFECT_THRESHOLD, CauseLedger.cause("event", "event_effect"))
	var after := ConfidenceSim.tally(state)
	t.equal(int(after["for"]), int(before["for"]) - seats, "past the mark its seats leave the government")
	t.equal(int(after["against"]), int(before["against"]) + seats, "and vote against it")
	t.near(float(OppositionSim.courted_leans(state, "any_bill")[w.id]), -OppositionSim.COURTED_WHIP, 1e-9,
		"and lean against its bills")
	t.equal(OppositionActions.call_in_reason(state, w.id, "confidence"), OppositionSim.words("favour.reasons.already_against"),
		"a bloc already voting against is not asked for its favour")
	state.opposition.government_bill = OppositionSim.choose_bill(state)
	t.equal(OppositionActions.call_in_reason(state, w.id, "bill"), "", "on a bill the favour still adds weight")


func _test_a_favour_is_spent_once(t) -> void:
	var state := _state()
	var ruling := OppositionSim.ruling_party(state)
	var w := _ruling_wing(state)
	if w == null:
		t.truth(false, "the ruling party has a bloc")
		return
	# A landslide third party joins the government, so it survives the motion and no snap election clears the room.
	for f in state.country.factions:
		if f != ruling and f.id != state.player.faction_id:
			f.in_coalition = true
			f.seats += 1000
			break
	state.turn = ConfidenceSim.GRACE_AFTER_ELECTION
	var seats := int(ParliamentaryVote._split_seats(ruling.wings, ruling.seats).get(w.id, 0))
	var before := ConfidenceSim.tally(state)
	t.truth(OppositionActions.call_in_courted(state, w.id, "confidence")["ok"] == false, "no courtship, no favour")
	state.opposition.courted[w.id] = {"last_turn": state.turn, "favour": "owed", "called_on": ""}
	t.truth(bool(OppositionActions.call_in_courted(state, w.id, "confidence")["ok"]), "a courted leader's favour is called in")
	t.equal(OppositionActions.call_in_reason(state, w.id, "confidence"), OppositionSim.words("favour.reasons.already_called"), "once")
	t.equal(int(ConfidenceSim.tally(state)["for"]), int(before["for"]) - seats, "on the motion, the bloc votes against")
	t.truth(bool(ConfidenceSim.call_vote(state).get("survived", false)), "the motion is voted and the government survives it")
	t.equal(String(state.opposition.courted[w.id]["favour"]), "spent", "the vote spends it")
	t.equal(String(state.opposition.courted[w.id]["called_on"]), "", "and clears the call")
	t.equal(ConfidenceSim.tally(state), before, "the next count is as before")
	t.truth(OppositionActions.call_in_courted(state, w.id, "confidence")["ok"] == false, "and it is refused a second time")
	state.opposition.courted[w.id]["last_turn"] = state.turn - OppositionActions.COURT_COOLDOWN
	CauseLedger.set_value(state, w, "loyalty", BlocLeaders.LOYAL_ABOVE, CauseLedger.cause("event", "event_effect"))
	t.truth(bool(OppositionActions.court_bloc(state, w.id)["ok"]), "it can be courted again")
	t.equal(String(state.opposition.courted[w.id]["favour"]), "owed", "and a spent favour is earned again")
	t.equal(OppositionActions.call_in_reason(state, w.id, "confidence"), "", "and can be called in")
	var bill_state := _state()
	var bw := _ruling_wing(bill_state)
	bill_state.opposition.courted[bw.id] = {"last_turn": bill_state.turn, "favour": "owed", "called_on": ""}
	t.truth(OppositionActions.call_in_courted(bill_state, bw.id, "bill")["ok"] == false, "with no government bill there is nothing to call it in on")
	bill_state.opposition.government_bill = OppositionSim.choose_bill(bill_state)
	t.truth(bool(OppositionActions.call_in_courted(bill_state, bw.id, "bill")["ok"]), "on a government bill it can be")
	var bill_id := bill_state.opposition.government_bill.id
	t.near(float(Favours.wings_on(bill_state, bill_id).get(bw.id, 0.0)), -Favours.FAVOUR_LEAN, 1e-9, "the bloc leans a favour's worth against it")
	bill_state.opposition.bill_introduced_turn = bill_state.turn - OppositionSim.RESPONSE_MONTHS
	OppositionSim.monthly(bill_state)
	t.truth(bill_state.opposition.government_bill == null, "the bill goes to its division")
	t.equal(String(bill_state.opposition.courted[bw.id]["favour"]), "spent", "which spends the favour")
	t.equal(String(bill_state.opposition.courted[bw.id]["called_on"]), "", "and clears the call")


func _test_a_change_of_government_clears_the_room(t) -> void:
	var state := _state()
	var w := _ruling_wing(state)
	if w == null:
		t.truth(false, "the ruling party has a bloc")
		return
	state.opposition.claims = {"inflation_pressure": {"weight": 0.75, "last_turn": 0}}
	state.opposition.government_bill = OppositionSim.choose_bill(state)
	state.opposition.courted[w.id] = {"last_turn": 0, "favour": "owed", "called_on": state.opposition.government_bill.id}
	OppositionSim.hand_over(state)
	t.truth(state.opposition.courted.is_empty(), "a new government carries over no courtship")
	t.equal(OppositionActions.call_in_reason(state, w.id, "confidence"), OppositionSim.words("favour.reasons.owes_nothing"),
		"and a lapsed bill leaves no call standing")
	t.equal(state.opposition.claims.size(), 1, "your claims stay yours")
	var taking := _state()
	taking.opposition.claims = {"inflation_pressure": {"weight": 0.75, "last_turn": 0}}
	taking.opposition.courted = {w.id: {"last_turn": 0, "favour": "owed", "called_on": ""}}
	OppositionSim.take_office(taking)
	t.truth(taking.opposition.claims.is_empty() and taking.opposition.courted.is_empty(), "taking office clears claims and courtships")


func _test_the_counter_cuts_the_strongest_claim(t) -> void:
	var state := _state()
	state.opposition.claims = {"inflation_pressure": {"weight": 1.0, "last_turn": 0},
		"household_hardship": {"weight": 0.5, "last_turn": 0}}
	var notes: Array[String] = []
	state.turn = OppositionSim.COUNTER_CADENCE + 1
	OppositionSim._counter(state, notes)
	t.near(float(state.opposition.claims["inflation_pressure"]["weight"]), 1.0, 1e-9, "off the cadence the government holds")
	state.turn = OppositionSim.COUNTER_CADENCE
	t.equal(OppositionSim.strongest_claim(state), "inflation_pressure", "the heaviest claim is the target")
	OppositionSim._counter(state, notes)
	t.near(float(state.opposition.claims["inflation_pressure"]["weight"]), 1.0 - OppositionSim.COUNTER_CUT, 1e-9, "on it, the strongest claim is cut")
	t.near(float(state.opposition.claims["household_hardship"]["weight"]), 0.5, 1e-9, "the others are left alone")
	t.equal(notes.size(), 1, "and the move is reported")
	var empty := _state()
	empty.turn = OppositionSim.COUNTER_CADENCE
	var none: Array[String] = []
	OppositionSim._counter(empty, none)
	t.truth(none.is_empty() and empty.opposition.claims.is_empty(), "with no claims it does nothing")


func _test_claims_and_courtships_are_saved(t) -> void:
	var state := _state()
	state.opposition.claims = {"inflation_pressure": {"weight": 0.75, "last_turn": 3}}
	state.opposition.courted = {"some_wing": {"last_turn": 2, "favour": "owed", "called_on": "confidence"}}
	var back := OppositionState.from_dict(state.opposition.to_dict())
	t.equal(back.claims, state.opposition.claims, "claims round-trip")
	t.equal(back.courted, state.opposition.courted, "courtships round-trip")
	var old := state.opposition.to_dict()
	old.erase("claims")
	old.erase("courted")
	var loaded := OppositionState.from_dict(old)
	t.truth(loaded != null and loaded.claims.is_empty() and loaded.courted.is_empty(), "an older save loads with none")


func _test_the_shadow_programme(t) -> void:
	var state := _state()
	state.opposition.claims = {"inflation_pressure": {"weight": 0.75, "last_turn": 3}}
	state.enacted_laws.append(LawActions.catalog_law(String(OppositionSim.ranked_bills(state)[0])))
	var row: Dictionary = PlanCourse.plan(state)[0]
	t.truth(row.has("shadow"), "in opposition the platform carries the shadow programme")
	t.equal(row["shadow"]["claims"], OppositionSim.claim_rows(state), "with the claims")
	var weighing: Array = row["shadow"]["government_shortlist"]
	t.equal(weighing.map(func(r: Dictionary) -> String: return r["id"]), OppositionSim.ranked_bills(state), "beside the government's programme")
	t.truth(not weighing.is_empty() and weighing.all(func(r: Dictionary) -> bool: return String(r["name"]) != ""), "each bill with a name to draw")
	var passed: Law = state.enacted_laws.back()
	t.equal((row["shadow"]["government_laws"] as Array).back(), {"id": passed.id, "name": passed.name}, "and its laws, by name")
	var section := OppositionActions.read_model(state)
	t.equal(section["claims"], OppositionSim.claim_rows(state), "the opposition section carries the claims")
	t.equal(section["shadow_programme"], row["shadow"], "and the same shadow programme")
	var governing := _state("government")
	t.truth(PlanCourse.plan(governing).all(func(r: Dictionary) -> bool: return not r.has("shadow")), "in government there is none")
	t.equal(OppositionActions.read_model(governing)["shadow_programme"], {}, "nor in the opposition section")


## What the screen reads and calls for courting: whether a bloc would listen, the reason a favour
## cannot be called, and both moves.
func _test_the_screen_can_court_and_call_in(t) -> void:
	var state := _state()
	var w := _ruling_wing(state)
	var row := func() -> Dictionary:
		var rows: Array = OppositionActions.read_model(state)["court"]
		return rows.filter(func(r: Dictionary) -> bool: return r["wing_id"] == w.id)[0]
	CauseLedger.set_value(state, w, "loyalty", BlocLeaders.LOYAL_ABOVE + 0.1, CauseLedger.cause("event", "event_effect"))
	t.equal(row.call()["listens"], false, "the row warns that a loyal bloc would turn you down")
	CauseLedger.set_value(state, w, "loyalty", BlocLeaders.LOYAL_ABOVE, CauseLedger.cause("event", "event_effect"))
	t.equal(row.call()["listens"], true, "and says when one would listen")
	var call_in := func() -> Dictionary: return row.call()["call_in"]
	t.equal(call_in.call()["confidence"], OppositionActions.call_in_reason(state, w.id, "confidence"), "the row says why no favour can be called yet")
	var game = NativeGameScript.new()
	game._state = state
	t.truth(bool(game.court_bloc(w.id)["ok"]), "the screen courts a bloc")
	t.equal(call_in.call()["confidence"], "", "which then owes a favour for the confidence vote")
	t.equal(call_in.call()["bill"], OppositionSim.words("favour.reasons.no_bill"), "and names why not for a bill, with none before parliament")
	t.truth(bool(game.call_in_courted(w.id, "confidence")["ok"]), "the screen calls it in")
	t.equal(String(state.opposition.courted[w.id]["called_on"]), "confidence", "on the confidence vote")
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_claim_builds_and_decays(t)
	_test_the_claim_is_worth_its_problem(t)
	_test_a_follow_up_arrives_after_its_parent(t)
	_test_the_screen_can_court_and_call_in(t)
	_test_courting_a_bloc(t)
	_test_a_courted_bloc_in_the_confidence_count(t)
	_test_a_favour_is_spent_once(t)
	_test_a_change_of_government_clears_the_room(t)
	_test_the_counter_cuts_the_strongest_claim(t)
	_test_claims_and_courtships_are_saved(t)
	_test_the_shadow_programme(t)
	quit(t.finish())
