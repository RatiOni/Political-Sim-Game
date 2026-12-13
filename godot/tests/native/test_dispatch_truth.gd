extends SceneTree

## The wire says only what the simulation records: a power pressed, sanctioned,
## or worked against a government. No tariff, loan, payment or speech it never made.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const UNRECORDED := ["tariff", "loan", "credit", "pays", "funding", "money", "allies", "speech", "rally", "motion", "envoy", "ambassador", "visit", "accord", "historic", "state media"]
const KEYS := ["power_improve", "power_pressure", "power_sanction", "power_destabilise", "government_foreign_improve",
	"government_foreign_cool", "world_condemn", "world_pressure_player", "world_condemn_player", "world_deepen", "world_trade_pact"]


func _initialize() -> void:
	var t = TestSupportScript.new()
	var leads: Dictionary = Press.leads()
	for key in KEYS:
		var lines: Array = (Voice.templates().get(key, []) as Array) + (leads.get(key, []) as Array) + (Press.headlines().get(key, []) as Array)
		t.truth(not lines.is_empty(), "%s is written" % key)
		for line in lines:
			var bad := UNRECORDED.filter(func(w: String) -> bool: return String(line).to_lower().contains(w))
			t.equal(bad, [], "%s claims only what happened (%s)" % [key, line])
	quit(t.finish())
