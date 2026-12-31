extends SceneTree

## Plan 2c, message settings: a day's kind (advance_day's `why`) can stop the
## clock or say so and carry on; only a vote, which cannot lapse, can also go
## by quietly, sound and all. Elections, confidence votes and civil war always
## stop, and so do a stop nothing explains and a day refused for want of a
## government.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var t = TestSupportScript.new()
var h: AppHarness
var app: Node
var settings: Node


## The political agreement's engine stand-in: it held the vote of an election day.
class FakeAgreement extends Node:
	func domestic_action(_kind: String, _args: Dictionary) -> Dictionary:
		return {"ok": true, "message": "Formed.", "vote": {"ok": true, "passed": true}}


func _initialize() -> void:
	_run.call_deferred()


## One day's result through the app, from a running clock: did it stop?
func _stops(result: Dictionary) -> bool:
	app._paused = false
	app._notice._header.text = ""
	app._apply_day_result(result.merged({"ok": true}))
	return app._paused


func _header() -> String:
	return app._notice._header.text


## A new law waiting in the next snapshot, as the engine pushes it with a vote.
func _new_law(id: String) -> void:
	var laws: Array = app.snapshot.get("enacted_law_ids", []) + [id]
	app._pending_snapshot = app.snapshot.merged({"enacted_law_ids": laws}, true)


func _run() -> void:
	h = AppHarness.new(self, "message_settings")
	await h.fresh("government")
	app = h.app
	settings = root.get_node("Settings")
	_each_choice()
	_failing_save()
	_mixed_and_unexplained()
	_world_news()
	_the_vote()
	_engine_tags()
	_every_stop_is_tagged()
	await _options()
	for key: String in ["messages/vote", "messages/situation", "messages/incident", "news/world"]:
		settings.set_value(key, settings.DEFAULTS[key])
	h.finish()
	quit(t.finish())


func _each_choice() -> void:
	for row: Array in NewsLevels.KINDS:
		t.equal(settings.DEFAULTS["messages/%s" % row[0]], "pause", "%s stops the clock unless told otherwise" % row[0])
	t.truth(not _stops({"why": []}), "a quiet day runs on")
	t.truth(not settings.DEFAULTS.has("messages/state") and _stops({"why": ["state"], "stop": true}),
		"an election, confidence vote or civil war always stops")
	for row: Array in NewsLevels.KINDS.slice(1):
		var kind: String = row[0]
		var day := {"why": [kind], "stop": true}
		t.truth(_stops(day), "%s stops the clock" % kind)
		settings.set_value("messages/%s" % kind, "show")
		t.truth(not _stops(day), "%s set to show runs on" % kind)
		t.equal(_header(), row[3], "%s says so in the header" % kind)
		t.equal(app._notice._footer.text, row[2], "%s names only itself" % kind)


## The month's news stays unless the autosave fails: that has the last word.
func _failing_save() -> void:
	settings.set_value("messages/incident", "show")
	app.autosave_slot = "test_messages_auto"
	var day := {"why": ["incident"], "stop": true, "month_rolled": true}
	_stops(day)
	t.equal(_header(), "INCIDENT", "a month that saves leaves the news in the header")
	app._failed_slots[app.autosave_slot] = true
	_stops(day)
	t.equal(_header(), "NOT SAVED", "a save that fails takes it")
	app._failed_slots.erase(app.autosave_slot)
	app.autosave_slot = ""


func _mixed_and_unexplained() -> void:
	t.truth(_stops({"why": ["stage"], "stop": true}), "a kind with no choice of its own stops the clock")
	# Situations and incidents are set to show here, from _each_choice.
	settings.set_value("messages/incident", "pause")
	t.truth(_stops({"why": ["situation", "incident"], "stop": true}), "one kind set to stop is enough")
	settings.set_value("messages/incident", "show")
	t.truth(not _stops({"why": ["situation", "incident"], "stop": true}), "and with none set, the day runs on")
	var said: String = app._notice._footer.text
	t.truth(said.contains("major situation") and said.contains("incident"), "naming both (%s)" % said)
	t.truth(_stops({"stop": true}), "a stop no kind explains still stops")
	t.truth(_stops({"ok": false, "why": ["situation"], "stop": true}), "a day refused for want of a government stops whatever the choice")


func _world_news() -> void:
	t.truth(not _stops({"why": ["world"]}), "foreign news shown runs on")
	t.truth(_stops({"why": ["world"], "stop": true}), "but a stop that news alone cannot explain stops")
	settings.set_value("news/world", "pause")
	t.truth(_stops({"why": ["world"]}), "foreign news set to stop the clock stops it")
	t.truth(not _stops({"why": []}), "only on a day with some")
	settings.set_value("news/world", "hidden")
	t.truth(not _stops({"why": ["world"]}), "hidden foreign news runs on")


