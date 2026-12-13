extends SceneTree

## Keyboard use and focus order: a desk
## is reached, used and left with the keyboard alone, at 1280x720. Tab walks
## the header, then the desk row, then the tiers, never landing on a hidden
## control; Enter opens the focused desk; inside it Tab walks the desk's
## controls with its Close button last; Escape closes it. Escape on the
## dashboard opens the pause menu, which keeps focus until it closes.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const MAX_TABS := 120

var h


func _initialize() -> void:
	_run.call_deferred()


func _press(keycode: Key, shift := false) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.physical_keycode = keycode
	down.shift_pressed = shift
	down.pressed = true
	root.push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)
	await h.frames(1)


func _focus() -> Control:
	return root.gui_get_focus_owner()


## Tab until the focus comes back to where it started; every stop, in order.
func _tab_cycle() -> Array[Control]:
	var stops: Array[Control] = []
	var first: Control = null
	for _i in MAX_TABS:
		await _press(KEY_TAB)
		var now := _focus()
		if now == null or now == first:
			break
		if first == null:
			first = now
		stops.append(now)
	return stops


func _inside(node: Node, ancestor: Node) -> bool:
	return ancestor != null and (node == ancestor or ancestor.is_ancestor_of(node))


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_keyboard_journey")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	var window := Rect2(Vector2.ZERO, Vector2(root.size))

	# 1. The dashboard's Tab order: visible stops only, header before desk row before tiers.
	var stops := await _tab_cycle()
	t.truth(stops.size() >= 5, "Tab reaches the dashboard's controls (%d stops)" % stops.size())
	var hidden := stops.filter(func(c: Control) -> bool: return not c.is_visible_in_tree() or not window.intersects(c.get_global_rect()))
	t.equal(hidden.map(func(c: Control) -> String: return String(c.name)), [], "no Tab stop is hidden or off screen")
	var budget_button: Control = app.find_child("BudgetButton", true, false)
	var header: Node = app.find_child("Header", true, false)
	var tiers: Node = app.find_child("NeedsPanel", true, false)
	var at_budget := stops.find(budget_button)
	t.truth(at_budget >= 0, "Tab reaches the Budget desk button")
	var first_header := -1
	var first_tier := -1
	for i in stops.size():
		if first_header < 0 and _inside(stops[i], header):
			first_header = i
		if first_tier < 0 and _inside(stops[i], tiers):
			first_tier = i
	t.truth(first_header >= 0 and first_header < at_budget, "the header comes before the desk row (%d < %d)" % [first_header, at_budget])
	t.truth(first_tier < 0 or at_budget < first_tier, "and the desk row before the tiers (%d < %d)" % [at_budget, first_tier])

	# 2. Enter on the focused desk button opens it.
	budget_button.grab_focus()
	await _press(KEY_ENTER)
	await h.frames(2)
	t.truth(app._budget_open, "Enter on the Budget button opens the budget")

	# 3. Inside the desk, Tab walks its own controls and Close is the last of them.
	var panel: Node = app.find_child("BudgetPanel", true, false)
	var close: Control = panel.find_child("CloseBudgetButton", true, false)
	var desk_stops := (await _tab_cycle()).filter(func(c: Control) -> bool: return _inside(c, panel))
	t.truth(desk_stops.size() >= 2, "Tab reaches the desk's controls (%d)" % desk_stops.size())
	t.truth(not desk_stops.is_empty() and desk_stops[-1] == close, "the desk's Close button is its last stop (%s)" % [desk_stops.map(func(c: Control) -> String: return String(c.name))])

	# 4. Escape closes the desk.
	await _press(KEY_ESCAPE)
	await h.frames(2)
	t.truth(not app._budget_open and not app._desk_open(), "Escape closes the desk")

	# 5. Escape on the dashboard opens the pause menu, and focus stays inside it.
	await _press(KEY_ESCAPE)
	await h.frames(2)
	var overlays: Array = get_nodes_in_group(Overlay.GROUP)
	t.equal(overlays.size(), 1, "Escape on the dashboard opens the pause menu")
	if overlays.size() == 1:
		var menu: Node = overlays[0]
		var menu_stops := await _tab_cycle()
		t.truth(not menu_stops.is_empty() and menu_stops.all(func(c: Control) -> bool: return _inside(c, menu)), "Tab stays inside the open menu (%d stops)" % menu_stops.size())
		await _press(KEY_ESCAPE)
		await h.frames(4)
		t.equal(get_nodes_in_group(Overlay.GROUP).size(), 0, "and Escape closes it")
	h.finish()
	quit(t.finish())
