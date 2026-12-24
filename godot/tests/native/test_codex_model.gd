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
	t.equal(names.slice(0, 7), ["History", "Places", "Peoples", "Institutions", "Economy", "Parties", "Figures"], "seven sections in reading order")
	t.truth(names.size() == 7 or names[7] == "Glossary", "and the glossary after them, once its file exists (%s)" % [names])
	for section in sections.slice(0, 7):
		t.truth(section["entries"].size() >= 3, "%s has entries (%d)" % [section["name"], section["entries"].size()])
		for entry in section["entries"]:
			t.truth(String(entry["title"]).length() > 2 and String(entry["body"]).length() > 20, "%s / %s reads as an entry" % [section["name"], entry["title"]])
			t.truth(not String(entry["title"]).contains("_"), "%s is titled, not an id" % entry["title"])
	var history: Array = sections[0]["entries"]
	t.truth(String(history[0]["title"]).contains("Terzhan"), "history opens at the beginning")
	var figures: Array = sections[6]["entries"]
	t.truth(figures.any(func(e): return String(e["title"]).begins_with("Dorin Vasca")), "a figure is titled by name")
	t.equal(CodexModel.sections({}), [], "no lore, no codex")

	# The glossary is {terms: [{name, body}]}: a section after Figures, its entries in the file's order.
	var with_terms := lore.duplicate()
	with_terms["glossary"] = {"terms": [{"name": "Approval", "body": "What the public thinks of the government."}, {"name": "PC", "body": "Political capital: what moves cost."}]}
	var glossary: Array = CodexModel.sections(with_terms).filter(func(s: Dictionary) -> bool: return s["id"] == "glossary")
	t.equal(glossary.size(), 1, "a glossary file adds one section")
	t.equal(glossary[0]["name"], "Glossary", "named Glossary")
	t.equal(glossary[0]["entries"], [{"title": "Approval", "body": "What the public thinks of the government."}, {"title": "PC", "body": "Political capital: what moves cost."}],
		"each term is an entry, in the file's order, however short its name")
	var without := lore.duplicate()
	without.erase("glossary")
	t.equal(CodexModel.sections(without).filter(func(s: Dictionary) -> bool: return s["id"] == "glossary"), [], "no glossary file, no glossary section")
	t.equal(CodexModel.sections(without).size(), 7, "and the other seven are untouched")
	quit(t.finish())
