extends SceneTree

## A desk's main action has
## weight. On every desk and dashboard box at most one button is drawn
## filled, and the legislation desk's is the bill's next step.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


static func filled_by_panel(app: Node) -> Dictionary:
	var out := {}
	for node in app.find_children("*", "Button", true, false):
		var b := node as Button
		if b.has_meta("cell_skin") and ButtonSkin.is_main(b):
			var scope := ButtonSkin.main_scope(b)
			out[String(scope.name)] = out.get(String(scope.name), []) + [String(b.name)]
	return out


func _run() -> void:
	var t = T.new()
	var h := AppHarness.new(self, "zz_main_action")
	var app: Node = await h.fresh()
	await h.frames(4)
	# A region selected: its brief's action is the box's one filled button.
	app._select_region("anera")
	await h.frames(6)
	for scope in filled_by_panel(app).values():
		t.equal(scope.size(), 1, "the dashboard: one filled button per box (%s)" % [scope])
	for desk in ["legislation", "budget", "diplomacy", "records"]:
		await app._go_to_desk(desk)
		await h.frames(6)
		var filled := filled_by_panel(app)
		for scope_name in filled:
			t.equal(filled[scope_name].size(), 1, "%s: one filled button in %s (%s)" % [desk, scope_name, filled[scope_name]])
		if desk == "legislation":
			t.truth(filled.get("LegislationPanel", []) == ["ProposeBillButton"], "the legislation desk fills its table button (%s)" % [filled])
	# In opposition the desk's buttons are the opposition's own.
	app = await h.fresh("opposition")
	await h.frames(4)
	app._open_opposition()
	await h.frames(6)
	var opposition := filled_by_panel(app)
	for scope_name in opposition:
		t.equal(opposition[scope_name].size(), 1, "opposition: one filled button in %s (%s)" % [scope_name, opposition[scope_name]])
	t.truth(opposition.has("OppositionPanel"), "the opposition desk has a main action (%s)" % [opposition])
	h.finish()
	quit(t.finish())
