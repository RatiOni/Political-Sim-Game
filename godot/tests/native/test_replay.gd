extends SceneTree

## The replay's monthly record: one plain record per month close, saved with the
## campaign, and a record that reads the state only.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const ReplayStage = preload("res://scripts/native/presentation/stage/replay.gd")
const SLOT := "test_replay"
const MONTHS := 14

var t = TestSupportScript.new()


func _initialize() -> void:
	_run.call_deferred()


func _game(extra := {}) -> Node:
	var game: Node = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242}.merged(extra, true))
	return game


## The whole state but the record itself, for "nothing else changes".
static func _without(state: GameState) -> Dictionary:
	var out := state.to_dict()
	(out["campaign_meta"] as Dictionary).erase(ReplayRecord.KEY)
	return out


## The last recorded month against the state: the turn, the chamber, who governs.
func _matches_now(state: GameState, label: String) -> void:
	var last: Dictionary = ReplayRecord.months(state)[-1]
	var seats := {}
	var coalition: Array = []
	for f: Faction in state.country.factions:
		seats[f.id] = f.seats
		if f.in_coalition:
			coalition.append(f.id)
	t.equal([last["turn"], last["seats"], last["ruling"], Array(last["coalition"])],
		[state.turn, seats, state.ruling_faction_id, coalition], label)


## The replay's captions for the last recorded month, as the view builds them.
static func _last_captions(game: Node) -> Array:
	var names := {}
	for f: Faction in (game._state as GameState).country.factions:
		names[f.id] = f.name
	var turns := ReplayView.election_turns(game.snapshot()["history"]["elections"])
	return ReplayView.captions(ReplayRecord.months(game._state), turns, names)[-1]


## Rigs the next confidence vote to fail: one seat each for the government's
## parties, the rest of theirs to a party that will not back them.
static func _lose_next_vote(state: GameState) -> void:
	state.last_election_turn = -99  # past the grace period
	state.player.political_capital = 100.0
	var freed := 0
	var other: Faction = null
	for f: Faction in state.country.factions:
		if f.in_coalition or f.id == state.ruling_faction_id:
			freed += f.seats - 1
			f.seats = 1
		else:
			f.loyalty = -1.0
			other = f
	other.seats += freed


## An election at a month close leaves the government to form: the month is
## recorded then, and redrawn when the choice is made.
func _test_formation_after_the_close() -> void:
	var game := _game({"interactive_elections": true})
	var state: GameState = game._state
	NativeGameScript.close_month(state)
	state.last_election_turn = state.turn + 1 - Elections.TERM_MONTHS
	NativeGameScript.close_month(state)
	t.truth(not state.domestic.pending_formation.is_empty(), "an election leaves a government to form")
	t.truth(Elections.settle(state, [], true).get("ok", false), "which the player settles")
	_matches_now(state, "a government formed after the close is in that month")
	var said := _last_captions(game)
	t.truth(said.has("General election") and said.any(func(line: String) -> bool: return line.begins_with("New government")),
		"captioned with the election: %s" % str(said))
	game.free()


## A snap election from the player's own confidence vote comes after the month
## was recorded: the month is redrawn, chamber and government.
func _test_snap_mid_month(interactive: bool) -> void:
	var game := _game({"interactive_elections": interactive})
	var state: GameState = game._state
	var mode := "choosing partners" if interactive else "automatic formation"
	NativeGameScript.close_month(state)
	NativeGameScript.close_month(state)
	_lose_next_vote(state)
	var result: Dictionary = game.call_confidence_vote()
	t.truth(result.get("ok", false) and not result.get("survived", true), "%s: the government loses its own vote" % mode)
	_matches_now(state, "%s: the new chamber is in this month" % mode)
	if interactive:
		t.truth(Elections.settle(state, [], true).get("ok", false), "the choice is made")
		_matches_now(state, "and so is the government formed")
	t.truth(_last_captions(game).has("Snap election"), "%s: the month says so" % mode)
	game.free()


