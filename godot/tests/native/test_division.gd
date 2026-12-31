extends SceneTree

## The Division: a close vote on your own bill waits for the on-screen moment,
## and resolving it is the same game as never having waited.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")
const DivisionView = preload("res://scripts/native/presentation/stage/division.gd")
const SLOT := "t-division"


static func _game(hold: bool) -> Variant:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	game._state.player.political_capital = 200.0
	game.hold_divisions = hold
	return game


## Advances until the pending bill's vote is held or waiting: that day's result.
static func _to_the_vote(game) -> Dictionary:
	var result := {}
	for i in 40:
		result = game.advance_day()
		if result.has("vote") or result.has("government_vote") or result.get("held", false):
			break
	return result


## The first catalogue bill whose vote day is close (or wide), tried with the hold on.
static func _find(close: bool) -> String:
	for law in LawActionsScript.catalog_laws():
		var game = _game(true)
		var result := _to_the_vote(game) if game.propose_law(law.id).get("ok", false) else {}
		game.free()
		if bool(result.get("held", false)) if close else result.has("vote"):
			return law.id
	return ""


static func _wipe(slot: String) -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/%s.json%s" % [slot, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _test_hold_off_votes_as_today(t, bill: String) -> void:
	var game = _game(false)
	game.propose_law(bill)
	var result := _to_the_vote(game)
	t.truth(result.has("vote") and not result.get("held", false), "hold off: a close vote is held on its day, as before")
	t.truth(game._state.pending_law == null, "hold off: the bill is decided")
	game.free()


func _test_a_close_vote_waits(t, bill: String) -> void:
	var game = _game(true)
	game.propose_law(bill)
	t.equal(game.snapshot()["stage"]["division"], {}, "nothing to show before the vote day")
	var result := _to_the_vote(game)
	t.truth(result.get("held", false) and result.get("stop", false) and not result.has("vote"), "a close vote waits and stops the day")
	t.truth(game._state.pending_law != null, "the bill is still before parliament")
	var data: Dictionary = game.snapshot()["stage"]["division"]
	t.truth(data.get("due", false) and data.get("close", false), "the moment is told a close vote is waiting")
	var seats := 0
	var ayes := 0
	var certainty := 9.0
	var ordered := true
	var fence := 0
	for bloc in data["blocs"]:
		seats += int(bloc["seats"])
		ayes += int(bloc["seats"]) if bloc["aye"] else 0
		ordered = ordered and absf(float(bloc["lean"])) <= certainty
		certainty = absf(float(bloc["lean"]))
		fence += 1 if bloc["fence"] else 0
	t.equal(ayes, int(data["votes_for"]), "the blocs add up to the ayes")
	t.equal(seats, int(data["votes_for"]) + int(data["votes_against"]), "and to the whole house")
	t.truth(ordered, "the closest blocs come last")
	t.equal(fence, 3, "three blocs are still on the fence")
	t.truth(data["blocs"].slice(-3).all(func(b): return b["fence"] and String(b["hint"]) != "" and String(b["leader"]) != ""), "their leaders have something to say")
	t.equal(game.snapshot()["stage"]["division"]["blocs"], data["blocs"], "and say the same thing every time it is read")
	game.free()


func _test_a_wide_vote_is_not_held(t, bill: String) -> void:
	var game = _game(true)
	game.propose_law(bill)
	var result := _to_the_vote(game)
	t.truth(result.has("vote") and not result.get("held", false), "a wide vote is held on its day without waiting")
	t.equal(game.snapshot()["stage"]["division"], {}, "and there is no moment to show")
	game.free()


func _test_resolving_matches_the_unheld_day(t, bill: String, on_the_first: bool) -> void:
	var tag := "vote on the 1st" if on_the_first else "vote with a later beat that day"
	var held = _game(true)
	var plain = _game(false)
	for game in [held, plain]:
		game.propose_law(bill)
		var day := LawActionsScript.vote_day_index(game._state)
		if on_the_first:
			var s: GameState = game._state
			day = s.day_index + Calendar.days_in_month(s.year, s.month) - s.day + 1
			Agenda.cancel(s, "bill_vote")
			Agenda.schedule(s, day, "bill_vote", {"bill_id": bill, "label": "Vote"})
		Agenda.schedule(game._state, day, "poll", {"label": "Poll", "line": "A poll after the vote."})
	var result := _to_the_vote(held)
	_to_the_vote(plain)
	t.truth(result.get("held", false), "%s: held" % tag)
	if on_the_first:
		t.equal(held._state.day, 1, "%s: on the 1st" % tag)
	t.equal(held._state.day_index, plain._state.day_index, "%s: the same day" % tag)
	var out: Dictionary = held.stage_action("division", "resolve", {})
	t.truth(out.get("ok", false) and out.get("vote", {}).get("ok", false), "%s: resolving runs the vote" % tag)
	t.equal(held._state.to_dict(), plain._state.to_dict(), "%s: the same game as never held" % tag)
	held.free()
	plain.free()


