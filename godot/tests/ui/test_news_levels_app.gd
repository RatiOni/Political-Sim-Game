extends SceneTree

## News levels (Early Access baseline: notification controls): Options >
## Gameplay's two dropdowns redraw TOUCHES YOU and the WORLD strip at once, at
## 1280x720 and 1920x1080. Nothing changes size, NEEDS YOU is not touched, and
## a snapshot that arrives afterwards keeps the player's level.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var h
var app: Node
var touches: TouchesPanel
var ticker: WorldTicker

const BIG := {"title": "Approval fell", "tag": "approval −0.03", "effects": {"approval": -0.03}}
const SMALL := {"title": "Polling slipped", "tag": "polling −0.006", "effects": {"polling": -0.006}}
const TRAIL := {"title": "Border reopened", "tag": "Kept", "source": "trail", "effects": {}}


func _initialize() -> void:
	_run.call_deferred()


func _title(i: int) -> String:
	return (touches._rows[i].find_child("Title", true, false) as Label).text


func _titles() -> Array:
	return range(3).map(_title)


func _push(rows: Array, world: Array) -> void:
	var snap: Dictionary = app.snapshot.duplicate(true)
	snap["tiers"] = {"needs": [], "needs_more": 0, "touches": rows, "world": world.map(func(title: String) -> Dictionary: return {"title": title, "source": "world"})}
	app.apply_snapshot(snap)
	await h.frames(3)


