extends SceneTree

## Every front-page headline has a lead, and a lead only names fields the story
## carries: its headline's fields or its dispatch template's fields.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
## Keys the review asked for at least two lead wordings (18 November review, W1).
const DRAMATIC := ["election", "vote_passed", "vote_failed", "confidence_vote",
	"vasca_captured", "vasca_dead", "vasca_exiled", "vasca_isolated",
	"vetrenka_retaken", "vetrenka_rout", "vetrenka_settled", "vetrenka_offensive",
	"vetrenka_talks_failed", "vetrenka_partition", "vetrenka_backlash"]


static func _fields(template: String) -> Array:
	var out := []
	for m in RegEx.create_from_string("\\{(\\w+)\\}").search_all(template):
		out.append(m.get_string(1))
	return out


func _test_every_headline_key_has_a_lead(t) -> void:
	var missing := []
	for key in Press.headlines():
		if (Press.leads().get(key, []) as Array).is_empty():
			missing.append(key)
	t.equal(missing, [], "every headline key has at least one lead")
	t.truth(Press.leads().has("quiet"), "and the quiet month keeps its lead")


func _test_a_lead_names_only_fields_its_story_carries(t) -> void:
	var dispatch: Dictionary = Voice.templates()
	var samples: Dictionary = ContentRepository.load_all()["catalogs"]["press_templates"]["sample_fields"]
	var stray := []
	for key in Press.leads():
		var known := {}
		for f in samples.get(key, {}):
			known[f] = true
		for source in [Press.headlines().get(key, []), dispatch.get(key, [])]:
			for template in source:
				for f in _fields(String(template)):
					known[f] = true
		for lead in Press.leads()[key]:
			for f in _fields(String(lead)):
				if not known.has(f):
					stray.append("%s:{%s}" % [key, f])
	t.equal(stray, [], "no lead names a field its story does not carry")
	t.truth(_fields("{a} and {b}") == ["a", "b"], "and the field reader finds fields")


func _test_the_biggest_stories_have_two_wordings(t) -> void:
	var thin := []
	for key in DRAMATIC:
		if (Press.leads().get(key, []) as Array).size() < 2:
			thin.append(key)
	t.equal(thin, [], "the most dramatic stories have two or more leads")
	t.truth((Press.leads().get("programme_done", []) as Array).size() >= 1, "while the others need only one")


## L9: after an election, one lead names the law most felt and its region.
func _test_the_verdict_lead_names_law_and_region(t) -> void:
	var leads: Array = Press.leads().get("verdict_felt", [])
	t.truth(not leads.is_empty() and leads.all(func(l: String) -> bool: return _fields(l) == ["region", "law"] or _fields(l) == ["law", "region"]),
		"the verdict lead names exactly {law} and {region}")
	t.equal(_fields("Voters in {region} felt it."), ["region"], "and a lead missing {law} is told apart")


## L2 phase 1: the largest rebellion of a vote names the bloc leader who led it,
## from the six fields LawActions passes.
func _test_the_rebellion_names_its_leader(t) -> void:
	var allowed := ["leader", "count", "wing", "party", "direction", "bill"]
	var lines: Array = Voice.templates().get("vote_rebellion", []) + Press.leads().get("vote_rebellion", [])
	var bad := lines.filter(func(l: String) -> bool:
		return not l.contains("{leader}") or _fields(l).any(func(f: String) -> bool: return not allowed.has(f)))
	t.equal(bad, [], "every rebellion line names {leader} and uses only the passed fields")
	t.truth(not Press.headlines().get("vote_rebellion", []).is_empty(), "and the headline remains")
	t.equal(["{count} deputies vote on {bill}"].filter(func(l: String) -> bool: return not l.contains("{leader}")).size(), 1, "a line without the leader is caught")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_headline_key_has_a_lead(t)
	_test_a_lead_names_only_fields_its_story_carries(t)
	_test_the_biggest_stories_have_two_wordings(t)
	_test_the_verdict_lead_names_law_and_region(t)
	_test_the_rebellion_names_its_leader(t)
	quit(t.finish())