## A major situation due behind a held vote is named when the vote is resolved.
func _test_what_waited_behind_the_vote_is_told(t, bill: String) -> void:
	for behind in [true, false]:
		var game = _game(true)
		game.propose_law(bill)
		if behind:
			Agenda.schedule(game._state, LawActionsScript.vote_day_index(game._state), "situation_arrives",
				{"event_id": "general_strike", "label": "Strike"})
		_to_the_vote(game)
		var why: Array = game.stage_action("division", "resolve", {}).get("why", [])
		t.equal(why.has("situation"), behind, "a waiting situation is named only when one waited (%s)" % behind)
		game.free()


func _test_a_held_vote_survives_a_save(t, bill: String) -> void:
	var game = _game(true)
	game.propose_law(bill)
	_to_the_vote(game)
	t.truth(game.save(SLOT).get("ok", false), "a waiting vote saves")
	var loaded = _game(true)
	t.truth(loaded.load(SLOT).get("ok", false), "and loads")
	t.truth(loaded.snapshot()["stage"]["division"].get("due", false), "still waiting after the load")
	t.truth(game.stage_action("division", "resolve", {}).get("ok", false), "resolved without the load")
	t.truth(loaded.stage_action("division", "resolve", {}).get("ok", false), "resolved after the load")
	var a = _game(false)
	var b = _game(false)
	game.save(SLOT)
	a.load(SLOT)
	loaded.save(SLOT)
	b.load(SLOT)
	t.equal(b._state.to_dict(), a._state.to_dict(), "the load changes nothing about the result")
	_wipe(SLOT)
	for g in [game, loaded, a, b]:
		g.free()


func _test_moves_are_limited_and_saved(t, bill: String) -> void:
	var game = _game(true)
	game.propose_law(bill)
	_to_the_vote(game)
	var used := 0
	var someone := String(game.snapshot()["stage"]["division"]["blocs"][0]["wing_id"])
	t.truth(not game.stage_action("division", "court", {"wing_id": someone}).get("ok", true), "no courting from government")
	t.truth(not game.stage_action("division", "respond", {"response": "oppose"}).get("ok", true), "nor answering your own bill")
	for bloc in game.snapshot()["stage"]["division"]["blocs"]:
		if used < DivisionSim.MAX_MOVES and String(bloc["ask"]) == "":
			used += 1 if game.stage_action("division", "ask", {"wing_id": bloc["id"]}).get("ok", false) else 0
	t.equal(used, DivisionSim.MAX_MOVES, "three moves can be made")
	t.equal(int(game.snapshot()["stage"]["division"]["moves_left"]), 0, "and none are left")
	var refused := false
	for bloc in game.snapshot()["stage"]["division"]["blocs"]:
		if String(bloc["ask"]) == "":
			refused = not game.stage_action("division", "ask", {"wing_id": bloc["id"]}).get("ok", true)
			break
	t.truth(refused, "a fourth is refused")
	t.truth(game.save(SLOT).get("ok", false), "moves save")
	var loaded = _game(true)
	loaded.load(SLOT)
	t.equal(int(loaded.snapshot()["stage"]["division"]["moves_left"]), 0, "and stay used after a load")
	loaded.stage_action("division", "resolve", {})
	t.truth(not loaded._state.campaign_meta.has(DivisionSim.MOVES_KEY), "the count goes with the vote")
	t.truth(loaded._state.domestic.favours.any(func(f): return String(f["direction"]) == Favours.YOU_OWE), "and what you asked for is still owed")
	_wipe(SLOT)
	game.free()
	loaded.free()


