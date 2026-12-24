extends SceneTree

## A programme names the parties it helps and the
## ones it costs, from the catalogue's own signs, only where the region counts
## the party (RegionsSim shifts nobody else), and says nothing when it moves none.

const T = preload("res://scripts/native/testing/test_support.gd")

const PARTIES := {
	"liberal_democrats": "Liberal Democrats", "national_conservatives": "Conservatives",
	"social_democrats": "Social Democrats", "agrarian_union": "Agrarian Union", "workers_front": "Workers' Front",
}


func _factions() -> Array:
	var out: Array = []
	for id: String in PARTIES:
		# The real rows carry a long name too; the short one is what is shown.
		out.append({"id": id, "name": "The " + PARTIES[id] + " of Ardenia", "short_name": PARTIES[id]})
	return out


## A region row counting every party but `except`.
func _region(except := "") -> Dictionary:
	var support := {}
	for id: String in PARTIES:
		if id != except:
			support[id] = 0.2
	return {"id": "anera", "party_support": support}


## The catalogue's parties for `program` with a positive (or negative) move, as shown names.
func _moved(program: String, sign: float) -> Array:
	var deltas: Dictionary = RegionsSim._program_definitions()[program].get("regional_support_deltas", {})
	var out: Array = []
	for id: String in deltas:
		if float(deltas[id]) * sign > 0.0:
			out.append(id)
	return out


func _initialize() -> void:
	var t := T.new()
	var definitions := RegionsSim._program_definitions()
	t.truth(definitions.size() >= 10, "sanity: the catalogue's programmes load (%d)" % definitions.size())

	# Both signs: public works builds two parties and costs a rival.
	var rising := _moved("public_works", 1.0)
	var falling := _moved("public_works", -1.0)
	t.truth(rising.size() >= 2 and falling.size() == 1, "sanity: public works raises two parties and costs one rival (%s / %s)" % [rising, falling])
	var works := ProgrammeParties.of("public_works", _region(), _factions())
	t.equal(works["helps"].size(), rising.size(), "it names each party it raises (%s)" % [works["helps"]])
	for id: String in rising:
		t.truth(works["helps"].has(PARTIES[id]), "%s is named as helped" % PARTIES[id])
	t.equal(works["costs"], [PARTIES[falling[0]]], "and the rival it costs (%s)" % [works["costs"]])
	var deltas: Dictionary = definitions["public_works"]["regional_support_deltas"]
	var biggest: String = rising.reduce(func(a: String, b: String) -> String: return a if float(deltas[a]) >= float(deltas[b]) else b)
	t.equal(works["helps"][0], PARTIES[biggest], "the party it helps most comes first")
	var sentence := ProgrammeParties.sentence(works)
	t.truth(sentence.begins_with("Helps ") and sentence.contains(" here. Costs ") and sentence.ends_with("."), "the card reads helped, then cost (%s)" % sentence)
	for id: String in rising:
		t.truth(sentence.find(PARTIES[id]) < sentence.find("Costs "), "%s is on the helped side" % PARTIES[id])
	t.truth(sentence.find(PARTIES[falling[0]]) > sentence.find("Costs "), "%s is on the cost side" % PARTIES[falling[0]])
	var done := ProgrammeParties.sentence(works, true)
	t.truth(done.begins_with("Raised support for ") and done.contains("; ") and done.ends_with(" lost ground."), "once finished it says what was raised and who lost (%s)" % done)
	t.truth(not done.contains("Helps") and not done.contains("Costs"), "in the past tense")

	# Only helps: no cost clause at all.
	var kind := ProgrammeParties.of("administrative_deployment", _region(), _factions())
	t.truth(not kind["helps"].is_empty() and kind["costs"].is_empty(), "a programme that costs nobody lists no cost (%s)" % [kind])
	var plain := ProgrammeParties.sentence(kind)
	t.truth(plain.begins_with("Helps ") and not plain.contains("Costs"), "and its line has none (%s)" % plain)
	t.truth(not ProgrammeParties.sentence(kind, true).contains("lost ground"), "nor does the finished line")

	# RegionsSim shifts only the parties a region counts: a rival the region does
	# not list is not named as losing anything here, nor a helped party it lacks.
	var without := ProgrammeParties.of("public_works", _region(falling[0]), _factions())
	t.truth(without["costs"].is_empty() and without["helps"] == works["helps"], "a party the region does not count is left out (%s)" % [without])
	t.truth(not ProgrammeParties.sentence(without).contains("Costs"), "so the line does not name it")
	var lacking := ProgrammeParties.of("public_works", _region(rising[0]), _factions())
	t.truth(not lacking["helps"].has(PARTIES[rising[0]]) and lacking["helps"].size() == rising.size() - 1, "nor a helped party it lacks (%s)" % [lacking])
	# No party row at all: nothing to filter by, so the catalogue's parties stand.
	t.equal(ProgrammeParties.of("public_works", {"id": "anera"}, _factions()), works, "a row without party support is not filtered")

	# Names: the short one, falling back to the long one; a party the snapshot
	# does not know is skipped (the line never shows an id).
	var long_only: Array = [{"id": "agrarian_union", "name": "Agrarian Union of Ardenia"}]
	t.equal(ProgrammeParties.of("land_survey", _region(), long_only)["helps"], ["Agrarian Union of Ardenia"] as Array, "a row with no short name shows its name")
	t.equal(ProgrammeParties.of("land_survey", _region(), []), {"helps": [], "costs": []}, "no faction rows, no names")
	t.equal(ProgrammeParties.sentence({"helps": [], "costs": []}), "", "a programme that moves nobody says nothing")
	t.equal(ProgrammeParties.sentence({"helps": [], "costs": []}, true), "", "finished or not")
	t.equal(ProgrammeParties.sentence(ProgrammeParties.of("not_a_programme", _region(), _factions())), "", "an unknown programme says nothing")

	# The wording at its edges.
	t.equal(ProgrammeParties.sentence({"helps": ["A"], "costs": []}), "Helps A here.", "one party helped")
	t.equal(ProgrammeParties.sentence({"helps": ["A", "B", "C"], "costs": []}), "Helps A, B and C here.", "three helped")
	t.equal(ProgrammeParties.sentence({"helps": [], "costs": ["C"]}), "Costs C here.", "a cost alone says where")
	t.equal(ProgrammeParties.sentence({"helps": ["A", "B"], "costs": ["C", "D"]}), "Helps A and B here. Costs C and D.", "both")
	t.equal(ProgrammeParties.sentence({"helps": [], "costs": ["C"]}, true), "C lost ground here.", "finished, a cost alone")
	t.equal(ProgrammeParties.sentence({"helps": ["A"], "costs": ["C", "D"]}, true), "Raised support for A here; C and D lost ground.", "finished, both")

	# Every programme in the catalogue: each party it moves is named, once.
	for id: String in definitions:
		var parties := ProgrammeParties.of(id, _region(), _factions())
		var named: Array = parties["helps"] + parties["costs"]
		t.equal(named.size(), _moved(id, 1.0).size() + _moved(id, -1.0).size(), "%s: each party it moves is named once (%s)" % [id, named])
	quit(t.finish())
