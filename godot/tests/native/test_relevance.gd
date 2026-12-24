extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _item(extra: Dictionary) -> Dictionary:
	var base := {"id": "x", "source": "alert", "title": "", "detail": "", "decision": false, "vote": false,
		"due_days": -1, "overdue": false, "effects": {}, "route": {}, "link": ""}
	base.merge(extra, true)
	return base


func _rule_tests(t) -> void:
	var gov := {"in_government": true, "pledge_portfolios": []}
	t.equal(Relevance.tier(_item({"decision": true}), gov), Relevance.NEEDS, "a decision needs you")
	t.equal(Relevance.tier(_item({}), gov), Relevance.WORLD, "an item with nothing measurable is world, never needs you")
	t.equal(Relevance.tier(_item({"vote": true}), gov), Relevance.NEEDS, "a vote the player takes part in needs you")
	t.equal(Relevance.tier(_item({"due_days": 59}), gov), Relevance.NEEDS, "a deadline at 59 days needs you")
	t.equal(Relevance.tier(_item({"due_days": 61}), gov), Relevance.WORLD, "at 61 days it does not")
	t.equal(Relevance.tier(_item({"overdue": true}), gov), Relevance.NEEDS, "an overdue obligation needs you")
	t.equal(Relevance.tier(_item({"effects": {"approval": 0.006}}), gov), Relevance.TOUCHES, "approval above its threshold touches you")
	t.equal(Relevance.tier(_item({"effects": {"approval": 0.004}}), gov), Relevance.WORLD, "below it, it does not")
	t.equal(Relevance.tier(_item({"effects": {"relation": -0.05}}), gov), Relevance.TOUCHES, "a bilateral relation touches you")
	var opp := {"in_government": false, "pledge_portfolios": ["Finance"]}
	t.equal(Relevance.tier(_item({"effects": {"treasury": 200.0}, "portfolio": "Finance"}), opp), Relevance.TOUCHES, "in opposition a treasury change hitting a pledge touches you")
	t.equal(Relevance.tier(_item({"effects": {"treasury": 200.0}, "portfolio": "Defense"}), opp), Relevance.WORLD, "one that hits no pledge does not")
	t.equal(Relevance.tier(_item({"effects": {"approval": 0.05}}), opp), Relevance.WORLD, "nor does the government's approval")
	t.equal(Relevance.tier(_item({"effects": {"polling": 0.01}}), opp), Relevance.TOUCHES, "but the party's polling does")
	t.equal(Relevance.tag(_item({"effects": {"faction": -0.03, "approval": 0.006}})), "loyalty −0.03", "the tag names the largest change against its threshold")
	t.equal(Relevance.tag(_item({})), "", "and nothing for nothing")


func _fresh() -> GameState:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 11})
	return game._state


func _touch_tests(t) -> void:
	var state := _fresh()
	var before := MonthlyTouches.capture(state)
	state.campaign_meta["world_ids"] = {"krasova": "w:krasova"}
	DiplomacySim.shift(state, "krasova", -0.1)
	var touches := MonthlyTouches.diff(before, MonthlyTouches.capture(state), state)
	var rel: Array = touches.filter(func(i): return i["effects"].has("relation"))
	t.truth(not rel.is_empty() and String(rel[0]["link"]) == "w:krasova", "a relation change links back to the world line that named the country")
	t.truth(touches.filter(func(i): return i["effects"].has("approval")).is_empty(), "and nothing unchanged is reported")
	state.player.approval += 0.02
	touches = MonthlyTouches.diff(before, MonthlyTouches.capture(state), state)
	t.truth(not touches.filter(func(i): return i["effects"].has("approval")).is_empty(), "a changed approval is")


func _build_tests(t) -> void:
	var state := _fresh()
	var tiers := Relevance.build(state)
	t.equal(tiers["needs"].size(), 0, "a fresh campaign needs nothing of you")
	t.equal(int(tiers["needs_more"]), 0, "and has nothing more")
	for n in 10:
		var s := Situation.new()
		s.event_id = "bank_run"
		s.arrived_turn = state.turn
		s.deadline_day_index = state.day_index + (1 + (n % 2)) * 30
		state.pending_situations.append(s)
	tiers = Relevance.build(state)
	t.equal(tiers["needs"].size(), 4, "ten decisions show four rows")
	t.equal(int(tiers["needs_more"]), 6, "and count the other six")
	t.truth(int(tiers["needs"][0]["due_days"]) <= int(tiers["needs"][3]["due_days"]), "soonest deadline first")
	state.campaign_meta["touches"] = []
	for n in 8:
		state.campaign_meta["touches"].append(_item({"id": "t%d" % n, "source": "touch", "effects": {"approval": 0.01 * (n + 1)}}))
	tiers = Relevance.build(state)
	t.equal(tiers["touches"].size(), 5, "touches you shows the five largest")
	t.truth(tiers["touches_all"].size() == 8 and tiers["touches_all"].slice(0, 5) == tiers["touches"], "and all eight stay for the news levels to filter before the cap")
	t.truth(float(tiers["touches"][0]["effects"]["approval"]) >= float(tiers["touches"][4]["effects"]["approval"]), "largest first")
	t.truth(tiers["world"] is Array, "world items come as a list")


func _snapshot_tests(t) -> void:
	var game: Node = root.get_node("NativeGame")
	_fresh()
	var snap: Dictionary = game.snapshot()
	t.truth(snap.has("tiers") and snap["tiers"].has("needs"), "the snapshot carries the three lists")
	# The ordinary-day reuse path: tiers are not rebuilt on a quiet day, and are at a month's turn.
	var first: Dictionary = game.advance_day()["snapshot"]
	var second: Dictionary = game.advance_day()["snapshot"]
	var quiet: bool = game._state.day != 1
	t.truth(not quiet or is_same(first["tiers"], second["tiers"]), "an ordinary day reuses the tiers")
	var rolled := {}
	for _d in 40:
		var r: Dictionary = game.advance_day()
		if r.get("month_rolled", false):
			rolled = r["snapshot"]
			break
	t.truth(not rolled.is_empty() and not is_same(rolled["tiers"], second["tiers"]), "and a month's turn rebuilds them")
	game.next_month(game._state)
	t.truth(game._state.campaign_meta.get("touches") is Array, "a month leaves its measured changes behind")


func _run() -> void:
	var t = TestSupportScript.new()
	_rule_tests(t)
	_touch_tests(t)
	_build_tests(t)
	_snapshot_tests(t)
	quit(t.finish())
