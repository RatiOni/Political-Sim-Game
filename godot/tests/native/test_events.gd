extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _config(seed: int = 424242, role: String = "contextual") -> Dictionary:
	return {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": seed}


static func _state(seed: int = 424242, role: String = "contextual") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), _config(seed, role))
	state.rng = SimRng.from_seed(seed)
	return state


## The close schedules arrivals as dated beats; walk the month's days to land
## them and to sweep lapses, as NativeGame.run_beats does.
static func _month(state: GameState) -> Array[String]:
	state.turn += 1
	var notes := EventsSim.monthly(state)
	for _d in range(Calendar.days_in_month(state.year, state.month)):
		Calendar.advance_day(state)
		notes.append_array(EventsSim.lapse_due(state))
		for beat in Agenda.take_due(state):
			if String(beat["kind"]) in ["situation_arrives", "follow_up"]:
				var arrived := EventsSim.arrive_beat(state, beat["data"])
				if String(arrived["line"]) != "":
					notes.append(String(arrived["line"]))
	return notes


static func _arrivals(notes: Array[String]) -> int:
	var n := 0
	for line in notes:
		if line.begins_with("A new situation"):
			n += 1
	return n


static func _force(state: GameState, event_id: String, target := "") -> Situation:
	var s := Situation.new()
	s.event_id = event_id
	s.arrived_turn = state.turn
	s.deadline_day_index = state.day_index + EventsSim.DEFAULT_DEADLINE_DAYS
	s.target_country_id = target
	state.pending_situations.append(s)
	return s


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null


func _test_catalog_integrity(t) -> void:
	var events := EventsSim.catalog()
	t.equal(events.size(), 77, "all 77 authored events load")
	var defaults_ok := true
	var gated_default := ""
	for e in events:
		var default := EventsSim.option_by_id(e, String(e.get("default_option_id", "")))
		if default.is_empty():
			defaults_ok = false
		elif default.get("requires", null) != null:
			gated_default = String(e["id"])
	t.truth(defaults_ok, "every event has a default option to fall back on")
	t.equal(gated_default, "", "no default option is gated (a lapse must always be possible)")
	var playable := events.size() - EventsSim.unplayable_events().size()
	t.truth(playable >= 20, "at least 20 events are fully playable now (%d)" % playable)
	var unhandled := EventsSim.event_by_id("opposition_by_election").duplicate(true)
	unhandled["options"][0]["on_apply"] = "no_such_handler"
	t.truth(not EventsSim.is_playable(unhandled), "events without consequence handlers are held back")
	t.equal(EventsSim.unplayable_events(), [] as Array[String], "and every authored event now has its handlers")
	t.truth(not ("labour_unrest_spreads" in EventsSim.unplayable_events()), "ordinary situations are playable")


func _test_no_unnamed_rules_remain(t) -> void:
	var bad := []
	for e in EventsSim.catalog():
		if String(e.get("condition", "")) == "<lambda>":
			bad.append(e["id"])
		for o in e.get("options", []):
			if o.get("requires", null) is String:
				bad.append("%s/%s" % [e["id"], o["id"]])
	t.equal(bad, [], "no condition or gate is an unnamed placeholder")


func _test_quiet_opening(t) -> void:
	var state := _state()
	var arrivals := 0
	for _i in range(EventsSim.QUIET_OPENING_MONTHS):
		arrivals += _arrivals(_month(state))
	t.equal(arrivals, 0, "a new government gets its first months without a crisis")


func _test_at_most_one_unprompted_arrival_a_month_and_a_capped_queue(t) -> void:
	var state := _state(7)
	var most := 0
	var longest := 0
	var total := 0
	for _i in range(60):
		var n := _arrivals(_month(state))
		most = maxi(most, n)
		total += n
		longest = maxi(longest, state.pending_situations.size())
	t.truth(most <= 1, "never more than one unprompted situation in a month")
	t.truth(longest <= EventsSim.MAX_PENDING, "the queue never exceeds %d" % EventsSim.MAX_PENDING)
	t.truth(total >= 5, "but five years is not uneventful (%d situations)" % total)


