extends SceneTree

## The pictures agree with themselves.
## Each check here is a fault that was once on
## screen: cars driving through each other, a caption naming barricades nobody
## had put up, a finished programme with no building, smoke rising from open
## ground, stars in front of a tower, a yellow bus gone dark at noon, a moon cut
## in half by the newspaper's edge, lines too thin to survive the pixel grid.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
## The dossier's picture at 1920x1080 and at 1280x720, in scene pixels.
const SIZES: Array[Vector2i] = [Vector2i(776, 190), Vector2i(976, 185)]
const KEPT := {"development": 0.86, "state_reach": 0.85, "pressure": 0.12, "unemployment": 0.06, "population_share": 0.08}
const BUS_LONG := 34.0
const TRAM_LONG := 61.0


func _initialize() -> void:
	_run.call_deferred()


func _scene(id: String, extra: Dictionary = {}, size: Vector2i = SIZES[0]) -> RegionScene:
	var s := RegionScene.new()
	s.month = 6
	s.day_index = 10
	var region := {"id": id, "development": 0.55, "state_reach": 0.6, "pressure": 0.2, "unemployment": 0.12, "population_share": 0.08}
	region.merge(extra, true)
	s.setup(region, size.x, size.y)
	return s


func _run() -> void:
	var t = TestSupportScript.new()
	for id: String in RegionScene.LAND_OF:
		_traffic(t, id)
		_buildings(t, id)
		_unrest(t, id)
		_sky(t, id)
	_caption(t)
	_vetrenka(t)
	_paint(t)
	_front_pages(t)
	_endings(t)
	_hall(t)
	await _rooms(t)
	await _shelf(t)
	quit(t.finish())


## [left, right] of everything in a lane at `at`.
func _lane(s: RegionScene, lane: int, at: float) -> Array:
	var spans: Array = []
	for c in s.cars:
		if int(c["lane"]) == lane:
			var x := RegionExtras.lane_x(s, lane, at, int(c["slot"]))
			spans.append([x, x + float(c["len"])])
	if lane == 0:
		for slot in s.bus_slots:
			var x := RegionExtras.lane_x(s, 0, at, slot)
			spans.append([x, x + BUS_LONG])
	elif s.trams_run():
		var x := RegionExtras.lane_x(s, 1, at, 0)
		spans.append([x, x + TRAM_LONG])
	return spans


func _collisions(s: RegionScene) -> int:
	var hits := 0
	for step in 160:
		for lane in 2:
			var spans := _lane(s, lane, step * 1.7)
			spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			for i in range(1, spans.size()):
				if float(spans[i][0]) < float(spans[i - 1][1]):
					hits += 1
	return hits


func _traffic(t: Variant, id: String) -> void:
	for width in [320, 776, 976]:
		var s := _scene(id, KEPT, Vector2i(width, 190))
		t.truth(not s.cars.is_empty() or not s.bus_slots.is_empty(), "%s at %d: a kept town has traffic" % [id, width])
		t.equal(_collisions(s), 0, "%s at %d: nothing in a lane drives through anything else" % [id, width])
	var shut := _scene(id, {"pressure": 0.8})
	t.truth(shut.cars.is_empty() and shut.bus_slots.is_empty() and not shut.trams_run(), "%s: and nothing drives through a barricade" % id)


func _buildings(t: Variant, id: String) -> void:
	var done := [{"program_id": "clinic_network"}, {"program_id": "school_building"}, {"program_id": "housing_programme"}]
	for size in SIZES:
		var s := _scene(id, KEPT.merged({"programmes_done": done}), size)
		var uses: Array = []
		for b in s.buildings:
			if int(b["kind"]) == RegionScene.Build.LOT:
				uses.append(String(b["use"]))
		uses = uses.filter(func(use: String) -> bool: return use != "")
		uses.sort()
		t.equal(uses, ["clinic", "housing", "school"], "%s at %d: three finished programmes stand as three buildings" % [id, size.x])


