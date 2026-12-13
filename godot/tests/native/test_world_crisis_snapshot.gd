extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")


func _test_an_empty_world_has_empty_sections(t) -> void:
	var state := Fixture.state()
	var snap := NativeGameScript._build_snapshot(state)
	t.truth(snap.has("world_crises") and snap.has("defections"), "the snapshot carries both sections")
	t.equal(snap["world_crises"], {"open": [], "recent": [], "marks": {}, "counts": {"started": 0, "open": 0}}, "no crises: empty lists")
	t.equal(snap["defections"], {"recent": [], "count": 0, "flash": {}}, "no defections: empty lists")


func _test_an_open_crisis_has_every_field(t) -> void:
	var state := Fixture.state()
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["months"] = 1
	row["backs"] = {"krasova": "a", "concert": "b", "kalvia": "b"}
	row["last_statement"] = {"speaker": "A Leader", "text": "We will not give an inch."}
	var open: Array = WorldCrisisModel.crises(state)["open"]
	t.equal(open.size(), 1, "one open crisis")
	var c: Dictionary = open[0]
	t.equal([c["kind"], c["kind_label"]], ["war", "War"], "kind and its label")
	t.equal([c["a_id"], c["a_name"], c["b_id"], c["b_name"]], ["drevnia", "Drevnia", "marisca", "Marisca"], "both sides, by id and name")
	t.equal([c["month"], c["months_total"]], [2, WorldCrisisSim.war_months(state, row)], "month 2 of the war's length")
	t.near(float(c["progress"]), 1.0 / float(c["months_total"]), 1e-9, "progress is the months done over the total")
	t.near(float(c["strength_a"]), CrisisStrength.share_of_a(state, row), 1e-9, "a's share of the strength is read from CrisisStrength")
	t.equal(c["backers_a"], [{"id": "krasova", "name": "Krasova", "power": true}], "side a's backers, with names")
	t.equal(c["backers_b"], [{"id": "concert", "name": "The Concert", "power": true}, {"id": "kalvia", "name": "Kalvia", "power": false}], "side b's, powers flagged, sorted by id")
	t.equal(c["statement"], {"speaker": "A Leader", "text": "We will not give an inch."}, "the last statement")
	t.equal([c["touches_player"], c["player_side"]], [false, ""], "it does not touch the player yet")
	t.equal(c["text"], "War: Drevnia against Marisca. Month 2 of %d." % c["months_total"], "one plain line")
	row["kind"] = "trade"
	t.equal(WorldCrisisModel.crises(state)["open"][0]["text"], "Trade war: Drevnia and Marisca. Month 2 of 5.", "a trade war reads with 'and'")
	row["touched"] = true
	row["player_side"] = "b"
	var touched: Dictionary = WorldCrisisModel.crises(state)["open"][0]
	t.equal([touched["touches_player"], touched["player_side"]], [true, "b"], "and when it touches Ardenia, it says so")
	row["backs"] = {state.country.id: "a"}
	t.equal(WorldCrisisModel.crises(state)["open"][0]["backers_a"], [{"id": state.country.id, "name": state.country.name, "power": false}], "Ardenia appears under its own name")


func _test_marks_name_both_countries(t) -> void:
	var state := Fixture.state()
	Fixture.open(state, "border", "drevnia", "marisca")
	var war := Fixture.open(state, "war", "haravan", "turaz")
	var marks: Dictionary = WorldCrisisModel.crises(state)["marks"]
	t.equal(marks.keys().size(), 4, "each of four countries is marked")
	t.equal([marks["drevnia"]["tag"], marks["drevnia"]["kind"], marks["drevnia"]["critical"], marks["drevnia"]["other_id"]], ["BORDER", "border", false, "marisca"], "a border mark points at the other country")
	t.equal([marks["turaz"]["tag"], marks["turaz"]["critical"], marks["turaz"]["other_id"], marks["turaz"]["crisis_id"]], ["WAR", true, "haravan", war["id"]], "only a war is critical, and the mark names its crisis")
	war["kind"] = "trade"
	t.equal(WorldCrisisModel.crises(state)["marks"]["haravan"]["tag"], "TRADE WAR", "a trade war has its own word")
	t.equal(WorldCrisisModel.crises(state)["counts"], {"started": 2, "open": 2}, "the counts")


