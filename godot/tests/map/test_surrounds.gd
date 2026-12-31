extends SceneTree

## The ground beyond the domestic frame is the real country out there:
## zoomed out, the land to the left used to end in a wide gap of
## sea. It is baked from the same cells as the world map, so the two agree;
## Ardenia itself is drawn exactly as its own tiles have it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MASK := "res://assets/maps/world_ids.png"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	root.size = Vector2i(1920, 1080)
	var map := ArdeniaMap.new()
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(map)
	for _i in 8:
		await process_frame
	var base: Image = map.ascii._base
	var tiles: Dictionary = map._tiles
	var pad := AsciiTerrain.PAD
	var grid := TileBaker.GRID
	var mask := (load(MASK) as Texture2D).get_image()

	# Each side of the ring, against the world map's own coast.
	var agree := {"left": 0, "right": 0, "above": 0, "below": 0}
	var total := {"left": 0, "right": 0, "above": 0, "below": 0}
	var land_left := 0
	var changed: Array[Vector2i] = []
	# Ardenia from its own tiles alone, dressed as the map dresses it.
	var own := Image.create_empty(base.get_width(), base.get_height(), false, base.get_format())
	for y in grid.y:
		for x in grid.x:
			own.set_pixel(x + pad.x, y + pad.y, Color8(MapDetails.kind_at(tiles, Vector2i(x, y)), 0, 0, 255))
	MapDetails.dress(own, tiles, pad)
	var home_changed: Array[Vector2i] = []
	var home_tiles := 0
	for y in base.get_height():
		for x in base.get_width():
			var cell := Vector2i(x, y) - pad
			var kind := base.get_pixel(x, y).r8
			if TileBaker.in_grid(cell):
				var was := MapDetails.kind_at(tiles, cell)
				if MapDetails.is_home(tiles, cell):
					home_tiles += 1
					if kind != own.get_pixel(x, y).r8:
						home_changed.append(cell)
				elif kind != was and not (was <= MapDetails.KIND_SHALLOWS and kind <= MapDetails.KIND_SHALLOWS):
					changed.append(cell)
				continue
			var side := "left" if cell.x < 0 else ("right" if cell.x >= grid.x else ("above" if cell.y < 0 else "below"))
			var at := WorldProjection.to_world((Vector2(cell) + Vector2(0.5, 0.5)) / Vector2(grid))
			var land := mask.get_pixelv(Vector2i(at)).a8 > 0
			total[side] += 1
			agree[side] += 1 if land == (kind > MapDetails.KIND_SHALLOWS) else 0
			land_left += 1 if side == "left" and kind > MapDetails.KIND_SHALLOWS else 0
	for side: String in total:
		t.truth(agree[side] >= total[side] * 0.98, "the land %s the frame is the world map's (%d of %d tiles)" % [side, agree[side], total[side]])
	t.truth(land_left > 1000, "Marisca goes on past the left edge (%d tiles)" % land_left)
	t.equal(changed, [] as Array[Vector2i], "the neighbours' land inside the frame is drawn as it was")
	t.truth(home_tiles > 1000, "Ardenia's own tiles are checked (%d)" % home_tiles)
	t.equal(home_changed, [] as Array[Vector2i], "Ardenia is drawn from its own tiles")

	# No straight cut where the frame ends: a coast crosses the edge at the
	# same row, or one tile off.
	var cuts := 0
	for y in range(1, grid.y - 1):
		var inside := MapDetails.kind_at(tiles, Vector2i(0, y)) > MapDetails.KIND_SHALLOWS
		var near := false
		for dy in [-1, 0, 1]:
			near = near or (base.get_pixel(pad.x - 1, pad.y + y + dy).r8 > MapDetails.KIND_SHALLOWS) == inside
		cuts += 0 if near else 1
	t.equal(cuts, 0, "the left edge of the frame shows no cut coast")
	quit(t.finish())