func _test_opposition_never_receives_government_business(t) -> void:
	var state := _state(11, "opposition")
	t.truth(not state.player.in_government, "sanity: opposition campaign")
	var wrong := ""
	for _i in range(60):
		_month(state)
		for s in state.pending_situations:
			if String(EventsSim.event_by_id(s.event_id).get("audience", "")) == "government":
				wrong = s.event_id
		state.pending_situations.clear()
	t.equal(wrong, "", "an opposition leader is never handed a government decision")


func _test_same_seed_same_story_and_reload_continues_it(t) -> void:
	var a := _state(99)
	var b := _state(99)
	var log_a: Array = []
	var log_b: Array = []
	for _i in range(12):
		log_a.append(_month(a))
		log_b.append(_month(b))
	t.equal(log_a, log_b, "the same seed tells the same story")
	var reloaded := GameState.from_dict(a.to_dict())
	var cont_a: Array = []
	var cont_r: Array = []
	for _i in range(24):
		cont_a.append(_month(a))
		cont_r.append(_month(reloaded))
	t.equal(cont_r, cont_a, "a reloaded campaign continues exactly as it would have")


func _test_choice_applies_once_and_is_paid_for(t) -> void:
	var state := _state()
	state.player.political_capital = 50.0
	_force(state, "labour_unrest_spreads")
	var labour := EffectBundle.resolve_faction(state, "@labour")
	var loyalty0 := labour.loyalty
	var mods0 := state.modifiers.size()
	var r := EventActions.resolve(state, "labour_unrest_spreads", "crackdown")
	t.truth(r.get("ok", false), "the crackdown can be ordered")
	t.near(state.player.political_capital, 42.0, 1e-9, "and costs its 8 political capital")
	t.near(labour.loyalty, loyalty0 - 0.15, 1e-9, "labour's voice turns against the government")
	t.equal(state.modifiers.size(), mods0 + 1, "the lingering public reaction is attached")
	t.equal(state.pending_situations.size(), 0, "the situation leaves the queue")
	t.equal(state.event_history[-1], {"event_id": "labour_unrest_spreads", "option_id": "crackdown",
		"turn": state.turn, "lapsed": false}, "and the decision is on the record")
	var again := EventActions.resolve(state, "labour_unrest_spreads", "crackdown")
	t.truth(not again.get("ok", true), "a decided situation cannot be decided twice")


func _test_refusals_change_nothing(t) -> void:
	var state := _state()
	state.player.political_capital = 3.0
	_force(state, "labour_unrest_spreads")
	var before := state.to_dict()
	var poor := EventActions.resolve(state, "labour_unrest_spreads", "negotiate")
	t.truth(not poor.get("ok", true) and String(poor["error"]).contains("political capital"),
		"an unaffordable choice is refused with the reason")
	var bogus := EventActions.resolve(state, "labour_unrest_spreads", "nonsense")
	t.truth(not bogus.get("ok", true), "an unknown option is refused")
	var absent := EventActions.resolve(state, "bank_run", "x")
	t.truth(not absent.get("ok", true), "a situation that is not waiting is refused")
	t.equal(state.to_dict(), before, "and none of those refusals changed anything")


func _test_background_gates_name_the_requirement(t) -> void:
	var state := _state()
	state.player.political_capital = 100.0
	_force(state, "bank_run")
	var option := EventsSim.option_by_id(EventsSim.event_by_id("bank_run"), "stake_reputation")
	t.truth(EventActions.option_reason(state, option).contains("economist"),
		"a background-only choice says which background it needs")
	state.campaign_meta["background"] = "economist"
	t.equal(EventActions.option_reason(state, option), "", "and opens for that leader")


