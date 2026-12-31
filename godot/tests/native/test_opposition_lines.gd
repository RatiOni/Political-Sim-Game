extends SceneTree
## L10 wording: the claim, court, favour and alternative lines are read from
## catalogs/opposition.json, with the English in OppositionSim.WORDS behind
## each key. Both branches of every line: the English when the catalogue has nothing, the
## catalogue's own line when it has one, through the same calls the player's screens make.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Loop = preload("res://tests/native/test_opposition_loop.gd")
const SOURCES := ["res://scripts/native/sim/opposition_sim.gd", "res://scripts/native/actions/opposition_actions.gd"]
const PER_SIGNAL := ["claims.labels.", "claims.issues."]
const FIELDS := {"issue": "rising prices", "months": 3, "bloc": "The Grange"}
const SIGNAL := "inflation_pressure"


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_english_stands_behind_every_key(t)
	_test_a_written_line_wins_and_a_malformed_one_does_not(t)
	_test_every_key_asked_for_exists_and_none_is_left_unasked(t)
	_test_the_catalogue_holds_only_what_the_code_reads(t)
	_test_the_player_reads_english_without_a_catalogue(t)
	_test_the_player_reads_the_catalogue_when_it_has_one(t)
	quit(t.finish())


## The shipped catalogue is read-only, so a case swaps in an editable copy of it with `edit`
## applied to its "catalogs", and puts the original back afterwards (the returned dictionary).
static func _swap(edit: Callable) -> Dictionary:
	ContentRepository.load_all()
	var shipped: Dictionary = ContentRepository._shipped_cache
	var copy: Dictionary = shipped.duplicate(true)
	edit.call(copy["catalogs"])
	ContentRepository._shipped_cache = copy
	return shipped


static func _fields_of(text: String) -> Array:
	var found := []
	for hit in RegEx.create_from_string("\\{(\\w+)\\}").search_all(text):
		if not found.has(hit.get_string(1)):
			found.append(hit.get_string(1))
	found.sort()
	return found


## "a.b.c" -> value in a nested dictionary (and the dotted leaves of one, see _leaves).
static func _put(root: Dictionary, path: String, value: String) -> void:
	var parts := path.split(".")
	var node := root
	for i in range(parts.size() - 1):
		if not node.has(parts[i]):
			node[parts[i]] = {}
		node = node[parts[i]]
	node[parts[parts.size() - 1]] = value


static func _leaves(node: Variant, path := "") -> Dictionary:
	var out := {}
	if node is Dictionary:
		for key in node:
			if String(key).begins_with("_"):
				continue  # "_note": documentation, not a line
			out.merge(_leaves(node[key], String(key) if path == "" else "%s.%s" % [path, key]))
	else:
		out[path] = node
	return out


## Every line stamped with its own key and fields, so a wrong key read cannot pass.
static func _stamped() -> Dictionary:
	var catalogue := {}
	for key in OppositionSim.WORDS:
		var holes := " ".join(_fields_of(String(OppositionSim.WORDS[key])).map(func(f: String) -> String: return "{%s}" % f))
		_put(catalogue, key, ("S:%s %s" % [key, holes]).strip_edges())
	for id in _signals():
		_put(catalogue, "claims.labels." + id, "S:label:%s" % id)
		_put(catalogue, "claims.issues." + id, "S:issue:%s" % id)
	return catalogue


static func _stamp(key: String, fields := {}) -> String:
	return String(_leaves(_stamped())[key]).format(fields)


static func _signals() -> Array:
	var ids := []
	for move in MonthlyMoves.DEFINITIONS:
		if not ids.has(String(move["signal"])):
			ids.append(String(move["signal"]))
	return ids


func _test_english_stands_behind_every_key(t) -> void:
	var original := _swap(func(c: Dictionary) -> void: c.erase("opposition"))
	for key in OppositionSim.WORDS:
		var said := OppositionSim.words(key, FIELDS)
		t.truth(said != "", "%s has English" % key)
		t.truth(not said.contains("{"), "%s fills from the fields its call supplies" % key)
		t.equal(said, String(OppositionSim.WORDS[key]).format(FIELDS), "%s is the English line" % key)
	t.equal(OppositionSim.claim_label(SIGNAL), "Your issue: inflation pressure", "a claim with no written label reads from its signal")
	t.equal(OppositionSim.claim_issue(SIGNAL), "inflation pressure", "and its issue phrase too")
	t.equal(OppositionSim.words("not.a.key", FIELDS), "", "a key nobody knows is empty, not an error")
	ContentRepository._shipped_cache = original


