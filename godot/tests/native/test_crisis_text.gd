extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const STATEMENT_KEYS := ["backs", "claims", "wins", "loses", "defects", "welcomes"]
const DISPATCH_FIELDS := {
	"world_crisis_border": {"a": "Drevnia", "b": "Marisca"},
	"world_crisis_trade": {"a": "Haravan", "b": "Turaz"},
	"world_crisis_war": {"a": "Drevnia", "b": "Marisca"},
	"world_crisis_defused": {"a": "Qadir", "b": "Solheim"},
	"world_crisis_backed": {"power": "Krasova", "side": "Haravan", "other": "Turaz"},
	"world_crisis_won": {"winner": "Drevnia", "loser": "Marisca"},
	"world_defection": {"country": "Kalvia", "from": "The Concert", "to": "Krasova", "leader": "Pavel Orlin"},
}


func _test_every_statement_has_three_plain_lines(t) -> void:
	for stance in LeaderSim.STANCES:
		for key in STATEMENT_KEYS:
			var pool: Array = LeaderSim.statements().get("%s_%s" % [key, stance], [])
			t.equal(pool.size(), 3, "%s_%s has three lines" % [key, stance])
			for said in pool:
				var text := String(said).format({"target": "Marisca"})
				t.truth(not text.contains("{") and not text.contains("}"), "%s_%s fills (%s)" % [key, stance, text])
				t.truth(text.length() <= 60 and text.ends_with("."), "%s_%s is one short sentence (%s)" % [key, stance, text])
				t.truth(not text.contains("—"), "%s_%s has no dash" % [key, stance])


func _test_every_dispatch_has_three_variants_and_its_marker(t) -> void:
	for key in DISPATCH_FIELDS:
		var fields: Dictionary = DISPATCH_FIELDS[key]
		var pool: Array = Voice.templates().get(key, [])
		t.equal(pool.size(), 3, "%s has three variants" % key)
		var marker := String(Voice.markers().get(key, "")).format(fields)
		t.truth(marker != "", "%s has a marker" % key)
		for variant in pool:
			var text := String(variant).format(fields)
			t.truth(not text.contains("{") and text.length() <= 90, "%s fills and fits (%s)" % [key, text])
			t.truth(text.findn(marker) >= 0, "%s carries its marker (%s)" % [key, text])


func _test_the_front_page_can_print_each_story(t) -> void:
	var samples: Dictionary = ContentRepository.load_all()["catalogs"]["press_templates"]["sample_fields"]
	for key in DISPATCH_FIELDS:
		t.truth(Press.headlines().has(key) and not (Press.headlines()[key] as Array).is_empty(), "%s has a headline" % key)
		t.truth(not (Press.leads().get(key, []) as Array).is_empty(), "%s has a lead" % key)
		t.truth(samples.has(key), "%s documents its fields" % key)
		for template in Press.headlines()[key] + Press.leads()[key]:
			t.truth(not String(template).format(samples[key]).contains("{"), "%s fills from its documented fields (%s)" % [key, template])


func _test_the_stories_rank_as_the_owner_would_read_them(t) -> void:
	var d: Dictionary = Press.DRAMA
	t.truth(d["world_crisis_war"] > d["power_sanction"], "a war outranks a sanction")
	t.truth(d["world_crisis_war"] > d["world_defection"] and d["world_defection"] > d["world_crisis_won"], "war, then a defection, then the result")
	t.truth(d["world_crisis_won"] > d["world_crisis_border"] and d["world_crisis_border"] > d["world_crisis_trade"], "a border over a trade war")
	t.truth(d["world_crisis_trade"] > d["world_crisis_backed"] and d["world_crisis_backed"] > d["world_crisis_defused"], "backing over a quiet end")
	t.truth(d["world_crisis_defused"] > d["world_deliberates"], "and all of it over a weighed plan")
	t.truth(d["leader_coup"] > d["world_crisis_war"], "a coup at home still leads")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_statement_has_three_plain_lines(t)
	_test_every_dispatch_has_three_variants_and_its_marker(t)
	_test_the_front_page_can_print_each_story(t)
	_test_the_stories_rank_as_the_owner_would_read_them(t)
	quit(t.finish())