func _test_an_ignored_situation_decides_itself(t) -> void:
	var state := _state()
	state.turn = 10
	_force(state, "labour_unrest_spreads")
	var notes: Array[String] = []
	for _i in range(EventsSim.DECISION_WINDOW_MONTHS + 1):
		notes.append_array(_month(state))
		state.pending_situations = state.pending_situations.filter(func(s): return s.event_id == "labour_unrest_spreads")
	var lapsed := state.event_history.filter(func(h): return h["event_id"] == "labour_unrest_spreads")
	t.equal(lapsed.size(), 1, "after the decision window the situation is settled")
	if lapsed.size() == 1:
		t.equal(lapsed[0]["option_id"], "ignore", "by its default option")
		t.truth(lapsed[0]["lapsed"], "and the record shows nobody chose it")
	var told := false
	for line in notes:
		if line.contains("settled by default"):
			told = true
	t.truth(told, "the monthly report tells the player it happened")


func _test_follow_up_arrives_on_schedule_even_into_a_full_queue(t) -> void:
	var state := _state()
	state.turn = 20
	var event := EventsSim.event_by_id("strike_wave")
	var option := EventsSim.option_by_id(event, "hold_firm").duplicate(true)
	t.truth(option.get("follow_up", null) is Dictionary, "sanity: holding firm against strikes can lead somewhere")
	if not (option.get("follow_up", null) is Dictionary):
		return
	option["follow_up"]["chance"] = 1.0
	var situation := _force(state, "strike_wave")
	state.pending_situations.erase(situation)
	EventsSim.apply_option(state, event, option, situation, false)
	var beats: Array = Agenda._beats(state).filter(func(b): return b["kind"] == "follow_up")
	t.equal(beats.size(), 1, "the consequence is set in motion")
	if beats.is_empty():
		return
	var due := int(beats[0]["day_index"])
	t.equal(due, EventsSim.months_ahead(state, int(option["follow_up"].get("delay", 1))), "dated at once, delay calendar months on")
	for id in ["bank_run", "bumper_harvest", "media_empire"]:
		_force(state, id)
	var reported := false
	while state.day_index < due:
		for line in _month(state):
			if line.begins_with("Following on from an earlier decision"):
				reported = true
	var arrived := state.pending_situations.any(func(s): return s.event_id == String(option["follow_up"]["event_id"]))
	t.truth(arrived, "and arrives when due, even though the queue was full")
	t.truth(reported, "reported as the consequence of an earlier decision, not a fresh surprise")


func _test_roles_resolve_to_the_plainest_voice(t) -> void:
	var state := _state()
	t.equal(EffectBundle.resolve_faction(state, "@labour").id, "workers_front",
		"of two labour parties, labour's furthest voice speaks for it")
	t.equal(EffectBundle.resolve_faction(state, "@nationalist").id, "national_conservatives", "nationalists resolve")
	var business := EffectBundle.resolve_faction(state, "@business")
	t.truth(business != null and business.ideology.economic > 0.0,
		"with no business party, the most pro-market faction speaks for business")
	t.equal(EffectBundle.resolve_faction(state, "@establishment"), null,
		"a role nobody holds and with no axis resolves to nobody, not to a wrong party")
	t.equal(EffectBundle.resolve_faction(state, "liberal_democrats").id, "liberal_democrats", "literal ids still work")


func _test_diplomatic_event_stays_about_its_country(t) -> void:
	var state := _state()
	var worst := ""
	var worst_score := INF
	for key in state.country.relations:
		var rel: Country.BilateralRelation = state.country.relations[key]
		if rel.score < worst_score:
			worst = key
			worst_score = rel.score
	var event := EventsSim.event_by_id("border_incident")
	var notes: Array[String] = []
	EventsSim._arrive(state, event, "", notes)
	var situation: Situation = state.pending_situations[-1]
	t.equal(situation.target_country_id, worst, "a border incident is with the neighbour we get on worst with")
	state.player.political_capital = 100.0
	var rel: Country.BilateralRelation = state.country.relations[worst]
	var before := rel.score
	EventActions.resolve(state, "border_incident", "protest_formally")
	t.near(rel.score, clampf(before - 0.04, -1.0, 1.0), 1e-9, "and the protest lands on that same country")


