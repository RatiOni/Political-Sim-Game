extends SceneTree

## Every country has a well-formed flag: a 24x9 grid whose keys all resolve.

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var flags := FlagView.all()
	var dir := DirAccess.open("res://data/native/countries")
	for file in dir.get_files():
		if file.ends_with(".json"):
			var id := file.get_basename()
			_check(flags.has(id), "flag exists for %s" % id)
	for org in ["isf", "concert", "meridian", "union"]:
		_check(flags.has(org), "flag exists for organisation %s" % org)
	for id in flags:
		var f: Dictionary = flags[id]
		var rows: Array = f.get("rows", [])
		_check(rows.size() == 9, "%s has 9 rows" % id)
		var keys_ok := true
		var width_ok := true
		for row in rows:
			width_ok = width_ok and String(row).length() == 24
			for key in row:
				keys_ok = keys_ok and f.legend.has(key)
		_check(width_ok, "%s rows are 24 wide" % id)
		_check(keys_ok, "%s legend covers every key" % id)
		for key in f.legend:
			var entry: Array = f.legend[key]
			_check(entry.size() == 2 and Color.html_is_valid(entry[1]), "%s/%s is [glyph, colour]" % [id, key])
	print("%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: %s" % what)
