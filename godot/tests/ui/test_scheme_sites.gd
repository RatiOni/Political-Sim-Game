extends SceneTree

## The near-black sites outside the palette read palette roles.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var convert := AsciiConvert.new()
	var ground: Vector3 = (convert.material as ShaderMaterial).get_shader_parameter("ground")
	var room := UiPalette.WINDOW
	t.truth(ground.is_equal_approx(Vector3(room.r, room.g, room.b)), "the picture ground is the room colour (%s)" % ground)
	convert.free()
	for path in ["res://scripts/ui/ascii/title_reveal.gd"]:
		var source := FileAccess.get_file_as_string(path)
		t.truth(not source.is_empty(), "%s is readable" % path)
		t.truth(RegEx.create_from_string(r"Color\(\s*[0-9.]+\s*,").search(source) == null, "%s has no fixed colours" % path.get_file())
	quit(t.finish())
