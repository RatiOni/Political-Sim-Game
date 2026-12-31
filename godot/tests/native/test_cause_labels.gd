extends SceneTree

## The cause list under a loyalty or support figure (L1 ledger spec, 18 Nov):
## a line for every cause kind, every write site's label_id and every fixed row,
## each within the 30-character label budget with {what} at its longest.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const BUDGET := 30
const KINDS := ["promised", "refused", "gave", "kept", "broke", "withdrew", "event", "vote", "drift", "setup"]
const ROWS := ["start", "drift", "earlier", "now", "empty"]
## label_id -> the longest {what} in today's catalogues.
const LONGEST := {"minister_appointed": 15, "loan_taken": 14, "power_condemned": 12, "minister_defended": 16}
const IDS := ["minister_dismissed", "minister_appointed", "loan_taken", "power_condemned", "law_repealed",
	"vote_rebellion", "programme_started", "schemer_bought_off", "challenge_faced_down", "challenge_accommodated",
	"arc_wing_slighted", "background_act", "budget_lost", "budget_won", "minister_drift", "promise_kept",
	"promise_broken", "law_effect", "event_effect", "minister_defended", "sector_resentment", "situation_choice",
	"farm_move", "employers_move", "coalition_move", "pledges_broken", "mandate_judged", "polls_drift",
	"demand_met", "promise_made", "bill_withdrawn", "pledge_dropped",
	"favour_given", "favour_owed", "favour_repaid", "favour_broken", "favour_unpaid", "favour_called_in", "campaign_stop",
	"movement_met", "movement_refused", "movement_ignored"]


static func _bad(lines: Dictionary, keys: Array) -> Array:
	return keys.filter(func(k: String) -> bool:
		var line := String(lines.get(k, "")).replace("{what}", "x".repeat(int(LONGEST.get(k, 40))))
		return line.is_empty() or line.length() > BUDGET or (String(lines.get(k, "")).contains("{what}") and not LONGEST.has(k)))


func _initialize() -> void:
	var t = TestSupportScript.new()
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"].get("causes", {})
	t.equal(_bad(catalog.get("causes", {}), KINDS), [], "every cause kind has a line within budget")
	t.equal(_bad(catalog.get("rows", {}), ROWS), [], "and every fixed row")
	t.equal(_bad(catalog.get("labels", {}), IDS), [], "and every write site, its {what} at the longest")
	t.equal(_bad({"gave": "You gave them the Ministry of Finance", "law_effect": "You passed {what}"}, ["gave", "kept", "law_effect"]),
		["gave", "kept", "law_effect"], "a long, missing or unmeasured line is caught")
	quit(t.finish())