func _the_vote() -> void:
	var heard: Array = []
	var listen := func(kind: String, _arg: String) -> void: heard.append(kind)
	app.ui_event.connect(listen)
	var cues: Array = []
	var hear := func(cue: String) -> void: cues.append(cue)
	app.sfx_cued.connect(hear)
	var day := {"why": ["vote"], "stop": true, "vote": {"ok": true, "passed": true, "message": "passed"}}
	settings.set_value("messages/vote", "quiet")
	_new_law("quiet_law")
	t.truth(not _stops(day), "a vote set quiet runs on")
	t.equal(_header(), "", "with no notice")
	t.truth(not cues.has("confirm") and not cues.has("law_passed"), "and no sound (%s)" % [cues])
	t.equal(heard.count("bill_voted"), 1, "though the guide still hears it")
	_new_law("hand_law")
	app._flush_snapshot()
	t.equal(cues.count("law_passed"), 1, "the mute lasts only for that day")
	settings.set_value("messages/vote", "show")
	cues.clear()
	_new_law("shown_law")
	t.truth(not _stops(day), "a vote set to show runs on")
	t.equal(_header(), "ENACTED", "and names the result")
	t.truth(cues.has("confirm") and cues.has("law_passed"), "with its sounds (%s)" % [cues])
	t.truth(not app._notice._footer.text.contains("Needs you"), "and nothing else waiting")
	# A same-day item set to show rides along, or the vote's notice would hide it.
	settings.set_value("messages/incident", "show")
	_stops({"why": ["vote", "incident"], "stop": true, "vote": day.vote})
	t.truth(app._notice._footer.text.begins_with("Law enacted. An incident is waiting"),
		"a same-day incident is named too (%s)" % app._notice._footer.text)
	settings.set_value("messages/vote", "pause")
	t.truth(_stops(day), "a vote set to stop the clock stops it")
	t.equal(_header(), "ENACTED", "and names the result")
	app.ui_event.disconnect(listen)

	# A vote held while forming a government follows the same choice.
	var game: Node = app._game
	var fake := FakeAgreement.new()
	root.add_child(fake)
	app._game = fake
	settings.set_value("messages/vote", "quiet")
	cues.clear()
	_new_law("agreed_law")
	app._on_politics_action("coalition", {})
	t.truth(not cues.has("law_passed") and not cues.has("confirm") and _header() != "ENACTED",
		"a vote held at a government's forming is as quiet (%s, %s)" % [cues, _header()])
	settings.set_value("messages/vote", "pause")
	_new_law("second_law")
	app._on_politics_action("coalition", {})
	t.truth(cues.count("law_passed") == 1 and cues.has("confirm") and _header() == "ENACTED",
		"and otherwise heard and named (%s, %s)" % [cues, _header()])
	app._game = game
	fake.queue_free()
	app.sfx_cued.disconnect(hear)


## The tags the screen reads are the engine's own.
func _engine_tags() -> void:
	t.truth(app._game.propose_law("minimum_wage_act").get("ok", false), "sanity: a bill is tabled")
	var voted: Dictionary = {}
	for i in 40:
		var day: Dictionary = app._game.advance_day()
		if day.has("vote"):
			voted = day
			break
	t.truth((voted.get("why", []) as Array).has("vote"), "the day of your bill's vote says vote (%s)" % [voted.get("why")])


## Over a year of play every stop the engine calls carries a tag the settings
## know: an untagged one would ignore them.
func _every_stop_is_tagged() -> void:
	var stops := 0
	var untagged: Array = []
	for i in 365:
		var day: Dictionary = app._game.advance_day()
		if not day.get("ok", false):
			break
		if day.get("stop", false):
			stops += 1
			var why: Array = day.get("why", [])
			if not why.has("state") and not NewsLevels.KINDS.any(func(row: Array) -> bool: return why.has(row[0])):
				untagged.append(why)
	t.truth(stops > 0, "sanity: the year stops the clock (%d times)" % stops)
	t.truth(untagged.is_empty(), "and every stop says why (%s)" % [untagged])


func _options() -> void:
	var panel = OptionsPanel.open(app)
	await h.frames(3)
	t.truth(panel.find_child("StateStops", true, false) == null, "elections offer no choice")
	for row: Array in NewsLevels.KINDS:
		var pick := panel.find_child("%sStops" % String(row[0]).capitalize(), true, false) as OptionButton
		# Only a vote happens without the player, so only it may go by quietly.
		var count: int = 3 if row[0] == "vote" else 2
		t.truth(pick != null and pick.item_count == count, "%s has %d choices" % [row[0], count])
		if pick != null:
			pick.item_selected.emit(count - 1)
			t.equal(settings.get_value("messages/%s" % row[0]), "quiet" if count == 3 else "show", "%s: the choice is kept" % row[0])
	var world := panel.find_child("WorldLevel", true, false) as OptionButton
	world.item_selected.emit(2)
	t.equal(settings.get_value("news/world"), "pause", "world news offers the clock too")
	panel.close()
	await h.frames(2)
