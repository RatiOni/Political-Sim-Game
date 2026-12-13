extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var lore: Dictionary = ContentRepository.load_all().get("lore", {})
	t.truth(not lore.is_empty(), "the lore loads")
	var sections: Array = CodexModel.sections(lore)
	var names: Array = sections.map(func(s): return s["name"])
	t.equal(names, ["History", "Places", "Peoples", "Institutions", "Economy", "Parties", "Figures"], "seven sections in reading order")
	for section in sections:
		t.truth(section["entries"].size() >= 3, "%s has entries (%d)" % [section["name"], section["entries"].size()])
		for entry in section["entries"]:
			t.truth(String(entry["title"]).length() > 2 and String(entry["body"]).length() > 20, "%s / %s reads as an entry" % [section["name"], entry["title"]])
			t.truth(not String(entry["title"]).contains("_"), "%s is titled, not an id" % entry["title"])
	var history: Array = sections[0]["entries"]
	t.truth(String(history[0]["title"]).contains("Terzhan"), "history opens at the beginning")
	var figures: Array = sections[6]["entries"]
	t.truth(figures.any(func(e): return String(e["title"]).begins_with("Dorin Vasca")), "a figure is titled by name")
	t.equal(CodexModel.sections({}), [], "no lore, no codex")
	quit(t.finish())