func _test_situations_survive_save_and_reload(t) -> void:
	var state := _state()
	state.turn = 5
	_force(state, "bank_run", "krasova")
	state.scheduled_events.append({"event_id": "general_strike", "due_turn": 9, "target_country_id": ""})
	state.event_fire_history["bank_run"] = 5
	state.event_history.append({"event_id": "x", "option_id": "y", "turn": 4, "lapsed": true})
	var copy := GameState.from_dict(state.to_dict())
	t.equal(copy.pending_situations.size(), 1, "waiting situations survive a reload")
	t.equal(copy.pending_situations[0].to_dict(), state.pending_situations[0].to_dict(), "with their deadline and target")
	t.equal(copy.scheduled_events, state.scheduled_events, "consequences in motion survive")
	t.equal(copy.event_fire_history, state.event_fire_history, "so do cooldowns")
	t.equal(copy.event_history, state.event_history, "and the record of decisions")


func _test_validator_rejects_impossible_situations(t) -> void:
	var state := _state()
	t.equal(StateValidator.validate(state).size(), 0, "sanity: a fresh campaign is valid")
	_force(state, "no_such_event")
	t.truth(StateValidator.validate(state).size() > 0, "a situation naming no real event is rejected")
	state.pending_situations.clear()
	_force(state, "bank_run")
	_force(state, "bank_run")
	t.truth(StateValidator.validate(state).size() > 0, "so is the same situation waiting twice")


func _test_situations_reach_the_player_through_the_game(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign(_config(31))
	var seen := false
	var reported := false
	for _day in range(400):
		var r: Dictionary = game.advance_day()
		if not r.get("snapshot", {}).get("situations", []).is_empty():
			seen = true
		# Arrivals are announced as the day's beat line, not in the close's digest.
		for line in game._state.monthly_digest + Agenda.lines(game._state):
			if String(line).begins_with("A new situation"):
				reported = true
		if seen and reported:
			break
	t.truth(seen, "within a year a situation reaches the player's snapshot")
	t.truth(reported, "and the monthly report announces it")
	if seen:
		var row: Dictionary = game.snapshot()["situations"][0]
		var choice := ""
		for o in row["options"]:
			if o["eligible"]:
				choice = o["id"]
				break
		game._state.player.political_capital = 200.0
		var done: Dictionary = game.resolve_situation(row["event_id"], choice)
		t.truth(done.get("ok", false), "and the player can decide it through the game (%s)" % done.get("error", ""))
	game.queue_free()


func _test_a_follow_up_waits_for_a_government_to_receive_it(t) -> void:
	var state := _state()
	state.turn = 20
	state.scheduled_events.append({"event_id": "vetrenka_settled", "due_turn": 21, "target_country_id": ""})
	state.player.in_government = false
	for _i in range(3):
		_month(state)
	t.equal(state.scheduled_events.size(), 1, "out of office, a government follow-up is kept, not thrown away")
	t.truth(not state.pending_situations.any(func(s): return s.event_id == "vetrenka_settled"), "and is not handed to the opposition")
	state.player.in_government = true
	# A 15-day deadline can lapse inside the month, so read the arrival from the month's lines.
	var title := String(EventsSim.event_by_id("vetrenka_settled")["title"])
	var notes := _month(state)
	# vetrenka_settled is a report (event audit): it lands as news and takes effect.
	t.truth(notes.any(func(l): return String(l).begins_with(title)) and String(state.campaign_meta.get("vetrenka_status", "")) == "settled",
		"back in office, the chain resumes where it stopped")


func _test_government_business_freezes_while_out_of_office(t) -> void:
	var state := _state()
	state.turn = 20
	state.player.political_capital = 100.0
	_force(state, "vetrenka_crossroads")
	state.player.in_government = false
	for _i in range(EventsSim.DECISION_WINDOW_MONTHS + 3):
		_month(state)
	t.truth(state.pending_situations.any(func(s): return s.event_id == "vetrenka_crossroads"),
		"a government decision does not lapse onto an opposition leader")
	t.truth(not state.campaign_meta.has("vetrenka_status") and state.scheduled_events.is_empty(),
		"so nothing is decided in their name")
	var r := EventActions.resolve(state, "vetrenka_crossroads", "formalise")
	t.truth(not r.get("ok", true), "and they cannot decide it themselves")
	t.truth(EventActions.read_model(state).is_empty(), "nor is it shown on their desk")


func _test_looking_away_costs_what_choosing_would(t) -> void:
	var state := _state()
	state.turn = 20
	state.player.political_capital = 50.0
	_force(state, "vetrenka_crossroads")
	for _i in range(EventsSim.DECISION_WINDOW_MONTHS + 1):
		_month(state)
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs"), 0.10, 1e-9,
		"letting the default happen loads Foreign Affairs by its 0.10, so ignoring is never the cheap way to choose it")
	t.near(state.player.political_capital, 50.0, 1e-9, "a foreign lapse leaves capital alone")


