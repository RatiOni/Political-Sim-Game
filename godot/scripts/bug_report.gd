class_name BugReport
extends RefCounted

## A tester's bug-report aid: open the saves folder, and
## copy the build's facts as plain text to paste into a message. Nothing is
## sent anywhere, and no user name or full user path goes into the text.

## Written by the export step as one line,
## `const COMMIT := "<short sha>"`; gitignored. A .gd file is always packed.
const BUILD_INFO := "res://scripts/build_info.gd"


## The build's short commit id, or "not recorded" without the file.
static func commit_from(path: String) -> String:
	if not ResourceLoader.exists(path):
		return "not recorded"
	var script := load(path) as GDScript
	var commit := String(script.get_script_constant_map().get("COMMIT", "")) if script != null else ""
	return commit if commit != "" else "not recorded"


static func build_info(window: Vector2i) -> String:
	var engine := Engine.get_version_info()
	var lines := PackedStringArray([
		"Version: %s" % GameVersion.LABEL,
		"Commit: %s" % commit_from(BUILD_INFO),
		"Engine: Godot %s" % String(engine.get("string", "")),
		"OS: %s %s" % [OS.get_name(), OS.get_version()],
		"Window: %dx%d" % [window.x, window.y],
		"Date: %s" % Time.get_datetime_string_from_system(false, true),
		"Last autosave: %s" % _last_autosave(),
		"Saves folder: %s" % saves_folder_text(),
	])
	return "\n".join(lines)


static func _last_autosave() -> String:
	var info := SaveStore.slot_info(SaveStore.AUTOSAVE_SLOT)
	if not info.get("exists", false):
		return "none"
	var saved := Time.get_datetime_string_from_unix_time(int(info["saved_unix"]), true)
	var game_date := String(info.get("date_text", ""))
	return saved if game_date == "" else "%s (game date %s)" % [saved, game_date]


static func open_saves_folder() -> void:
	OS.shell_show_in_file_manager(OS.get_user_data_dir())


static func copy_build_info(window: Vector2i) -> void:
	DisplayServer.clipboard_set(build_info(window))


## Shown from %APPDATA%, never as a full path, so the user name stays out. The
## project pins its user folder, so this is where Godot keeps it.
static func saves_folder_text() -> String:
	return "%APPDATA%\\" + String(ProjectSettings.get_setting("application/config/custom_user_dir_name")).replace("/", "\\")
