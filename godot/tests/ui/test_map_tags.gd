extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var tags := ArdeniaMap.status_tags({
		"a": {"pressure": 0.9},
		"b": {"pressure": 0.5},
		"c": {"civil_war": true},
		"d": {"pressure": 0.1},
	})
	t.equal(tags["b"][0].size(), 3, "a tag carries text, colour and a critical flag")
	t.truth(not bool(tags["a"][0][2]) and tags["a"][0].size() == 4 and bool(tags["a"][0][3]), "unrest is filled, the strongest badge, but does not blink")
	t.truth(not bool(tags["b"][0][2]), "restlessness is outlined, not critical")
	t.truth(bool(tags["c"][0][2]), "armed conflict is the critical tag")
	t.equal(tags["d"].size(), 0, "a calm region carries no tag")
	var crowd := ArdeniaMap.status_tags({
		"p1": {"pressure": 0.95}, "p2": {"pressure": 0.9}, "p3": {"pressure": 0.8},
		"p4": {"pressure": 0.7}, "p5": {"pressure": 0.5}, "w": {"pressure": 0.4, "civil_war": true},
	})
	var chipped := 0
	for id in ["p1", "p2", "p3", "p4", "p5"]:
		chipped += 1 if not (crowd[id] as Array).is_empty() else 0
	t.equal(chipped, ArdeniaMap.PRESSURE_TAGS, "only the most pressed regions carry an unrest chip")
	t.truth(not (crowd["p1"] as Array).is_empty(), "the worst region keeps its chip")
	t.equal((crowd["p5"] as Array).size(), 0, "a less pressed region loses its chip when others are worse")
	t.truth(bool(crowd["w"][0][2]), "armed conflict is always tagged, whatever the pressure ranking")
	quit(t.finish())