func _wire_lines() -> Array:
	app._open_wire()
	await h.frames(2)
	var log: Node = app.find_child("WireOverlay", true, false).find_child("WireLog", true, false)
	var lines: Array = []
	for line in log.get_children():
		if line is Label:
			lines.append(line.text)
	for overlay in get_nodes_in_group(Overlay.GROUP):
		(overlay as Overlay).close()
	await h.frames(3)
	return lines


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_news_levels_app")
	app = await h.fresh("government")
	var settings: Node = root.get_node("Settings")
	touches = app.find_child("TouchesPanel", true, false)
	ticker = app.find_child("WorldTicker", true, false)
	var needs: NeedsPanel = app.find_child("NeedsPanel", true, false)

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var where := "at %d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(4)
		settings.set_value("news/touches", "all")
		settings.set_value("news/world", "shown")
		await _push([BIG, SMALL, TRAIL], ["Krasova backs the authorities"])
		var extent := [touches.size, ticker.size, needs.size]
		t.equal(_titles(), ["Approval fell", "Polling slipped", "Border reopened"], "all changes lists every row " + where)
		t.equal(ticker.current(), "Krasova backs the authorities", "the world strip shows its line " + where)

		settings.set_value("news/touches", "big")
		await h.frames(2)
		t.equal(_titles(), ["Approval fell", "Border reopened", ""], "big keeps the big change and the commitment " + where)
		t.truth(not touches._rows[1].disabled and touches._rows[2].disabled, "and the freed row is blank, not clickable " + where)

		settings.set_value("news/touches", "hidden")
		await h.frames(2)
		t.equal(_titles(), [NewsLevels.HIDDEN_TEXT, "", ""], "hidden says so in the first row " + where)
		t.truth(touches._rows.all(func(row: Control) -> bool: return row.disabled), "and no row is clickable " + where)

		# A level that leaves nothing says why, in its own words.
		await _push([SMALL], [])
		settings.set_value("news/touches", "big")
		await h.frames(2)
		t.equal(_title(0), NewsLevels.EMPTY["big"], "big with only small changes says nothing big happened " + where)
		settings.set_value("news/touches", "all")
		await h.frames(2)
		t.equal(_title(0), "Polling slipped", "all changes lists it again " + where)
		await _push([], [])
		t.equal(_title(0), TouchesPanel.EMPTY_TEXT, "all changes with nothing to list keeps the panel's own words " + where)

		# The strip: hidden, a new snapshot keeps it, the wire log leaves the world lines out.
		await _push([BIG], ["Veldoria closes a crossing"])
		t.equal(ticker.current(), "Veldoria closes a crossing", "shown, the strip follows the snapshot " + where)
		t.truth((await _wire_lines()).has("Veldoria closes a crossing"), "and the wire log lists the world line " + where)
		settings.set_value("news/world", "hidden")
		await h.frames(2)
		t.equal(ticker.current(), NewsLevels.HIDDEN_TEXT, "hidden, the strip says so " + where)
		await _push([BIG], ["Orvena mobilises"])
		t.equal(ticker.current(), NewsLevels.HIDDEN_TEXT, "a new snapshot keeps it hidden " + where)
		var lines: Array = await _wire_lines()
		t.truth(not lines.has("Orvena mobilises") and not lines.has(NewsLevels.HIDDEN_TEXT), "and the wire log leaves the world line out " + where)
		settings.set_value("news/world", "shown")
		await h.frames(2)
		t.equal(ticker.current(), "Orvena mobilises", "shown again, the strip is back " + where)

		t.equal([touches.size, ticker.size, needs.size], extent, "no frame changed size through any level " + where)

	# A commitment below five small changes: the level filters before the cap.
	settings.set_value("news/touches", "all")
	var many := [SMALL, SMALL, SMALL, SMALL, SMALL, TRAIL]
	var snap: Dictionary = app.snapshot.duplicate(true)
	snap["tiers"] = {"needs": [], "needs_more": 0, "touches": many.slice(0, 5), "touches_all": many, "world": []}
	app.apply_snapshot(snap)
	await h.frames(3)
	t.equal(_title(0), "Polling slipped", "all changes shows the first five")
	settings.set_value("news/touches", "big")
	await h.frames(2)
	t.equal(_title(0), "Border reopened", "big only still finds the commitment under them")

	# A status notice on the hidden strip lasts until the next turn, not for good.
	settings.set_value("news/world", "hidden")
	await h.frames(2)
	app._notice.say("Saved.")
	app.apply_snapshot(snap)
	await h.frames(2)
	t.equal(ticker._line.text, "Saved.", "the notice stays for the rest of the turn")
	var later: Dictionary = snap.duplicate(true)
	later["date"]["turn"] = int(later["date"].get("turn", 0)) + 1
	app.apply_snapshot(later)
	await h.frames(2)
	t.equal(ticker._line.text, NewsLevels.HIDDEN_TEXT, "the next turn says it is hidden again")

	# The dropdowns are the settings, and the dashboard behind them follows at once.
	settings.set_value("news/touches", "all")
	settings.set_value("news/world", "shown")
	await _push([BIG, SMALL], ["Orvena mobilises"])
	var panel := OptionsPanel.open(app)
	await h.frames(3)
	var touches_level: OptionButton = panel.find_child("TouchesLevel", true, false)
	var world_level: OptionButton = panel.find_child("WorldLevel", true, false)
	t.truth(touches_level != null and world_level != null and touches_level.get_script() == null, "Options > Gameplay has the two News dropdowns")
	t.equal(touches_level.get_item_text(touches_level.selected), "My figures: all changes", "the first reads the setting")
	t.equal(world_level.get_item_text(world_level.selected), "World news: shown", "and so does the second")
	touches_level.select(2)
	touches_level.item_selected.emit(2)
	world_level.select(1)
	world_level.item_selected.emit(1)
	await h.frames(2)
	t.equal([settings.get_value("news/touches"), settings.get_value("news/world")], ["hidden", "hidden"], "choosing writes the settings")
	t.equal([_title(0), ticker.current()], [NewsLevels.HIDDEN_TEXT, NewsLevels.HIDDEN_TEXT], "and the dashboard behind the panel follows at once")
	panel.close()
	await h.frames(3)
	panel = OptionsPanel.open(app)
	await h.frames(3)
	t.equal([(panel.find_child("TouchesLevel", true, false) as OptionButton).selected, (panel.find_child("WorldLevel", true, false) as OptionButton).selected], [2, 1],
		"reopened, the dropdowns show the saved choice")
	panel.close()
	await h.frames(2)

	h.finish()
	quit(t.finish())
