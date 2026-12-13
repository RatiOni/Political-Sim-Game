extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")
const EVENT_IDS := ["approach_crisis_border", "approach_crisis_trade", "approach_crisis_war"]


## Registers bare events for the length of a test, so this file does not depend on the catalogue.
static func _with_events(body: Callable) -> void:
	EventsSim.event_by_id("border_incident")
	var kept := {}
	for id in EVENT_IDS:
		kept[id] = EventsSim._by_id.get(id, null)
		EventsSim._by_id[id] = {"id": id, "approach": {"kind": "warning", "want": "crisis"}}
	body.call()
	for id in EVENT_IDS:
		if kept[id] == null:
			EventsSim._by_id.erase(id)
		else:
			EventsSim._by_id[id] = kept[id]


static func _without_rotating_seats(state: GameState) -> void:
	for seat in state.foreign.leaders.keys():
		if bool(state.foreign.leaders[seat]["rotating"]):
			state.foreign.leaders.erase(seat)


static func _plain_trade(state: GameState, ids: Array) -> void:
	for id in ids:
		var rel := state.country.relations[id] as Country.BilateralRelation
		rel.trade_volume = 0.0
		rel.treaties.clear()


func _test_ardenia_s_neighbours_are_read_either_way_round(t) -> void:
	var state := Fixture.state()
	var near := CrisisApproach.ardenia_neighbours(state)
	for id in ["veldoria", "krasova", "merova", "ozmara"]:
		t.truth(id in near, "%s borders Ardenia" % id)
	t.truth(not ("drevnia" in near) and not ("ardenia" in near), "Drevnia does not, and Ardenia is not its own neighbour")


func _test_a_crisis_touches_ardenia_by_border_trade_treaty_or_choice(t) -> void:
	var state := Fixture.state()
	_plain_trade(state, ["drevnia", "marisca", "ilmar", "ozmara"])
	var far := Fixture.open(state, "border", "drevnia", "marisca")
	t.truth(not CrisisApproach.touches(state, far), "a quarrel between two strangers does not")
	var near := Fixture.open(state, "border", "ilmar", "ozmara")
	t.truth(CrisisApproach.touches(state, near), "one with a state on Ardenia's border does")
	(state.country.relations["marisca"] as Country.BilateralRelation).trade_volume = CrisisApproach.TOUCH_TRADE
	t.truth(CrisisApproach.touches(state, far), "so does one with a state Ardenia trades with")
	(state.country.relations["marisca"] as Country.BilateralRelation).trade_volume = CrisisApproach.TOUCH_TRADE - 1.0
	t.truth(not CrisisApproach.touches(state, far), "just under the line it does not")
	(state.country.relations["drevnia"] as Country.BilateralRelation).treaties.append({"id": "t", "type": "trade", "name": "Pact", "parties": [], "turns_active": 0})
	t.truth(CrisisApproach.touches(state, far), "or holds a treaty with")
	(state.country.relations["drevnia"] as Country.BilateralRelation).treaties.clear()
	far["player_side"] = "a"
	t.truth(CrisisApproach.touches(state, far), "and one the player has taken a side in")


func _test_the_asker_is_whoever_has_a_seat_and_a_side(t) -> void:
	var state := Fixture.state()
	_without_rotating_seats(state)
	var near := Fixture.open(state, "border", "ilmar", "ozmara")
	t.equal(CrisisApproach.asker(state, near), {"country_id": "ozmara", "side": "b"}, "a party with a seat asks for itself")
	var far := Fixture.open(state, "border", "drevnia", "marisca")
	t.equal(CrisisApproach.asker(state, far), {}, "two unseated states and no backers: nobody can ask")
	far["backs"] = {"kalvia": "a", "krasova": "b", "hanlin": "a"}
	t.equal(CrisisApproach.asker(state, far), {"country_id": "hanlin", "side": "a"}, "a backing power asks, the first by id")
	far["backs"] = {"concert": "a"}
	var who := CrisisApproach.asker(state, far)
	t.equal(who["side"], "a", "the Concert speaks through its lead state")
	t.equal(LeaderSim.for_country(state, String(who["country_id"])), state.foreign.leaders["concert"], "and that state's seat is the Concert's")


