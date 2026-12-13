extends SceneTree

## The near-black sites outside the palette read palette roles, so a colour
## scheme reaches them.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	# Start from the default scheme whatever the player saved; put theirs back at the end.
	var saved := UiPalette.current
	UiPalette.apply(UiPalette.DEFAULT)
	var keep := UiPalette.WINDOW
	UiPalette.WINDOW = Color(0.2, 0.05, 0.08)
	var convert := AsciiConvert.new()
	var ground: Vector3 = (convert.material as ShaderMaterial).get_shader_parameter("ground")
	t.truth(ground.is_equal_approx(Vector3(0.2, 0.05, 0.08)), "the picture ground follows the room colour (%s)" % ground)
	UiPalette.WINDOW = keep
	var second := AsciiConvert.new()
	var plain: Vector3 = (second.material as ShaderMaterial).get_shader_parameter("ground")
	second.free()
	t.truth(plain.is_equal_approx(Vector3(keep.r, keep.g, keep.b)), "and is the default room colour otherwise")
	root.add_child(convert)
	UiPalette.apply("burgundy", null, self)
	var switched: Vector3 = (convert.material as ShaderMaterial).get_shader_parameter("ground")
	var w := UiPalette.WINDOW
	t.truth(switched.is_equal_approx(Vector3(w.r, w.g, w.b)) and not w.is_equal_approx(keep), "a live switch to Burgundy recolours the ground")
	UiPalette.apply("terminal", null, self)
	var back: Vector3 = (convert.material as ShaderMaterial).get_shader_parameter("ground")
	t.truth(back.is_equal_approx(Vector3(keep.r, keep.g, keep.b)), "and switching back restores it")
	convert.free()
	for path in ["res://scripts/ui/ascii/event_flash.gd", "res://scripts/ui/ascii/title_reveal.gd"]:
		var source := FileAccess.get_file_as_string(path)
		t.truth(not source.is_empty(), "%s is readable" % path)
		t.truth(RegEx.create_from_string(r"Color\(\s*[0-9.]+\s*,").search(source) == null, "%s has no fixed colours" % path.get_file())
	UiPalette.apply(saved)
	quit(t.finish())
