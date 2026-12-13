extends SceneTree

## A monthly touch below its threshold is dropped, never shown in the world
## strip as a bare figure name. Both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _touch(id: String, approval: float) -> Dictionary:
	return {"id": id, "source": "touch", "title": "Public approval", "detail": "", "decision": false, "vote": false,
		"due_days": -1, "overdue": false, "effects": {"approval": approval}, "route": {}, "link": ""}


func _initialize() -> void:
	var t = TestSupportScript.new()
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	var limit := float(Relevance.THRESHOLDS["approval"])
	state.campaign_meta["touches"] = [_touch("small", limit * 0.5), _touch("large", limit * 4.0)]
	var tiers := Relevance.build(state)
	var ids := func(rows: Array) -> Array: return rows.map(func(r: Dictionary) -> String: return String(r["id"]))
	t.truth(not ids.call(tiers["world"]).has("small"), "a touch below its threshold is not in the world strip")
	t.truth(not ids.call(tiers["touches"]).has("small"), "nor among the things that touch you")
	t.truth(ids.call(tiers["touches"]).has("large"), "a touch above it is still shown where it belongs")
	state.campaign_meta["touches"] = []
	state.campaign_meta[Agenda.WORLD_LINES_KEY] = ["Krasova recalls its ambassador."]
	t.truth(not (Relevance.build(state)["world"] as Array).is_empty(), "and a world line still reaches the world strip")
	quit(t.finish())
