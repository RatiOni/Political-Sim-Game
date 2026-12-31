extends SceneTree

## One version: project.godot's application/config/version is shown in the game
## and matched by the Windows export preset.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


## Where a label's letters are drawn, on screen.
func _ink(label: Label) -> Rect2:
	var ink := Rect2()
	for i in label.get_total_character_count():
		var letter := label.get_character_bounds(i)
		if letter.has_area():
			ink = ink.merge(letter) if ink.has_area() else letter
	return Rect2(label.global_position + ink.position, ink.size)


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
	var scratch: Node = preload("res://scripts/settings.gd").new()
	scratch.name = "Settings"
	scratch.path = "user://test_version_settings.cfg"
	scratch.load_from_disk()
	root.add_child(scratch)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1920, 1080)  # the project's canvas, as the game starts
	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	# The menu draws at the window's own size, as the campaign does: on the
	# 1920x1080 canvas its 15 px text shrank to 10 px in a 1280x720 window.
	t.equal(root.content_scale_size, root.size, "at 1280x720 the menu's text keeps its full size")
	var plate: Control = menu.get_node("Center/Plate")
	t.truth(Rect2(0, 0, 1280, 720 - 40).encloses(plate.get_global_rect()), "and its buttons still fit above the footer (%s)" % plate.get_global_rect())
	root.size = Vector2i(1600, 900)
	await process_frame
	t.equal(root.content_scale_size, root.size, "and it follows the window when that changes")
	root.size = Vector2i(1280, 720)
	await process_frame
	var options_button: Button = menu.find_child("OptionsButton", true, false)
	var welcome_button: Button = menu.find_child("WelcomeButton", true, false)
	t.equal(options_button.get_theme_color("font_color"), welcome_button.get_theme_color("font_color"), "Options is as bright as the other entries, not dimmed like a disabled one")
	t.truth(options_button.get_theme_color("font_color") != (menu.find_child("ContinueButton", true, false) as Button).get_theme_color("font_disabled_color"), "a disabled entry is dimmer")
	var shown: Label = menu.get_node_or_null("VersionLabel")
	t.truth(shown != null and shown.text == GameVersion.text(), "the title screen shows the version")
	if shown != null:
		var ink := _ink(shown)
		t.truth(ink.end.x > 1280 - 40 and ink.end.y > 720 - 40, "in the bottom-right corner (%s)" % ink)
		t.truth(ink.end.x <= 1280 - 8 and ink.end.y <= 720 - 8, "clear of the window's edges")
		t.truth(not ink.intersects(_ink(menu.get_node("Footer"))), "clear of the footer line")
	root.remove_child(menu)
	menu.free()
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
