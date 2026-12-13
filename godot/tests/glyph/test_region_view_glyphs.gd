extends SceneTree

## The region view's looks: the default is the pixel scene with a light glyph
## accent in sky, smoke and water; "printed" keeps the
## all-glyph print for comparison captures.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _region(unemployment: float) -> Dictionary:
	return {"id": "vetrenka", "development": 0.58, "state_reach": 0.6, "pressure": 0.18,
		"unemployment": unemployment, "insurgency": 0.0, "population_share": 0.12}


func _run() -> void:
	var t = TestSupportScript.new()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	# The default: the pixel scene with a light accent in sky, smoke and water.
	var accent := RegionView.new()
	accent.size = Vector2(940, 320)
	root.add_child(accent)
	accent.show_region(_region(0.12))
	await _frames(2)
	t.equal(accent.look, "accent", "the default look is the pixel scene with a glyph accent")
	var am := accent._printed.material as ShaderMaterial if accent._printed != null else null
	t.truth(am != null and bool(am.get_shader_parameter("masked")) and bool(am.get_shader_parameter("accent")), "an accent converter covers the scene")
	t.truth(am != null and am.get_shader_parameter("sky_mask") is Texture2D, "the accent knows where the sky is")
	accent.queue_free()

	# The printed look, kept for comparison: every cell printed, no accent.
	var printed := RegionView.new()
	printed.look = "printed"
	printed.size = Vector2(940, 320)
	root.add_child(printed)
	printed.show_region(_region(0.12))
	await _frames(2)
	var pm := printed._printed.material as ShaderMaterial if printed._printed != null else null
	t.truth(pm != null and bool(pm.get_shader_parameter("masked")), "a masked converter covers the printed scene")
	t.truth(pm != null and not bool(pm.get_shader_parameter("accent")), "the printed look prints every cell, not an accent")
	printed.queue_free()

	quit(t.finish())
