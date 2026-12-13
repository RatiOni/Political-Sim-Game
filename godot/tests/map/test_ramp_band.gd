extends SceneTree

## Pressure without colour alone, drawn lighter: each ramp step is a band inside the
## region's border, a tile wider per step and none at the calm end, so the
## measure reads in greyscale by width while the land inside stays in view.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _tiles(runs: Array) -> int:
	var n := 0
	for run: Rect2i in runs:
		n += run.get_area()
	return n


func _run() -> void:
	var t := T.new()
	var bounds: Array = MapModes.RANGES["pressure"]
	var calm := MapModes.mark("pressure", {"pressure": float(bounds[0])}, [])
	var crisis := MapModes.mark("pressure", {"pressure": float(bounds[1])}, [])
	t.equal(int(calm.get("step", -1)), 0, "calm pressure is the first step")
	t.equal(int(crisis.get("step", -1)), MapModes.PRESSURE_RAMP.size() - 1, "crisis pressure is the last step")
	t.equal(MapModes.band_tiles(0), 0, "the calm step wears no band")
	for step in range(1, MapModes.PRESSURE_RAMP.size()):
		t.equal(MapModes.band_tiles(step), MapModes.band_tiles(step - 1) + 1, "step %d's band is a tile wider than step %d's" % [step, step - 1])
	t.equal(int(MapModes.mark("political", {"pressure": 0.9}, []).get("step", 0)), 0, "plain views carry no band")
	t.truth(MapModes.FIELD_SHARE < 0.5, "the land inside a region is only tinted (%.2f of the mark)" % MapModes.FIELD_SHARE)

	var map := ArdeniaMap.new()
	map.size = Vector2(1280, 720)
	root.add_child(map)
	for _i in 6:
		await process_frame
	map.set_map_mode("pressure")
	# The largest region, so even the widest band leaves its middle clear.
	var id: String = ""
	for key: String in map._cells:
		if id == "" or (map._cells[key] as Dictionary).size() > (map._cells[id] as Dictionary).size():
			id = key
	var area: int = (map._cells[id] as Dictionary).size()
	t.equal(map.band_runs({"pressure": float(bounds[0])}, id).size(), 0, "a calm region wears no band")
	var last := 0
	for step in range(1, MapModes.PRESSURE_RAMP.size()):
		var value := lerpf(float(bounds[0]), float(bounds[1]), (step + 0.5) / MapModes.PRESSURE_RAMP.size())
		var n := _tiles(map.band_runs({"pressure": value}, id))
		t.truth(n > last, "step %d marks more of the region than step %d (%d > %d tiles)" % [step, step - 1, n, last])
		last = n
	t.truth(last < area * 0.75, "even in crisis the region's middle stays clear (%d of %d tiles)" % [last, area])
	var inside := true
	for run: Rect2i in map.band_runs({"pressure": float(bounds[1])}, id):
		for x in range(run.position.x, run.end.x):
			inside = inside and (map._cells[id] as Dictionary).has(Vector2i(x, run.position.y))
	t.truth(inside, "the band stays inside its region")
	map.set_map_mode(MapModes.PHYSICAL)
	t.equal(map.band_runs({"pressure": float(bounds[1])}, id).size(), 0, "the terrain view draws no band")
	map.queue_free()
	quit(t.finish())
