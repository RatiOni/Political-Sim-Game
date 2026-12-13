extends SceneTree

## Dossier portraits: one deterministic pixel bust per person id.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _colours(img: Image) -> int:
	var seen := {}
	for y in img.get_height():
		for x in img.get_width():
			seen[img.get_pixel(x, y).to_html()] = true
	return seen.size()


func _run() -> void:
	var t = TestSupportScript.new()
	var blue := UiPalette.PARTY[1]
	var red := UiPalette.PARTY[2]

	var a := PortraitGen.generate("min_interior", blue)
	t.equal(a.get_size(), Vector2i(20, 20), "a bust is 20x20")
	t.equal(PortraitGen.generate("min_interior", blue).get_data(), a.get_data(), "the same id is the same face")
	t.truth(PortraitGen.generate("min_finance", blue).get_data() != a.get_data(), "another id is another face")

	var hair := {}
	var glasses := 0
	var poor := []
	for i in 40:
		var id := "minister_%d" % i
		var f := PortraitGen.features(id)
		hair[f["hair_colour"]] = true
		if f["glasses"]:
			glasses += 1
		if _colours(PortraitGen.generate(id, blue)) < 8:
			poor.append(id)
	t.truth(hair.size() >= 6, "40 people show at least 6 hair colours (got %d)" % hair.size())
	t.truth(glasses >= 4 and glasses <= 16, "glasses on 10-40%% of 40 people (got %d)" % glasses)
	t.equal(poor, [], "every bust has at least 8 colours")

	var on_red := PortraitGen.generate("min_interior", red)
	t.truth(on_red.get_pixel(0, 0) != a.get_pixel(0, 0), "the background follows the party colour")

	var p := DossierPortrait.new()
	p.set_person("min_interior", blue, "Interior")  # before the tree, as the desk does
	p.custom_minimum_size = Vector2(96, 96)
	root.add_child(p)
	await process_frame
	await process_frame
	t.equal(p.size, Vector2(96, 96), "the portrait keeps its 96x96")
	t.equal(p.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the portrait never takes input")
	t.equal(p.picture().get_data(), a.get_data(), "the control shows the generated bust")
	t.truth(not p.stamp_visible(), "no room for the stamp at 96x96")
	t.equal(p.tooltip_text, "Interior", "the stamp moves to the tooltip")

	p.size = Vector2(96, 112)
	t.truth(p.stamp_visible(), "the stamp is drawn with 16 px to spare")
	t.equal(p.tooltip_text, "", "a drawn stamp is not repeated in the tooltip")
	var baran := PortraitGen.features("baran")
	t.equal(baran["clothing"], "suit_tie", "Baran wears the suit and tie his spec gives him")
	t.equal(baran["hair_colour"], 4, "and has grey hair")
	quit(t.finish())
