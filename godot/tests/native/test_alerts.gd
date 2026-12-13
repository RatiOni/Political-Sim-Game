extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AlertsScript = preload("res://scripts/native/presentation/alerts.gd")


func _initialize() -> void:
	_run.call_deferred()


func _fresh() -> GameState:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	return game._state


func _find(rows: Array, key: String, value: String) -> Dictionary:
	for row in rows:
		if String(row.get(key, "")) == value:
			return row
	return {}


func _run() -> void:
	var t = TestSupportScript.new()
	var state := _fresh()
	for row in AlertsScript.rows(state):
		for key in ["tag", "title", "due_text", "event_id", "region_id", "desk", "days_left"]:
			t.truth(row.has(key), "every alert carries %s" % key)

	# The budget is set live: there is no vote to call, so no month puts it on the desk.
	for governing in [true, false]:
		state.player.in_government = governing
		for month in range(1, 13):
			state.month = month
			t.truth(_find(AlertsScript.rows(state), "desk", "budget").is_empty(),
				"no budget alert in month %d (%s)" % [month, "government" if governing else "opposition"])
	state.player.in_government = true

	# Unrest is the map's to show, not the rail's: the opening would bury it.
	state = _fresh()
	t.equal(AlertsScript.rows(state), [], "a fresh campaign opens with an empty desk")

	# A diplomatic incident and an armed clash point at the diplomacy desk.
	state = _fresh()
	state.campaign_meta["escalation"] = {"tension": 0.4, "incident": {"actor": "krasova", "actor_name": "Krasova", "move": "border_drill", "turn": state.turn}}
	var incident := _find(AlertsScript.rows(state), "tag", "Incident")
	t.truth(not incident.is_empty() and String(incident["desk"]) == "diplomacy" and String(incident["title"]).contains("Krasova"), "an incident is on the desk")
	t.truth(not String(incident["title"]).contains("_"), "named, not an id")
	# 18 Nov review U9: the move reads as what was done, from the sim's own label, not the id with spaces.
	state.campaign_meta["escalation"]["incident"]["move"] = "sabotage_supply"
	var sabotage := String(_find(AlertsScript.rows(state), "tag", "Incident")["title"])
	t.equal(sabotage, "Krasova %s" % EscalationSim.PROXY_MOVES["sabotage_supply"][1], "a known move reads as its label (%s)" % sabotage)
	t.truth(not sabotage.contains("sabotage supply"), "never the id with spaces")
	state.campaign_meta["escalation"]["incident"]["move"] = "border_drill"
	state.campaign_meta["escalation"]["clash"] = true
	t.truth(not _find(AlertsScript.rows(state), "tag", "Armed clash").is_empty(), "a clash outranks the incident")

	# A ministry past 90% load is on the desk, routed to the cabinet.
	state = _fresh()
	root.get_node("NativeGame").next_month(state)
	var interior: MinistryState = state.ministries["Interior"]
	interior.workload = interior.capacity * 0.95
	var overload := _find(AlertsScript.rows(state), "tag", "Ministry")
	t.truth(not overload.is_empty() and String(overload["desk"]) == "cabinet" and String(overload["title"]).contains("Interior"), "an overloaded ministry is on the desk")
	t.truth(String(overload.get("title", "")).contains("95%"), "with its load")
	interior.workload = interior.capacity * 0.85
	t.truth(_find(AlertsScript.rows(state), "tag", "Ministry").is_empty(), "and leaves it below 90%")

	# Situations still lead, soonest deadline first.
	state = _fresh()
	var s := Situation.new()
	s.event_id = "bank_run"
	s.arrived_turn = state.turn
	s.deadline_day_index = state.day_index
	state.pending_situations.append(s)
	state.month = 10
	var rows: Array = AlertsScript.rows(state)
	t.equal(String(rows[0].get("event_id", "")), "bank_run", "a situation due this month comes first")
	quit(t.finish())