func _unrest(t: Variant, id: String) -> void:
	var s := _scene(id, {"pressure": 0.75})
	var homeless := 0
	for p in s.plumes:
		var under := s.buildings.filter(func(b: Dictionary) -> bool: return p.x >= int(b["x"]) and p.x <= int(b["x"]) + int(b["w"]))
		if under.is_empty() or int(under[0]["kind"]) == RegionScene.Build.LOT:
			homeless += 1
	t.truth(not s.plumes.is_empty() and homeless == 0, "%s: smoke rises from houses (%d of %d do not)" % [id, homeless, s.plumes.size()])


func _sky(t: Variant, id: String) -> void:
	var s := _scene(id, KEPT)
	var before := s.stars.size()
	RegionBake.bake(s)
	var hidden := 0
	for star in s.stars:
		if s.day.get_pixel(int(star.x), int(star.y)).a > 0.0:
			hidden += 1
	t.truth(before > 0 and not s.stars.is_empty() and hidden == 0, "%s: stars only where the sky is open" % id)


func _caption(t: Variant) -> void:
	var bar := RegionBake.ALARM.darkened(0.15)
	for pressure: float in [0.2, 0.45, 0.55, 0.65, 0.75, 0.95]:
		var s := _scene("zavost", {"pressure": pressure})
		RegionBake.bake(s)
		var bars := 0
		for y in range(s.road_top, s.front):
			for x in s.cols:
				var c := s.day.get_pixel(x, y)
				if absf(c.r - bar.r) + absf(c.g - bar.g) + absf(c.b - bar.b) < 0.02:
					bars += 1
		var says := RegionCity.caption(s.region)
		var crowd := s.people.any(func(p: Dictionary) -> bool: return bool(p.get("protest", false)))
		t.equal(says.contains("arricades"), bars > 0, "at %.2f the caption names barricades only if they stand (%s)" % [pressure, says])
		t.equal(says.contains("crowd"), crowd and bars == 0, "at %.2f and a crowd only if one is out" % pressure)
		t.equal(says.to_lower().contains("smoke"), not s.plumes.is_empty() and not crowd, "at %.2f and smoke only if there is some" % pressure)
	t.equal(RegionCity.caption({"development": 0.5, "unemployment": 0.1, "pressure": 0.1, "state_reach": 0.7}), "An ordinary month.", "a quiet month is called one")


func _vetrenka(t: Variant) -> void:
	var held := _scene("vetrenka", {"control": "separatist", "state_reach": 0.04, "development": 0.05, "insurgency": 0.6, "pressure": 0.9})
	var ours := _scene("vetrenka", {"control": "state"})
	RegionBake.bake(held)
	RegionBake.bake(ours)
	t.truth(held.held and not ours.held, "the hall flies the separatists' flag while they hold it, and only then")
	t.truth(held.abandoned and held.beacons.is_empty() and not ours.beacons.is_empty(), "their lighthouse is dark, ours is lit")
	t.truth(RegionCity.caption(held.region).contains("nother flag") and not RegionCity.caption(ours.region).contains("nother flag"), "and the caption says so")


func _paint(t: Variant) -> void:
	# A bus is not a lamp: by day only lamplight turns to dark glass.
	t.truth(RegionLife.by_day(RegionExtras.BUS).get_luminance() > 0.5, "the yellow bus stays yellow at noon")
	t.truth(RegionLife.by_day(RegionLife.LAMP).get_luminance() < 0.3, "and a lamp goes out")
	# The night's country is painted on a second thread; the picture may not
	# depend on which finishes first, nor on what is kept from the last time.
	for id in ["kelvet", "lower_kesla", "sela"]:
		RegionTown._plains.clear()
		var a := _scene(id)
		var first := RegionBake.bake(a).get_data()
		var again := _scene(id)
		var kept := RegionBake.bake(again).get_data()
		RegionTown._plains.clear()
		var b := _scene(id)
		var fresh := RegionBake.bake(b).get_data()
		t.truth(first == fresh and first == kept and a.day.get_data() == b.day.get_data(), "%s: the same town is painted the same every time" % id)
	var angry := RegionBake.bake(_scene("sela", {"pressure": 0.9})).get_data()
	t.truth(angry != RegionBake.bake(_scene("sela")).get_data(), "and a town in revolt is not taken for a quiet one")


