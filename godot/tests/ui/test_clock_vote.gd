extends SceneTree

## The clock holds a bill's vote on its day, the usual way a bill is decided. The
## desk, the header and the guide must hear it just as when it is called by hand;
## a day without a vote says nothing.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var h
var app: Node
var state: GameState


func _initialize() -> void:
	_run.call_deferred()


## Whip every party hard enough to decide the vote (past any wing's ideology pull),
## then let the clock run until the vote is held. Returns the day that held it.
## Table bills with the game's propose_law: it alone gives a bill its vote date.
func _decided_by_clock(lean: float) -> Dictionary:
	for faction in state.country.factions:
		state.pending_law.lobbying_bonus[faction.id] = lean
	app.apply_snapshot(app._game.snapshot())
	await h.frames(3)
	var day := {}
	for i in 90:
		if state.pending_law == null:
			break
		day = app._game.advance_day()
		app._apply_day_result(day)
	await h.frames(3)
	return day


func _status() -> String:
	return (app.find_child("LegislationStatus", true, false) as Label).text


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_clock_vote")
	app = await h.fresh("government")
	state = app._game._state
	state.player.political_capital = 500.0
	var heard: Array = []
	app.ui_event.connect(func(kind: String, _arg: String) -> void: heard.append(kind))
	app._apply_day_result(app._game.advance_day())
	t.truth(not heard.has("bill_voted"), "a day without a vote announces none")
	await app._go_to_desk("legislation")
	await h.frames(4)

	t.truth(app._game.propose_law("minimum_wage_act").get("ok", false), "sanity: a bill is tabled")
	var day: Dictionary = await _decided_by_clock(5.0)
	t.truth(day.get("vote", {}).get("passed", false), "sanity: the clock held the vote and it passed (%s)" % [day.get("vote")])
	t.equal(_status(), "Law enacted — now in force, listed under On the books", "the desk says the bill passed")
	t.equal(app._notice._header.text, "ENACTED", "and so does the header")
	t.equal(heard.count("bill_voted"), 1, "the guide hears it once")

	heard.clear()
	app._apply_day_result(app._game.advance_day())
	t.truth(not heard.has("bill_voted"), "the day after announces nothing again")

	t.truth(app._game.propose_law("telecom_privatization_act").get("ok", false), "sanity: another bill is tabled")
	day = await _decided_by_clock(-5.0)
	t.truth(day.has("vote") and not day["vote"].get("passed", true), "sanity: the clock held the vote and it fell (%s)" % [day.get("vote")])
	t.equal(_status(), "Bill defeated", "the desk says the bill fell")
	t.equal(app._notice._header.text, "DEFEATED", "and so does the header")
	t.equal(heard.count("bill_voted"), 1, "the guide hears it once")

	# The whips above are past what a save may hold: put the laws back in range.
	for law in state.enacted_laws + state.law_history:
		law.lobbying_bonus.clear()

	# A vote on the day the month rolls over: the autosave only speaks when it fails.
	var rolled := {"ok": true, "month_rolled": true, "vote": {"ok": true, "passed": true, "message": "passed"}}
	app.autosave_slot = "test_clock_vote_auto"
	app._apply_day_result({"ok": true, "month_rolled": true})
	t.equal(app._notice._header.text, "Autosaved", "sanity: a month without a vote says it saved")
	app._apply_day_result(rolled)
	t.equal(app._notice._header.text, "ENACTED", "a save that works leaves the result in the header")
	app._failed_slots[app.autosave_slot] = true
	app._apply_day_result(rolled)
	t.equal(app._notice._header.text, "NOT SAVED", "a save that fails takes it")
	app._failed_slots.erase(app.autosave_slot)
	app.autosave_slot = ""

	# The vote falls on election day: the count waits for a government, then is held.
	heard.clear()
	t.truth(app._game.propose_law("central_bank_independence_act").get("ok", false), "sanity: a third bill is tabled")
	for faction in state.country.factions:
		state.pending_law.lobbying_bonus[faction.id] = 5.0
	Agenda.cancel(state, "bill_vote")
	Agenda.schedule(state, state.day_index, "bill_vote", {"bill_id": state.pending_law.id})
	Elections.hold(state, false)
	var willing: Array = Elections.coalition_options(state).filter(func(o: Dictionary) -> bool: return o["willing"])
	t.truth(not willing.is_empty(), "sanity: a government can be formed")
	# Cleared, so only this vote can put the result back.
	app._legislation.set_status("")
	app._notice._header.text = ""
	app._on_politics_action("coalition", {"faction_ids": willing[0]["faction_ids"] if not willing.is_empty() else []})
	t.equal(_status(), "Law enacted — now in force, listed under On the books", "a vote held while forming a government is announced")
	t.equal(app._notice._header.text, "ENACTED", "and so does the header")
	t.equal(heard.count("bill_voted"), 1, "the guide hears it once")
	h.finish()
	quit(t.finish())
