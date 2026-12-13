extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")
const FIXTURE := "res://tests/native/fixtures/saves/v2_proposed_budget.json"


func _test_the_pool_is_gone(t) -> void:
	var state := Leaders._state()
	t.truth(not (state.to_dict()["player"] as Dictionary).has("diplomatic_standing"), "a save no longer writes standing")
	var old := state.to_dict()
	(old["player"] as Dictionary)["diplomatic_standing"] = 42.0
	var loaded := GameState.from_dict(old)
	t.truth(loaded != null, "an old save carrying the field loads")
	t.equal(StateValidator.validate(loaded).size() if loaded != null else -1, 0, "and leaves a valid state")
	t.truth(loaded != null and not (loaded.to_dict()["player"] as Dictionary).has("diplomatic_standing"), "and the next save drops it")
	t.truth(not NativeGameScript._build_snapshot(state).has("diplomatic_standing"), "the snapshot no longer carries it")
	t.truth(not ("diplomatic_standing" in state.player), "and the player has no such property")


func _test_a_frozen_save_drops_standing(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	t.truth((raw["state"]["player"] as Dictionary).has("diplomatic_standing"), "the frozen fixture carries standing")
	var result := SaveStore._load_file(FIXTURE)
	t.truth(result.get("ok", false), "and loads (%s)" % result.get("error", "ok"))
	if result.get("ok", false):
		var saved: Dictionary = (result["state"] as GameState).to_dict()
		t.truth(not (saved["player"] as Dictionary).has("diplomatic_standing"), "a re-save drops it")


func _test_a_foreign_act_needs_no_points(t) -> void:
	var state := Leaders._state()
	var pc := state.player.political_capital
	t.truth(DiplomacyActions.act(state, "improve_relations", "veldoria").get("ok", false), "an act needs no standing")
	t.equal(state.player.political_capital, pc, "and spends no capital")
	t.equal(OrientationActions.reason_for(state, "meridian_partnership"), "", "an orientation step has no price to be short of")
	t.truth(DiplomacyActions.VERBS.has("hold_summit") and not DiplomacyActions.VERBS.has("nonsense"), "the verbs are listed")


func _test_the_escalation_ladder_loads_the_ministry(t) -> void:
	var state := Leaders._state()
	var notes: Array[String] = []
	EscalationSim.on_hostile(state, state.world_country("krasova"), false, notes)
	var before := MinistryGate.commitments_for(state, "Foreign Affairs")
	t.truth(EscalationSim.respond(state, "internationalise")["ok"], "an incident is answered with no standing")
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs") - before, 0.10, 1e-9, "the answer adds its load to Foreign Affairs")
	state.turn += EventsSim.ANSWER_MONTHS
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs"), before, 1e-9, "for six months only")
	var clash := Leaders._state()
	EscalationSim._meta(clash)["tension"] = 0.9
	clash.turn += 1
	var w0 := MinistryGate.commitments_for(clash, "Foreign Affairs")
	EscalationSim.monthly(clash)
	t.near(MinistryGate.commitments_for(clash, "Foreign Affairs") - w0, EscalationSim.CLASH_LOAD, 1e-9, "an armed clash swamps the ministry")
	var row: Dictionary = EscalationSim.read_model(state)["responses"][0]
	t.truth(row["currency"] == "ministry" and row.has("added_load") and not row.has("cost"), "the read model prices a response in workload")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_pool_is_gone(t)
	_test_a_frozen_save_drops_standing(t)
	_test_a_foreign_act_needs_no_points(t)
	_test_the_escalation_ladder_loads_the_ministry(t)
	quit(t.finish())
