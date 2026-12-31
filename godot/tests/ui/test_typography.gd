extends SceneTree

## UI review (2026-11-13, item l): serif for headlines, names and big
## figures; mono for numbers and controls. Capitals are for headings only (UI
## review fixes, 31 Dec): Title and Section labels, in the dashboard and in an
## overlay alike; every other label and every button keeps its case.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_typography")
	var app: Node = await h.fresh("government")
	await h.frames(2)
	# The rule, both ways, as labels enter the tree.
	var plain := Label.new()
	plain.text = "Regional pressure"
	var heading := Label.new()
	heading.theme_type_variation = &"Section"
	heading.text = "Regional pressure"
	var sentence := Label.new()
	sentence.theme_type_variation = &"Section"
	sentence.text = "Unrest pulled it down."
	sentence.set_meta("keep_case", true)
	app.add_child(plain)
	app.add_child(sentence)
	app.add_child(heading)
	await h.frames(2)
	t.truth(heading.uppercase, "a heading is set in capitals")
	t.truth(not plain.uppercase, "a plain one-line label keeps its case")
	t.truth(not sentence.uppercase, "and so does a heading marked keep_case")
	var budget := app.find_child("BudgetButton", true, false) as Button
	t.equal(ButtonSkin.inner_text(budget), "Budget", "a button keeps its case too")
	var overlay := Overlay.new()
	var in_overlay := Label.new()
	in_overlay.text = "Asks: a law."
	in_overlay.set_meta("keep_case", true)
	var label_in_overlay := Label.new()
	label_in_overlay.text = "Section"
	label_in_overlay.theme_type_variation = &"Section"
	overlay.body.add_child(in_overlay)
	overlay.body.add_child(label_in_overlay)
	app.add_child(overlay)
	await h.frames(3)
	t.truth(not in_overlay.uppercase and label_in_overlay.uppercase, "and the same inside an overlay")
	overlay.close()
	await h.frames(6)

	# Serif for names and headlines.
	t.equal((app.find_child("RegionBrief", true, false).find_child("RegionName", true, false) as Label).theme_type_variation, &"Headline", "a region's name is in the serif")
	t.equal((app.find_child("LegislationPanel", true, false).find_child("BillTitle", true, false) as Label).theme_type_variation, &"Headline", "a bill's title is in the serif")
	t.equal(app.get_theme_font("font", &"Headline").get_font_name(), "Source Serif 4", "the serif is Source Serif 4")
	t.truth(app.get_theme_font("font", &"Label").get_font_name().contains("Plex Mono"), "and labels and numbers are IBM Plex Mono (%s)" % app.get_theme_font("font", &"Label").get_font_name())

	# Sentences stay sentences: the bill desk's lines and a situation's trade-offs.
	app._open_legislation()
	await h.frames(4)
	for i in 3:
		t.truth(not (app.find_child("GetsLine%d" % i, true, false) as Label).uppercase, "bill line %d keeps its case" % i)
	app._close_legislation()
	await h.frames(2)
	var notes: Array[String] = []
	var game: Node = root.get_node("NativeGame")
	EventsSim._arrive(game._state, EventsSim.event_by_id("vetrenka_friction"), "", notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	app._selected_event_id = "vetrenka_friction"
	app._situation_open = true
	app._refresh_situation()
	app._resize_layout()
	await h.frames(4)
	# Item 2: both are coloured lines (EffectText), which capitals never touch; the words keep their case.
	var lapse: EffectText = app.find_child("SituationDefault", true, false)
	t.truth(lapse.shown() == "" or lapse.shown() != lapse.shown().to_upper(), "what doing nothing means keeps its case (%s)" % lapse.shown())
	for line in app.find_children("OptionTradeOff", "", true, false):
		t.truth((line as EffectText).shown() != (line as EffectText).shown().to_upper(), "a trade-off keeps its case (%s)" % (line as EffectText).shown())
	h.finish()
	quit(t.finish())
