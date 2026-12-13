extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Harness = preload("res://tests/ui/app_harness.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var t = T.new()
	var h = Harness.new(self, "test_security_app_journey")
	var app: Node = await h.fresh()
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	var state: GameState = app._game._state
	state.campaign_meta["vetrenka_status"] = "talks_failed"
	state.pending_situations.clear()
	state.scheduled_events.clear()
	state.campaign_meta[Agenda.KEY] = []
	app._game.invalidate_snapshot()
	app.apply_snapshot(app._game.snapshot())
	app.selected_region_id = "vetrenka"
	app._open_region_panel()
	await h.frames(3)
	var section: Control = app._security_section
	t.truth(is_instance_valid(section), "Vetrenka dossier displays security controls")
	var talks: Button = section.find_child("Security_talks", true, false)
	t.truth(talks != null and not talks.disabled, "continuing talks are offered in the real dossier")
	if talks != null and not talks.disabled:
		talks.pressed.emit()
		await h.frames(3)
		t.truth(state.security.operation != null and state.security.operation.kind == "talks", "clicking talks starts the real security operation")
		t.truth(state.modifiers.any(func(m): return m.source_id == state.security.operation.id), "the UI action creates a real operating cost")
		var cancel: Button = section.find_child("CancelSecurityOperation", true, false)
		t.truth(cancel != null and not cancel.disabled, "running operation exposes its cancel action")
		if cancel != null and not cancel.disabled:
			cancel.pressed.emit()
			await h.frames(3)
			t.truth(state.security.operation == null, "clicking cancel ends the operation")
	h.finish()
	quit(t.finish())
