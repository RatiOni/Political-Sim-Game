extends SceneTree

## The world map matches the Ardenia map: open sea fills the panel instead of black bars, names are
## readable and never overprint, Ardenia keeps a gold rim, and the political
## colours lie light enough over the land for the relief to show.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	var t := T.new()

	# The sea round the painting: same cells inside, deep sea outside, which
	# is what the painting's own edges are.
	var cells := Image.create_empty(4, 3, false, Image.FORMAT_RGBA8)
	cells.fill(Color8(1, 7, 0, 255))
	cells.set_pixel(0, 1, Color8(6, 9, 0, 255))
	var padded := WorldMap.sea_padded(cells)
	var pad := WorldMap.SEA_PAD
	t.equal(padded.get_size(), cells.get_size() + Vector2i.ONE * pad * 2, "the sea adds the same margin on every side")
	t.equal(padded.get_pixel(pad, pad + 1), cells.get_pixel(0, 1), "the painting itself is unchanged")
	t.equal(padded.get_pixel(0, pad + 1).r8, 0, "outside it lies deep sea, not a streak of the edge's land")
	var real := (load(WorldMap.CELLS) as Texture2D).get_image()
	var deep := true
	for x in real.get_width():
		deep = deep and real.get_pixel(x, 0).r8 == 0 and real.get_pixel(x, real.get_height() - 1).r8 == 0
	for y in real.get_height():
		deep = deep and real.get_pixel(0, y).r8 == 0 and real.get_pixel(real.get_width() - 1, y).r8 == 0
	t.truth(deep, "the painting's own edges are deep sea, so the margin meets them without a seam")

	for panel in [Vector2(1260, 650), Vector2(684, 382), Vector2(900, 700)]:
		var world := WorldMap.new()
		world.size = panel
		root.add_child(world)
		await _frames(3)
		var terrain := Rect2(world._terrain.position, world._terrain.size)
		t.truth(terrain.encloses(Rect2(Vector2.ZERO, panel)), "at %s the sea fills the whole panel, no bars" % panel)
		var painting := Rect2(world._origin, Vector2(world._image_size) * world._scale)
		t.truth(painting.size.x <= panel.x + 0.5 and painting.size.y <= panel.y + 0.5, "and the whole world still fits at %s" % panel)
		# Names: Ardenia always, none touching another, all readable.
		world._labels.queue_redraw()
		await _frames(2)
		t.truth(world.named.has("ardenia"), "Ardenia is always named at %s" % panel)
		var boxes: Array = world.named.values()
		var apart := true
		for i in boxes.size():
			for j in range(i + 1, boxes.size()):
				apart = apart and not (boxes[i] as Rect2).intersects(boxes[j])
		t.truth(apart, "no two names overprint at %s (%d named)" % [panel, boxes.size()])
		if panel == Vector2(1260, 650):
			# At the dashboard's size every country is named, and the two that
			# had no name until the map was zoomed in,
			# Vetrenka and Solheim, keep theirs, and their neighbours theirs.
			var unnamed := world._ids.filter(func(id: String) -> bool: return not world.named.has(id))
			t.equal(unnamed, [] as Array[String], "every country is named at the fit view")
			for _step in 8:
				for id in ["borynia", "veldoria", "vetrenka", "ardenia", "solheim", "valcourt"]:
					t.truth(world.named.has(id), "%s is named at zoom %.2f" % [id, world._zoom])
				world.zoom_at(panel / 2.0, 1.25)
				await _frames(2)
		world.queue_free()
		await _frames(1)

	var world := WorldMap.new()
	world.size = Vector2(1260, 650)
	root.add_child(world)
	await _frames(3)
	t.equal(world.name_order()[0], "ardenia", "Ardenia is named first")
	var order := world.name_order()
	t.truth(int(world._areas[order[1]]) >= int(world._areas[order[-1]]), "then the countries from the largest down")
	t.equal(world._material.get_shader_parameter("home_nation"), world._ids.find("ardenia") + 1, "the shader rims Ardenia in gold")
	t.truth(int(world._material.get_shader_parameter("home_nation")) > 0, "and Ardenia is a country it knows")
	world.set_view("political")
	var political: float = world._material.get_shader_parameter("world_tint")
	world.set_view("relations")
	var relations: float = world._material.get_shader_parameter("world_tint")
	# The world's political colours were once too faint. They
	# stay at least as strong as they were (0.72); relief shows through shading.
	t.truth(political >= 0.72, "the political colours are at least as strong as before (%.2f)" % political)
	t.truth(relations > 0.0 and relations != political, "a data view keeps its own strength (%.2f)" % relations)
	# Clicking still finds the country under the cursor once the sea is added.
	var label: Array = world._entries["ardenia"]["label"]
	var at := world._origin + Vector2(float(label[0]), float(label[1])) * world._scale
	t.equal(world.country_at(at), "ardenia", "a click on Ardenia's name finds Ardenia")
	t.equal(world.country_at(Vector2(2, 2)), "", "a click on the open sea finds no country")
	world.queue_free()
	quit(t.finish())
