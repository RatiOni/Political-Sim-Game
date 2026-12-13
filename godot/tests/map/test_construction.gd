extends SceneTree

## Growth you can see happen (living map): a building that
## goes up stands in scaffolding first, one that comes down leaves rubble,
## and both clear after CONSTRUCTION_SECONDS. Farms and routes need no work.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(AsciiTerrain.overlay_code("scaffold"), 23, "scaffolding has its own overlay")
	t.equal(AsciiTerrain.overlay_code("rubble"), 24, "and so does rubble")
	t.truth(MapSprites.SPRITES.size() >= 16 and MapSprites.SPRITES[14][0] != MapSprites.SPRITES[15][0], "with a sprite each (14, 15), appended after smoke")

	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var kept := Vector2i(40, 40)
	var gone := Vector2i(41, 40)
	var new := Vector2i(42, 40)
	var field := Vector2i(43, 40)
	var before := {kept: {"sprite": "house", "lit": false}, gone: {"sprite": "tower", "lit": false}}
	var after := {kept: {"sprite": "house", "lit": false}, new: {"sprite": "house", "lit": false}, field: {"sprite": "farm_0", "lit": false}}
	GrowthPainter.mark_construction(map, before, after)
	t.equal(map.construction.get(new, [""])[0], "scaffold", "a new house goes up in scaffolding")
	t.equal(map.construction.get(gone, [""])[0], "rubble", "a lost tower leaves rubble")
	t.truth(not map.construction.has(kept), "a standing house needs no work")
	t.truth(not map.construction.has(field), "a new field needs no building work")

	var data: Image = map.ascii.overlay_image()
	t.equal(data.get_pixelv(new + AsciiTerrain.PAD).b8, 23, "the shader is handed the scaffolding")
	t.equal(data.get_pixelv(gone + AsciiTerrain.PAD).b8, 24, "and the rubble")

	map.construction[new][1] = Time.get_ticks_msec() - 1
	t.truth(map.prune_construction(), "finished work is cleared")
	t.truth(not map.construction.has(new) and map.construction.has(gone), "only the finished entry goes")
	t.truth(not map.prune_construction(), "nothing more to clear yet")
	quit(t.finish())
