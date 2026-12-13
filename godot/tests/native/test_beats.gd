extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")
const BILL := "infrastructure_investment_act"


static func _state(role := "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	MinistriesSim.ensure_ministries(state)
	state.player.political_capital = 100.0
	return state


static func _day(state: GameState) -> Dictionary:
	var rolled := Calendar.advance_day(state)
	if rolled:
		NativeGameScript.close_month(state)
	return NativeGameScript.run_beats(state)


func _test_parliament_runs_from_the_agenda(t) -> void:
	var state := _state()
	var r := LawActionsScript.propose(state, BILL)
	LawActionsScript.schedule(state)  # NativeGame.propose_law does this after a successful propose
	t.truth(r.get("ok", false), "a bill can be tabled (%s)" % r.get("error", "ok"))
	t.truth(Agenda.has_kind(state, "bill_vote"), "tabling schedules the vote as a beat")
	t.truth(Agenda.has_kind(state, "bill_verdicts"), "and the verdicts")
	t.truth(not state.campaign_meta.has(LawActionsScript.SCHEDULE_KEY), "the old schedule key is not used")
	var verdict_day := -1
	var vote_day := -1
	for i in range(20):
		var out := _day(state)
		if out.has("verdicts") and verdict_day < 0:
			verdict_day = i + 1
		if out.has("vote"):
			vote_day = i + 1
			t.truth(bool(out["stop"]), "the vote on the player's own bill stops the clock")
			break
	t.equal(verdict_day, LawActionsScript.VERDICT_DELAY, "verdicts land after a week")
	t.equal(vote_day, LawActionsScript.vote_delay_days(BILL), "the vote lands on its day")


func _test_withdraw_cancels_the_vote(t) -> void:
	var state := _state()
	LawActionsScript.propose(state, BILL)
	LawActionsScript.schedule(state)
	LawActionsScript.withdraw(state)
	t.truth(not Agenda.has_kind(state, "bill_vote") and not Agenda.has_kind(state, "bill_verdicts"),
		"a withdrawn bill takes its beats with it")


func _test_leaving_office_cancels_the_lapsed_bills_vote(t) -> void:
	var state := _state()
	LawActionsScript.propose(state, BILL)
	LawActionsScript.schedule(state)
	Agenda.schedule(state, state.day_index + 5, "poll", {"label": "Poll", "line": ""})
	OppositionSim.leave_office(state)
	t.truth(not Agenda.has_kind(state, "bill_vote") and not Agenda.has_kind(state, "bill_verdicts"),
		"a bill lapsed by leaving office takes its beats with it")
	t.truth(Agenda.has_kind(state, "poll"), "and other beats stay")
	var idle := _state()
	Agenda.schedule(idle, idle.day_index + 5, "poll", {"label": "Poll", "line": ""})
	OppositionSim.leave_office(idle)
	t.truth(Agenda.has_kind(idle, "poll"), "leaving with no bill cancels nothing")


func _test_quiet_day_reports_nothing(t) -> void:
	var state := _state()
	state.campaign_meta[Agenda.KEY] = []
	var out := NativeGameScript.run_beats(state)
	t.truth(not bool(out["ran"]) and not bool(out["stop"]), "a day with no beat runs nothing and does not stop")


## Review S10: an old schedule is upgraded once, when the save is read
## (SaveMigrations.v6_to_v7), and no longer looked for on every game day.
func _test_old_schedule_migrates(t) -> void:
	var state := _state()
	LawActionsScript.propose(state, BILL)
	LawActionsScript.schedule(state)
	state.campaign_meta[Agenda.KEY] = []
	state.campaign_meta[LawActionsScript.SCHEDULE_KEY] = {"bill_id": BILL, "tabled_day_index": state.day_index,
		"vote_day_index": state.day_index + 9, "verdict_day_index": state.day_index + 7, "partner_verdicts": []}
	NativeGameScript.run_beats(state)
	t.truth(state.campaign_meta.has(LawActionsScript.SCHEDULE_KEY), "the daily path no longer upgrades an old save")
	var back := GameState.from_dict(SaveMigrations.v6_to_v7(state.to_dict()))
	t.truth(not back.campaign_meta.has(LawActionsScript.SCHEDULE_KEY), "the legacy key is consumed when the save is read")
	t.truth(Agenda.has_kind(back, "bill_vote") and Agenda.has_kind(back, "bill_verdicts"), "and becomes beats")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_parliament_runs_from_the_agenda(t)
	_test_withdraw_cancels_the_vote(t)
	_test_leaving_office_cancels_the_lapsed_bills_vote(t)
	_test_quiet_day_reports_nothing(t)
	_test_old_schedule_migrates(t)
	_test_situations_arrive_on_drawn_days(t)
	_test_deadline_is_in_days_and_lapses_on_it(t)
	_test_old_save_deadline_converts(t)
	_test_major_flags_exist(t)
	_test_rejected_follow_up_is_requeued(t)
	_test_clamped_day_keeps_the_gap(t)
	_test_each_country_acts_on_its_day(t)
	_test_the_opening_month_has_foreign_days(t)
	_test_poll_on_the_fifteenth(t)
	_test_beat_lines_reach_the_ticker(t)
	_test_foreign_lines_stay_off_the_next_front_page(t)
	_test_a_quiet_foreign_day_keeps_the_snapshot(t)
	_test_read_model_names_the_next_beat(t)
	_test_touches_are_month_to_date(t)
	_test_the_close_stops_for_an_election_only(t)
	_test_a_quiet_day_rebuilds_only_the_date(t)
	_test_civil_war_starting_or_ending_stops_the_close(t)
	_test_a_forced_confidence_vote_stops_the_close(t)
	_test_next_waits_behind_the_close(t)
	quit(t.finish())


func _test_read_model_names_the_next_beat(t) -> void:
	var state := _state()
	NativeGameScript.next_month(state)
	var agenda: Dictionary = NativeGameScript.agenda_read_model(state)
	t.equal(String(agenda["next"]["label"]), "Poll", "with no move or bill, the next known beat is the poll")
	state.campaign_meta[Agenda.KEY] = []
	agenda = NativeGameScript.agenda_read_model(state)
	t.equal(String(agenda["next"]["label"]), "Books close", "with nothing scheduled, Next names the close")
	t.equal(int(agenda["next"]["day_index"]), state.day_index + Calendar.days_in_month(state.year, state.month) - state.day + 1,
		"on the 1st of next month")


static func _pc_touch(state: GameState) -> float:
	for i in state.campaign_meta.get("touches", []):
		if (i["effects"] as Dictionary).has("pc"):
			return float(i["effects"]["pc"])
	return 0.0


func _test_touches_are_month_to_date(t) -> void:
	var state := _state()
	NativeGameScript.next_month(state)
	var base_pc := float(state.campaign_meta["touches_base"]["pc"])
	var at_close := _pc_touch(state)
	state.player.political_capital -= 25.0 # a beat-sized change to a tracked figure
	state.campaign_meta[Agenda.KEY] = []
	Calendar.advance_day(state)
	var quiet: Array = (state.campaign_meta["touches"] as Array).duplicate(true)
	NativeGameScript.run_beats(state)
	t.equal(state.campaign_meta["touches"], quiet, "a day with no beat leaves the touches as they were")
	t.equal(_pc_touch(state), at_close, "so the change is not yet counted")
	Agenda.schedule(state, state.day_index, "poll", {})
	NativeGameScript.run_beats(state)
	t.truth(is_equal_approx(_pc_touch(state), state.player.political_capital - base_pc),
		"a beat day measures PC from the close's base (%.2f)" % _pc_touch(state))
	t.truth(is_equal_approx(_pc_touch(state) - at_close, -25.0), "so the touch moves by exactly the change")
	while not Calendar.advance_day(state):
		NativeGameScript.run_beats(state)
	var pc_before_close := state.player.political_capital
	NativeGameScript.close_month(state)
	t.truth(is_equal_approx(float(state.campaign_meta["touches_base"]["pc"]), pc_before_close),
		"the next close takes a new base")
	t.truth(is_equal_approx(_pc_touch(state), state.player.political_capital - pc_before_close),
		"and its touches count only that close")


## Live a month to its last day, apply `setup`, then close. Returns close_stop.
static func _close_with(state: GameState, setup: Callable) -> bool:
	while not Calendar.advance_day(state):
		NativeGameScript.run_beats(state)
	setup.call(state)
	NativeGameScript.close_month(state)
	return bool(state.campaign_meta["close_stop"])


func _test_civil_war_starting_or_ending_stops_the_close(t) -> void:
	var calm := func(s: GameState): s.civil_war_risk = 0.0
	t.truth(not _close_with(_state(), calm), "a peaceful close does not stop")
	t.truth(_close_with(_state(), func(s: GameState): s.civil_war_risk = 1.0), "a civil war breaking out stops the close")
	var ending := func(s: GameState):
		s.civil_war = true
		s.country.in_civil_war = true
		s.civil_war_risk = 0.0
	t.truth(_close_with(_state(), ending), "a civil war ending stops the close")
	var raging := func(s: GameState):
		s.civil_war = true
		s.country.in_civil_war = true
		s.civil_war_risk = 1.0
	t.truth(not _close_with(_state(), raging), "a civil war that carries on does not")


func _test_a_forced_confidence_vote_stops_the_close(t) -> void:
	var out_of_grace := func(s: GameState, stability: float):
		s.civil_war_risk = 0.0
		s.last_election_turn = s.turn - ConfidenceSim.GRACE_AFTER_ELECTION
		s.stability_value = stability
	var state := _state()
	t.truth(_close_with(state, out_of_grace.bind(0.0)), "a dissolution forced by collapse stops the close")
	t.truth(state.campaign_meta.has("confidence_vote_turn") or state.last_election_turn == state.turn,
		"because parliament was tested")
	state = _state()
	t.truth(not _close_with(state, out_of_grace.bind(1.0)), "a stable government faces no vote and the close runs on")
	t.truth(not state.campaign_meta.has("confidence_vote_turn"), "no vote was held")


func _test_next_waits_behind_the_close(t) -> void:
	var state := _state()
	NativeGameScript.next_month(state)
	var close_index: int = state.day_index + Calendar.days_in_month(state.year, state.month) - state.day + 1
	state.campaign_meta[Agenda.KEY] = []
	Agenda.schedule(state, close_index + 3, "poll", {})
	var next: Dictionary = NativeGameScript.agenda_read_model(state)["next"]
	t.equal(String(next["label"]), "Books close", "a beat after the 1st of next month waits behind the close")
	t.equal(int(next["day_index"]), close_index, "which falls on the 1st")
	Agenda.schedule(state, close_index - 1, "poll", {})
	next = NativeGameScript.agenda_read_model(state)["next"]
	t.equal(String(next["label"]), "Poll", "a beat before the close is Next")
	t.equal(int(next["day_index"]), close_index - 1, "on its own day")


## Advance a fresh game to the last day of its month, then one more day.
static func _cross_close(game, election_due: bool) -> Dictionary:
	var state: GameState = game._state
	while state.day < Calendar.days_in_month(state.year, state.month):
		game.advance_day()
	if election_due:
		# The close adds a month before Elections.monthly reads the term clock.
		state.last_election_turn = state.turn + 1 - Elections.TERM_MONTHS
	return game.advance_day()


func _test_the_close_stops_for_an_election_only(t) -> void:
	for election_due in [false, true]:
		var game = NativeGameScript.new()
		game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
			"opening_role": "government", "seed": 424242})
		var r := _cross_close(game, election_due)
		t.truth(bool(r["month_rolled"]), "the day crosses the close")
		t.equal(bool(r["stop"]), election_due, "an election close stops the clock; an ordinary one does not (election=%s)" % election_due)
		game.free()


