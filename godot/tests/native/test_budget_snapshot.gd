extends SceneTree

## The contract the budget page reads. Changing a key here changes
## the contract.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const TOP := {"ok": TYPE_BOOL, "year": TYPE_INT, "edits": TYPE_INT,
	"level": TYPE_DICTIONARY, "money": TYPE_DICTIONARY, "lines": TYPE_ARRAY,
	"interest_line": TYPE_DICTIONARY, "actions": TYPE_DICTIONARY, "active": TYPE_DICTIONARY,
	"history": TYPE_ARRAY, "revenue_sources": TYPE_ARRAY, "government_budget": TYPE_BOOL,
	"debt_service": TYPE_FLOAT}
## The vote is gone: these keys must not come back.
const REMOVED := ["proposal_year", "lobby_factions", "vote", "pending", "pending_preview"]
const LEVEL := {"current": TYPE_FLOAT, "target": TYPE_FLOAT, "actual": TYPE_FLOAT, "min": TYPE_FLOAT,
	"max": TYPE_FLOAT, "step": TYPE_FLOAT, "trend": TYPE_STRING}
const MONEY := ["forecast_revenue", "interest", "pool", "programme_spending", "measures",
	"spending", "balance", "debt_pct", "interest_share"]
const LINE := {"id": TYPE_STRING, "name": TYPE_STRING, "body": TYPE_STRING, "portfolio": TYPE_STRING,
	"target_share": TYPE_FLOAT, "actual_share": TYPE_FLOAT, "target_money": TYPE_FLOAT,
	"actual_money": TYPE_FLOAT, "trend": TYPE_STRING, "months_left": TYPE_INT, "locked": TYPE_BOOL}
const INTEREST := {"name": TYPE_STRING, "body": TYPE_STRING, "money": TYPE_FLOAT, "share": TYPE_FLOAT}
const ACTIONS := ["set_target", "set_lock", "set_level"]
const REMOVED_ACTIONS := ["propose", "lobby", "vote", "withdraw", "supplement"]


func _check(t, data: Dictionary, shape: Dictionary, where: String) -> void:
	for key in shape:
		t.truth(data.has(key) and typeof(data[key]) == shape[key], "%s.%s has the agreed type" % [where, key])


func _initialize() -> void:
	var t = TestSupportScript.new()
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	var snap: Dictionary = game.snapshot()
	var budget: Dictionary = snap["budget"]
	_check(t, budget, TOP, "budget")
	for key in REMOVED:
		t.truth(not budget.has(key), "%s is gone with the vote" % key)
	_check(t, budget["level"], LEVEL, "level")
	t.truth(not budget["level"].has("pending") and not budget["level"].has("base_cost_pc"), "the level carries no tabled figure or price")
	for key in MONEY:
		t.truth(typeof(budget["money"].get(key)) == TYPE_FLOAT, "money.%s is a number" % key)
	t.equal((budget["lines"] as Array).size(), 12, "twelve lines")
	for line: Dictionary in budget["lines"]:
		_check(t, line, LINE, String(line.get("id", "line")))
	_check(t, budget["interest_line"], INTEREST, "interest_line")
	for key in ACTIONS:
		var action: Dictionary = budget["actions"][key]
		t.truth(typeof(action.get("eligible")) == TYPE_BOOL and typeof(action.get("disabled_reason")) == TYPE_STRING, "actions.%s has eligible and disabled_reason" % key)
	for key in REMOVED_ACTIONS:
		t.truth(not budget["actions"].has(key), "actions.%s is gone" % key)
	t.near(float(budget["money"]["balance"]), float(snap["economy"]["revenue"]) - float(snap["economy"]["expenditure"]), 1e-9, "one treasury figure")
	t.truth(JSON.parse_string(JSON.stringify(budget)) is Dictionary, "the snapshot is plain JSON")

	var level := float(budget["level"]["target"])
	t.equal(budget["level"]["trend"], "", "a settled level shows no trend")
	t.truth(game.set_budget_level(snappedf(level + 0.05, 0.01)).get("ok", false), "a level is set live through NativeGame")
	var moved: Dictionary = game.snapshot()["budget"]
	t.near(float(moved["level"]["target"]), snappedf(level + 0.05, 0.01), 1e-9, "the target moves at once")
	t.near(float(moved["level"]["actual"]), float(budget["level"]["actual"]), 1e-12, "the actual level has not moved yet")
	t.equal(moved["level"]["trend"], "up", "and the level shows it rising")
	game.free()
	quit(t.finish())
