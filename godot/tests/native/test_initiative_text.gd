extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const SAMPLE := {"label": "Trade agreement", "country": "Hanlin", "months": 6, "leader": "Zhu Rongjian", "target": "Krasova",
	"minister": "Dmitri Koval", "loyalty": 50, "lost": 9, "load": 95, "pace": 88, "reason": "no reason", "count": 2,
	"needed": 30, "trust": 62}


func _test_every_line_formats_cleanly(t) -> void:
	for key in InitiativeSim.catalog().get("lines", {}):
		var text := InitiativeSim.line(String(key), SAMPLE)
		t.truth(not text.contains("{") and not text.contains("}"), "%s has no stray brace (%s)" % [key, text])
		t.truth(text.length() <= 120, "%s fits a line (%d characters)" % [key, text.length()])


func _test_labels_and_blurbs_are_short_and_plain(t) -> void:
	var rows: Array = []
	for kind in InitiativeSim.KINDS:
		rows.append([kind, InitiativeSim.spec(kind)])
	for kind in InitiativeSim.catalog().get("terms", {}):
		for terms in InitiativeSim.catalog()["terms"][kind]:
			rows.append(["%s/%s" % [kind, terms], InitiativeSim.spec(String(kind), String(terms))])
	for row in rows:
		var s: Dictionary = row[1]
		t.truth(String(s.get("label", "")).length() <= 34 or not s.has("label"), "%s: the label is short" % row[0])
		t.truth(not s.has("blurb") or (String(s["blurb"]).length() <= 110 and String(s["blurb"]).ends_with(".")), "%s: the blurb is one short sentence" % row[0])
		t.truth(not String(s.get("label", "")).contains("—"), "%s: no dash in a label (the price is added after it)" % row[0])


func _test_statements_cover_the_new_verbs(t) -> void:
	for stance in LeaderSim.STANCES:
		for key in ["signed", "lent", "guaranteed"]:
			var pool: Array = LeaderSim.statements().get("%s_%s" % [key, stance], [])
			t.equal(pool.size(), 3, "%s_%s has three lines" % [key, stance])
			for said in pool:
				t.truth(not String(said).format({"target": "Ardenia"}).contains("{"), "%s_%s formats (%s)" % [key, stance, said])
	for verb in ["trade_agreement", "foreign_loan", "defense_pact"]:
		t.truth(LeaderSim.VERB_SPOKEN.has(verb), "a leader answers a finished %s" % verb)


func _test_the_wire_pools_are_written(t) -> void:
	for key in ["government_foreign_improve", "government_foreign_cool"]:
		t.equal((Voice.templates().get(key, []) as Array).size(), 3, "%s has three variants" % key)


func _test_no_gas_is_left_in_the_orientation_table(t) -> void:
	for figure in OrientationRows.FIGURES:
		t.truth(not String(figure[3]).to_lower().contains("gas") and not String(figure[3]).to_lower().contains("heating"), "%s no longer talks about gas (%s)" % [figure[0], figure[3]])


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_line_formats_cleanly(t)
	_test_labels_and_blurbs_are_short_and_plain(t)
	_test_statements_cover_the_new_verbs(t)
	_test_the_wire_pools_are_written(t)
	_test_no_gas_is_left_in_the_orientation_table(t)
	quit(t.finish())
