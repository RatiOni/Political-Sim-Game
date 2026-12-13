extends SceneTree

## The Vetrenka ceasefire line is drawn while the front stands and goes once
## the state retakes Vetrenka or a settlement replaces the front (it once
## stayed after the reconquest).

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	for status in ["", "unresolved", "talks_failed", "routed", "partitioned", "partitioned_contested"]:
		t.truth(MapLines.front_stands(status), "the front stands while Vetrenka is '%s'" % status)
	for status in ["retaken", "settled"]:
		t.truth(not MapLines.front_stands(status), "the front is gone once Vetrenka is '%s'" % status)
	for status in MapLines.FRONT_GONE:
		t.truth(Arcs.VETRENKA_REGION_OUTCOMES.has(status), "'%s' is an ending the campaign can reach" % status)

	var tiles := TileBaker.load_tiles()
	var geo := MapGeometry.load_world()
	var red := MapPalette.DAY[MapPalette.CEASEFIRE]
	t.truth(_count(MapLines.build(tiles, geo, MapPalette.DAY), red) > 0, "the border image carries the line by default")
	t.equal(_count(MapLines.build(tiles, geo, MapPalette.DAY, TileBaker.TILE, false), red), 0, "and none when the front is gone")

	var map := ArdeniaMap.new()
	map.size = Vector2(1200, 700)
	root.add_child(map)
	await process_frame
	map.apply_snapshot([{"id": "vetrenka", "vetrenka_status": "talks_failed"}], "")
	t.truth(map.front and _count(map.lines_rect.texture.get_image(), red) > 0, "the map draws the line after failed talks")
	map.apply_snapshot([{"id": "vetrenka", "vetrenka_status": "retaken"}], "")
	t.truth(not map.front and _count(map.lines_rect.texture.get_image(), red) == 0, "the map drops the line once Vetrenka is retaken")
	map.apply_snapshot([{"id": "vetrenka", "vetrenka_status": "routed"}], "")
	t.truth(map.front and _count(map.lines_rect.texture.get_image(), red) > 0, "and draws it again if the front comes back")
	quit(t.finish())


func _count(img: Image, colour: Color) -> int:
	var total := 0
	for y in img.get_height():
		for x in img.get_width():
			total += 1 if img.get_pixel(x, y) == colour else 0
	return total
