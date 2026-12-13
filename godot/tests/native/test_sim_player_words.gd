extends SceneTree

## Review W6: no player-facing string in scripts/native uses a developer word.
## Internal errors (push_error, the validator's error list) and trail_text's
## own BANNED list are exempt.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const BANNED := ["authored", "ledger", "slice"]
const EXEMPT := ["push_error(", "errors.append(", "const BANNED"]


static func _files(dir: String, out: Array) -> void:
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	for sub in DirAccess.get_directories_at(dir):
		_files(dir.path_join(sub), out)


static func hits() -> Array:
	var literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var word := RegEx.create_from_string("(?i)\\b(%s)\\b" % "|".join(BANNED))
	var files: Array = []
	_files("res://scripts/native", files)
	var out: Array = []
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line: String = lines[i]
			if line.strip_edges().begins_with("#") or EXEMPT.any(func(e): return line.contains(e)):
				continue
			for m in literal.search_all(line):
				if word.search(m.get_string(1)) != null:
					out.append("%s:%d %s" % [path, i + 1, m.get_string(0)])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var found := hits()
	t.equal(found, [], "no developer word in a player string")
	# The other branch: the scanner does catch a banned word.
	var probe := RegEx.create_from_string("(?i)\\b(%s)\\b" % "|".join(BANNED))
	t.truth(probe.search("The foreign ledger is not ready.") != null, "the check would catch the old wording")
	t.truth(probe.search("Foreign relations are not ready yet.") == null, "and passes the new wording")
	quit(t.finish())
