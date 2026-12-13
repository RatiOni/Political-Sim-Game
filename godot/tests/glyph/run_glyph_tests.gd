extends SceneTree

## Runs every glyph test (each `test_*.gd` in this folder, found on disk so a
## new file cannot be left out) in its own headless process, and prints one
## total in the NATIVE TESTS form. A file with no clean result counts as one
## failure. Exits 1 if anything failed.
## Run: --headless --path godot --script res://tests/glyph/run_glyph_tests.gd

const DIR := "res://tests/glyph/"


func _initialize() -> void:
	var files: Array[String] = []
	for name in DirAccess.get_files_at(DIR):
		if name.begins_with("test_") and name.ends_with(".gd"):
			files.append(DIR + name)
	files.sort()
	var tally_re := RegEx.create_from_string(r"NATIVE TESTS: (\d+) passed, (\d+) failed")
	var passed := 0
	var failed := 0
	for path in files:
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", path], out, true)
		var text := "\n".join(out)
		var tally := tally_re.search(text)
		if tally == null or text.contains("SCRIPT ERROR") or code != 0:
			failed += 1
			print("%s: no clean result (exit %d)" % [path, code])
			continue
		passed += int(tally.get_string(1))
		failed += int(tally.get_string(2))
		print("%s: %s passed, %s failed" % [path, tally.get_string(1), tally.get_string(2)])
	print("GLYPH SUITE: %d files" % files.size())
	print("NATIVE TESTS: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
