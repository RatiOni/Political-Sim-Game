extends SceneTree

## Review S12: content loading. A failed load of the shipped content is kept and
## returned at once, not re-read on every call; a good load is shared. Both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _files(dir: String) -> Array:
	var out: Array = []
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(sub)))
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var first := ContentRepository.load_all()
	t.truth(not first.has("error"), "sanity: the shipped content loads")
	t.truth(is_same(first, ContentRepository.load_all()), "a good load is shared, not read again")
	# A failure is kept: with one recorded, load_all returns it without reading the files.
	var good := ContentRepository._shipped_cache
	ContentRepository._shipped_cache = {}
	ContentRepository._shipped_failure = {"error": "probe failure"}
	var started := Time.get_ticks_usec()
	var failed := ContentRepository.load_all()
	var spent := Time.get_ticks_usec() - started
	t.equal(failed, {"error": "probe failure"}, "a recorded failure is returned as it is")
	t.truth(spent < 2000, "at once, without reading the files again (%d us)" % spent)
	ContentRepository._shipped_failure = {}
	ContentRepository._shipped_cache = good
	t.truth(is_same(ContentRepository.load_all(), first), "and with no failure recorded the shared load comes back")
	# A real failure, from a broken root, is reported (other roots are not cached).
	var root := "user://s12_broken_content/"
	DirAccess.make_dir_recursive_absolute(root)
	var f := FileAccess.open(root.path_join("catalog_manifest.json"), FileAccess.WRITE)
	f.store_string("{\"files\": [\"catalogs/missing.json\"]}")
	f.close()
	t.truth(ContentRepository.load_all(root).has("error"), "a missing file fails the load with an error")
	DirAccess.remove_absolute(root.path_join("catalog_manifest.json"))
	DirAccess.remove_absolute(root)
	# guide.json and flags.json come through the loader, and no script reads content by its own path.
	var catalogs: Dictionary = first["catalogs"]
	t.truth(catalogs.has("guide") and catalogs.has("flags"), "the guide and the flags are in the loaded content")
	t.truth(not (first["manifest"] as Dictionary).has("id_counts"), "the manifest has no unchecked counts")
	var direct := RegEx.create_from_string("\"res://data/native/[^\"]*[.]json\"")
	var found: Array = []
	for dir in ["res://scripts/native", "res://scripts/ui"]:
		for path in _files(dir):
			if direct.search(FileAccess.get_file_as_string(path)) != null:
				found.append(path)
	t.equal(found, [], "no script loads a content file by its own path")
	t.truth(direct.search("const P := \"res://data/native/flags.json\"") != null, "the scan would catch one")
	quit(t.finish())
