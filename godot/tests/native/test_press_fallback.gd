extends SceneTree

## Review S7: a lead story with no lead text falls back to the dispatch's own
## text, so every headline key yields a non-empty front-page body.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var s: GameState = Fixtures._state("government", 424242)
	for key in Press.headlines():
		s.monthly_news = [{"key": key, "text": "Dispatch for %s." % key, "fields": {}}]
		t.truth(String(Press.front_page(s).lead.body).strip_edges() != "", "a lead for %s has a body" % key)
	# Both branches, whatever the catalogue holds: strip one key's lead text.
	var key: String = Press.headlines().keys()[0]
	s.monthly_news = [{"key": key, "text": "Dispatch.", "fields": {}}]
	var original: Dictionary = Press._templates
	Press._templates = original.duplicate(true)
	var leads: Dictionary = Press._templates["leads"]
	leads[key] = ["Lead text."]
	t.equal(String(Press.front_page(s).lead.body), "Lead text.", "a key with lead text keeps its lead")
	leads.erase(key)
	t.equal(String(Press.front_page(s).lead.body), "Dispatch.", "a key with no lead text shows its dispatch")
	leads[key] = [""]
	t.equal(String(Press.front_page(s).lead.body), "Dispatch.", "an empty lead text shows the dispatch too")
	Press._templates = original
	quit(t.finish())