func _test_a_tie_for_worst_relation_survives_a_reload(t) -> void:
	var state := _state()
	for key in state.country.relations:
		(state.country.relations[key] as Country.BilateralRelation).score = -0.5
	var before := EventsSim._worst_relation(state, INF)
	var copy := GameState.from_dict(state.to_dict())
	t.equal(EventsSim._worst_relation(copy, INF), before, "equally bad relations pick the same country before and after a reload")


func _test_a_follow_up_lands_a_calendar_month_on(t) -> void:
	var state := _state()
	while not (state.month == 1 and state.day == 1):
		Calendar.advance_day(state)
	EventsSim.queue(state, "bank_run", state.turn + 1, "")
	var beat: Dictionary = Agenda._beats(state).filter(func(b): return b["kind"] == "follow_up")[0]
	while state.day_index < int(beat["day_index"]):
		Calendar.advance_day(state)
	t.equal([state.month, state.day], [2, 1], "a delay-1 follow-up made on 1 January lands on 1 February")
	var s2 := _state()
	while not (s2.month == 1 and s2.day == 31):
		Calendar.advance_day(s2)
	t.equal(EventsSim.months_ahead(s2, 1) - s2.day_index, Calendar.days_in_month(s2.year, 2),
		"made on 31 January it is clamped to February's last day")