func _test_drop_a_clause(t) -> void:
	var game = _game(true)
	var bill := ""
	var clause := ""
	for law in LawActionsScript.catalog_laws():
		for row in Clauses.catalog():
			if bill == "" and Clauses.applies_to(row, law) and LawActionsScript.preview_bill(game._state, law.id, [row["id"]]).get("ok", false):
				bill = law.id
				clause = row["id"]
	var bare: Dictionary = LawActionsScript.preview_bill(game._state, bill)["preview"]
	t.truth(game.propose_law(bill, [clause]).get("ok", false), "a bill with a clause is tabled")
	game._state.pending_law.lobbying_bonus["workers_front"] = 0.22
	var args := {"clause_id": clause}
	t.truth(not game.stage_action("division", "drop", args).get("ok", true), "no moves before the vote day")
	Agenda.cancel(game._state, "bill_vote")  # an undated bill: the vote can be called, so moves are open
	var before := LawActionsScript.projection(game._state, game._state.pending_law)
	t.truth(game.stage_action("division", "drop", args).get("ok", false), "the clause is dropped")
	t.equal(int(game.snapshot()["stage"]["division"]["moves_left"]), DivisionSim.MAX_MOVES - 1, "and it cost a move")
	t.equal(Array(game._state.pending_law.clause_ids), [], "it is gone from the bill")
	t.equal(game._state.pending_law.lobbying_bonus.get("workers_front", 0.0), 0.22, "lobbying stays")
	var record := Trail.find_open(game._state, "law", bill)
	t.equal(float(record["cost"]["money_m"]), float(game._state.pending_law.effects.get("budget_expenditure_delta", 0.0)), "the record follows the new price")
	var after := LawActionsScript.projection(game._state, game._state.pending_law)
	t.truth(after["votes_for"] != before["votes_for"] or after["breakdown"] != before["breakdown"], "the chamber moves with it")
	var plain_copy := Law.from_dict(game._state.pending_law.to_dict())
	plain_copy.lobbying_bonus.clear()
	t.equal(LawActionsScript.projection(game._state, plain_copy)["votes_for"], int(bare["votes_for"]), "to the bill without the clause")
	t.equal(game.stage_action("division", "drop", args).get("error", ""), DivisionView.TEXT["no_clause"], "it cannot be dropped twice")
	game.free()


## A bloc row as the after-result line reads it.
static func _row(bloc_name: String, favour: bool, free: bool, aye: bool, own := false, you_owe := false, opening := true) -> Dictionary:
	return {"name": bloc_name, "favour": favour, "free_aye": free, "aye": aye, "own": own,
		"you_owe": you_owe, "opening_aye": opening, "fence": true}


func _test_the_line_after(t) -> void:
	var text: Dictionary = DivisionView.TEXT
	var grange := _row("The Grange", true, true, true, false, true)
	var circle := _row("The Circle", true, true, true)
	t.equal(DivisionView.anyway_line([grange, _row("The Circle", true, true, true, false, true)]),
		text["anyway_owed"] % "The Grange and the Circle", "a favour that bought nothing is named, with what it cost")
	t.equal(DivisionView.anyway_line([grange, circle]),
		"The Grange and the Circle would have backed you anyway. You still owe the Grange.", "only the blocs you owe are owed")
	t.equal(DivisionView.anyway_line([circle]), text["anyway"] % "The Circle", "a favour called in costs you nothing")
	t.equal(DivisionView.anyway_line([_row("The Works", false, true, true), _row("The Line", false, true, true, true)]),
		text["anyway"] % "The Works", "else who came over for free, your own party aside")
	t.equal(DivisionView.anyway_line([_row("The Works", false, false, false), _row("The Line", true, false, true)]),
		text["nobody"], "else nobody")
	t.equal(DivisionView.anyway_line([_row("The Works", false, true, true, false, false, false),
			_row("The Square", true, true, true, false, true, false)]),
		text["nobody"], "a bloc your moves won over did not back you anyway")


