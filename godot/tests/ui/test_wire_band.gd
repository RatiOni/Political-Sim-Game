extends SceneTree

## The world ticker: one line of the WORLD tier along the bottom band. It
## rotates, holds still under reduced motion, keeps its size, and opens the wire.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_wire_band")
	var app: Node = await h.fresh()
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	var game: Node = root.get_node("NativeGame")
	# The strip's own lines: the world tier's news, without touches too small to touch you.
	var world: Array = []
	for _month in 4:
		game.next_month(game._state)
		app.apply_snapshot(game.snapshot())
		await h.frames(3)
		world = OpeningBand.world_titles(game.snapshot())
		if world.size() > 1:
			break
	t.truth(world.size() > 1, "the months bring more than one world line (%d)" % world.size())
	var ticker: WorldTicker = app.find_child("WorldTicker", true, false)
	var footer: Label = app.find_child("Footer", true, false)
	t.truth(ticker.is_visible_in_tree() and footer.get_parent() == ticker, "the ticker carries the band's line")
	t.equal(footer.text, String(world[0]), "it opens on the first world line")
	var size := ticker.size
	ticker._rotate()
	await h.frames(2)
	t.equal(footer.text, String(world[1]), "and turns to the next")
	t.equal(ticker.size, size, "without changing size")
	t.truth(not ticker._timer.is_stopped(), "a timer turns it")
	# A status notice gets a full tick, then the headlines return.
	_seconds_left(ticker, 2.0)
	app._notice.say("Saved to slot 1", false, "SAVED")
	t.truth(ticker._timer.time_left > 5.0, "a notice gets a full tick (%.1f s left)" % ticker._timer.time_left)
	_seconds_left(ticker, 2.0)
	ticker.show_items(world + ["A late headline"], ticker._turn)
	t.equal(footer.text, "Saved to slot 1", "a headline arriving in the same month waits behind it")
	t.truth(ticker._timer.time_left <= 2.0, "without restarting the count (%.1f s left)" % ticker._timer.time_left)
	ticker._rotate()
	t.equal(footer.text, String(world[0]), "and the tick starts the new list from its first")
	app._notice.say("Saved to slot 1", false, "SAVED")
	ticker.show_items(world, ticker._turn)
	t.equal(footer.text, "Saved to slot 1", "the same words said again count again")
	ticker.show_items(world, ticker._turn + 1)
	t.equal(footer.text, String(world[0]), "a new month takes the line back at once")
	# The monthly autosave says so in the header alone.
	app.autosave_slot = h.slot
	app._autosave()
	t.equal([app._notice._header.text, footer.text], ["Autosaved", String(world[0])], "an autosave leaves the line to the headlines")
	app.autosave_slot = ""
	# Reduced motion: the line holds still.
	var settings := root.get_node("/root/Settings")
	settings.set_value("display/reduced_motion", true)
	ticker._items = []
	ticker.show_items(world)
	t.truth(ticker._timer.is_stopped(), "under reduced motion the ticker holds still")
	ticker._rotate()
	t.equal(footer.text, String(world[0]), "and a stray tick does not turn it")
	app._notice.say("Saved to slot 1", false, "SAVED")
	ticker.show_items(world + ["A late headline"])
	t.equal(footer.text, "Saved to slot 1", "with nothing turning, a notice outlasts a same-month change")
	ticker.show_items(world, 0)
	t.equal(footer.text, String(world[0]), "and gives way to the next turn")
	settings.set_value("display/reduced_motion", false)
	ticker.pressed.emit()
	await h.frames(2)
	var overlay: Node = app.find_child("WireOverlay", true, false)
	t.truth(overlay != null, "a click opens the wire")
	if overlay != null:
		var log: WireLog = overlay.find_child("WireLog", true, false)
		t.truth(log != null and log.get_child_count() >= world.size(), "with every line on it")
		overlay.close()
	await h.frames(2)
	ticker.show_items([])
	t.equal(footer.text, "The wire is quiet.", "an empty world says so")
	t.truth(ticker._timer.is_stopped(), "and does not turn")
	h.finish()
	quit(t.finish())


## Leaves `left` seconds on the running timer without changing its period.
func _seconds_left(ticker: WorldTicker, left: float) -> void:
	ticker._timer.start(left)
	ticker._timer.wait_time = WorldTicker.ROTATE_SECONDS