func _test_a_change_of_office_retires_the_old_sides_situations(t) -> void:
	# Government -> opposition: a pending government situation goes, unpaid.
	var state := _state(11, "government")
	state.turn = 20
	state.player.political_capital = 50.0
	_force(state, "cabinet_corruption_expose")
	Agenda.schedule(state, state.day_index + 3, "situation_arrives", {"event_id": "bank_run", "target_country_id": "", "follows_on": false})
	OppositionSim.leave_office(state)
	t.truth(state.pending_situations.is_empty(), "leaving office retires the government's open situations")
	t.truth(not Agenda.has_kind(state, "situation_arrives", "event_id", "bank_run"), "and cancels its unlanded arrivals")
	OppositionSim.take_office(state)
	for _i in range(EventsSim.DECISION_WINDOW_MONTHS + 1):
		_month(state)
		state.pending_situations = state.pending_situations.filter(func(s): return s.event_id == "cabinet_corruption_expose")
	t.near(state.player.political_capital, 50.0, 1e-9, "back in office years later, nothing old is charged")
	t.truth(not state.event_history.any(func(h): return h["event_id"] == "cabinet_corruption_expose"), "nor settled in their name")
	t.truth(not EventsSim._is_pending(state, "cabinet_corruption_expose"), "the slot is free and the situation can fire again")
	# Opposition -> government: a pending opposition situation goes the same way.
	var opp := _state(11, "opposition")
	opp.turn = 20
	opp.player.political_capital = 50.0
	_force(opp, "opposition_by_election")
	t.truth(not opp.player.in_government and opp.pending_situations.size() == 1, "setup: an opposition situation is open")
	OppositionSim.take_office(opp)
	t.truth(opp.pending_situations.is_empty(), "taking office retires the opposition's open situations")
	t.truth(not EventsSim._is_pending(opp, "opposition_by_election"), "freeing the slot for the event to fire again")
	OppositionSim.leave_office(opp)
	for _i in range(EventsSim.DECISION_WINDOW_MONTHS + 1):
		_month(opp)
		opp.pending_situations = opp.pending_situations.filter(func(s): return s.event_id == "opposition_by_election")
	t.truth(not opp.event_history.any(func(h): return h["event_id"] == "opposition_by_election"), "and it never lapses later")
	t.near(opp.player.political_capital, 50.0, 1e-9, "so it costs nothing")
	# Negative: a situation for the side now in office stays and still lapses with its cost.
	var keep := _state(11, "opposition")
	keep.turn = 20
	keep.player.political_capital = 50.0
	OppositionSim.take_office(keep)
	_force(keep, "cabinet_corruption_expose")
	OppositionSim.renew_mandate(keep)
	EventsSim.retire_off_side(keep)
	t.equal(keep.pending_situations.size(), 1, "the current side's situation is not retired")
	for _i in range(EventsSim.DECISION_WINDOW_MONTHS + 1):
		_month(keep)
		keep.pending_situations = keep.pending_situations.filter(func(s): return s.event_id == "cabinet_corruption_expose")
	t.near(keep.player.political_capital, 40.0, 1e-9, "and lapses with its 10 capital")


func _test_a_situation_counts_down_every_quiet_day(t) -> void:
	var game = NativeGameScript.new()
	t.truth(game.new_campaign(_config(11, "government")).get("ok", false), "campaign starts")
	game._state.day = 3
	game._state.pending_situations.clear()
	game.snapshot()
	var quiet: Dictionary = game.advance_day()
	t.truth((quiet["snapshot"]["situations"] as Array).is_empty() and quiet["snapshot"]["date"]["day"] == 4,
		"with nothing open a quiet day still moves the date")
	_force(game._state, "cabinet_corruption_expose")
	game.snapshot()
	var seen: Array = []
	for _i in range(5):
		var r: Dictionary = game.advance_day()
		seen.append(int(r["snapshot"]["situations"][0]["days_left"]))
	t.equal(seen, [29, 28, 27, 26, 25], "an open situation's days left falls every day, quiet or not")
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_follow_up_lands_a_calendar_month_on(t)
	_test_a_situation_counts_down_every_quiet_day(t)
	_test_catalog_integrity(t)
	_test_no_unnamed_rules_remain(t)
	_test_quiet_opening(t)
	_test_at_most_one_unprompted_arrival_a_month_and_a_capped_queue(t)
	_test_opposition_never_receives_government_business(t)
	_test_same_seed_same_story_and_reload_continues_it(t)
	_test_choice_applies_once_and_is_paid_for(t)
	_test_refusals_change_nothing(t)
	_test_background_gates_name_the_requirement(t)
	_test_an_ignored_situation_decides_itself(t)
	_test_follow_up_arrives_on_schedule_even_into_a_full_queue(t)
	_test_roles_resolve_to_the_plainest_voice(t)
	_test_diplomatic_event_stays_about_its_country(t)
	_test_situations_survive_save_and_reload(t)
	_test_validator_rejects_impossible_situations(t)
	_test_situations_reach_the_player_through_the_game(t)
	_test_a_follow_up_waits_for_a_government_to_receive_it(t)
	_test_government_business_freezes_while_out_of_office(t)
	_test_looking_away_costs_what_choosing_would(t)
	_test_a_tie_for_worst_relation_survives_a_reload(t)
	_test_a_change_of_office_retires_the_old_sides_situations(t)
	quit(t.finish())
