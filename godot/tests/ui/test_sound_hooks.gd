extends SceneTree

## The three moments that get their own sound, wired against cue ids before
## sounds are chosen: a law coming into
## force (on either side of the chamber), a new election result and the
## campaign's end. A cue with no sound behind it is silent; the hook still
## names it. A start or a load only sets the baseline: nothing already in the
## save is news.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const EPILOGUE := {"year": 2005, "title": "The long republic", "summary": "Ardenia came through.",
	"grades": ["B"], "stats": {"terms": 1, "terms_governing": 1, "elections_won": 1, "average_score": 0.6}, "arcs": {}}

var h
var cues: Array[String] = []


class FakeVote extends Node:
	var passed := true

	func call_law_vote() -> Dictionary:
		return {"ok": true, "passed": passed}


func _initialize() -> void:
	_run.call_deferred()


## The snapshot the engine would push with these laws in force
## (enacted_law_ids).
func _with_laws(app: Node, ids: Array) -> Dictionary:
	return app.snapshot.merged({"enacted_law_ids": ids}, true)


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_sound_hooks")
	var app: Node = await h.fresh("government")
	app.sfx_cued.connect(func(cue: String) -> void: cues.append(cue))

	# A law coming into force: once per law that was not in force at the last
	# snapshot. The first list only sets the baseline; a repeal is silent.
	app._reset_desks()
	app.apply_snapshot(_with_laws(app, ["a"]))
	t.equal(cues.count("law_passed"), 0, "the first list of laws only sets the baseline")
	app.apply_snapshot(_with_laws(app, ["a", "b"]))
	t.equal(cues.count("law_passed"), 1, "a new law plays law_passed")
	app.apply_snapshot(_with_laws(app, ["a", "b"]))
	t.equal(cues.count("law_passed"), 1, "the same laws again play nothing")
	app.apply_snapshot(_with_laws(app, ["b"]))
	t.equal(cues.count("law_passed"), 1, "a repeal plays nothing")
	app.apply_snapshot(_with_laws(app, ["b", "a"]))
	t.equal(cues.count("law_passed"), 2, "a repealed law passed again plays again")
	app.apply_snapshot(_with_laws(app, ["b", "a", "c", "d"]))
	t.equal(cues.count("law_passed"), 4, "two laws in one snapshot play one each")
	var without: Dictionary = app.snapshot.duplicate(true)
	without.erase("enacted_law_ids")
	app.apply_snapshot(without)
	t.equal(cues.count("law_passed"), 4, "a snapshot without the list plays nothing")
	# A load (or a new campaign) starts from a new baseline.
	app._reset_desks()
	app.apply_snapshot(_with_laws(app, ["a", "b", "c", "d", "e", "f"]))
	t.equal(cues.count("law_passed"), 4, "laws already in a loaded save play nothing")
	app.apply_snapshot(_with_laws(app, ["a", "b", "c", "d", "e", "f", "g"]))
	t.equal(cues.count("law_passed"), 5, "and the next law after the load plays")

	# The player's own vote: the engine pushes the snapshot with the new law
	# during the call, and the cue plays once, not twice. A defeat is silent.
	cues.clear()
	var game: Node = app._game
	var fake := FakeVote.new()
	root.add_child(fake)
	app._game = fake
	var vote: Button = app.find_child("LegislationPanel", true, false).find_child("VoteBillButton", true, false)
	vote.disabled = false
	app._pending_snapshot = _with_laws(app, ["a", "b", "c", "d", "e", "f", "g", "mine"])
	app._legislation.call_vote()
	t.equal(cues.count("law_passed"), 1, "the player's passing vote plays law_passed once (%s)" % [cues])
	cues.clear()
	fake.passed = false
	vote.disabled = false
	app._legislation.call_vote()
	t.equal(cues.count("law_passed"), 0, "a defeated bill plays none (%s)" % [cues])
	app._game = game
	fake.queue_free()

	# A new election result; the same count seen again is silent.
	cues.clear()
	var row := {"year": 1995, "turnout": 0.7, "vote_share": {}}
	app._elections_seen = 0
	app.snapshot["history"] = app.snapshot.get("history", {}).merged({"elections": [row]}, true)
	app._notice_election()
	t.equal(cues.count("election_result"), 1, "a new result plays election_result once")
	app._notice_election()
	t.equal(cues.count("election_result"), 1, "and the same result again plays nothing")
	# A load starts from a new baseline: an election already in the save is not news.
	app._reset_desks()
	app.snapshot["history"]["elections"] = [row, row.merged({"year": 1999}, true)]
	app._notice_election()
	t.equal(cues.count("election_result"), 1, "an election already in a loaded save plays nothing")
	app.snapshot["history"]["elections"] = [row, row.merged({"year": 1999}, true), row.merged({"year": 2003}, true)]
	app._notice_election()
	t.equal(cues.count("election_result"), 2, "and the next result after the load plays")
	for node in get_nodes_in_group(Overlay.GROUP):
		node.queue_free()
	await h.frames(2)

	# The campaign's end, once.
	cues.clear()
	app.apply_snapshot(app.snapshot.merged({"epilogue": EPILOGUE, "epilogue_seen": false}, true))
	await h.frames(2)
	t.equal(cues.count("campaign_end"), 1, "the epilogue opening plays campaign_end")
	app._notice_campaign_ending()
	t.equal(cues.count("campaign_end"), 1, "and only once")

	# In opposition the same watcher runs: the government's law plays it too.
	app = await h.fresh("opposition")
	cues.clear()
	app.sfx_cued.connect(func(cue: String) -> void: cues.append(cue))
	t.truth(not app._in_government(), "sanity: the player sits in opposition")
	app._reset_desks()
	app.apply_snapshot(_with_laws(app, ["a"]))
	t.equal(cues.count("law_passed"), 0, "in opposition too, the first list only sets the baseline")
	app.apply_snapshot(_with_laws(app, ["a", "government_law"]))
	t.equal(cues.count("law_passed"), 1, "and the government's law plays law_passed")
	h.finish()
	quit(t.finish())