func _front_pages(t: Variant) -> void:
	var moon := Color(0.95, 0.93, 0.82)
	var page := FrontPageCut.new()
	root.add_child(page)
	for story: Array in [["election", "ELECTION"], ["scandal", "SCANDAL"], ["cabinet", "CABINET"], ["world", "WORLD"], ["quiet", "QUIET"]]:
		page.set_story(_key_for(story[1]))
		t.equal(page.motif, story[1], "the %s page is drawn" % story[0])
		var img := page.picture()
		var lit := 0
		var cut := 0
		for y in 40:
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if absf(c.r - moon.r) + absf(c.g - moon.g) + absf(c.b - moon.b) < 0.12:   # some pages lie under a tint
					lit += 1
					cut += 1 if y == 0 else 0
		t.truth(lit > 30 and cut == 0, "%s: the moon is whole (%d lit, %d on the edge)" % [story[1], lit, cut])
	for motif in ["WAR", "CROWD", "INSURGENCY"]:
		page.set_story(_key_for(motif))
		t.truth(page.motif == motif and page._scene.cars.is_empty() and page._scene.bus_slots.is_empty(), "%s: no traffic through it" % motif)
	page.set_story(_key_for("WAR"))
	t.truth(not page._scene.people.any(func(p: Dictionary) -> bool: return bool(p.get("protest", false))), "WAR: nobody holds a placard on the front line")
	page.set_story(_key_for("WORLD"))
	t.truth(page._scene.river_taken, "WORLD: no ferry crosses the ship at the quay")
	page.set_story(_key_for("ELECTION"))
	t.truth(not page._scene.river_taken and not page._scene.cars.is_empty(), "ELECTION: the ferry and the traffic run")
	page.free()


func _endings(t: Variant) -> void:
	var pairs: Array = [["unresolved", "exiled"]]
	for i in EpilogueScene.VETRENKA.size():
		pairs.append([EpilogueScene.VETRENKA[i], EpilogueScene.VASCA[i % EpilogueScene.VASCA.size()]])
	for pair: Array in pairs:
		var e := EpilogueScene.new()
		e.set_epilogue({"arcs": {"vetrenka": pair[0], "vasca": pair[1]}, "stats": {"average_score": 0.1}, "year": 2005})
		var s := e._scene
		t.equal(s.river_taken, pair[0] == "settled" or pair[1] == "exiled", "%s, %s: the ferry sails unless a bridge or a boat is in its way" % pair)
		# Only the bridge's arch stands before the traffic; nothing may lie over the
		# road like a lid.
		var over := 0
		for x in s.cols:
			if s.fore_night.get_pixel(x, s.road_top + 4 - s.ground).a > 0.0:
				over += 1
		t.truth(over < s.cols / 4, "%s, %s: the road is open to its traffic (%d columns covered)" % [pair[0], pair[1], over])
		e.free()


## Every member has a bench: none sits on the stairs, at any row.
func _hall(t: Variant) -> void:
	var places := RoomParliament._places()
	var on_stairs := 0
	for p: Vector2 in places:
		var radius := RoomParliament.INNER + p.x * RoomParliament.STEP
		for i in RoomParliament.AISLES:
			if absf(p.y - RoomParliament._aisle_angle(i)) < RoomParliament.AISLE_GAP * 0.42 + 2.0 / RoomParliament._speed(p.y, radius):
				on_stairs += 1
	t.truth(places.size() > 100 and on_stairs == 0, "%d places in the hall, %d of them on the stairs" % [places.size(), on_stairs])


