extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const PC := {"value": 42.0, "gain": 3.1, "breakdown": {"base": 0.0, "terms": {"Base": 4.0, "Commitments": -0.9}},
	"unsettled_laws": [{"name": "Minimum Wage Increase Act", "settles_turn": 13}]}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(CostLabel.text({"currency": "pc", "cost": 12.0}), "12 PC", "a capital price")
	t.equal(CostLabel.text({"currency": "ds", "cost": 8.0}), "8 PC", "an unknown currency reads as capital")
	t.equal(CostLabel.text({"currency": "ministry", "portfolio": "Interior", "added_load": 0.12}), "Interior workload +12%", "a ministry's load")
	t.equal(CostLabel.text({"currency": "ministry", "portfolio": "Foreign Affairs", "added_load": 0.0}), "", "a free meeting shows no price")
	t.equal(CostLabel.text({"currency": "ministry", "portfolio": "Foreign Affairs", "added_load": 0.1, "load_after": 0.5}), "Foreign Affairs to 50% of capacity", "with the capacity it leaves, the price is in the gauge's unit")
	t.equal(CostLabel.text({"pc_cost": 5.0}), "5 PC", "a row from before the currencies reads as capital")
	t.equal(CostLabel.text({"currency": "pc", "cost": 0.0}), "", "a free action shows no price")

	var h = AppHarness.new(self, "test_currencies")
	var app: Node = await h.fresh()
	var header: Node = app.find_child("Header", true, false)
	var pc: CurrencyReadout = app.find_child("PoliticalCapitalReadout", true, false)
	t.truth(pc != null and pc.get_parent().get_parent() == header, "the header carries the capital pool")
	t.equal(app.find_child("DiplomaticStandingReadout", true, false), null, "and no standing pool")
	t.truth(app.find_child("SoundControl", true, false) == null or not (app.find_child("SoundControl", true, false) as Control).is_visible_in_tree(), "sound has left the header")
	# The real snapshot: the readout shows the regeneration the month will add.
	var game: Node = root.get_node("NativeGame")
	var regen: Dictionary = PoliticalCapital.regeneration_preview(game._state)
	t.truth(not is_zero_approx(pc.gain), "a live campaign's capital gain is not stuck at zero")
	t.truth(is_equal_approx(pc.gain, float(regen["regen"])), "it is the month's regeneration (%.2f vs %.2f)" % [pc.gain, float(regen["regen"])])
	t.truth(pc.tooltip_text.contains("Mandate") or pc.tooltip_text.contains("Base"), "and says where it comes from")
	app.apply_snapshot(app.snapshot.merged({"political_capital": PC}, true))
	await h.frames(1)
	t.equal(pc.label_text(), "PC  42 ▲3.1", "capital reads its value and monthly gain")
	t.truth(pc.tooltip_text.contains("Commitments") and pc.tooltip_text.contains("Minimum Wage Increase Act"), "capital explains its gain and its unsettled laws")
	t.equal(CurrencyReadout.change_tone(3.1, 42.0, false), UiPalette.GOOD, "a rising pool is green")
	t.equal(CurrencyReadout.change_tone(-1.0, 42.0, false), UiPalette.WARN, "a falling one is the warning colour, not the accent")
	t.truth(UiPalette.WARN != UiPalette.GOLD, "which the accent no longer is")
	t.equal(CurrencyReadout.change_tone(0.5, 2.0, true), UiPalette.BAD, "and a gain at its floor in a nearly empty pool is red")
	for w in [1920, 1280]:
		root.size = Vector2i(w, 720 if w == 1280 else 1080)
		app._resize_layout()
		await h.frames(3)
		t.truth(pc.get_theme_font("font", "Label").get_string_size(CurrencyReadout.CAPTION, HORIZONTAL_ALIGNMENT_LEFT, -1, CurrencyReadout.CAPTION_PX).x <= pc.size.x, "%d: its name in full is not cut" % w)
		t.truth(header.get_combined_minimum_size().x <= w, "the header fits %d (%.0f)" % [w, header.get_combined_minimum_size().x])
	h.finish()
	quit(t.finish())
