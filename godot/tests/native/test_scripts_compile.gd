extends SceneTree

## Every .gd file in the project compiles, including the ones no other test loads.
## Autoloads and class_name types are registered here, unlike with --check-only.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _gd_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return out
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == "gd":
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			out.append_array(_gd_files(dir.path_join(sub)))
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var files := _gd_files("res://")
	var broken: Array[String] = []
	for path in files:
		var script := load(path) as Script
		if script == null or not (script.can_instantiate() or script.is_abstract()):
			broken.append(path)
	t.truth(files.has("res://scripts/app.gd") and files.has("res://tools/close_month_timing.gd"),
		"the walk reaches the game and the tools (%d scripts)" % files.size())
	t.equal(broken, [] as Array[String], "every script compiles")
	quit(t.finish())
