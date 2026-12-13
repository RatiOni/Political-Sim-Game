extends SceneTree

## The brief once printed "TREATIES: ," and clipped the plan.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var brief := CountryBrief.new()
	brief.size = Vector2(320, 400)
	brief.visible = true
	root.add_child(brief)
	var facts: Label = brief.find_child("CountryFacts", true, false)
	var row := {"id": "krasova", "name": "Krasova", "treaties": [
		{"id": "a", "name": "Trade agreement", "type": "trade"},
		{"id": "b", "name": "Defence pact", "type": "defense"}],
		"plan": "improving relations with a very distant neighbouring republic of the east"}
	brief.show_country(row, {})
	t.truth(facts.text.contains("Treaties: Trade agreement, Defence pact"), "treaties are named (%s)" % facts.text)
	t.truth(facts.text.contains("Relations: 0 (scale -100 to 100)") and facts.text.contains("Trade: 0 M a year"), "figures say their scale and unit (%s)" % facts.text)
	t.truth(not facts.text.contains("Trust:"), "no trust line without a figure")
	await process_frame
	await process_frame
	t.truth(facts.get_line_count() > facts.text.split("\n").size(), "the long plan wraps instead of clipping")
	t.truth(facts.get_minimum_size().y <= facts.get_line_height() + 1.0, "and cannot grow the column")
	row["treaties"] = []
	row["trust"] = 0.3
	brief.show_country(row, {})
	t.truth(facts.text.contains("Treaties: none"), "a country without treaties says none")
	t.truth(facts.text.contains("Trust: 30 (scale 0 to 100)"), "and trust shows when the row has it")
	quit(t.finish())
