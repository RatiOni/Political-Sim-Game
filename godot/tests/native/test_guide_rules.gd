extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _record_tests(t) -> void:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 7})
	t.equal(game.snapshot()["guide"], {}, "a fresh campaign has no guide record")
	var ok: Dictionary = game.update_guide({"mode": "opening", "step": 2, "done": [], "seen": [], "role": "government"})
	t.truth(ok.get("ok", false), "the guide can store its record")
	t.equal(int(game.snapshot()["guide"]["step"]), 2, "and read it back")
	t.truth(not game.update_guide({"mode": "nonsense"}).get("ok", true), "an unknown mode is refused")
	var restored := GameState.from_dict(game._state.to_dict())
	t.equal(String(restored.campaign_meta["guide"]["mode"]), "opening", "the record survives a save")


const MAIN_NODES := ["NationalPanel", "ArdeniaMap", "BudgetButton", "BudgetRows", "PlayButton"]
const DESKS := ["", "budget", "legislation", "diplomacy", "records", "cabinet"]


func _lint_tests(t) -> void:
	var content := GuideRules.load_content()
	t.truth(not content.is_empty(), "guide.json parses")
	var placeholder := RegEx.create_from_string("\\{([a-z_]+)\\}")
	for role in ["government", "opposition"]:
		var year: Dictionary = content[role]
		for step in year["opening"]:
			t.truth(GuideRules.known_rule(String(step["until"])), "%s.until resolves" % step["id"])
			t.truth(String(step["point_at"]) == "" or MAIN_NODES.has(String(step["point_at"])), "%s.point_at is a known node" % step["id"])
		for item in year["agenda"]:
			t.truth(GuideRules.known_rule(String(item["done_when"])), "%s.done_when resolves" % item["id"])
			t.truth(DESKS.has(String(item["opens"])), "%s.opens is a desk" % item["id"])
		for briefing in year["briefings"]:
			t.truth(GuideRules.known_rule(String(briefing["when"])), "%s.when resolves" % briefing["id"])
		for list in [year["opening"], year["agenda"], year["briefings"]]:
			for entry in list:
				for m in placeholder.search_all(String(entry["text"]) + String(entry.get("consequence", ""))):
					t.truth(GuideRules.PLACEHOLDERS.has(m.get_string(1)), "{%s} is a known placeholder" % m.get_string(1))
				t.truth(String(entry["text"]).split(" ").size() <= 60, "%s stays under sixty words" % entry["id"])


func _rule_tests(t) -> void:
	var snap := {"date": {"year": 1993, "month": 11, "day": 1}, "budget": {"pending": null, "proposal_year": 1994, "active": {"year": 1993}},
		"situations": [], "digest": []}
	t.truth(GuideRules.holds("date>=1993-11-01", snap, {}), "a date rule holds on the day")
	t.truth(not GuideRules.holds("date>=1993-11-02", snap, {}), "and not before")
	t.truth(GuideRules.holds("date>=1993-11-01 & !budget_touched", snap, {}), "& and ! combine")
	snap["budget"]["edits"] = 1
	t.truth(GuideRules.holds("budget_touched", snap, {}), "one moved line counts as touching the budget")
	t.truth(GuideRules.holds("desk_opened:budget", {}, {"desk_opened:budget": true}), "events are heard")
	t.truth(not GuideRules.holds("situation_answered", {}, {}), "and unheard ones are false")
	t.truth(GuideRules.holds("first_situation", {"situations": [{"event_id": "x"}]}, {}), "a pending situation is the first situation")
	t.truth(not GuideRules.known_rule("made_up_rule"), "an unknown rule is unknown")
	var filled := GuideRules.fill("{leader} needs {majority}.", {"player": {"name": "Maren Steele"}, "factions": [{"seats": 60}, {"seats": 40}]})
	t.equal(filled, "Maren Steele needs 51.", "placeholders fill from the snapshot")


func _run() -> void:
	var t = TestSupportScript.new()
	_record_tests(t)
	_lint_tests(t)
	_rule_tests(t)
	quit(t.finish())
