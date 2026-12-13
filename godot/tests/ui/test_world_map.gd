extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var map := WorldMap.new()
	map.size = Vector2(1280, 560)
	root.add_child(map)
	map.size = Vector2(1280, 560)
	await process_frame
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA))
	var image := Vector2((load(WorldMap.CELLS) as Texture2D).get_size() * WorldMap.CELL_PX)
	var fit := minf(1280.0 / image.x, 560.0 / image.y)
	var origin := ((map.size - image * fit) / 2.0).floor()
	var to_local := func(p: Array) -> Vector2: return origin + (Vector2(float(p[0]), float(p[1])) + Vector2(0.5, 0.5)) * fit
	t.equal(map.country_at(to_local.call(data["ardenia"]["label"])), "ardenia", "Ardenia's painted name is Ardenia")
	var aster: Vector2 = WorldMap.SEAS[0][1]
	t.equal(map.country_at(to_local.call([aster.x, aster.y])), "", "the Aster Sea, where its name is drawn, is no one's")
	t.equal(map.country_at(to_local.call(data["marisca"]["label"])), "marisca", "and Marisca across it is Marisca")
	t.equal(map.country_at(Vector2(-5, -5)), "", "outside the painting is no one's")

	var picked: Array[String] = []
	map.country_selected.connect(func(id: String) -> void: picked.append(id))
	var regions: Array[String] = []
	map.region_clicked.connect(func(id: String) -> void: regions.append(id))
	map.select_country("krasova")
	t.equal(picked, ["krasova"] as Array[String], "selecting Krasova announces it")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = to_local.call(data["vetrenka"]["seed"])
	map._gui_input(click)
	click.pressed = false
	map._gui_input(click)
	t.equal(regions, ["vetrenka"] as Array[String], "clicking Vetrenka opens the Ardenian region")
	t.equal(picked.size(), 1, "Vetrenka is not a foreign country")
	click.position = to_local.call(data["columbria"]["label"])
	click.pressed = true
	map._gui_input(click)
	click.pressed = false
	map._gui_input(click)
	t.equal(picked[-1], "columbria", "clicking Columbria's land selects it")

	t.truth(WorldMap.VIEWS is Array[String], "VIEWS is a list of view ids")
	for v in WorldMap.VIEWS:
		map.set_view(v)
		t.equal(map.view, v, "the %s view applies" % v)
		t.truth(WorldMap.title(v) != "", "the %s view has a title" % v)
	t.equal(WorldMap.title("relations"), "Relations", "titles read like MapModes'")
	t.equal(WorldMap.VIEWS[1], "physical", "Terrain is directly beside Political in the world selector")

	var before := map.get_combined_minimum_size()
	t.equal(before, Vector2(480, 260), "the world map asks for the same slot as the Ardenia map")
	map.apply_snapshot({"diplomacy": [{"id": "krasova", "name": "Krasova", "score": -0.8, "sanctioned": true, "treaties": []}],
		"escalation": {"rung": "clash", "clash": true, "incident": {"actor": "krasova"}}}, "krasova")
	t.equal(map.get_combined_minimum_size(), before, "news never resizes the map")
	map.apply_snapshot({"diplomacy": [], "escalation": {}}, "")
	t.equal(map.get_combined_minimum_size(), before, "an empty world never resizes the map")
	t.equal(map.size_flags_horizontal, Control.SIZE_EXPAND_FILL, "the map fills its slot across")
	t.equal(map.size_flags_vertical, Control.SIZE_EXPAND_FILL, "the map fills its slot down")
	t.truth(is_equal_approx(WorldMap.wash("sanctions", {"sanctioned": true}, {}, "x").a, MapModes.WORLD_ALPHA), "a sanctioned country is washed")
	t.equal(WorldMap.wash("political", {"sanctioned": true}, {}, "x").a, 0.0, "the political view adds no wash")
	quit(t.finish())