## A bloc your own move won over is remembered as it was when the chamber opened.
func _test_the_opening_vote_is_kept(t, bill: String) -> void:
	var game = _game(true)
	game.propose_law(bill)
	_to_the_vote(game)
	var before := {}
	var target := ""
	for bloc in game.snapshot()["stage"]["division"]["blocs"]:
		before[bloc["id"]] = bloc["aye"]
		if not bloc["aye"] and String(bloc["ask"]) == "" and float(bloc["lean"]) + Favours.FAVOUR_LEAN >= 0.0:
			target = bloc["id"]
	t.truth(target != "", "a No bloc can be won over by asking")
	game.stage_action("division", "ask", {"wing_id": target})
	t.truth(game.save(SLOT).get("ok", false), "the opening vote saves")
	var loaded = _game(true)
	loaded.load(SLOT)
	var kept := {}
	for bloc in loaded.snapshot()["stage"]["division"]["blocs"]:
		kept[bloc["id"]] = bloc.get("opening_aye")
		if bloc["id"] == target:
			t.truth(bloc["aye"] and bloc.get("opening_aye") == false, "won over, but No when the chamber opened")
	t.equal(kept, before, "every bloc's vote before your first move is kept through a save")
	_wipe(SLOT)
	game.free()
	loaded.free()


## Election day with the bill's vote due, every bloc whipped by `push`: the
## campaign and a willing coalition.
static func _election_day(bill: String, hold: bool, push: float) -> Array:
	var game = _game(hold)
	if not game.propose_law(bill).get("ok", false):
		return [game, []]
	var state: GameState = game._state
	for f in state.country.factions:
		state.pending_law.lobbying_bonus[f.id] = push
	Agenda.cancel(state, "bill_vote")
	Agenda.schedule(state, state.day_index, "bill_vote", {"bill_id": bill, "label": "Vote"})
	state.domestic.interactive_elections = true  # as in the app: the player forms the government
	Elections.hold(state, false)
	var willing := Elections.coalition_options(state).filter(func(o: Dictionary) -> bool: return o["willing"])
	return [game, willing[0]["faction_ids"] if not willing.is_empty() else []]


## [bill, push] of a vote that is close once the government is formed.
static func _close_after_election() -> Array:
	for push in [0.0, -0.15, 0.15, -0.3, 0.3]:
		for law in LawActionsScript.catalog_laws():
			var probe := _election_day(law.id, false, push)
			var close := false
			if not (probe[1] as Array).is_empty():
				DomesticPoliticsActions.act(probe[0]._state, "coalition", {"faction_ids": probe[1]})
				close = DivisionSim.is_close(probe[0]._state)
			probe[0].free()
			if close:
				return [law.id, push]
	return ["", 0.0]


func _test_formation_day_waits_too(t) -> void:
	var found := _close_after_election()
	t.truth(found[0] != "", "a bill still close once a government is formed (%s)" % [found])
	for hold in [true, false]:
		var day := _election_day(found[0], hold, found[1])
		var game = day[0]
		t.truth(game.domestic_action("coalition", {"faction_ids": day[1]}).get("ok", false), "a government is formed")
		if hold:
			t.truth(game._state.pending_law != null and game.snapshot()["stage"]["division"].get("due", false),
				"formation day: a close vote waits for the chamber")
		else:
			t.truth(game._state.pending_law == null, "formation day, hold off: decided as before")
		game.free()


## --- In opposition: the government's bill -----------------------------------

## An opposition campaign; the government brings `bill` on day 1, every party
## pushed by `push`, and you declare `response` ("" for none).
static func _opposed(bill: String, hold: bool, push := 0.0, response := "") -> Variant:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "opposition", "seed": 424242})
	var state: GameState = game._state
	state.player.political_capital = 200.0
	game.hold_divisions = hold
	var notes: Array[String] = []
	OppositionSim._introduce(state, LawActionsScript.catalog_law(bill), notes)
	var law := state.opposition.government_bill
	for f in state.country.factions:
		law.lobbying_bonus[f.id] = float(law.lobbying_bonus.get(f.id, 0.0)) + push
	if response != "":
		OppositionActions.respond(state, response)
	return game


const PUSHES := [0.0, -0.15, 0.15, -0.3, 0.3, -0.45, -0.6]  # an amendment carries easily: push hard


## [bill, push] of a government vote that is close (or wide) on its day.
static func _find_government_bill(close: bool, response := "") -> Array:
	for push in PUSHES:
		for law in LawActionsScript.catalog_laws():
			if law.tier == "executive_order":
				continue
			var game = _opposed(law.id, true, push, response)
			var result := _to_the_vote(game)
			game.free()
			if bool(result.get("held", false)) if close else result.has("government_vote"):
				return [law.id, push]
	return ["", 0.0]