func _run() -> void:
	var a := _game()
	var b := _game()
	var state: GameState = a._state
	t.equal(ReplayRecord.months(state).size(), 0, "a new campaign has recorded nothing")
	t.equal(ReplayStage.read_model(state)["months"], 0, "and the snapshot says so")

	var first_turn := state.turn
	for i in MONTHS:
		NativeGameScript.next_month(state)
		NativeGameScript.next_month(b._state)
		(b._state as GameState).campaign_meta.erase(ReplayRecord.KEY)  # b never sees its past records
	# One more close with no next-day beats after it: the last record is the state as it closed.
	NativeGameScript.close_month(state)
	NativeGameScript.close_month(b._state)
	(b._state as GameState).campaign_meta.erase(ReplayRecord.KEY)
	var months: Array = ReplayRecord.months(state)
	t.equal(months.size(), state.turn - first_turn, "one record for each month closed")
	t.truth(months.size() > 2, "several months closed (%d)" % months.size())
	t.equal(ReplayStage.read_model(state)["months"], months.size(), "the snapshot counts them")

	var turns: Array = months.map(func(m: Dictionary) -> int: return int(m["turn"]))
	t.equal(turns, range(first_turn + 1, state.turn + 1), "one per turn, in order")

	var last: Dictionary = months[-1]
	t.equal([last["turn"], last["year"], last["month"]], [state.turn, state.year, state.month], "dated with the month it closes into")
	t.equal((last["regions"] as Dictionary).keys(), state.regions.keys(), "every region")
	for id: String in state.regions:
		var r: RegionState = state.regions[id]
		t.equal(last["regions"][id], [r.pressure, r.population, r.development, r.unemployment, r.state_reach, r.control],
			"%s: pressure, population, development, unemployment, reach, control" % id)
	_matches_now(state, "the seats, party by party, and who governs")
	t.equal([last["insurgency"], last["civil_war"], last["vetrenka_status"]],
		[state.insurgency_pressure, state.civil_war, String(state.campaign_meta.get("vetrenka_status", ""))],
		"insurgency, civil war and Vetrenka")

	var before := _without(state)
	var count := months.size()  # `months` is the live list
	ReplayRecord.record(state)
	t.equal(ReplayRecord.months(state).size(), count + 1, "recording adds a month")
	t.equal(_without(state), before, "and changes nothing else, the random stream included")
	ReplayRecord.months(state).pop_back()

	t.equal(_without(a._state), _without(b._state), "a campaign with the record equals one without in every other field")

	var saved: Array = ReplayRecord.months(state).duplicate(true)
	t.truth(a.save(SLOT).get("ok", false), "a campaign with a record saves")
	var c: Node = NativeGameScript.new()
	root.add_child(c)
	t.truth(c.load(SLOT).get("ok", false), "and loads")
	t.equal(ReplayRecord.months(c._state), saved, "with every recorded month")

	var history: Dictionary = a.stage_action("replay", "history", {}, true)
	t.truth(history.get("ok", false), "the replay reads the record through the stage")
	t.truth(not history.has("snapshot"), "rebuilding no snapshot")
	t.equal(history.get("months", []), saved, "all of it")
	(history["months"][0]["regions"] as Dictionary).clear()
	t.equal(ReplayRecord.months(state), saved, "as a copy")
	t.equal(_without(a._state), _without(b._state), "and reading it changes nothing")
	t.equal(a.stage_action("replay", "rewrite", {}, true).get("ok", true), false, "there is nothing else to do with it")

	var dir := "user://saves/%s.json" % SLOT
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(dir + suffix):
			DirAccess.remove_absolute(dir + suffix)
	a.free()
	b.free()
	c.free()
	_test_formation_after_the_close()
	_test_snap_mid_month(false)
	_test_snap_mid_month(true)
	quit(t.finish())
