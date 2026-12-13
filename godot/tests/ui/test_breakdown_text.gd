extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var text := BreakdownText.tooltip("How the public rates you.", 0.48,
		{"base": 0.5, "terms": {"The economy": 0.04, "Policy effects": 0.0, "Party loyalty": -0.09}})
	var lines := text.split("\n")
	t.truth(text.begins_with("How the public rates you."), "the explanation comes first")
	t.truth(text.contains("Heading for 45%"), "it says where the reading is heading: %s" % text)
	t.truth(text.contains("falling"), "and which way it is moving")
	t.truth(text.find("Party loyalty") < text.find("The economy"), "the heaviest term comes first")
	t.truth(not text.contains("Policy effects"), "a term worth nothing is left out")
	t.truth(text.contains("-9.0  Party loyalty") and text.contains("+4.0  The economy"), "each term in signed points")
	t.equal(BreakdownText.tooltip("Base.", 0.5, {}), "Base.", "no breakdown, no change")

	var h = AppHarness.new(self, "test_breakdown_text")
	var app: Node = await h.fresh()
	for key in ["approval", "stability"]:
		t.truth(String(app._vital_row(key).tooltip_text).contains("Heading for"), "the %s figure explains what holds it" % key)
	h.finish()
	quit(t.finish())
