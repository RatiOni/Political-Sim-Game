extends SceneTree

## A town changes face with how it is governed (places improve
## through projects and development, and get worse when neglected). Three things
## carry it, checked here for all twelve towns:
##   upkeep      development read as wear (holes in the road, dead lamps) or
##               polish (a crossing, every lamp lit)
##   programmes  each finished one takes an empty plot for its building, the
##               same building the map puts by the town; the running one shows
##               as a building site that rises as its months pass
##   unrest      the map's own steps: smoke from 0.5, a crowd from 0.6, the
##               road shut from 0.7

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const PUDDLE := Color(0.56, 0.68, 0.76)
const ROAD_LINE := Color(0.95, 0.93, 0.84)


func _initialize() -> void:
	_run.call_deferred()


func _scene(id: String, extra: Dictionary = {}, width: int = 770) -> RegionScene:
	var s := RegionScene.new()
	s.month = 6
	var region := {"id": id, "development": 0.55, "state_reach": 0.6, "pressure": 0.2, "unemployment": 0.12, "population_share": 0.08}
	region.merge(extra, true)
	s.setup(region, width, 232)
	RegionBake.bake(s)
	return s


func _near(c: Color, want: Color) -> bool:
	return absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b) < 0.02


## Pixels of `want` in the rectangle.
func _count(img: Image, x0: int, y0: int, x1: int, y1: int, want: Color) -> int:
	var n := 0
	for y in range(maxi(0, y0), mini(img.get_height(), y1)):
		for x in range(maxi(0, x0), mini(img.get_width(), x1)):
			if _near(img.get_pixel(x, y), want):
				n += 1
	return n


func _road(s: RegionScene, want: Color) -> int:
	return _count(s.day, 0, s.road_top, s.cols, s.front, want)


func _plots(s: RegionScene) -> Array:
	return s.buildings.filter(func(b: Dictionary) -> bool: return int(b["kind"]) == RegionScene.Build.LOT)


## Everything on the street but the plots: [x, width].
func _places(s: RegionScene) -> Array:
	return s.buildings.filter(func(b: Dictionary) -> bool: return int(b["kind"]) != RegionScene.Build.LOT).map(func(b: Dictionary) -> Array: return [b["x"], b["w"]])


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal([RegionScene.PROTEST, RegionScene.BARRICADE], [ArdeniaMap.PROTEST_PRESSURE, GrowthLayers.BARRICADE_TROUBLE], "the street takes the map's steps of unrest")
	t.equal([RegionLegacy.plots(240), RegionLegacy.plots(480), RegionLegacy.plots(770)], [0, 2, 3], "a narrow frame keeps no plots, the dossier three")
	for id: String in RegionScene.LAND_OF:
		_town(t, id)
	quit(t.finish())


func _town(t: Variant, id: String) -> void:
	var s := _scene(id)

	# --- upkeep, both ways
	var left := _scene(id, {"development": 0.12})
	var kept := _scene(id, {"development": 0.86})
	t.truth(left.wear > 0.9 and left.polish == 0.0 and kept.wear == 0.0 and kept.polish > 0.9, "%s: neglect reads as wear, care as polish" % id)
	t.truth(not left.dark_lamps.is_empty() and kept.dark_lamps.is_empty(), "%s: lamps die where it is left (%d of %d) and all burn where it is kept" % [id, left.dark_lamps.size(), left.lamps.size()])
	t.truth(_road(left, PUDDLE) > 12 and _road(kept, PUDDLE) == 0, "%s: water stands in the holes of a neglected road (%d), none in a kept one" % [id, _road(left, PUDDLE)])
	t.truth(_road(kept, ROAD_LINE) > _road(left, ROAD_LINE) + 60, "%s: a kept road has its lines and a crossing" % id)

	# --- programmes: empty plots, then what was built on them
	var plots := _plots(s)
	t.truth(plots.size() >= 1 and plots.size() <= RegionLegacy.plots(s.cols), "%s: the street has plots nobody has built on (%d)" % [id, plots.size()])
	t.truth(plots.all(func(b: Dictionary) -> bool: return String(b["use"]) == ""), "%s: empty until a programme is finished" % id)
	var done := [{"program_id": "clinic_network"}, {"program_id": "clinic_network"}, {"program_id": "school_building"}]
	var built := _scene(id, {"programmes_done": done, "active_program": {"program_id": "housing_programme", "months_active": 16, "duration": 18}})
	t.equal(built.legacies, ["clinic", "school"] as Array[String], "%s: a programme run twice leaves one building" % id)
	var filled := _plots(built)
	filled.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["slot"]) < int(b["slot"]))
	var uses := filled.map(func(b: Dictionary) -> String: return String(b["use"]))
	t.equal(uses, ["clinic", "school", "site"], "%s: the plots fill in the order the programmes finished, the running one last" % id)
	var stand := _places(s)
	var after := _places(built)
	t.truth(after.all(func(place: Array) -> bool: return stand.has(place)), "%s: no house moves to make room" % id)
	t.equal(stand.size() - after.size(), 3 - plots.size(), "%s: and one comes down only where there is no empty plot left" % id)
	var first: Dictionary = filled[0]
	var x0 := int(first["x"])
	var cross := func(scene: RegionScene) -> int: return _count(scene.day, x0 + 10, scene.ground - 22, x0 + 20, scene.ground - 13, RegionLegacy.RED)
	# 22 pixels of cross; a wire or a lamp post may stand in front of a few.
	t.truth(cross.call(built) >= 12 and cross.call(s) == 0, "%s: the clinic has its cross where the plot stood empty (%d)" % [id, cross.call(built)])
	if uses.has("site"):
		var early := _scene(id, {"programmes_done": done, "active_program": {"program_id": "housing_programme", "months_active": 1, "duration": 18}})
		var site: Dictionary = filled[uses.find("site")]
		var top := built.ground - 46
		var differs := 0
		for y in range(top, top + 20):
			for x in range(int(site["x"]), int(site["x"]) + RegionLegacy.W):
				if built.day.get_pixel(x, y) != early.day.get_pixel(x, y):
					differs += 1
		t.truth(early.site_progress < 0.1 and built.site_progress > 0.8 and differs > 60, "%s: the building site rises as the months pass (%d)" % [id, differs])
	var remade := _scene(id, {"development": 0.12, "programmes_done": [{"program_id": "public_works"}, {"program_id": "electrification"}]})
	t.truth(remade.road_wear == 0.0 and _road(remade, PUDDLE) == 0, "%s: public works leave the road remade, however poor the town" % id)
	t.truth(remade.dark_lamps.is_empty(), "%s: and electrification leaves every lamp lit" % id)

	# --- unrest, in the map's steps
	var uneasy := _scene(id, {"pressure": 0.55})
	var angry := _scene(id, {"pressure": 0.65})
	var shut := _scene(id, {"pressure": 0.75})
	var crowd := func(scene: RegionScene) -> bool: return scene.people.any(func(p: Dictionary) -> bool: return bool(p.get("protest", false)))
	var bar := RegionBake.ALARM.darkened(0.15)
	t.truth(s.plumes.is_empty() and not uneasy.plumes.is_empty() and not crowd.call(uneasy), "%s: at 0.55 there is smoke over the roofs and no crowd yet" % id)
	t.truth(crowd.call(angry) and _road(angry, bar) == 0, "%s: at 0.65 a crowd is out and the road is open" % id)
	t.truth(crowd.call(shut) and _road(shut, bar) > 0, "%s: at 0.75 the road is shut" % id)