static func _vote_beats(state: GameState) -> Array:
	return Agenda.upcoming(state, 99).filter(func(b): return b["kind"] == "government_vote")


static func _bloc(game, id: String) -> Dictionary:
	for bloc in game.snapshot()["stage"]["division"]["blocs"]:
		if bloc["id"] == id:
			return bloc
	return {}


func _test_the_government_books_a_vote_day(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "opposition", "seed": 424242})
	var state: GameState = game._state
	state.turn = OppositionState.FIRST_GOVERNMENT_BILL_TURN
	var notes := OppositionSim.monthly(state)
	var beats := _vote_beats(state)
	t.equal(beats.size(), 1, "the government's bill comes with a vote day")
	if beats.size() == 1:
		var day: int = beats[0]["day_index"]
		var of_month := state.day + day - state.day_index
		t.truth(day > state.day_index and of_month >= 20 and of_month <= 27, "later this month (%d)" % of_month)
		t.equal(beats[0]["label"], "Vote on %s" % state.opposition.government_bill.name, "on the agenda by name")
		t.truth(notes.any(func(l: String) -> bool: return l.contains(Agenda.date_text(state, day)) and not l.contains("next month")),
			"and the dispatch names the date (%s)" % [notes])
	state.turn += 1
	OppositionSim.monthly(state)
	t.truth(state.opposition.government_bill != null, "the booked day decides it, not the close")
	game.free()


func _test_a_close_government_vote_waits(t, close: Array, wide: Array) -> void:
	var game = _opposed(close[0], true, close[1])
	var result := _to_the_vote(game)
	t.truth(result.get("held", false) and result.get("stop", false) and not result.has("vote"), "a close government vote waits and stops the day")
	t.truth("vote" in result.get("why", []), "under the vote message setting")
	t.truth(game._state.opposition.government_bill != null, "the bill is still before parliament")
	var data: Dictionary = game.snapshot()["stage"]["division"]
	t.truth(data.get("due", false) and data.get("close", false) and data.get("opposition", false), "the moment is told a government vote waits")
	t.equal(data.get("clauses", null), [], "with no clause to drop")
	var seats := 0
	var pools: Array = []
	for key in ["opp_hint_aye", "opp_hint_no", "opp_hint_waver"]:
		pools.append_array(DivisionView.TEXT.get(key, []))
	for bloc in data.get("blocs", []):
		seats += int(bloc["seats"])
		t.truth(String(bloc["hint"]) in pools, "%s talks to the opposition (%s)" % [bloc["name"], bloc["hint"]])
	t.equal(seats, int(data.get("votes_for", -1)) + int(data.get("votes_against", 0)), "the blocs add up to the whole house")
	game.free()
	game = _opposed(close[0], false, close[1])
	result = _to_the_vote(game)
	t.truth(result.has("government_vote") and not result.get("held", false) and not "vote" in result.get("why", []) and not result.has("vote"),
		"not holding: voted on its day, the clock runs on, and it is not announced as your bill")
	t.truth(game._state.opposition.government_bill == null, "and decided")
	var name := LawActionsScript.catalog_law(close[0]).name
	t.truth(Agenda.lines(game._state).any(func(l) -> bool: return String(l).contains(name)), "the result is reported that day")
	NativeGameScript.next_month(game._state)
	t.truth(game._state.monthly_digest.any(func(l) -> bool: return String(l).contains(name)), "and in the month's report, as before")
	game.free()
	game = _opposed(wide[0], true, wide[1])
	result = _to_the_vote(game)
	t.truth(result.has("government_vote") and not result.get("held", false) and not "vote" in result.get("why", []),
		"a wide one is voted on its day without stopping")
	game.free()


