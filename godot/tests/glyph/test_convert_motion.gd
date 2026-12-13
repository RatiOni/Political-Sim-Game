extends SceneTree

## Reduced motion freezes the converter's own animation (the water sparkle),
## and turning it off lets the water move again.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var settings := root.get_node_or_null("/root/Settings")
	t.truth(settings != null, "the Settings autoload is present")
	if settings == null:
		quit(t.finish())
		return
	# Work on a scratch settings file so the player's saved one is never read or written.
	settings.path = "user://test_harness_settings.cfg"
	settings.load_from_disk()
	var was: bool = settings.get_value("display/reduced_motion")
	var host := Control.new()
	host.size = Vector2(100, 60)
	root.add_child(host)
	var cover := AsciiConvert.cover(host)
	await process_frame
	var mat := cover.material as ShaderMaterial
	settings.set_value("display/reduced_motion", false)
	t.equal(mat.get_shader_parameter("motion"), 1.0, "the water sparkles with motion on")
	settings.set_value("display/reduced_motion", true)
	t.equal(mat.get_shader_parameter("motion"), 0.0, "reduced motion freezes the sparkle")
	settings.set_value("display/reduced_motion", was)
	DirAccess.remove_absolute(settings.path)
	settings.path = settings.get_script().PATH
	settings.load_from_disk()
	quit(t.finish())
