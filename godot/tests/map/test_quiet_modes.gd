extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var map := ArdeniaMap.new()
	map.size = Vector2(1200, 700)
	root.add_child(map)
	await process_frame
	for mode in ["pressure", "parties", "jobs", "reach", "hardship", "physical", "political", "pressure"]:
		map.set_map_mode(mode)
		var data := not MapModes.plain(mode)
		if data:
			t.truth(map.ascii.self_modulate.v < 1.0, "%s: the ground recedes" % mode)
			t.truth(map.routes_rect.self_modulate.a < 1.0 and map.lines_rect.self_modulate.a < 1.0 and map.trains.self_modulate.a < 1.0, "%s: roads, rails and trains recede" % mode)
		else:
			t.equal(map.ascii.self_modulate, Color.WHITE, "%s: the ground is shown as it is" % mode)
			t.truth(map.routes_rect.self_modulate.a == 1.0 and map.lines_rect.self_modulate.a == 1.0, "%s: and so are the roads and rails" % mode)
	var fresh := ArdeniaMap.new()
	root.add_child(fresh)
	await process_frame
	t.equal(fresh.map_mode, MapModes.DEFAULT, "a new map opens on its default view")
	t.equal(MapModes.DEFAULT, MapModes.PHYSICAL, "which is the terrain itself")
	t.equal(fresh.ascii.self_modulate, Color.WHITE, "so the ground opens as it is, not quietened")
	t.truth(fresh.routes_rect.self_modulate.a == 1.0 and fresh.lines_rect.self_modulate.a == 1.0, "and so do the roads and rails")
	fresh.queue_free()

	var low: Color = MapModes.wash("pressure", {"pressure": 0.2}, [])
	var high: Color = MapModes.wash("pressure", {"pressure": 0.8}, [])
	t.truth(high.a >= 0.69, "the pressure fill is strong (%.2f)" % high.a)
	t.truth(high.get_luminance() < low.get_luminance() - 0.15, "and high pressure reads darker than low in grayscale")

	var tags := ArdeniaMap.status_tags({"a": {"pressure": 0.8}, "b": {"pressure": 0.4}})
	t.truth(tags["a"][0][0] == "UNREST" and bool(tags["a"][0][3]), "unrest is a filled badge")
	t.truth(tags["b"][0][0] == "RESTLESS" and tags["b"][0].size() == 3, "restlessness stays an outline")
	map.queue_free()
	quit(t.finish())
