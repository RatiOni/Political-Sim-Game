extends SceneTree

## Nothing the player reads may still hold a blank ({leader}, {town}) or count
## "1 months".

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


static func _blank(text: String) -> bool:
	return RegEx.create_from_string("\\{[a-z_]+\\}").search(text) != null


## The names a situation is about, as EventSubject would have picked them.
static func _subject(state: GameState) -> Dictionary:
	var m: Minister = state.ministers[0]
	return {"minister_id": m.id, "minister": m.name, "portfolio": m.portfolio, "deputy": "D", "party": "P", "law": "L",
		"clause": "C", "faction": "F", "grievance": "G", "sector": "S", "duty": "1", "region": "R", "town": "Haldovo",
		"movement": "M", "demand": "W"}


func _test_every_answer_is_filled_in(t) -> void:
	var state := Leaders._state()
	var subject := _subject(state)
	var seen := 0
	for event in EventsSim.catalog():
		for governing in [true, false]:
			state.player.in_government = governing
			if not EventsSim.audience_ok(state, event):
				continue
			state.pending_situations.clear()
			var notes: Array[String] = []
			EventsSim._arrive(state, event, "krasova", notes, false, subject)
			for row in EventActions.read_model(state):
				seen += 1
				for option in row["options"]:
					for text in [option["label"], option["description"], option["disabled_reason"]] + option["preview"]:
						if _blank(String(text)):
							t.truth(false, "%s/%s: %s" % [event["id"], option["id"], text])
				for text in row["lapse_cost"]:
					if _blank(String(text)):
						t.truth(false, "%s lapse: %s" % [event["id"], text])
	t.truth(seen > 50, "every situation was read (%d)" % seen)
	# The other branch: the blanks are filled with the names, not dropped.
	state.player.in_government = true
	state.pending_situations.clear()
	var notes: Array[String] = []
	EventsSim._arrive(state, EventsSim.event_by_id("haldovo_pit_failing"), "", notes, false, subject)
	t.truth(str(EventActions.read_model(state)[0]["options"][0]["preview"]).contains("The Haldovo Pit"), "the follow-up names its town")


func _test_an_effect_is_labelled_with_the_filled_title(t) -> void:
	var state := Leaders._state()
	var event := {"id": "x", "title": "{minister} Accused"}
	var option := {"id": "y", "effects": {"modifiers": [{"target": "approval_bias", "magnitude": 0.01, "hold_duration": 3}]}}
	var situation := Situation.new()
	situation.event_id = "x"
	situation.subject = _subject(state)
	EventsSim.apply_option(state, event, option, situation, false)
	t.equal(state.modifiers[-1].source, "%s Accused" % state.ministers[0].name, "the approval breakdown names the minister")


func _test_one_is_singular(t) -> void:
	t.equal(InitiativeSim.line("cooldown_meet", {"leader": "A", "months": 1}), "You met A recently. Wait 1 month.", "one month")
	t.equal(InitiativeSim.line("cooldown_meet", {"leader": "A", "months": 2}), "You met A recently. Wait 2 months.", "two months")
	var state := Leaders._state()
	state.last_election_turn = -99
	state.turn = 50
	state.campaign_meta["confidence_vote_turn"] = 50 - ConfidenceSim.COOLDOWN_MONTHS + 1
	t.truth(ConfidenceSim._block_reason(state).ends_with("in 1 month."), "one month to the next confidence vote")
	state.campaign_meta["confidence_vote_turn"] = 50 - ConfidenceSim.COOLDOWN_MONTHS + 2
	t.truth(ConfidenceSim._block_reason(state).ends_with("in 2 months."), "two months")
	for seats in [1, 2]:
		state.campaign_meta["term_reports"] = [{"score": 0.0, "reasons": []}]
		LegacySim.settle_result(state, false, seats, 100)
		t.equal(state.campaign_meta["term_reports"][-1]["reasons"][-1], "Your party gained %s." % ("1 seat" if seats == 1 else "2 seats"), "%d seats gained" % seats)


func _test_a_partner_refuses_in_good_english(t) -> void:
	var state := Leaders._state()
	for name in ["National Conservatives", "Agrarian Union"]:
		var lead := Faction.new()
		var partner := Faction.new()
		partner.name = name
		lead.ideology = Faction.Ideology.new()
		partner.ideology = Faction.Ideology.new()
		partner.loyalty = -1.0
		var line := Elections.partner_refusal(lead, partner)
		t.truth(line.contains(name) and not line.contains(name + " is "), "no verb to disagree with the name (%s)" % line)
		partner.loyalty = 1.0
		t.equal(Elections.partner_refusal(lead, partner), "", "a willing partner has no reason")


func _test_the_players_party_has_no_other_leader(t) -> void:
	var state := Leaders._state()
	for f in state.country.factions:
		var before := ReactionsSim.capture(state)
		f.loyalty -= 0.2
		var line: Dictionary = ReactionsSim.react(state, "the bill", before)[0]
		var own: bool = f.id == state.player.faction_id
		t.equal(line["party_id"], f.id, "%s reacts" % f.name)
		t.equal(String(line["text"]).to_lower().contains("your own party"), own, "only the player's party is called that (%s)" % line["text"])
		t.equal(String(line["text"]).contains(f.leader), not own, "and only the others speak through their leader")
		t.equal(String(line["text"]).left(1), String(line["text"]).left(1).to_upper(), "a line starts with a capital")


## An ordinary day reuses the month's snapshot: nothing in it may count days.
func _test_an_ordinary_day_goes_stale_nowhere(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 7})
	t.truth(game.propose_law("minimum_wage_act").get("ok", false), "a bill is tabled")
	var waited := 0
	for i in 70:
		var day: Dictionary = game.advance_day()
		var real: Dictionary = NativeGameScript._build_snapshot(game._state)
		if game._state.pending_law != null:
			waited += 1
			t.equal(day["snapshot"]["legislation"]["actions"]["vote"], real["legislation"]["actions"]["vote"], "the vote's date holds on day %d" % i)
		if day["snapshot"]["world_moves"] != real["world_moves"]:
			t.truth(false, "world_moves is stale on day %d" % i)
	t.truth(waited > 3, "the bill waited (%d days)" % waited)
	# A move the player may still comment on today, and not tomorrow.
	var move := {}
	while move.is_empty():
		for row in game.advance_day()["snapshot"]["world_moves"]:
			if row["line_open"] and game._state.day > 2 and game._state.day < 20:
				move = row
	for row in game._state.foreign.world_moves:
		if row["id"] == move["id"]:
			row["day_index"] = game._state.day_index - PublicLineActions.WINDOW_DAYS
	var open := func(rows: Array) -> bool: return rows.filter(func(r: Dictionary) -> bool: return r["id"] == move["id"])[0]["line_open"]
	t.truth(open.call(PowerSim.read_model(game._state)), "on its last day the line is open")
	t.truth(not open.call(game.advance_day()["snapshot"]["world_moves"]), "the next day it is closed on screen too")
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_answer_is_filled_in(t)
	_test_an_effect_is_labelled_with_the_filled_title(t)
	_test_one_is_singular(t)
	_test_a_partner_refuses_in_good_english(t)
	_test_the_players_party_has_no_other_leader(t)
	_test_an_ordinary_day_goes_stale_nowhere(t)
	quit(t.finish())