func _test_a_government_vote_resolved_matches_the_unheld_day(t, close: Array, response: String) -> void:
	var tag := "declared %s" % response if response != "" else "undeclared"
	var held = _opposed(close[0], true, close[1], response)
	var plain = _opposed(close[0], false, close[1], response)
	var result := _to_the_vote(held)
	_to_the_vote(plain)
	t.truth(result.get("held", false), "%s: held" % tag)
	if response == "amend":
		var copy := LawActionsScript.canonical(held._state.opposition.government_bill)
		OppositionActions.apply_amendment(held._state, copy)
		t.equal(int(held.snapshot()["stage"]["division"].get("votes_for", -1)),
			int(LawActionsScript.projection(held._state, copy)["votes_for"]), "%s: the chamber counts the amended text" % tag)
	var out: Dictionary = held.stage_action("division", "resolve", {})
	t.truth(out.get("ok", false) and out.get("vote", {}).get("ok", false), "%s: resolving runs the vote" % tag)
	t.equal(held._state.to_dict(), plain._state.to_dict(), "%s: the same game as never held" % tag)
	held.free()
	plain.free()


## Close or not is judged on the amended text once you have offered an amendment.
func _test_the_close_test_reads_the_amendment(t) -> void:
	var found := false
	for push in PUSHES:
		for law in LawActionsScript.catalog_laws():
			if found or law.tier == "executive_order":
				continue
			var game = _opposed(law.id, true, push, "amend")
			var state: GameState = game._state
			var plain := LawActionsScript.canonical(state.opposition.government_bill)
			var amended := LawActionsScript.canonical(state.opposition.government_bill)
			OppositionActions.apply_amendment(state, amended)
			var close := func(l: Law) -> bool:
				var p := LawActionsScript.projection(state, l)
				return absi(int(p["votes_for"]) - int(p["threshold"])) <= DivisionSim.CLOSE_MARGIN
			if close.call(plain) != close.call(amended):
				found = true
				t.equal(DivisionSim.is_close(state), close.call(amended), "%s: judged on the amended text" % law.id)
			game.free()
	t.truth(found, "there is a bill the amendment moves across the close line")


func _test_an_old_save_still_divides_at_the_close(t, bill: String) -> void:
	var booked = _opposed(bill, false)
	_to_the_vote(booked)
	var game = _opposed(bill, false)
	Agenda.cancel(game._state, "government_vote")  # saved before vote days were booked
	var old := GameState.from_dict(game._state.to_dict())
	NativeGameScript.next_month(old)
	t.truth(old.opposition.government_bill == null and old.law_history.any(func(l: Law) -> bool: return l.id == bill),
		"with no vote day it divides at the next close, as before")
	t.equal(booked._state.opposition.next_bill_turn, old.opposition.next_bill_turn, "the booked day keeps the government's cadence")
	booked.free()
	game.free()


func _test_a_lapse_cancels_the_vote_day(t, bill: String) -> void:
	for how in ["take_office", "hand_over", "leave_office"]:
		var game = _opposed(bill, true)
		var state: GameState = game._state
		t.equal(_vote_beats(state).size(), 1, "sanity, %s: a vote is booked" % how)
		match how:
			"take_office":
				OppositionSim.take_office(state)
			"hand_over":
				OppositionSim.hand_over(state)
			"leave_office":
				OppositionSim.leave_office(state)
		t.equal(_vote_beats(state).size(), 0, "%s: the vote day goes with the bill" % how)
		game.free()


func _test_a_waiting_government_vote_survives_a_save(t, close: Array) -> void:
	var game = _opposed(close[0], true, close[1])
	_to_the_vote(game)
	t.equal(StateValidator.validate(game._state), PackedStringArray(), "a waiting government vote is a valid state")
	t.truth(game.save(SLOT).get("ok", false), "it saves")
	var loaded = _game(true)
	t.truth(loaded.load(SLOT).get("ok", false), "and loads")
	t.truth(loaded.snapshot()["stage"]["division"].get("due", false), "still waiting after the load")
	t.truth(loaded.stage_action("division", "resolve", {}).get("ok", false), "and can be resolved")
	_wipe(SLOT)
	game.free()
	loaded.free()


