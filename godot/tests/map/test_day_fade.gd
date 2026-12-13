extends SceneTree

## Day and night change by degrees (the map must not snap
## into darkness and into light). The clock's skip eases in, and the map
## darkens and swaps its line palette by a fade, not a switch.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var was_night := DayCycle.is_night()
	var light := DayCycle.daylight()
	DayCycle.skip()
	t.truth(DayCycle.is_night() != was_night, "a skip turns day or night over at once")
	t.truth(absf(DayCycle.daylight() - light) < 0.05, "but the light itself has barely moved yet")

	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var mat := map.ascii.material as ShaderMaterial
	map.set_dusk(true)
	t.equal(map.lines_night.modulate.a, 1.0, "full night shows the night lines")
	t.equal(float(mat.get_shader_parameter("dusk")), 1.0, "full night darkens the ground fully")
	map.set_dusk(false)
	t.equal(map.lines_night.modulate.a, 0.0, "full day hides the night lines")
	t.equal(float(mat.get_shader_parameter("dusk")), 0.0, "full day leaves the ground unshaded")
	map._shade(0.4)
	t.truth(is_equal_approx(map.lines_night.modulate.a, 0.4), "halfway through dusk the night lines are part faded in")
	t.truth(is_equal_approx(float(mat.get_shader_parameter("dusk")), 0.4), "and the ground is part shaded")
	t.truth(map._highlight.modulate.r < 1.0 and map._highlight.modulate.r > 0.5, "and the region wash part dimmed")
	map._shade(0.0)
	t.equal(map._highlight.modulate, Color.WHITE, "by day the wash is at full strength")
	t.truth(map.lines_rect.texture != null and map.lines_night.texture != null and map.lines_rect.texture != map.lines_night.texture, "day and night lines are both ready, in their own palettes")
	# Past the skip's ease-in the light moves slowly, so one frame's shade and
	# the clock read just after it agree.
	await create_timer(DayCycle.SKIP_SECONDS + 0.3).timeout
	await process_frame
	t.truth(absf(float(mat.get_shader_parameter("dusk")) - (1.0 - DayCycle.daylight())) < 0.02, "each frame the ground follows the clock's light")
	quit(t.finish())
