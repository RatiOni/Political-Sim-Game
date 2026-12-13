extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")

func _initialize() -> void:
	var t := T.new()
	var path := "res://scripts/native/sim/security_sim.gd"
	t.truth(ResourceLoader.exists(path), "production security service exists")
	if not ResourceLoader.exists(path):
		quit(t.finish())
		return
	var sim = load(path)
	var actions = load("res://scripts/native/actions/security_actions.gd")
	var security = load("res://scripts/native/state/security_state.gd")
	var content := ContentRepository.load_all()
	var state := GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "seed": 73})
	state.security = security.new()
	BudgetSim.ensure_budget_state(state)
	RegionsSim.ensure_region_states(state)
	MinistriesSim.ensure_ministries(state)
	state.campaign_meta["vetrenka_status"] = "talks_failed"
	var before := state.rng.to_dict()
	var readiness: float = state.security.readiness
	state.active_budget.targets["defence"] = 0.4
	# Keep the budget valid (targets sum to 1) so the state can be saved (review S1 validates saves).
	var rest := 0.0
	for line in state.active_budget.targets:
		if line != "defence":
			rest += float(state.active_budget.targets[line])
	for line in state.active_budget.targets.keys():
		if line != "defence":
			state.active_budget.targets[line] = float(state.active_budget.targets[line]) * 0.6 / rest
	t.near(float(sim.read_model(state)["readiness"]), readiness, 0.000001, "budget target never creates instant readiness")
	for i in range(1, 13):
		state.turn = i
		sim.monthly(state)
	t.truth(state.security.readiness > readiness, "sustained actual funding trains the force")
	t.equal(state.rng.to_dict(), before, "monthly preparation and models never draw RNG")
	t.truth(actions.act(state, "talks", {}).ok, "continuing talks start after failed original talks")
	t.truth(not actions.act(state, "isolate", {}).ok, "one operation at a time")
	t.truth(sim.workload(state, "Foreign Affairs") > 0.0, "talks consume real Foreign Affairs capacity")
	t.truth(state.modifiers.any(func(m): return m.source_id == state.security.operation.id), "operation has uniquely sourced fiscal cost")
	var operation_id: String = state.security.operation.id
	var restored := GameState.from_dict(state.to_dict())
	t.truth(restored != null and restored.security.operation != null, "running operation survives save round trip")
	t.equal(restored.modifiers.filter(func(m): return m.source_id == operation_id).size(), 1, "restored operation has exactly one fiscal cost")
	var slot := "test_security_%d" % Time.get_ticks_usec()
	var saved := SaveStore.save_slot(slot, state)
	t.truth(saved.get("ok", false), "mid-operation campaign saves to a real slot: %s" % saved.get("error", ""))
	if saved.get("ok", false):
		var loaded := SaveStore.load_slot(slot)
		t.truth(loaded.get("ok", false), "mid-operation campaign loads from its real slot")
		if loaded.get("ok", false):
			var from_file: GameState = loaded.state
			t.equal(from_file.security.operation.id, operation_id, "loaded operation keeps its identity")
			t.equal(from_file.modifiers.filter(func(m): return m.source_id == operation_id).size(), 1, "loaded operation cost does not duplicate")
			var before_progress := from_file.security.operation.progress
			from_file.turn += 1
			sim.monthly(from_file)
			t.truth(from_file.security.operation == null or from_file.security.operation.progress >= before_progress, "loaded operation continues from recorded progress")
		DirAccess.remove_absolute(String(saved.path))
	var snapshot_readiness: float = restored.security.readiness
	sim.read_model(restored)
	t.near(restored.security.readiness, snapshot_readiness, 0.000001, "reading restored operation does not replay aftermath")
	restored.player.in_government = false
	var cancel: Dictionary = sim.read_model(restored)
	t.truth(not bool(cancel.get("cancel_enabled", true)), "cancel is disabled after the player leaves government")
	t.truth(String(cancel.get("cancel_reason", "")) != "", "disabled cancellation explains why")
	var cancelled := GameState.from_dict(state.to_dict())
	t.truth(actions.act(cancelled, "cancel", {}).ok, "the government may cancel a running operation")
	t.truth(not cancelled.modifiers.any(func(m): return m.source_id == operation_id), "explicit cancellation removes its cost immediately")
	var starved := GameState.from_dict(state.to_dict())
	for id in MinistriesSim.envelope_ids("Foreign Affairs"):
		starved.active_budget.allocations[id] = 0.0
	for turn in range(13, 16):
		starved.turn = turn
		sim.monthly(starved)
		if turn < 15:
			t.truth(starved.security.operation != null, "underfunded work remains open until the stall limit")
	t.truth(starved.security.operation == null, "three underfunded reports withdraw the operation")
	t.equal(String(starved.security.reports[-1].outcome), "withdrawn", "withdrawal is recorded for the player")
	t.truth(starved.modifiers.any(func(m): return m.source_id == operation_id), "withdrawn final month remains chargeable")
	sim.after_economy(starved)
	t.truth(not starved.modifiers.any(func(m): return m.source_id == operation_id), "withdrawal cost stops after accounting")
	var final_notes: Array[String] = []
	for i in range(13, 26):
		state.turn = i
		var notes: Array[String] = sim.monthly(state)
		if state.security.operation == null and final_notes.is_empty():
			final_notes = notes
			t.truth(state.modifiers.any(func(m): return m.source_id == operation_id), "final operation month remains chargeable before books close")
			sim.after_economy(state)
			t.truth(not state.modifiers.any(func(m): return m.source_id == operation_id), "finished operation cost is removed after books close")
	t.equal(String(state.campaign_meta.vetrenka_status), "settled", "funded continuing talks reach an autonomous framework")
	t.truth(state.security.operation == null, "talks end in bounded time")
	t.truth(not state.security.reports.is_empty(), "a dated report survives the operation")
	t.truth(not final_notes.is_empty(), "monthly completion report can be preserved in the digest")
	t.equal(state.security.validation_errors(), [], "typed security state validates")
	quit(t.finish())