func _test_the_opposition_moves(t, close: Array) -> void:
	var game = _opposed(close[0], true, close[1])
	_to_the_vote(game)
	var state: GameState = game._state
	var target := ""
	for bloc in game.snapshot()["stage"]["division"].get("blocs", []):
		if String(bloc.get("court", "x")) == "" and bloc["aye"]:
			target = bloc["id"]
	t.truth(target != "", "a governing bloc voting for it can be courted")
	if target == "":
		game.free()
		return
	for f in state.country.factions:
		for w in f.wings:
			if w.id == target:
				w.loyalty = 0.4  # restless enough to listen
	t.truth(not game.stage_action("division", "ask", {"wing_id": target}).get("ok", true), "no asking a favour from opposition")
	t.truth(not game.stage_action("division", "drop", {"clause_id": "x"}).get("ok", true), "nor dropping a clause")
	var before := float(_bloc(game, target)["lean"])
	t.truth(game.stage_action("division", "court", {"wing_id": target}).get("ok", false), "it is courted")
	t.equal(int(game.snapshot()["stage"]["division"]["moves_left"]), DivisionSim.MAX_MOVES - 1, "for a move")
	t.equal(_bloc(game, target).get("call_in", "x"), "", "and then owes a favour")
	t.truth(game.stage_action("division", "call_in", {"wing_id": target}).get("ok", false), "which is called in")
	var bloc := _bloc(game, target)
	t.truth(float(bloc["lean"]) < before - 0.2 and bool(bloc["favour"]), "and it leans against the government (%.2f to %.2f)" % [before, float(bloc["lean"])])
	t.truth(game.stage_action("division", "respond", {"response": "oppose"}).get("ok", false), "you declare")
	var data: Dictionary = game.snapshot()["stage"]["division"]
	t.equal([data.get("response"), int(data["moves_left"])], ["oppose", 0], "that was the third move")
	t.truth(not game.stage_action("division", "court", {"wing_id": target}).get("ok", true), "and there is no fourth")
	t.truth(game.stage_action("division", "resolve", {}).get("ok", false), "they vote")
	t.equal(state.opposition.courted[target]["favour"], "spent", "the favour is spent on this vote")
	t.truth(not state.campaign_meta.has(DivisionSim.MOVES_KEY), "and the move count goes with it")
	game.free()


func _test_the_line_after_in_opposition(t) -> void:
	var grange := _row("The Grange", true, false, false, false, false, false)
	var circle := _row("The Circle", false, false, false, false, false, false)
	var own := _row("The Line", false, false, false, true, false, false)
	t.equal(DivisionView.anyway_line([grange, circle], true), "The Grange would have voted no anyway.",
		"a favour that bought nothing is named first")
	t.equal(DivisionView.anyway_line([circle, own], true), "The Circle would have voted no anyway.",
		"else who voted no for free, your own party aside")
	t.equal(DivisionView.anyway_line([_row("The Works", true, true, false), _row("The Square", false, true, true)], true),
		DivisionView.TEXT.get("opp_nobody", "?"), "a favour that turned a bloc bought something")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_line_after(t)
	_test_the_line_after_in_opposition(t)
	_test_the_government_books_a_vote_day(t)
	var theirs := _find_government_bill(true)
	var theirs_wide := _find_government_bill(false)
	var amended := _find_government_bill(true, "amend")
	t.truth(theirs[0] != "" and theirs_wide[0] != "" and amended[0] != "", "government bills with a close vote, a wide one and a close amended one (%s, %s, %s)" % [theirs, theirs_wide, amended])
	_test_a_close_government_vote_waits(t, theirs, theirs_wide)
	_test_a_government_vote_resolved_matches_the_unheld_day(t, theirs, "")
	_test_a_government_vote_resolved_matches_the_unheld_day(t, amended, "amend")
	_test_the_close_test_reads_the_amendment(t)
	_test_an_old_save_still_divides_at_the_close(t, theirs[0])
	_test_a_lapse_cancels_the_vote_day(t, theirs[0])
	_test_a_waiting_government_vote_survives_a_save(t, theirs)
	_test_the_opposition_moves(t, theirs)
	var close := _find(true)
	var wide := _find(false)
	t.truth(close != "", "there is a bill that goes to a close vote")
	t.truth(wide != "", "there is a bill that does not")
	_test_hold_off_votes_as_today(t, close)
	_test_a_close_vote_waits(t, close)
	_test_a_wide_vote_is_not_held(t, wide)
	_test_resolving_matches_the_unheld_day(t, close, false)
	_test_resolving_matches_the_unheld_day(t, close, true)
	_test_what_waited_behind_the_vote_is_told(t, close)
	_test_a_held_vote_survives_a_save(t, close)
	_test_moves_are_limited_and_saved(t, close)
	_test_drop_a_clause(t)
	_test_the_opening_vote_is_kept(t, close)
	_test_formation_day_waits_too(t)
	quit(t.finish())
