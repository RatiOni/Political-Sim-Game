extends SceneTree

## The desk rooms as repainted: what can be checked without
## looking. The situation room's wall map is the country the map draws; the
## opposition hall hangs the player's own party colour and a banner that reads;
## a room's windows take the towns' day and night.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()

	# --- the situation room's map is Ardenia
	var outline := PackedVector2Array(RoomSituation.OUTLINE)
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	t.truth(box.position.length() < 0.01 and (box.end - Vector2.ONE).length() < 0.01, "the border fills the map's box")
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/ardenia_world.json"))
	t.equal(RoomSituation.CITIES.size(), (world["cities"] as Array).size(), "every town on the map is on the wall")
	t.truth(RoomSituation.CITIES.all(func(c: Vector2) -> bool: return Geometry2D.is_point_in_polygon(c, outline)), "and each lies inside the border")
	t.truth(not Geometry2D.is_point_in_polygon(Vector2(0.02, 0.9), outline), "the sea to the south-west is outside it")
	t.truth(RoomSituation.LINE.all(func(p: Vector2) -> bool: return p.x < 0.3), "the ceasefire line runs down the north-west, where Vetrenka is")
	t.truth(RoomSituation.SITES.all(func(p: Vector2) -> bool: return Geometry2D.is_point_in_polygon(p, outline)), "a situation's marker always falls on land")

	# --- the opposition hall
	t.equal([RoomOpposition._columns("N"), RoomOpposition._columns("W"), RoomOpposition._columns("A"), RoomOpposition._columns(" ")], [5, 5, 3, 2], "N and W have room for their diagonals")
	t.truth(RoomOpposition.GLYPHS["N"] != RoomOpposition.GLYPHS.get("H", []) and (RoomOpposition.GLYPHS["N"] as Array)[2] == "10101", "an N is not an H")
	for ch in RoomOpposition.SLOGAN:
		t.truth(RoomOpposition.GLYPHS.has(ch), "the banner can letter '%s'" % ch)
	var snapshot := {"player": {"party_id": "agrarian_union"}, "factions": [{"id": "liberal_democrats", "color": "#c9a227", "support": 0.3}, {"id": "agrarian_union", "color": "#4f8a3c", "support": 0.1}]}
	t.equal(RoomOpposition.data_from(snapshot)["color"], "#4f8a3c", "the hall is dressed in the player's party colour")
	t.equal(RoomOpposition.data_from({})["color"], "", "and in the default where no party is known")

	# --- windows take the day
	var view := DeskView.new()
	view.daylight = 1.0
	var noon := view.sky_tone(0.5)
	view.daylight = 0.0
	var midnight := view.sky_tone(0.5)
	t.truth(noon.get_luminance() > 0.5 and midnight.get_luminance() < 0.15, "a window is bright at noon (%.2f) and dark at midnight (%.2f)" % [noon.get_luminance(), midnight.get_luminance()])
	view.free()
	quit(t.finish())
