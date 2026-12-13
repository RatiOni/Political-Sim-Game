extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")

func _initialize() -> void:
	var t = T.new()
	var state := GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "opening_role": "government", "seed": 424242,
		"background_id": "none", "difficulty_id": "normal"})
	var fields: Array = state.get_property_list().map(func(p: Dictionary): return String(p["name"]))
	t.truth(fields.has("domestic"), "campaign owns its domestic political career")
	t.truth(fields.has("security"), "campaign owns its security progress")
	t.truth(state.domestic != null and state.security != null, "new campaigns initialise both career ledgers")
	if state.domestic != null and state.security != null:
		state.domestic.priority_bill_id = "minimum_wage_act"
		state.security.readiness = 0.72
	var stored := state.to_dict()
	t.truth(stored.has("domestic") and stored.has("security"), "a save carries campaign strategy and delivered readiness")
	var restored := GameState.from_dict(stored)
	t.truth(restored != null and restored.domestic != null and restored.security != null, "saved career state restores")
	if restored != null and restored.domestic != null and restored.security != null:
		t.equal(restored.domestic.priority_bill_id, "minimum_wage_act", "campaign priority survives a round trip")
		t.near(restored.security.readiness, 0.72, 0.000001, "delivered readiness survives a round trip")
	var legacy := stored.duplicate(true)
	legacy.erase("domestic")
	legacy.erase("security")
	var old := GameState.from_dict(legacy)
	t.truth(old != null and old.domestic != null and old.security != null, "old saves receive safe empty career ledgers")
	var bad := stored.duplicate(true)
	bad["security"] = []
	t.truth(GameState.from_dict(bad) == null, "malformed security save is rejected")
	bad = stored.duplicate(true)
	bad["domestic"] = []
	t.truth(GameState.from_dict(bad) == null, "malformed domestic save is rejected")
	quit(t.finish())
