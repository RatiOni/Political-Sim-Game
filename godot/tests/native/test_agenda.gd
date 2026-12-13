extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state() -> GameState:
	return GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})


func _test_schedule_and_take_in_order(t) -> void:
	var state := _state()
	state.campaign_meta[Agenda.KEY] = []  # a new campaign already holds its opening foreign days
	var d := state.day_index
	Agenda.schedule(state, d + 2, "poll", {})
	Agenda.schedule(state, d + 1, "move_reports", {"id": "b"})
	Agenda.schedule(state, d + 1, "bill_vote", {})
	Agenda.schedule(state, d + 1, "move_reports", {"id": "a"})
	t.equal(Agenda.take_due(state).size(), 0, "nothing is due today")
	state.day_index = d + 1
	var due := Agenda.take_due(state)
	t.equal(due.map(func(b): return b["kind"]), ["bill_vote", "move_reports", "move_reports"], "same day runs in kind order")
	t.equal([due[1]["data"]["id"], due[2]["data"]["id"]], ["b", "a"], "then in the order they were scheduled")
	t.equal(Agenda.take_due(state).size(), 0, "a beat runs once")
	state.day_index = d + 2
	t.equal(Agenda.take_due(state)[0]["kind"], "poll", "the later beat waits for its day")


func _test_persists_with_the_save(t) -> void:
	var state := _state()
	Agenda.schedule(state, state.day_index + 5, "poll", {})
	Agenda.note(state, "A line")
	var back := GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	t.equal(Agenda.upcoming(back).size(), 1, "beats survive save and load")
	t.equal(Agenda.lines(back), ["A line"], "the month's beat lines survive save and load")
	Agenda.schedule(back, back.day_index + 6, "poll", {})
	t.truth(Agenda.upcoming(back)[1]["day_index"] == back.day_index + 6, "sequence numbers continue after a load")


func _test_upcoming_lists_known_beats_only(t) -> void:
	var state := _state()
	Agenda.schedule(state, state.day_index + 3, "situation_arrives", {"event_id": "x"})
	Agenda.schedule(state, state.day_index + 4, "foreign_acts", {"index": 0})
	Agenda.schedule(state, state.day_index + 9, "poll", {})
	var up := Agenda.upcoming(state)
	t.equal(up.map(func(b): return b["kind"]), ["poll"], "hidden arrivals and foreign plans are not announced")
	t.truth(String(up[0]["date_text"]) != "", "each upcoming beat carries its date")


func _test_day_of_month_clamps(t) -> void:
	var state := _state()
	state.day = 1
	t.equal(Agenda.day_of_month(state, 15), state.day_index + 14, "the 15th from the 1st")
	t.equal(Agenda.day_of_month(state, 40), state.day_index + Calendar.days_in_month(state.year, state.month) - 1,
		"a day past the month's end clamps to its last day")


func _test_cancel_and_has(t) -> void:
	var state := _state()
	Agenda.schedule(state, state.day_index + 3, "bill_vote", {"bill_id": "x"})
	t.truth(Agenda.has_kind(state, "bill_vote", "bill_id", "x"), "has_kind finds a beat by its data")
	Agenda.cancel(state, "bill_vote")
	t.truth(not Agenda.has_kind(state, "bill_vote"), "cancel removes every beat of the kind")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_schedule_and_take_in_order(t)
	_test_persists_with_the_save(t)
	_test_upcoming_lists_known_beats_only(t)
	_test_day_of_month_clamps(t)
	_test_cancel_and_has(t)
	quit(t.finish())
