extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state() -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	return state


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null


func _test_gainers_praise_and_losers_criticise(t) -> void:
	var state := _state()
	var before := ReactionsSim.capture(state)
	_faction(state, "workers_front").loyalty += 0.10
	_faction(state, "national_conservatives").loyalty -= 0.08
	var lines := ReactionsSim.react(state, "the minimum wage bill", before)
	t.truth(lines.size() >= 2, "a divisive move draws at least two reactions")
	var by_party := {}
	for l in lines:
		by_party[l["party_id"]] = l
	t.equal(by_party.get("workers_front", {}).get("stance", ""), "praise", "the biggest gainer praises it")
	t.equal(by_party.get("national_conservatives", {}).get("stance", ""), "criticism", "the biggest loser criticises it")
	t.truth(String(by_party["workers_front"]["speaker"]) != "", "every reaction has a named speaker")
	t.truth(String(by_party["workers_front"]["text"]).contains("the minimum wage bill"), "and names what it reacts to")


func _test_reactions_are_flavour_only(t) -> void:
	var state := _state()
	var before := ReactionsSim.capture(state)
	_faction(state, "workers_front").loyalty += 0.10
	var snapshot := state.to_dict()
	ReactionsSim.react(state, "a reform", before)
	var after := state.to_dict()
	after["campaign_meta"].erase("reactions")
	after["campaign_meta"].erase("reaction_seq")
	snapshot["campaign_meta"].erase("reactions")
	t.equal(after, snapshot, "a reaction changes no number")


func _test_a_quiet_move_still_gets_a_line(t) -> void:
	var state := _state()
	var lines := ReactionsSim.react(state, "a summit", ReactionsSim.capture(state))
	t.equal(lines.size(), 1, "a move that shifts no party gets one press line")
	t.equal(lines[0]["stance"], "neutral", "and it is neutral")


func _test_determinism_and_cap(t) -> void:
	var a := _state()
	var b := _state()
	var ba := ReactionsSim.capture(a)
	var bb := ReactionsSim.capture(b)
	_faction(a, "agrarian_union").loyalty += 0.05
	_faction(b, "agrarian_union").loyalty += 0.05
	t.equal(ReactionsSim.react(a, "x", ba), ReactionsSim.react(b, "x", bb), "the same move reads the same way")
	for i in 15:
		ReactionsSim.react(a, "move %d" % i, ReactionsSim.capture(a))
	t.equal((a.campaign_meta["reactions"] as Array).size(), ReactionsSim.CAP, "the feed keeps the latest ten")
	var ids := {}
	for r in a.campaign_meta["reactions"]:
		ids[r["id"]] = true
	t.equal(ids.size(), ReactionsSim.CAP, "every reaction has its own id")
	var last := String(a.campaign_meta["reactions"][-1]["id"])
	ReactionsSim.react(a, "one more", ReactionsSim.capture(a))
	t.truth(String(a.campaign_meta["reactions"][-1]["id"]) != last, "and a new one never reuses an old id")


func _test_public_actions_surface_reactions(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	var result: Dictionary = game.start_initiative("improve", "krasova")
	if not result.get("ok", false):
		result = game.adopt_reform_objective("restore_fiscal_room")
	t.truth(result.get("ok", false), "sanity: a public action succeeds")
	t.truth((result["snapshot"]["reactions"] as Array).size() >= 1, "and its snapshot carries a reaction")
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_gainers_praise_and_losers_criticise(t)
	_test_reactions_are_flavour_only(t)
	_test_a_quiet_move_still_gets_a_line(t)
	_test_determinism_and_cap(t)
	_test_public_actions_surface_reactions(t)
	quit(t.finish())
