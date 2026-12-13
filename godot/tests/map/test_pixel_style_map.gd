extends SceneTree

## The map in the game's pixel style (the pixel pictures
## are the style of the entire game, and the map gets a physical view with
## no colour overlay). Both maps draw sprites on land; the physical mode (the
## view a map opens on) drops the region wash and the neighbours' tints, every
## other mode keeps them.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var strip := MapSprites.strip()
	t.equal(strip.get_width(), MapSprites.SPRITES.size() * MapSprites.W, "one 6 px column per sprite")
	t.truth(strip.get_pixel(2 * MapSprites.W + 2, 0).r > 0.9 and strip.get_pixel(0, 0).r < 0.01, "the pine's light tip and bare ground land in the strip as tones")

	var row := {"pressure": 0.7}
	t.truth(MapModes.wash("pressure", row, []).a > 0.0, "the pressure mode washes a region")
	t.equal(MapModes.wash(MapModes.PHYSICAL, row, []).a, 0.0, "the physical mode washes nothing")
	t.equal(MapModes.wash(MapModes.PHYSICAL, {"control": "separatist"}, []).a, 0.0, "not even separatist ground")
	t.truth(MapModes.scale(MapModes.PHYSICAL)["stops"].is_empty(), "the physical mode has no colour scale")

	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var mat := map.ascii.material as ShaderMaterial
	t.truth(mat.get_shader_parameter("pixel_look") == true, "the Ardenia map draws pixel art")
	t.truth(mat.get_shader_parameter("domestic_relief") == true, "domestic terrain uses elevation relief")
	t.truth(mat.get_shader_parameter("world_relief") != true, "domestic map keeps its local terrain treatment")
	t.truth(mat.get_shader_parameter("elevation") is Texture2D, "domestic relief has a baked height texture")
	t.truth(float(mat.get_shader_parameter("frontier_soft")) > 0.0, "the neighbours' frontiers are softened into curves")
	t.truth(mat.get_shader_parameter("sprites") is Texture2D, "with its sprites")
	t.truth(mat.get_shader_parameter("physical") == true, "the map opens on the physical view, without the neighbours' tints")
	map.set_map_mode("pressure")
	t.truth(mat.get_shader_parameter("physical") != true, "a data view keeps the neighbours' tints")
	map.set_map_mode(MapModes.PHYSICAL)
	t.truth(mat.get_shader_parameter("physical") == true, "the physical mode drops them")
	map.set_map_mode("pressure")
	t.truth(mat.get_shader_parameter("physical") != true, "leaving it brings them back")
	t.truth(mat.get_shader_parameter("political") != true, "the default mode is not the political map")
	map.set_map_mode(MapModes.POLITICAL)
	t.truth(mat.get_shader_parameter("political") == true and mat.get_shader_parameter("physical") != true, "the political mode colours the countries")
	var home: Color = mat.get_shader_parameter("home_tint")
	t.equal(home.to_html(false), Color.html(String(JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA))["ardenia"]["paint"])).to_html(false), "Ardenia takes its own colour")
	t.equal(MapModes.wash(MapModes.POLITICAL, {"pressure": 0.9}, []).a, 0.0, "the political mode washes no region")
	map.set_map_mode("pressure")
	t.truth(mat.get_shader_parameter("political") != true, "leaving it drops the country colours")
	map.queue_free()

	var world := WorldMap.new()
	root.add_child(world)
	await process_frame
	t.truth(world._material.get_shader_parameter("pixel_look") == true, "the world map draws the same pixel art")
	t.truth(world._material.get_shader_parameter("world_relief") == true, "world map uses broad canopy and ridge texture")
	t.truth(world._material.get_shader_parameter("domestic_relief") != true, "the domestic redesign leaves world terrain shading unchanged")
	world.set_view("physical")
	t.truth(world._material.get_shader_parameter("physical") == true, "world terrain lens removes country colour")
	t.equal(WorldMap.VIEWS[1], "physical", "terrain is the first alternate world lens, not buried after diplomacy")
	world.set_view("relations")
	t.truth(world._material.get_shader_parameter("physical") == false, "returning to diplomacy restores country colour")
	var anchor := world.size * 0.5
	var original_country := world.country_at(anchor)
	var original_scale := world._scale
	world.zoom_at(anchor, 2.0)
	t.truth(is_equal_approx(world._scale, original_scale * 2.0), "world zoom doubles the visible map scale")
	t.equal(world.country_at(anchor), original_country, "zoom preserves the country under the cursor")
	var pan_before := world._pan
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = anchor
	world._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = anchor + Vector2(48, 24)
	drag.relative = Vector2(48, 24)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	world._gui_input(drag)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = drag.position
	world._gui_input(release)
	t.truth(world._pan.distance_to(pan_before) > 20.0, "left-drag pans the zoomed world with the mouse")
	t.truth(world.tooltip_text.contains("Left-drag"), "the map advertises its normal drag control")
	world.zoom_at(anchor, 100.0)
	t.equal(world._zoom, 4.0, "world zoom has a bounded close view")
	world.zoom_at(anchor, 0.001)
	t.equal(world._zoom, 1.0, "zooming out returns to the whole world")
	t.truth(world._pan.is_zero_approx(), "whole-world view recentres after zooming out")
	t.truth(float(world._material.get_shader_parameter("frontier_soft")) > 0.0, "and softens its frontiers too")
	world.queue_free()
	quit(t.finish())
