extends SceneTree

## No Vetrenka prop or programme building sits under a region's name at the
## default view, at 1280x720 or 1920x1080 (V6 finding: a barricade under the
## VETRENKA label). The label stays at its centroid; the props move.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _rows(geo: MapGeometry, status: String) -> Array:
	var rows := []
	for rid in geo.region_ids:
		var row := {"id": rid, "population": 800.0, "development": 0.5, "unemployment": 0.06,
				"programmes_done": ProgrammeSites.BUILDING.keys().map(func(p: String) -> Dictionary: return {"program_id": p, "month": 12})}
		if rid == "vetrenka":
			row["vetrenka_status"] = status
		rows.append(row)
	return rows


func _run() -> void:
	var t := T.new()
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		var map := ArdeniaMap.new()
		map.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(map)
		for _i in 8:
			await process_frame
		var total := 0
		var placed := 0
		for status in VetrenkaProps.PROPS:
			map.apply_snapshot(_rows(map._geo, status), "")
			await process_frame
			total += map.sites_under_labels()
			placed += map.vetrenka_props.size()
		t.truth(placed > 0, "props are placed at %s" % size)
		t.equal(total, 0, "no prop or building sits under a region name at %s" % size)
		map.queue_free()
		await process_frame
	quit(t.finish())
