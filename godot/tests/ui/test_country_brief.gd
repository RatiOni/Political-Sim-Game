extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_country_brief")
	var app: Node = await h.fresh()
	var row: Dictionary = (app.snapshot["diplomacy"] as Array).filter(func(r): return String(r["id"]) == "krasova")[0]
	var brief := CountryBrief.new()
	app.add_child(brief)
	brief.visible = true
	brief.show_country(row, {"incident": {"actor": "krasova"}, "rung": "crisis"})
	await h.frames(1)
	t.equal(String((brief.find_child("CountryName", true, false) as Label).text), String(row["name"]), "the brief names the country")
	t.truth(String((brief.find_child("CountryStatus", true, false) as Label).text).contains(String(row["status"])), "with its standing")
	var facts := String((brief.find_child("CountryFacts", true, false) as Label).text)
	t.truth(facts.contains("Treaties") and facts.contains("Tension: Crisis"), "its treaties and an open incident's tension")
	t.truth(not facts.contains("_"), "in words, not ids")
	var asked := []
	brief.open_in_diplomacy.connect(func(id: String) -> void: asked.append(id))
	(brief.find_child("OpenInDiplomacy", true, false) as Button).pressed.emit()
	t.equal(asked, ["krasova"], "and offers the Diplomacy desk for it")
	brief.queue_free()
	h.finish()
	quit(t.finish())
