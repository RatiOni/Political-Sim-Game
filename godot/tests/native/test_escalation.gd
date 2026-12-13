extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(seed: int = 424242) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": seed})
	state.rng = SimRng.from_seed(seed)
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 200.0
	return state


static func _rival(state: GameState) -> Country:
	return WorldSim.country_by_id(state, "krasova")


func _test_feed_and_incident(t) -> void:
	var state := _state()
	var notes: Array[String] = []
	var move := EscalationSim.on_hostile(state, _rival(state), false, notes)
	t.truth(EscalationSim.PROXY_MOVES.has(move), "a hostile plan becomes a proxy move")
	t.near(EscalationSim.tension(state), float(EscalationSim.PROXY_MOVES[move][0]), 0.0001, "the move feeds tension by its weight")
	t.truth(state.campaign_meta["escalation"]["incident"] is Dictionary, "the move opens an incident")
	t.truth(notes.size() == 1 and notes[0].begins_with("INCIDENT"), "the move is foreshadowed in a dispatch")
	var shielded := _state()
	var n2: Array[String] = []
	var m2 := EscalationSim.on_hostile(shielded, _rival(shielded), true, n2)
	t.near(EscalationSim.tension(shielded), float(EscalationSim.PROXY_MOVES[m2][0]) * EscalationSim.DETERRENCE, 0.0001, "deterrence weakens the feed")


func _test_responses(t) -> void:
	var calm := _state()
	var n: Array[String] = []
	EscalationSim.on_hostile(calm, _rival(calm), false, n)
	var before := EscalationSim.tension(calm)
	t.truth(EscalationSim.respond(calm, "de_escalate")["ok"], "the player can de-escalate")
	t.truth(EscalationSim.tension(calm) < before, "de-escalation lowers tension")
	t.truth(not EscalationSim.respond(calm, "de_escalate")["ok"], "a closed incident cannot be answered twice")
	var hawk := _state()
	EscalationSim.on_hostile(hawk, _rival(hawk), false, n)
	before = EscalationSim.tension(hawk)
	EscalationSim.respond(hawk, "respond_in_kind")
	t.truth(EscalationSim.tension(hawk) > before, "responding in kind raises tension")
	var lapse := _state()
	EscalationSim.on_hostile(lapse, _rival(lapse), false, n)
	before = EscalationSim.tension(lapse)
	lapse.turn += EscalationSim.INCIDENT_MONTHS
	EscalationSim.monthly(lapse)
	t.truth(lapse.campaign_meta["escalation"]["incident"] == null, "an unanswered incident lapses to ignore")
	var poor := _state()
	EscalationSim.on_hostile(poor, _rival(poor), false, n)
	t.truth(EscalationSim.respond(poor, "internationalise")["ok"], "a response is never refused for want of points")
	t.truth(not EscalationSim.respond(poor, "internationalise")["ok"], "and once answered there is nothing left to answer")
	var snap := poor.to_dict()
	t.truth(not EscalationSim.respond(poor, "internationalise")["ok"] and poor.to_dict() == snap, "a refused response is atomic")
	t.truth(not EscalationSim.respond(poor, "no_such_response")["ok"] and poor.to_dict() == snap, "and so is an unknown one")


func _test_rungs(t) -> void:
	var state := _state()
	EscalationSim._meta(state)["tension"] = 0.6
	state.turn += 1
	var stability := state.stability_value
	var notes := EscalationSim.monthly(state)
	t.truth(notes.size() == 1 and notes[0].begins_with("CRISIS"), "the crisis rung charges mobilisation")
	t.truth(state.stability_value < stability, "mobilisation costs stability")
	EscalationSim._meta(state)["tension"] = 0.9
	state.turn += 1
	notes = EscalationSim.monthly(state)
	t.truth(state.campaign_meta["escalation"]["clash"] and notes[0].begins_with("ARMED CLASH"), "high tension becomes a limited clash")
	stability = state.stability_value
	state.turn += 1
	EscalationSim.monthly(state)
	t.truth(state.stability_value < stability, "an ongoing clash keeps costing stability")
	t.truth(EscalationSim.end_clash(state, "talks")["ok"] and not state.campaign_meta["escalation"]["clash"], "talks end the clash")
	t.truth(EscalationSim.tension(state) < EscalationSim.CLASH, "ending the clash steps tension down the ladder")
	t.truth(not EscalationSim.end_clash(state, "talks")["ok"], "there is nothing to end once peace holds")


func _test_decay_and_snapshot(t) -> void:
	var state := _state()
	EscalationSim._meta(state)["tension"] = 0.2
	for i in 5:
		state.turn += 1
		EscalationSim.monthly(state)
	t.near(EscalationSim.tension(state), 0.1, 0.0001, "unfed tension decays")
	var snap := NativeGameScript._build_snapshot(GameState.from_dict(state.to_dict()))
	t.truth(snap["escalation"]["rung"] == "calm" and snap["escalation"]["responses"].size() == 4, "snapshot exposes the ladder after a save round-trip")
	t.equal(NativeGameScript._build_snapshot(_state())["escalation"]["tension"], 0.0, "a fresh campaign starts calm")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_feed_and_incident(t)
	_test_responses(t)
	_test_rungs(t)
	_test_decay_and_snapshot(t)
	quit(t.finish())
