extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(role: String = "government", seed: int = 424242) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": seed})
	state.rng = SimRng.from_seed(seed)
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 100.0
	state.turn = 12
	return state


static func _turn_everyone_against(state: GameState) -> void:
	for f in state.country.factions:
		f.loyalty = -0.9
		if f.id != state.ruling_faction_id:
			f.in_coalition = false
	var ruling: Faction = null
	for f in state.country.factions:
		if f.id == state.ruling_faction_id:
			ruling = f
	for f in state.country.factions:
		if f != ruling:
			f.seats += ruling.seats - 1
	ruling.seats = 1


func _test_tally(t) -> void:
	var state := _state()
	var a := ConfidenceSim.tally(state)
	t.equal(a, ConfidenceSim.tally(state), "tally is deterministic")
	t.truth(int(a["for"]) + int(a["against"]) > 0, "tally counts seats")


func _test_player_call_survive(t) -> void:
	var state := _state()
	for f in state.country.factions:
		f.loyalty = 0.9
	var stability := state.stability_value
	var result := ConfidenceSim.call_vote(state)
	t.truth(result["ok"] and result["survived"], "a loyal parliament backs the government")
	t.truth(state.stability_value > stability, "surviving reasserts the mandate")
	t.truth(not ConfidenceSim.call_vote(state)["ok"], "a second vote is refused during the cooldown")


func _test_loss_brings_snap_election(t) -> void:
	var state := _state()
	_turn_everyone_against(state)
	var elections := state.election_history.size()
	var result := ConfidenceSim.call_vote(state)
	t.truth(result["ok"] and not result["survived"], "a hostile parliament brings the government down")
	t.equal(state.election_history.size(), elections + 1, "losing a confidence vote triggers a snap election")
	t.truth(state.election_history[-1].was_snap, "the election is marked snap")
	t.equal(state.last_election_turn, state.turn, "the snap election restarts the term")


func _test_guards(t) -> void:
	var state := _state()
	state.player.political_capital = 0.0
	var before := state.to_dict()
	t.truth(not ConfidenceSim.call_vote(state)["ok"] and state.to_dict() == before, "unaffordable call is atomic")
	var fresh := _state()
	fresh.turn = 2
	fresh.last_election_turn = 0
	t.truth(not ConfidenceSim.call_vote(fresh)["ok"], "no confidence vote straight after an election")
	t.truth(ConfidenceSim.call_vote(_state("opposition"))["ok"], "the opposition can table a no-confidence motion")


func _test_forced_vote(t) -> void:
	var calm := _state()
	calm.stability_value = 0.8
	var calm_votes := 0
	for i in 24:
		calm.turn += 1
		calm_votes += ConfidenceSim.monthly(calm).size()
	t.equal(calm_votes, 0, "a stable government faces no forced vote")
	var shaky := _state()
	var fired := false
	for i in 48:
		shaky.turn += 1
		shaky.stability_value = 0.10
		fired = fired or ConfidenceSim.monthly(shaky).size() > 0
	t.truth(fired, "a collapsing government eventually faces a forced vote")
	t.truth(bool(shaky.campaign_meta["confidence_last_vote"]["forced"]), "the forced vote is recorded for the alert row")
	var snap := NativeGameScript._build_snapshot(shaky)
	t.truth(snap.has("confidence") and snap["confidence"].has("call_eligible"), "snapshot exposes confidence vote status")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_tally(t)
	_test_player_call_survive(t)
	_test_loss_brings_snap_election(t)
	_test_guards(t)
	_test_forced_vote(t)
	quit(t.finish())
