extends SceneTree

## The dashboard runs the stage host: features hear each snapshot, a moment
## holds the clock until Escape skips it, and a load resets the stage.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


class FakeMoment extends Control:
	signal finished

	func skip() -> void:
		finished.emit()


class FakeFeature extends RefCounted:
	var heard: Array = []
	var resets := 0

	func on_snapshot(_stage: Node, snapshot: Dictionary) -> void:
		heard.append(snapshot)

	func reset() -> void:
		resets += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_stage_app")
	var app: Node = await h.fresh("government")
	var stage: Variant = app.get("_stage")
	t.truth(stage != null and stage.host == app, "the dashboard runs the stage host")
	if stage == null:
		h.finish()
		quit(t.finish())
		return
	var fake := FakeFeature.new()
	stage.features["fake"] = fake
	app.apply_snapshot(root.get_node("NativeGame").snapshot())
	t.equal(fake.heard.size(), 1, "features hear the snapshot the dashboard shows")

	stage.show_moment(FakeMoment.new())
	await h.frames(2)
	t.truth(app._clock_held(), "a moment holds the clock")
	var day: int = root.get_node("NativeGame").snapshot().get("date", {}).get("day_index", -1)
	await h.tick(3)
	t.equal(int(root.get_node("NativeGame").snapshot().get("date", {}).get("day_index", -2)), day,
		"and no days pass under it")
	var esc := InputEventAction.new()
	esc.action = "back"
	esc.pressed = true
	root.push_input(esc)
	await h.frames(20)
	t.truth(not app._clock_held(), "Escape skips it and the clock is free")

	app._reset_desks()
	t.equal(fake.resets, 1, "a load or a new campaign resets the stage")
	stage.features.erase("fake")
	h.finish()
	quit(t.finish())