func _test_recent_crises_read_newest_first(t) -> void:
	var state := Fixture.state()
	for i in range(8):
		state.foreign.crisis_log.append({"id": "crisis:%d" % i, "kind": "war" if i % 2 == 0 else "trade", "path": ["border"], "a": "drevnia", "b": "marisca",
			"started_turn": i, "ended_turn": i + 4, "outcome": ["a", "b", "draw", "defused"][i % 4],
			"winner": "drevnia" if i % 4 == 0 else ("marisca" if i % 4 == 1 else ""),
			"loser": "marisca" if i % 4 == 0 else ("drevnia" if i % 4 == 1 else ""), "player_side": "", "touched": false, "approach": "", "voiced": []})
	state.foreign.crisis_seq = 8
	var recent: Array = WorldCrisisModel.crises(state)["recent"]
	t.equal(recent.size(), WorldCrisisModel.RECENT, "six at most")
	t.equal(recent[0]["id"], "crisis:7", "newest first")
	var first: Dictionary = recent[1]
	t.equal([first["outcome"], first["winner_id"], first["winner_name"], first["loser_id"]], ["draw", "", "", ""], "a draw has no winner")
	t.equal(first["text"], "War: Drevnia and Marisca ended with no winner.", "and says so")
	t.equal(recent[3]["text"], "War: Drevnia won against Marisca.", "a win names the winner")
	t.equal(recent[2]["text"], "Trade war: Marisca won against Drevnia.", "side b can win")
	t.equal(recent[0]["text"], "Trade war: Drevnia and Marisca stepped back.", "a defused crisis stepped back")
	t.equal(WorldCrisisModel.crises(state)["counts"], {"started": 8, "open": 0}, "started counts every crisis ever opened")


func _test_defections_read_newest_first_and_flash_for_two_weeks(t) -> void:
	var state := Fixture.state()
	state.day_index = 1000
	var old := Fixture.defection("nordhaven", "concert", "columbria", "election")
	old["id"] = "defection:1"
	old["day_index"] = 1000 - DefectionSim.FLASH_DAYS - 1
	var fresh := Fixture.defection("kalvia", "concert", "krasova", "coup")
	fresh["id"] = "defection:2"
	fresh["day_index"] = 1000 - DefectionSim.FLASH_DAYS
	state.foreign.defections.append_array([old, fresh])
	state.foreign.defection_count = 2
	var model := WorldCrisisModel.defections(state)
	t.equal(model["count"], 2, "the count")
	t.equal(model["recent"][0]["country_id"], "kalvia", "newest first")
	var r: Dictionary = model["recent"][0]
	t.equal([r["country_name"], r["from"], r["to"], r["from_name"], r["to_name"], r["cause"], r["cause_label"]],
		["Kalvia", "concert", "krasova", "The Concert", "Krasova", "coup", "after a coup"], "names, ids and cause")
	t.equal(r["text"], "Kalvia leaves The Concert for Krasova, after a coup.", "one plain line")
	t.equal([r["leader"], r["statement"], r["date_text"], r["turn"], r["day_index"]], ["Leader", "Said.", "3 Jul", 30, 1000 - DefectionSim.FLASH_DAYS], "the leader, the words and the date")
	t.equal(model["flash"], {"kalvia": {"from": "concert", "to": "krasova"}}, "a defection flashes for 14 days and not a day more")


func _test_the_snapshot_carries_them_and_is_json_safe_and_repeatable(t) -> void:
	var state := Fixture.state()
	var row := Fixture.open(state, "border", "drevnia", "marisca")
	row["backs"] = {"krasova": "a"}
	state.foreign.defections.append(Fixture.defection("kalvia", "concert", "krasova"))
	state.foreign.defection_count = 1
	var snap := NativeGameScript._build_snapshot(state)
	t.equal(snap["world_crises"]["open"].size(), 1, "the snapshot has the open crisis")
	t.equal(snap["defections"]["recent"].size(), 1, "and the defection")
	t.truth(JSON.stringify(snap["world_crises"]) != "" and JSON.stringify(snap["defections"]) != "", "both turn into JSON")
	t.equal(NativeGameScript._build_snapshot(state)["world_crises"], snap["world_crises"], "building twice gives the same")
	var rng_before := state.rng.to_dict()
	NativeGameScript._build_snapshot(state)
	t.equal(state.rng.to_dict(), rng_before, "and reading never draws on the stream")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_an_empty_world_has_empty_sections(t)
	_test_an_open_crisis_has_every_field(t)
	_test_marks_name_both_countries(t)
	_test_recent_crises_read_newest_first(t)
	_test_defections_read_newest_first_and_flash_for_two_weeks(t)
	_test_the_snapshot_carries_them_and_is_json_safe_and_repeatable(t)
	quit(t.finish())
