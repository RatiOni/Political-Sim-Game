extends SceneTree

## The bug-report text has every field a tester needs and never a real user path.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var text := BugReport.build_info(Vector2i(1280, 720))
	for field in ["Version: " + GameVersion.LABEL, "Commit: ", "Engine: Godot ", "OS: ", "Window: 1280x720", "Date: ", "Last autosave: ", "Saves folder: %APPDATA%\\Godot\\app_userdata\\"]:
		t.truth(text.contains(field), "the text has '%s'" % field)
	var real := OS.get_user_data_dir()
	t.equal(text.contains(real) or text.contains(real.replace("/", "\\")), false, "the real user folder is not in the text")
	var user := OS.get_environment("USERNAME")
	t.truth(user == "" or not text.contains(user), "the user name is not in the text")
	var probe := "user://test_build_info.gd"
	if FileAccess.file_exists(probe):
		DirAccess.remove_absolute(probe)
	t.equal(BugReport.commit_from(probe), "not recorded", "no build file: the commit is not recorded")
	var file := FileAccess.open(probe, FileAccess.WRITE)
	file.store_string("const COMMIT := \"abc1234\"\n")
	file.close()
	t.equal(BugReport.commit_from(probe), "abc1234", "a build file gives its commit")
	DirAccess.remove_absolute(probe)
	t.equal(BugReport.BUILD_INFO, "res://scripts/build_info.gd", "the export step writes this path")

	# Options carries both buttons, with the real Settings set aside.
	var real_settings := root.get_node_or_null("Settings")
	if real_settings != null:
		root.remove_child(real_settings)
	var scratch: Node = preload("res://scripts/settings.gd").new()
	scratch.name = "Settings"
	scratch.path = "user://test_bug_report_settings.cfg"
	scratch.load_from_disk()
	root.add_child(scratch)
	var host := Control.new()
	root.add_child(host)
	var options := OptionsPanel.open(host)
	t.truth(options.find_child("SavesFolderButton", true, false) is BaseButton, "Options can open the saves folder")
	t.truth(options.find_child("CopyInfoButton", true, false) is BaseButton, "Options can copy the build information")
	t.truth(options.find_child("DoneButton", true, false) is BaseButton, "Done is still there")
	var saves: Control = options.find_child("SavesFolderButton", true, false)
	var copy: Control = options.find_child("CopyInfoButton", true, false)
	var done: Control = options.find_child("DoneButton", true, false)
	t.equal(saves.focus_mode, Control.FOCUS_ALL, "Saves is a Tab stop")
	t.equal(copy.focus_mode, Control.FOCUS_ALL, "Copy info is a Tab stop")
	t.equal(saves.find_next_valid_focus(), copy, "Tab goes from Saves to Copy info")
	t.equal(copy.find_next_valid_focus(), done, "and from Copy info to Done")
	t.equal(done.find_prev_valid_focus(), copy, "Done is not reached before them")
	var back := InputEventAction.new()
	back.action = &"back"
	back.pressed = true
	options._input(back)
	t.equal(options.is_in_group(Overlay.GROUP), false, "Escape (back) still closes Options")
	root.remove_child(host)
	host.free()
	root.remove_child(scratch)
	scratch.free()
	if real_settings != null:
		root.add_child(real_settings)
	quit(t.finish())