## A story key that gives `motif`.
func _key_for(motif: String) -> String:
	for key: String in FrontPageCut.EXACT:
		if FrontPageCut.EXACT[key] == motif:
			return key
	for p: Array in FrontPageCut.PREFIXES:
		if p[1] == motif:
			return String(p[0]) + "x"
	return "nothing of note"


func _rooms(t: Variant) -> void:
	for room: GDScript in [RoomTreasury, RoomParliament, RoomForeign, RoomRecords, RoomSituation, RoomOpposition]:
		var over: Array = []
		var consts := room.get_script_constant_map()
		for key: String in consts:
			if consts[key] is Color and maxf(consts[key].r, maxf(consts[key].g, consts[key].b)) > 1.0:
				over.append(key)
		t.equal(over, [], "%s: no colour is brighter than white" % room.resource_path.get_file())
	var rows := {}
	for frame: Vector2 in [Vector2(640, 420), Vector2(590, 680)]:
		var view := DeskView.new()
		view.painter = RoomParliament.paint
		view.data = RoomParliament.data_from({})
		view.size = frame
		root.add_child(view)
		for i in 4:
			await process_frame
		rows[frame] = view._pushed_rows
		view.queue_free()
	t.truth(rows[Vector2(590, 680)] > rows[Vector2(640, 420)], "a tall frame has more picture rows, not bigger pixels (%s)" % [rows])


## Going back to a region puts the same picture up; a region that has changed
## since is painted again.
func _shelf(t: Variant) -> void:
	var view := RegionView.new()
	view.size = Vector2(SIZES[0])
	root.add_child(view)
	var sela := {"id": "sela", "development": 0.55, "state_reach": 0.6, "pressure": 0.2, "unemployment": 0.12, "population_share": 0.08}
	view.show_region(sela)
	await process_frame
	await process_frame
	var first := view._scene
	view.show_region(sela.merged({"id": "kelvet"}, true))
	await process_frame
	await process_frame
	t.truth(first != null and view._scene != first and view._scene.id == "kelvet", "another region is another picture")
	view.show_region(sela)
	await process_frame
	await process_frame
	t.truth(view._scene == first, "going back paints nothing again")
	view.show_region(sela.merged({"pressure": 0.9}, true))
	await process_frame
	await process_frame
	t.truth(view._scene != first and view._scene.trouble > 0.8, "a region that has changed is painted as it now is")
	# A hair either side of a step the caption names: the picture has to follow it.
	for step: Array in [["pressure", RegionScene.PROTEST], ["pressure", RegionScene.BARRICADE], ["pressure", GrowthLayers.TROUBLE_FLOOR], ["state_reach", RegionScene.HALL_OPEN], ["unemployment", RegionScene.WORK_STOPS]]:
		view.show_region(sela.merged({step[0]: float(step[1]) - 0.001}, true))
		await process_frame
		await process_frame
		var under := view._scene
		view.show_region(sela.merged({step[0]: float(step[1]) + 0.001}, true))
		await process_frame
		await process_frame
		t.truth(view._scene != under, "%s crossing %.2f repaints the town as well as the caption" % step)
	# Neglect wears a block of flats down; it does not turn it into a cottage.
	for id: String in ["sela", "zavost", "darev", "vashtera"]:
		var well := _scene(id, {"development": 0.6})
		var poor := _scene(id, {"development": 0.2})
		RegionBake.bake(well)
		RegionBake.bake(poor)
		var shape := func(s: RegionScene) -> Array: return s.buildings.filter(func(b: Dictionary) -> bool: return int(b["kind"]) != RegionScene.Build.LOT).map(func(b: Dictionary) -> Array: return [b["x"], b["w"], b["kind"]])
		t.equal(shape.call(poor), shape.call(well), "%s: the same street, kept or run down" % id)
	view.queue_free()
	await process_frame
