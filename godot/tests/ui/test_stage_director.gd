extends SceneTree

## The stage host: one moment at a time, the clock held while it is up, Escape
## skips it, it waits behind other overlays, and a reload drops everything.
## Its snapshot section and its actions come one file per feature.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const DirectorScript = preload("res://scripts/ui/stage/stage_director.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

var t = TestSupportScript.new()


class FakeMoment extends Control:
	signal finished
	var log: Array
	var ready_to_show := true

	func _init(skips: Array = []) -> void:
		log = skips

	func can_show() -> bool:
		return ready_to_show

	func skip() -> void:
		log.append(self)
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
	var host := Control.new()
	root.add_child(host)
	var stage: Node = DirectorScript.new()
	host.add_child(stage)
	stage.setup(host)
	await _test_queue_holds_the_clock(stage)
	await _test_waits_for_other_overlays(stage)
	await _test_a_waiting_moment_does_not_block(stage)
	await _test_escape_and_close_skip(stage)
	await _test_reset_drops_everything(stage)
	_test_features_hear_snapshots(stage)
	_test_stage_actions_refuse()
	quit(t.finish())


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _test_queue_holds_the_clock(stage: Node) -> void:
	var a := FakeMoment.new()
	var b := FakeMoment.new()
	stage.show_moment(a)
	stage.show_moment(b)
	t.truth(a.is_inside_tree() and not b.is_inside_tree(), "one moment at a time, the first one first")
	t.truth(Overlay.any_open(self), "a moment holds the clock")
	t.truth(stage.busy(), "the stage is busy while moments wait")
	a.skip()
	await _frames(3)
	t.truth(b.is_inside_tree(), "the next moment follows when one finishes")
	b.skip()
	await _frames(3)
	t.truth(not Overlay.any_open(self), "the clock runs again after the last moment")
	t.truth(not stage.busy(), "the stage is idle after the last moment")


func _test_waits_for_other_overlays(stage: Node) -> void:
	var other := Control.new()
	other.add_to_group(Overlay.GROUP)
	root.add_child(other)
	var m := FakeMoment.new()
	stage.show_moment(m)
	await _frames(3)
	t.truth(not m.is_inside_tree(), "a moment waits behind another overlay")
	other.remove_from_group(Overlay.GROUP)
	await _frames(3)
	t.truth(m.is_inside_tree(), "and shows once it closes")
	m.skip()
	other.queue_free()
	await _frames(3)


func _test_a_waiting_moment_does_not_block(stage: Node) -> void:
	var shy := FakeMoment.new()
	shy.ready_to_show = false
	var m := FakeMoment.new()
	stage.show_moment(shy)
	stage.show_moment(m)
	t.truth(m.is_inside_tree() and not shy.is_inside_tree(), "a moment that cannot show yet does not hold up the next")
	m.skip()
	shy.ready_to_show = true
	await _frames(3)
	t.truth(shy.is_inside_tree(), "it shows when it can")
	shy.skip()
	await _frames(3)


func _test_escape_and_close_skip(stage: Node) -> void:
	var skips: Array = []
	stage.show_moment(FakeMoment.new(skips))
	var esc := InputEventAction.new()
	esc.action = "back"
	esc.pressed = true
	root.push_input(esc)
	await _frames(3)
	t.equal(skips.size(), 1, "Escape skips the moment")
	t.truth(not Overlay.any_open(self), "and the clock runs")
	stage.show_moment(FakeMoment.new(skips))
	for node in get_nodes_in_group(Overlay.GROUP):
		node.close()
	await _frames(3)
	t.equal(skips.size(), 2, "close(), as the soak test calls it on every overlay, skips too")


func _test_reset_drops_everything(stage: Node) -> void:
	var skips: Array = []
	var fake := FakeFeature.new()
	stage.features["fake"] = fake
	stage.show_moment(FakeMoment.new(skips))
	stage.show_moment(FakeMoment.new(skips))
	stage.reset()
	await _frames(3)
	t.truth(not Overlay.any_open(self) and not stage.busy(), "a reload drops the moment on screen and those waiting")
	t.equal(skips.size(), 0, "without skipping them: a reload decides nothing")
	t.equal(fake.resets, 1, "features forget their baselines on a reload")
	stage.features.erase("fake")


func _test_features_hear_snapshots(stage: Node) -> void:
	var had: Variant = stage.features.get("ribbon")
	var fake := FakeFeature.new()
	stage.features["ribbon"] = fake
	stage.on_snapshot({"date": {"turn": 1}})
	t.equal(fake.heard.size(), 1, "features hear each snapshot")
	if had == null:
		stage.features.erase("ribbon")
	else:
		stage.features["ribbon"] = had


func _test_stage_actions_refuse() -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	t.equal(game.stage_action("division", "vote").get("ok", true), false, "no stage action without a campaign")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	t.equal(game.stage_action("no_such_feature", "x").get("ok", true), false, "an unknown feature is refused, not a crash")
	t.truth(game.snapshot().get("stage") is Dictionary, "the snapshot carries the stage section")
	game.free()