func _test_a_quiet_day_rebuilds_only_the_date(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	var prev: Dictionary = game.advance_day()["snapshot"]
	game._state.campaign_meta[Agenda.KEY] = []
	var r: Dictionary = game.advance_day()
	var snap: Dictionary = r["snapshot"]
	t.truth(not bool(r["ran"]) and not bool(r["month_rolled"]), "the day has no beat and no close")
	t.truth(snap["date"] != prev["date"], "the date moves")
	t.truth(is_same(prev["agenda"], snap["agenda"]) and is_same(prev["diplomacy"], snap["diplomacy"]),
		"every other section is the cached one")
	game._state.campaign_meta[Agenda.KEY] = []
	Agenda.schedule(game._state, game._state.day_index + 1, "poll", {})
	var loud: Dictionary = game.advance_day()["snapshot"]
	t.truth(not is_same(snap["agenda"], loud["agenda"]), "a beat day rebuilds the rest")
	game.free()


func _test_rejected_follow_up_is_requeued(t) -> void:
	var state := _state()
	var id := "bank_run"
	EventsSim.arrive_beat(state, {"event_id": id, "target_country_id": "", "follows_on": false})
	state.scheduled_events.clear()
	var out := EventsSim.arrive_beat(state, {"event_id": id, "target_country_id": "krasova", "follows_on": true})
	t.equal(String(out["line"]), "", "a follow-up for a pending event does not land")
	t.equal(state.scheduled_events, [{"event_id": id, "due_turn": state.turn, "target_country_id": "krasova"}],
		"and goes back to wait for the next close")
	EventsSim.arrive_beat(state, {"event_id": id, "target_country_id": "", "follows_on": false})
	t.equal(state.scheduled_events.size(), 1, "a rejected fresh arrival is not queued")


func _test_clamped_day_keeps_the_gap(t) -> void:
	t.equal(EventsSim._spaced_day(28, 30, [30]), 26, "a clamp onto a taken day steps back to keep the gap")
	t.equal(EventsSim._spaced_day(10, 30, [20]), 10, "a clear draw is kept")
	var full := range(4, 31)
	t.equal(EventsSim._spaced_day(28, 30, full), 30, "with no room, the clamped day stands")


func _test_situations_arrive_on_drawn_days(t) -> void:
	var state := _state()
	var arrivals: Array = []
	for i in range(24 * 31):
		# A follow-up lands on its own fixed date; only the drawn arrivals are checked.
		var follow_ids: Array = Agenda._beats(state).filter(func(b): return String(b["kind"]) == "follow_up" \
			and int(b["day_index"]) <= state.day_index + 1).map(func(b): return String(b["data"]["event_id"]))
		var before: Array = state.pending_situations.map(func(s): return s.event_id)
		_day(state)
		for s in state.pending_situations:
			if not before.has(s.event_id) and not follow_ids.has(s.event_id):
				arrivals.append([state.turn, state.day, state.day_index])
	t.truth(arrivals.size() >= 3, "situations arrive over two years (%d)" % arrivals.size())
	t.truth(arrivals.all(func(a): return int(a[1]) >= 4), "never on days 1-3")
	var too_close := false
	for i in range(1, arrivals.size()):
		if int(arrivals[i][0]) == int(arrivals[i - 1][0]) and int(arrivals[i][2]) - int(arrivals[i - 1][2]) < 4:
			too_close = true
	t.truth(not too_close, "at least four days apart within a month")


func _test_deadline_is_in_days_and_lapses_on_it(t) -> void:
	var state := _state()
	var event: Dictionary = EventsSim.catalog().filter(func(e): return e.has("default_option_id"))[0]
	EventsSim.arrive_beat(state, {"event_id": String(event["id"]), "target_country_id": "", "follows_on": false})
	var s: Situation = state.pending_situations[-1]
	var days := int(event.get("deadline_days", EventsSim.DEFAULT_DEADLINE_DAYS))
	t.equal(s.deadline_day_index, state.day_index + days, "the deadline is counted in days")
	state.day_index = s.deadline_day_index
	EventsSim.lapse_due(state)
	t.truth(state.pending_situations.has(s), "still open on its last day")
	state.day_index += 1
	var lines := EventsSim.lapse_due(state)
	t.truth(not state.pending_situations.has(s) and lines.size() == 1, "lapses the day after")


func _test_old_save_deadline_converts(t) -> void:
	var state := _state()
	var event: Dictionary = EventsSim.catalog()[0]
	var data := state.to_dict()
	data["pending_situations"] = [{"event_id": String(event["id"]), "arrived_turn": state.turn,
		"deadline_turn": state.turn + 1, "target_country_id": ""}]
	var back := GameState.from_dict(SaveMigrations.v6_to_v7(data))
	var expected := back.day_index + (Calendar.days_in_month(back.year, back.month) - back.day) \
		+ Calendar.days_in_month(back.year if back.month < 12 else back.year + 1, back.month % 12 + 1)
	t.equal(back.pending_situations[0].deadline_day_index, expected, "a month deadline becomes the last day of that month")


func _test_major_flags_exist(t) -> void:
	var majors := EventsSim.catalog().filter(func(e): return EventsSim.is_major(e))
	t.truth(majors.size() >= 1, "at least one situation is flagged major")
	var minors := EventsSim.catalog().filter(func(e): return not EventsSim.is_major(e))
	t.truth(minors.size() > majors.size(), "most situations are minor")


func _test_each_country_acts_on_its_day(t) -> void:
	var state := _state()
	NativeGameScript.next_month(state)
	var foreign := Agenda._beats(state).filter(func(b): return b["kind"] == "foreign_acts")
	t.equal(foreign.size(), state.world.size(), "every world country gets one day this month")
	t.truth(foreign.all(func(b): return int(b["day_index"]) == Agenda.day_of_month(state, WorldSim.act_day(int(b["data"]["index"])))),
		"each on its own fixed day")
	t.truth(not foreign.any(func(b): return int(b["day_index"]) == state.day_index), "none on the 1st")


func _test_poll_on_the_fifteenth(t) -> void:
	var state := _state()
	NativeGameScript.next_month(state)
	var polls := Agenda._beats(state).filter(func(b): return b["kind"] == "poll")
	t.equal(polls.size(), 1, "one poll a month")
	t.equal(int(polls[0]["day_index"]), Agenda.day_of_month(state, 15), "on the 15th")
	t.truth((polls[0]["data"] as Dictionary).has("line"), "carrying the line computed at the close")
	NativeGameScript.next_month(state)
	t.equal(Agenda._beats(state).filter(func(b): return b["kind"] == "poll").size(), 1, "and last month's has been spent")


func _test_beat_lines_reach_the_ticker(t) -> void:
	var state := _state()
	Agenda.note_world(state, "Krasova recalls its ambassador.")
	Agenda.note(state, "Your report is in.")
	var ticker := Relevance.world_lines(state)
	t.truth("Krasova recalls its ambassador." in ticker, "a foreign beat's line is on the ticker the day it lands")
	t.truth(not ("Your report is in." in ticker), "but a move report is not world news")


func _test_foreign_lines_stay_off_the_next_front_page(t) -> void:
	var state := _state()
	var heard: Array = []
	for _m in range(4):
		while not Calendar.advance_day(state):
			NativeGameScript.run_beats(state)
		heard = Agenda.world_lines(state)
		if not heard.is_empty():
			break
		NativeGameScript.close_month(state)
		NativeGameScript.run_beats(state)
	t.truth(not heard.is_empty(), "the countries said something during a month")
	NativeGameScript.close_month(state)
	var page: Array = Relevance.world_lines(state)
	var large: Array = state.foreign.world_moves.filter(func(r): return bool(r["large"])).map(func(r): return String(r["text"]))
	t.truth(not heard.any(func(l): return l in page and not (l in large)), "the next front page prints the close's news and large power moves, nothing else from the wire")
	t.truth(Agenda.world_lines(state).is_empty(), "and the ticker's foreign lines reset at the close")


func _test_a_quiet_foreign_day_keeps_the_snapshot(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	var quiet := 0
	var loud := 0
	var prev: Dictionary = game.advance_day()["snapshot"]
	for _d in range(120):
		var tomorrow: int = game._state.day_index + 1
		var foreign_due := Agenda._beats(game._state).any(func(b): return b["kind"] == "foreign_acts" and int(b["day_index"]) == tomorrow)
		var heard := Agenda.world_lines(game._state).size()
		var r: Dictionary = game.advance_day()
		var snap: Dictionary = r["snapshot"]
		if foreign_due and not r["month_rolled"]:
			if not r["ran"] and not game._state.pending_situations.is_empty():
				# An open situation's countdown is rebuilt every day (review S11: only the
				# sections that count it down, not the whole snapshot).
				t.truth(not is_same(prev["situations"], snap["situations"]) and not is_same(prev["decisions"], snap["decisions"]),
					"a quiet day with a situation open rebuilds its countdown")
			elif not r["ran"]:
				quiet += 1
				# The diplomacy desk is rebuilt after a silent world beat, so a plan made in
				# silence shows that day (review ruling, 21 Nov); the other world sections are reused.
				t.truth(is_same(prev["spheres"], snap["spheres"]) and is_same(prev["leaders"], snap["leaders"]), "a foreign day that says nothing reuses the snapshot")
			elif Agenda.world_lines(game._state).size() > heard:
				loud += 1
				t.truth(not is_same(prev["diplomacy"], snap["diplomacy"]), "a foreign day with news rebuilds it")
		prev = snap
	t.truth(quiet > 0, "some foreign days were quiet (%d)" % quiet)
	t.truth(loud > 0, "and some carried news (%d)" % loud)
	game.free()


func _test_the_opening_month_has_foreign_days(t) -> void:
	var state := _state()
	var foreign := Agenda._beats(state).filter(func(b): return b["kind"] == "foreign_acts")
	t.equal(foreign.size(), state.world.size(), "the opening month gives every country its day too")
	t.truth(foreign.all(func(b): return int(b["day_index"]) > state.day_index), "all still ahead of the start")