func _test_a_written_line_wins_and_a_malformed_one_does_not(t) -> void:
	var original := _swap(func(c: Dictionary) -> void:
		c["opposition"] = {"claims": {"labels": {SIGNAL: "Label!"}, "issues": {SIGNAL: "prices"}, "counter": "Moves on {issue}."},
			"court": {"reasons": {"cooldown_many": "{months} more"}, "messages": {"heard": ["not", "a", "string"]}}})
	t.equal(OppositionSim.claim_label(SIGNAL), "Label!", "a written label wins")
	t.equal(OppositionSim.claim_issue(SIGNAL), "prices", "a written issue wins")
	t.equal(OppositionSim.claim_label("household_hardship"), "Your issue: household hardship", "a signal it does not name keeps the English")
	t.equal(OppositionSim.words("claims.counter", {"issue": "prices"}), "Moves on prices.", "a written line is filled from its fields")
	t.equal(OppositionSim.words("court.reasons.cooldown_many", {"months": 3}), "3 more", "in a nested group")
	t.equal(OppositionSim.words("court.reasons.cooldown_one"), String(OppositionSim.WORDS["court.reasons.cooldown_one"]),
		"a key its group lacks keeps the English")
	t.equal(OppositionSim.words("court.messages.heard", {"bloc": "X"}), "X listens to your approach.",
		"a value that is not text is ignored")
	t.equal(OppositionSim.words("favour.messages.called_in"), String(OppositionSim.WORDS["favour.messages.called_in"]),
		"a group the catalogue lacks altogether keeps the English")
	ContentRepository._shipped_cache = original


## Every dotted key the two files ask for is a key in WORDS (or a per-signal prefix), and every key in
## WORDS is asked for somewhere: the table and the code cannot drift apart.
func _test_every_key_asked_for_exists_and_none_is_left_unasked(t) -> void:
	var asked := {}
	var literal := RegEx.create_from_string("\"((?:claims|court|favour|results)\\.[a-z_.]+)\"")
	for path in SOURCES:
		var text := FileAccess.get_file_as_string(path)
		var table := text.find("const WORDS := {")  # the table lists every key, so it is not a call
		if table >= 0:
			text = text.substr(0, table) + text.substr(text.find("\n}", table) + 2)
		for hit in literal.search_all(text):
			asked[hit.get_string(1)] = true
	var missing := []
	for key in asked:
		if not (OppositionSim.WORDS.has(key) or PER_SIGNAL.has(key)):
			missing.append(key)
	var unasked := []
	for key in OppositionSim.WORDS:
		if not asked.has(key):
			unasked.append(key)
	t.equal(missing, [], "every line the code asks for is in the English table")
	t.equal(unasked, [], "and every line in the table is asked for")
	t.truth(asked.size() > PER_SIGNAL.size(), "the check found the calls (%d keys)" % asked.size())


## If the shipped catalogue has opposition.json, it holds only keys the code reads, uses only the fields each
## call supplies, and covers every claimable signal; without it, the English above is the whole of the words.
func _test_the_catalogue_holds_only_what_the_code_reads(t) -> void:
	var written: Variant = ContentRepository.load_all().get("catalogs", {}).get("opposition", null)
	if written == null:
		t.truth(true, "no opposition.json yet: the English stands")
	else:
		var leaves := _leaves(written)
		var stray := []
		for path in leaves:
			var english := ""
			if OppositionSim.WORDS.has(path):
				english = String(OppositionSim.WORDS[path])
			elif not PER_SIGNAL.any(func(p: String) -> bool: return path.begins_with(p) and _signals().has(path.substr(p.length()))):
				stray.append(path)
				continue
			for field in _fields_of(String(leaves[path])):
				if not _fields_of(english).has(field):
					stray.append("%s uses {%s}" % [path, field])
		t.equal(stray, [], "opposition.json holds only lines the game reads, with only the fields each call supplies")
		var uncovered := []
		for id in _signals():
			for prefix in PER_SIGNAL:
				if not leaves.has(prefix + id):
					uncovered.append(prefix + id)
		t.equal(uncovered, [], "and a label and an issue for every claimable signal")
		var gaps := []
		for key in OppositionSim.WORDS:
			if not leaves.has(key):
				gaps.append(key)
		t.equal(gaps, [], "and every other line")
	var edited := _swap(func(c: Dictionary) -> void:
		c["opposition"] = {"_note": "x", "claims": {"labels": {"bogus": "x"}}, "court": {"reasons": {"cooldown_one": "{months} left", "nope": "x"}}})
	var leaves2 := _leaves(ContentRepository.load_all()["catalogs"]["opposition"])
	t.equal(leaves2.keys(), ["claims.labels.bogus", "court.reasons.cooldown_one", "court.reasons.nope"], "the leaf walk skips notes and finds the rest")
	ContentRepository._shipped_cache = edited


## Through the calls the screens make, with no catalogue: the English, filled from the real figures.
func _test_the_player_reads_english_without_a_catalogue(t) -> void:
	var original := _swap(func(c: Dictionary) -> void: c.erase("opposition"))
	_play(t, "English", func(key: String, fields: Dictionary) -> String: return String(OppositionSim.WORDS[key]).format(fields),
		func(id: String) -> String: return "Your issue: %s" % id.replace("_", " "),
		func(id: String) -> String: return id.replace("_", " "))
	ContentRepository._shipped_cache = original


