extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _overlays() -> Array:
	return get_nodes_in_group(Overlay.GROUP)


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_reform_journal")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 60.0
	app.apply_snapshot(game.snapshot())

	app._open_legislation()
	await h.frames(2)
	var button: Button = app.find_child("ReformsButton", true, false)
	t.truth(button != null and button.is_visible_in_tree(), "the legislation desk offers the reform journal")
	button.pressed.emit()
	await h.frames(2)
	t.truth(_overlays().size() == 1 and _overlays()[0] is ReformJournal, "it opens the journal")
	var journal: ReformJournal = _overlays()[0]
	var objectives: Array = game.snapshot()["reform"]["objectives"]
	t.equal(journal.find_child("ObjectiveRows", true, false).get_child_count(), objectives.size(), "every objective is listed, most urgent first")
	var body := String((journal.find_child("ObjectiveBody", true, false) as Label).text)
	t.truth(body.contains(String(objectives[0]["body"])), "the first objective reads")
	var why: Label = journal.find_child("Fact_why", true, false)
	var why_rows: Array = why.get_meta("effect_hover", ["", "", []])[2]
	t.truth(String(why_rows[0]["text"]).to_lower().contains(String(objectives[0]["leading"][0]["label"]).to_lower().replace("-", " ")), "with what drives it, and its number on hover (%s)" % why_rows[0]["text"])
	t.truth(why.text.begins_with("Why: ") and not why.text.contains(String(objectives[0]["leading"][0]["label"])), "in a plain sentence, not the engine's label (%s)" % why.text)
	var urgent := String((journal.find_child("Fact_urgency", true, false) as Label).text)
	t.truth(urgent.contains("%d out of 100" % roundi(float(objectives[0]["score"]) * 100.0)) and not urgent.contains(String(objectives[0]["urgency"])), "urgency reads as a number and a plain word (%s)" % urgent)
	t.truth(String((journal.find_child("ActiveLine", true, false) as Label).text).to_lower().contains("no reform"), "no objective is active yet")

	(journal.find_child("Objective_1", true, false) as Button).pressed.emit()
	await h.frames(1)
	var adopt: Button = journal.find_child("AdoptButton", true, false)
	t.truth(not adopt.disabled, "an objective can be adopted")
	t.truth(ButtonSkin.is_main(adopt) and adopt.ink() == UiPalette.WINDOW, "and adopting is the window's one solid block")
	t.truth(not (journal.find_children("*", "CellButton", true, false).any(func(b: CellButton) -> bool: return b != adopt and ButtonSkin.is_main(b))), "the only one")
	adopt.pressed.emit()
	await h.frames(3)
	var active: Variant = game.snapshot()["reform"]["active"]
	t.truth(active is Dictionary and String(active["objective_id"]) == String(objectives[1]["id"]), "adopting sets the government's purpose")
	journal = _overlays()[0]
	t.truth(String((journal.find_child("ActiveLine", true, false) as Label).text).contains(String(objectives[1]["name"])), "and the journal says so")
	(journal.find_child("Objective_1", true, false) as Button).pressed.emit()
	await h.frames(1)
	t.truth((journal.find_child("AdoptButton", true, false) as Button).disabled, "the active objective cannot be adopted twice")
	t.truth(not ButtonSkin.is_main(journal.find_child("AdoptButton", true, false)), "and is no block while there is nothing to press")
	journal.close()
	await h.frames(2)

	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.pressed = true
	app._unhandled_key_input(key)
	await h.frames(2)
	t.truth(_overlays().size() == 1 and _overlays()[0] is ReformJournal, "J opens it too")
	h.finish()
	quit(t.finish())
