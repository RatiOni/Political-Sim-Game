extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Harness = preload("res://tests/ui/app_harness.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var t = T.new()
	var h = Harness.new(self, "test_politics_app_journey")
	var app: Node = await h.fresh()
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	app._open_politics()
	await h.frames(3)
	var desk = app._politics_desk
	t.truth(is_instance_valid(desk), "politics desk opens in the real application")
	if is_instance_valid(desk):
		t.truth(desk.get_global_rect().size.y <= 720, "politics desk fits a 720-high window")
		app._on_politics_action("priority", {"bill_id": "minimum_wage_act"})
		t.equal(String(app.snapshot.get("domestic", {}).get("priority_bill_id", "")), "minimum_wage_act", "desk action reaches the running campaign")
		app._politics_overlay.close()
	await h.frames(3)
	app.selected_region_id = "vetrenka"
	app._open_region_panel()
	await h.frames(2)
	var security = app._security_section
	t.truth(is_instance_valid(security), "Vetrenka dossier includes security controls")
	app._refresh_region_panel()
	t.equal(app._security_section, security, "updating the dossier preserves the security controls")
	h.finish()
	quit(t.finish())