## With a catalogue that stamps every line, the same calls read it, line for line.
func _test_the_player_reads_the_catalogue_when_it_has_one(t) -> void:
	var original := _swap(func(c: Dictionary) -> void: c["opposition"] = _stamped())
	_play(t, "catalogue", func(key: String, fields: Dictionary) -> String: return _stamp(key, fields),
		func(id: String) -> String: return "S:label:%s" % id,
		func(id: String) -> String: return "S:issue:%s" % id)
	ContentRepository._shipped_cache = original


## The player's calls, each asserted against what the line should say. `said` is the line for a key and
## its fields; `label` and `issue` are the per-signal rows.
func _play(t, where: String, said: Callable, label: Callable, issue: Callable) -> void:
	# The desk's claim rows and the government's counter.
	var state := Loop._state()
	state.opposition.claims = {SIGNAL: {"weight": 1.0, "last_turn": 0}}
	var rows := OppositionSim.claim_rows(state)
	t.equal(String(rows[0]["label"]), label.call(SIGNAL), "%s: the claim row's label" % where)
	var notes: Array[String] = []
	state.turn = OppositionSim.COUNTER_CADENCE
	OppositionSim._counter(state, notes)
	t.equal(notes, [said.call("claims.counter", {"issue": issue.call(SIGNAL)})], "%s: the counter line names the issue" % where)
	# Courting: a bloc that listens, one that refuses, then the cooldown in months and in one month.
	var court := Loop._state()
	var w := Loop._ruling_wing(court)
	CauseLedger.set_value(court, w, "loyalty", BlocLeaders.LOYAL_ABOVE, CauseLedger.cause("event", "event_effect"))
	var heard := OppositionActions.court_bloc(court, w.id)
	t.equal(String(heard["message"]), said.call("court.messages.heard", {"bloc": w.name}), "%s: a bloc that listens" % where)
	t.equal(OppositionActions.court_reason(court, w.id),
		said.call("court.reasons.cooldown_many", {"months": OppositionActions.COURT_COOLDOWN}), "%s: courted again at once" % where)
	court.turn += OppositionActions.COURT_COOLDOWN - 1
	t.equal(OppositionActions.court_reason(court, w.id), said.call("court.reasons.cooldown_one", {}), "%s: one month left" % where)
	var loyal := Loop._state()
	var lw := Loop._ruling_wing(loyal)
	CauseLedger.set_value(loyal, lw, "loyalty", BlocLeaders.LOYAL_ABOVE + 0.1, CauseLedger.cause("event", "event_effect"))
	t.equal(String(OppositionActions.court_bloc(loyal, lw.id)["message"]), said.call("court.messages.refused", {"bloc": lw.name}),
		"%s: a bloc that refuses" % where)
	var own := OppositionSim.own_party(court)
	t.equal(OppositionActions.court_reason(court, own.wings[0].id), said.call("court.reasons.not_governing", {}), "%s: your own party's bloc" % where)
	# Calling a favour in, and every way it can be refused.
	var favours := Loop._state()
	var fw := Loop._ruling_wing(favours)
	t.equal(OppositionActions.call_in_reason(favours, fw.id, "nonsense"), said.call("favour.reasons.unknown_vote", {}), "%s: an unknown vote" % where)
	t.equal(OppositionActions.call_in_reason(favours, fw.id, "confidence"), said.call("favour.reasons.owes_nothing", {}), "%s: a bloc owing nothing" % where)
	favours.opposition.courted[fw.id] = {"last_turn": favours.turn, "favour": "owed", "called_on": ""}
	t.equal(OppositionActions.call_in_reason(favours, fw.id, "bill"), said.call("favour.reasons.no_bill", {}), "%s: no government bill" % where)
	t.equal(String(OppositionActions.call_in_courted(favours, fw.id, "confidence")["message"]), said.call("favour.messages.called_in", {}),
		"%s: calling the favour in" % where)
	t.equal(OppositionActions.call_in_reason(favours, fw.id, "confidence"), said.call("favour.reasons.already_called", {}), "%s: called in twice" % where)
	var governing := Loop._state("government")
	t.equal(OppositionActions.call_in_reason(governing, fw.id, "confidence"), said.call("favour.reasons.not_opposition", {}), "%s: in government" % where)
	# The alternative's test: held, exposed, and revised.
	var strong := Loop._state()
	strong.opposition.credibility = OppositionSim.ALTERNATIVE_BAR
	t.equal(OppositionSim.run_event(strong, "opposition_alternative_holds"), said.call("results.holds", {}), "%s: the costings hold" % where)
	var weak := Loop._state()
	weak.opposition.credibility = OppositionSim.ALTERNATIVE_BAR - 0.1
	t.equal(OppositionSim.run_event(weak, "opposition_alternative_holds"), said.call("results.fails", {}), "%s: the costings fail" % where)
	t.equal(OppositionSim.run_event(Loop._state(), "opposition_alternative_revised"), said.call("results.revised", {}), "%s: revised quietly" % where)
