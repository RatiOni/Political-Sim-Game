extends SceneTree

## Review 18 Nov U9: the screen spells Defence the British way everywhere,
## while the sim keeps its "Defense" key.

const T = preload("res://scripts/native/testing/test_support.gd")
const AlertsScript = preload("res://scripts/native/presentation/alerts.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	t.equal(PortfolioName.of("Defense"), "Defence", "the sim key reads as Defence")
	t.equal(PortfolioName.of("Interior"), "Interior", "other portfolios read as they are")
	t.truth(MinistriesSim.CORE_PORTFOLIOS.has("Defense"), "sanity: the sim key is unchanged")
	t.equal(CostLabel.text({"currency": "ministry", "portfolio": "Defense", "added_load": 0.1, "load_after": 0.6}), "Defence to 60% of capacity", "a ministry cost says Defence")
	t.equal(CostLabel.text({"currency": "ministry", "portfolio": "Interior", "added_load": 0.1, "load_after": 0.6}), "Interior to 60% of capacity", "and other ministries as before")
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	game.next_month(game._state)
	var state: GameState = game._state
	state.ministries["Defense"].workload = state.ministries["Defense"].capacity * 1.2
	var rows: Array = AlertsScript.rows(state).filter(func(r: Dictionary) -> bool: return String(r["tag"]) == "Ministry")
	t.truth(rows.any(func(r: Dictionary) -> bool: return String(r["title"]).begins_with("Defence workload at")), "an overloaded Defence ministry alert says Defence (%s)" % [rows.map(func(r): return r["title"])])
	t.truth(not rows.any(func(r: Dictionary) -> bool: return String(r["title"]).contains("Defense")), "never Defense")
	quit(t.finish())
