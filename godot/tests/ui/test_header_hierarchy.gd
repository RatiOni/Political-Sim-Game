extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _keys(app: Node) -> Array:
	var out: Array = []
	for slot in app.find_child("BigFigures", true, false).get_children():
		out.append(String(slot.name))
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_header_hierarchy")
	var app: Node = await h.fresh()
	await h.frames(2)
	t.equal(_keys(app), ["Figure_approval", "Figure_stability"], "in government the header leads with approval and stability")
	var value: Label = app.find_child("BigFigures", true, false).get_child(0).get_node("Value")
	t.equal(value.theme_type_variation, &"BigFigure", "set as big serif figures")
	var flag: FlagView = app.find_child("HeaderFlag", true, false)
	t.truth(flag != null and flag.country_id == "ardenia" and flag.is_visible_in_tree(), "Ardenia's flag sits beside its name")
	t.truth(app.find_child("CountryGlyph", true, false) == null, "and no map silhouette")
	t.equal(flag.size, Vector2(36, 27), "the flag keeps its fixed size")
	var window_before: Vector2i = root.size
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(3)
	var office: Label = app.find_child("OfficeLabel", true, false)
	var font := office.get_theme_font("font")
	var need := font.get_string_size(office.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, office.get_theme_font_size("font_size")).x
	t.truth(need <= office.size.x, "the leader's name fits at full width (%.0f of %.0f)" % [need, office.size.x])
	t.truth(not app._vital_rows.has("capital"), "political capital shows once, in the header, not again in the left column")
	var dusk: Button = app.find_child("ArdeniaMap", true, false).dusk_button
	t.truth(dusk.icon != null and not dusk.has_meta("cell_skin"), "the map's day/night toggle keeps its pixel moon, not a bracketed glyph")
	root.size = window_before
	app._resize_layout()
	await h.frames(3)

	# A crisis takes a slot, and gives it back.
	var clash: Dictionary = app.snapshot.duplicate(true)
	clash["escalation"]["clash"] = true
	app.apply_snapshot(clash)
	await h.frames(1)
	t.truth(_keys(app).has("Figure_crisis"), "an armed clash takes a slot")
	var calm: Dictionary = app.snapshot.duplicate(true)
	calm["escalation"]["clash"] = false
	app.apply_snapshot(calm)
	await h.frames(1)
	t.truth(not _keys(app).has("Figure_crisis"), "and gives it back when it ends")

	# The header holds still through a month of snapshots and fits 1280.
	var header: Control = app.find_child("Header", true, false)
	var game: Node = root.get_node("NativeGame")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	var size := header.size
	for _d in 31:
		app.apply_snapshot(game.advance_day()["snapshot"])
		await process_frame
	t.truth(header.size.is_equal_approx(size), "the header does not change size over a month (%s vs %s)" % [header.size, size])
	t.truth(app.get_combined_minimum_size().x <= 1280.0, "and fits 1280 (%.0f)" % app.get_combined_minimum_size().x)
	var nav: Control = app.find_child("BudgetButton", true, false)
	t.truth(nav.is_visible_in_tree() and nav.get_global_rect().position.y > header.get_global_rect().end.y - 1.0, "at 1280 the destinations sit in their own row under the header")
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(3)
	t.truth(nav.get_parent() == header, "and return to the header when there is room")

	# Opposition leads with polling and credibility.
	var opp_app: Node = await h.fresh("opposition")
	await h.frames(2)
	t.equal(_keys(opp_app), ["Figure_polling", "Figure_credibility"], "in opposition the header leads with polling and credibility")
	h.finish()
	quit(t.finish())
