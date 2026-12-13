extends SceneTree

## Captures the welcome panel under one scheme and size, on scratch settings.
## Usage: --script res://tools/welcome_capture.gd -- --out=C:/path --scheme=burgundy --size=1280x720

var out := ""
var scheme := "terminal"
var size := Vector2i(1920, 1080)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--scheme="):
			scheme = arg.trim_prefix("--scheme=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	var settings: Node = root.get_node("Settings")
	settings.path = "user://zz_welcome_capture_settings.cfg"
	settings.set_value("display/fullscreen", false)
	settings.set_value("display/color_scheme", scheme)
	root.get_window().size = size
	root.size = size
	var host := PanelContainer.new()
	host.theme = load("res://theme/ardenia_theme.tres")
	host.theme_type_variation = &"App"
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	if "--options" in OS.get_cmdline_user_args():
		OptionsPanel.open(host)
	else:
		WelcomePanel.open(host)
	for _i in 30:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s_%s_%dx%d.png" % [out, "options" if "--options" in OS.get_cmdline_user_args() else "welcome", scheme, size.x, size.y])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	quit(0)