func _test_monthly_books_one_approach_with_the_usual_throttles(t) -> void:
	_with_events(func() -> void:
		var state := Fixture.state()
		_without_rotating_seats(state)
		_plain_trade(state, ["ilmar", "ozmara", "drevnia", "marisca"])
		state.turn = 20
		state.foreign.approach_last_turn = -99
		var near := Fixture.open(state, "war", "ilmar", "ozmara")
		var far := Fixture.open(state, "border", "drevnia", "marisca")
		var rng_before := state.rng.to_dict()
		var fires := state.event_history.size()
		CrisisApproach.monthly(state)
		t.equal(near["approach"], "sent", "the crisis that touches Ardenia is the one that asks")
		t.equal(near["asker"], {"country_id": "ozmara", "side": "b"}, "through Ozmara's leader")
		t.truth(bool(near["touched"]) and not bool(far["touched"]), "the touch is remembered")
		t.equal(far["approach"], "", "and the far one asks nobody")
		var booked := Agenda._beats(state).filter(func(b: Dictionary) -> bool: return String(b["kind"]) == "situation_arrives")
		t.equal(booked.size(), 1, "one arrival is booked")
		t.equal([booked[0]["data"]["event_id"], booked[0]["data"]["target_country_id"]], ["approach_crisis_war", "ozmara"], "the war event, addressed to Ozmara")
		t.truth(int(booked[0]["day_index"]) > state.day_index - Calendar.days_in_month(state.year, state.month), "on a day of this month")
		t.equal(state.foreign.approach_last_turn, 20, "the approach clock is set, so ApproachSim waits")
		t.equal(state.foreign.leaders["ozmara"]["last_approach_turn"], 20, "and so is the leader's")
		t.equal(state.event_fire_history["approach_crisis_war"], 20, "the event is stamped")
		t.equal(state.event_history.size(), fires, "but nothing is answered")
		t.equal(state.rng.to_dict(), rng_before, "and the campaign stream is untouched")
		# The same month again: the gap holds.
		near["approach"] = ""
		CrisisApproach.monthly(state)
		t.equal(near["approach"], "", "a second approach in the same month waits")
		state.turn = 20 + ApproachSim.MIN_GAP_MONTHS
		CrisisApproach.monthly(state)
		t.equal(near["approach"], "", "and the same event waits out its cooldown")
		state.turn = 20 + CrisisApproach.EVENT_COOLDOWN
		state.foreign.approach_last_turn = -99
		Agenda.cancel(state, "situation_arrives")
		CrisisApproach.monthly(state)
		t.equal(near["approach"], "sent", "and may come again after eighteen months"))


func _test_monthly_holds_back_when_the_desk_is_full_or_out_of_office(t) -> void:
	_with_events(func() -> void:
		var full := Fixture.state()
		_without_rotating_seats(full)
		full.turn = 20
		var row := Fixture.open(full, "war", "ilmar", "ozmara")
		for _i in range(ApproachSim.MAX_OPEN):
			Agenda.schedule(full, full.day_index + 5, "situation_arrives", {"event_id": "approach_trade_offer", "target_country_id": "", "follows_on": false})
		CrisisApproach.monthly(full)
		t.equal(row["approach"], "", "with two approaches already waiting, none is added")
		var opposition := Fixture.state(424242, "opposition")
		_without_rotating_seats(opposition)
		opposition.turn = 20
		var seen := Fixture.open(opposition, "war", "ilmar", "ozmara")
		CrisisApproach.monthly(opposition)
		t.equal([seen["approach"], seen["touched"]], ["", false], "out of office nobody asks and nothing is tracked"))


func _test_no_event_in_the_catalogue_books_nothing(t) -> void:
	var state := Fixture.state()
	_without_rotating_seats(state)
	state.turn = 20
	var row := Fixture.open(state, "war", "ilmar", "ozmara")
	EventsSim.event_by_id("border_incident")
	if not EventsSim.event_by_id("approach_crisis_war").is_empty():
		t.pending("the catalogue already carries the crisis events", "Task 9 has landed: test_crisis_approach_events covers booking")
		return
	CrisisApproach.monthly(state)
	t.equal(row["approach"], "", "with no such event authored there is nothing to book")


func _test_the_answers_back_a_side_and_cost_nothing(t) -> void:
	var state := Fixture.state()
	_without_rotating_seats(state)
	var row := Fixture.open(state, "war", "ilmar", "ozmara")
	row["asker"] = {"country_id": "ozmara", "side": "b"}
	t.truth(Arcs.has_handler("crisis_back_asker") and Arcs.has_handler("crisis_back_other"), "both answers are known handlers")
	var load := MinistryGate.commitments_for(state, "Foreign Affairs")
	var pc := state.player.political_capital
	var before_b := CrisisStrength.side_strength(state, row, "b")
	row["backs"] = {}
	t.equal(Arcs.run(state, "crisis_back_asker", "ozmara"), "Ardenia backs Ozmara.", "backing the asker says so")
	t.equal(row["player_side"], "b", "and takes the asker's side")
	row["backs"] = CrisisStrength.backers(state, row)
	t.truth(CrisisStrength.side_strength(state, row, "b") > before_b or before_b == 0.0, "Ardenia's weight now counts on that side")
	t.equal(Arcs.run(state, "crisis_back_other", "ozmara"), "Ardenia backs Ilmar.", "backing the other side says so")
	t.equal(row["player_side"], "a", "and flips the choice")
	t.equal(Arcs.run(state, "crisis_back_asker", "nobody"), "", "an answer to a crisis that is gone does nothing")
	t.equal(MinistryGate.commitments_for(state, "Foreign Affairs"), load, "no capacity is used")
	t.equal(state.player.political_capital, pc, "and no capital")


func _test_the_close_calls_it(t) -> void:
	var state := Fixture.state()
	state.turn = 10
	var row := Fixture.open(state, "border", "ilmar", "ozmara")
	ForeignSim.monthly(state)
	t.truth(bool(row["touched"]), "ForeignSim's monthly step marks the touch")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_ardenia_s_neighbours_are_read_either_way_round(t)
	_test_a_crisis_touches_ardenia_by_border_trade_treaty_or_choice(t)
	_test_the_asker_is_whoever_has_a_seat_and_a_side(t)
	_test_monthly_books_one_approach_with_the_usual_throttles(t)
	_test_monthly_holds_back_when_the_desk_is_full_or_out_of_office(t)
	_test_no_event_in_the_catalogue_books_nothing(t)
	_test_the_answers_back_a_side_and_cost_nothing(t)
	_test_the_close_calls_it(t)
	quit(t.finish())
