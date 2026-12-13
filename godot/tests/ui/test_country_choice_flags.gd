extends SceneTree

## Every entry in the Diplomacy country list carries its flag, the blocs and
## the ISF included (the organisations once had none).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_country_choice_flags")
	var app: Node = await h.fresh("government")
	app._open_diplomacy()
	await h.frames(3)
	var choice: OptionButton = app.find_child("CountryChoice", true, false)
	var orgs := 0
	var missing: Array = []
	for i in choice.item_count:
		if choice.is_item_separator(i):
			continue
		var id := str(choice.get_item_metadata(i))
		if id in ["concert", "meridian", "union", "isf"]:
			orgs += 1
		if choice.get_item_icon(i) == null:
			missing.append(id)
	t.equal(orgs, 4, "the three blocs and the ISF are listed")
	t.equal(missing, [], "every entry has a flag or emblem")
	for id in ["concert", "meridian", "union", "isf"]:
		t.truth(FlagView.has_flag(id), "%s has an emblem drawn" % id)
	t.truth(FlagView.texture("nowhere") == null, "an unknown id has no emblem")
	quit(t.finish())
