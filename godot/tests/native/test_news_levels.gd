extends SceneTree

## News levels (Early Access baseline: notification controls): TOUCHES YOU and
## the WORLD strip at the level the player chose. Pure; no scene.

const T = preload("res://scripts/native/testing/test_support.gd")
const SettingsScript = preload("res://scripts/settings.gd")


func _initialize() -> void:
	_run.call_deferred()


func _row(title: String, effects: Dictionary, source := "touch") -> Dictionary:
	return {"title": title, "source": source, "effects": effects}


func _titles(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return String(row["title"]))


func _run() -> void:
	var t = T.new()
	var line: float = Relevance.THRESHOLDS["approval"]
	var rows := [
		_row("Approval at the line", {"approval": line * NewsLevels.BIG}),
		_row("Approval past its threshold", {"approval": line * 1.5}),
		_row("Treasury down a lot", {"treasury": -Relevance.THRESHOLDS["treasury"] * 3.0}),
		_row("Commitment kept", {}, "trail"),
		_row("A figure nobody named", {"mystery": 99.0}),
		_row("No measured change", {}),
	]
	t.equal(_titles(NewsLevels.touches(rows, "all")), _titles(rows), "all changes shows every row")
	t.equal(NewsLevels.touches(rows, "hidden"), [], "hidden shows none")
	t.equal(_titles(NewsLevels.touches(rows, "big")), ["Approval at the line", "Treasury down a lot", "Commitment kept"],
		"big keeps a figure at twice its threshold or more, whichever way it moved, and every commitment, and drops the rest")
	t.equal(_titles(NewsLevels.touches(rows, "loud")), _titles(rows), "a level it does not know shows everything")
	t.equal(NewsLevels.touches([], "big"), [], "nothing in, nothing out")

	var lines := ["Krasova backs the authorities", "Veldoria closes a crossing"]
	t.equal(NewsLevels.world(lines, "shown"), lines, "the world strip shown keeps its lines")
	t.equal(NewsLevels.world(lines, "hidden"), [NewsLevels.HIDDEN_TEXT], "hidden, the strip says so instead")
	t.equal(NewsLevels.world(lines, "loud"), lines, "a level it does not know shows everything")

	t.equal(NewsLevels.EMPTY.keys(), ["big", "hidden"], "only the two filtering levels name their own empty text")
	t.equal(NewsLevels.EMPTY.get("all", TouchesPanel.EMPTY_TEXT), TouchesPanel.EMPTY_TEXT, "all changes keeps the panel's own words")

	# The settings agree with the lists the dropdowns are built from.
	for pair in [["news/touches", NewsLevels.TOUCHES], ["news/world", NewsLevels.WORLD]]:
		var ids: Array = pair[1].map(func(level: Array) -> String: return level[0])
		t.truth(ids.has(SettingsScript.DEFAULTS[pair[0]]), "%s starts at one of its levels (%s)" % [pair[0], ids])
		t.equal(SettingsScript.DEFAULTS[pair[0]], ids[0], "%s starts at the fullest level, so nothing is hidden until the player says so" % pair[0])
	quit(t.finish())
