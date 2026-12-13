extends SceneTree

## Night on the map has lights: in
## place of an even dimming, towns glow by size, the open rail carries signal
## lamps and the harbour lights sweep the sea. All of it is data the shader
## reads, built when the map changes, never per frame (V4).

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


## Cell data with `codes` written as buildings at the given tiles of the grid proper.
func _cells(buildings: Dictionary) -> Image:
	var pad := AsciiTerrain.PAD
	var image := Image.create_empty(TileBaker.GRID.x + pad.x * 2, TileBaker.GRID.y + pad.y * 2, false, Image.FORMAT_RGBA8)
	for cell: Vector2i in buildings:
		image.set_pixelv(cell + pad, Color8(6, 0, buildings[cell], 255))
	return image


## The light's mean over a square of `half` tiles round `centre`.
func _glow(light: Image, centre: Vector2i, half: int) -> float:
	var sum := 0.0
	for y in range(centre.y - half, centre.y + half + 1):
		for x in range(centre.x - half, centre.x + half + 1):
			sum += light.get_pixel(x, y).r
	return sum / pow(2 * half + 1, 2)


func _lit_pixels(img: Image) -> int:
	var lit := MapPalette.DAY[MapPalette.LIT]
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(lit):
				n += 1
	return n


func _run() -> void:
	var t := T.new()
	var house := int(AsciiTerrain.OVERLAY["house_lit"])
	var farm := 1

	# Towns glow by size: a town of nine lit houses outshines a single house
	# over the same ground, and the countryside gives off no light at all.
	var town := {}
	for y in 3:
		for x in 3:
			town[Vector2i(40 + x, 40 + y)] = house
	var big := AsciiTerrain.light_image(_cells(town))
	var small := AsciiTerrain.light_image(_cells({Vector2i(41, 41): house}))
	var dark := AsciiTerrain.light_image(_cells({Vector2i(41, 41): farm}))
	t.equal(big.get_size(), TileBaker.GRID, "one light texel per tile of the grid")
	t.truth(big.has_mipmaps(), "with mipmaps, so the glow spreads wider for bigger places")
	t.truth(_glow(big, Vector2i(41, 41), 4) > _glow(small, Vector2i(41, 41), 4) * 4.0, "nine houses glow far more than one (%.3f vs %.3f)" % [_glow(big, Vector2i(41, 41), 4), _glow(small, Vector2i(41, 41), 4)])
	t.truth(_glow(small, Vector2i(41, 41), 0) > 0.0, "a single lit house still gives off light")
	t.equal(_glow(dark, Vector2i(41, 41), 4), 0.0, "farmland gives off none")
	t.equal(_glow(big, Vector2i(120, 80), 4), 0.0, "and empty country stays dark")

	# The open rail carries lamps at night, and only at night.
	var geo := MapGeometry.load_world()
	var night := MapLines.routes(geo, MapPalette.DUSK, TileArt.HALF)
	var day := MapLines.routes(geo, MapPalette.DAY, TileArt.HALF)
	t.truth(_lit_pixels(night) > 20, "the night rail carries signal lamps (%d lit pixels)" % _lit_pixels(night))
	t.equal(_lit_pixels(day), 0, "the day rail carries none")
	var closed := {}
	for i in geo.routes.size():
		if geo.routes[i]["kind"] == "rail":
			closed[i] = true
	t.equal(_lit_pixels(MapLines.routes(geo, MapPalette.DUSK, TileArt.HALF, {}, closed)), 0, "a closed line is dark")

	# The map wires all of it into the terrain shader once, when it is built.
	var map := ArdeniaMap.new()
	map.size = Vector2(1280, 720)
	root.add_child(map)
	for _i in 6:
		await process_frame
	var mat := map.ascii.material as ShaderMaterial
	t.truth(mat.get_shader_parameter("has_light") == true and mat.get_shader_parameter("night_light") is Texture2D, "the map's terrain reads the night light")
	var beams: int = mat.get_shader_parameter("beam_count")
	t.truth(beams > 0 and beams <= AsciiTerrain.MAX_BEAMS, "the harbour lights sweep the sea (%d beams)" % beams)
	var lamps: PackedColorArray = mat.get_shader_parameter("beams")
	var on_map := true
	for i in beams:
		on_map = on_map and Rect2(0, 0, 1, 1).has_point(Vector2(lamps[i].r, lamps[i].g))
	t.truth(on_map, "every harbour light stands on the map")
	var world := WorldMap.new()
	root.add_child(world)
	await process_frame
	t.truth(world._material.get_shader_parameter("has_light") != true, "the world map draws no domestic lights")
	world.queue_free()
	map.queue_free()
	quit(t.finish())
