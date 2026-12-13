extends SceneTree

## One version: project.godot's application/config/version is shown in the game
## and matched by the Windows export preset.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	t.truth(version != "", "the project has a version")
	t.equal(GameVersion.LABEL, version, "GameVersion reads the project version")
	t.truth(GameVersion.text().contains(version), "the shown text carries the version")

	# Set the real Settings aside so the menu's welcome never writes the player's file.
	var real := root.get_node_or_null("Settings")
	if real != null:
		root.remove_child(real)
	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	var shown: Label = menu.get_node_or_null("VersionLabel")
	t.truth(shown != null and shown.text == GameVersion.text(), "the title screen shows the version")
	root.remove_child(menu)
	menu.free()
	var scratch: Node = preload("res://scripts/settings.gd").new()
	scratch.name = "Settings"
	scratch.path = "user://test_version_settings.cfg"
	scratch.load_from_disk()
	root.add_child(scratch)
	var host := Control.new()
	root.add_child(host)
	var options := OptionsPanel.open(host)
	var line: Label = options.find_child("VersionNote", true, false)
	t.truth(line != null and line.text == GameVersion.text(), "Options shows the version")
	root.remove_child(host)
	host.free()
	root.remove_child(scratch)
	scratch.free()
	if real != null:
		root.add_child(real)

	var preset := ConfigFile.new()
	t.equal(preset.load("res://export_presets.cfg"), OK, "the export preset loads")
	var path := String(preset.get_value("preset.0", "export_path", ""))
	t.equal(path.contains("0.") or path.contains(version), false, "the export path carries no label, so a label change is one edit")
	var numbers := version.get_slice("-", 0)
	for key in ["application/file_version", "application/product_version"]:
		var value := String(preset.get_value("preset.0.options", key, ""))
		t.truth(value.begins_with(numbers + "."), "%s %s matches %s" % [key, value, numbers])
	t.equal("0.0.0.1".begins_with("0.1.0."), false, "a different number does not match")
	quit(t.finish())
