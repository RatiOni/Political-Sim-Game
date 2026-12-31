extends SceneTree

## The office opens from the name in the header. It shows one object per
## decision, named and dated on hover or focus, glints what is new once (never
## under reduced motion), and writes nothing but the seen list.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const Office = preload("res://scripts/native/presentation/stage/office.gd")
const RoomOffice = preload("res://scripts/ui/desk/room_office.gd")
const TEXT_X := 6.0


## A moment still waiting its turn, as a ribbon does while the map is away.
class Waiting extends Control:
	signal finished

	func can_show() -> bool:
		return false

var h: RefCounted
var app: Node
var game: Node
var stage: Node
var door: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	h = AppHarness.new(self, "test_office_app")
	var window_before: Vector2i = root.size
	root.size = Vector2i(1920, 1080)
	app = await h.fresh("government")
	game = root.get_node("NativeGame")
	stage = app.get("_stage")
	door = app.get_node("Margin/Layout/Header/Identity")
	await _test_the_door(t)
	await _test_a_waiting_moment(t)
	await _test_looking_changes_nothing(t)
	await _test_objects_and_glint(t)
	await _test_reduced_motion(t)
	await _test_a_small_window(t)
	await _test_every_object_paints(t)
	root.size = window_before
	h.finish()
	quit(t.finish())


## What F1 would read for `control`.
func _explained(control: Control) -> String:
	var spec := Explain.hover_of(control)
	return "" if spec.is_empty() else "%s\n%s" % [spec[0], spec[1]]


## A real press and release, so picking and focus work as they do for a player.
func _click_at(at: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		root.push_input(e)
	await h.frames(2)


func _key(code: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.pressed = true
	root.push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)
	await h.frames(2)


func _open() -> Node:
	await _click_at(door.global_position + Vector2(TEXT_X, door.size.y * 0.5))
	await h.frames(1)
	var found := app.find_children("OfficeScreen", "", true, false)
	return found.back() if not found.is_empty() else null


func _escape() -> void:
	var esc := InputEventAction.new()
	esc.action = "back"
	esc.pressed = true
	root.push_input(esc)
	await create_timer(0.4).timeout   # past the frame's soft fade out


## Lands the situation the way a drawn beat does, then answers it in the game.
func _decide(event_id: String, option_id: String) -> bool:
	game._state.player.political_capital = 500.0
	EventsSim.arrive_beat(game._state, {"event_id": event_id, "target_country_id": "", "follows_on": false})
	var ok: bool = game.resolve_situation(event_id, option_id).get("ok", false)
	await h.frames(2)
	return ok


func _test_the_door(t) -> void:
	var name_label: Label = app.find_child("OfficeLabel", true, false)
	t.equal(door.focus_mode, Control.FOCUS_ALL, "the header's name is a Tab stop")
	t.truth(_explained(door).contains(Office.DOOR_HINT), "F1 on it says what it does")
	# Headless has no real pointer to hover with: the signals stand in for it.
	door.mouse_entered.emit()
	t.equal(door.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND, "over the name the pointer is a hand")
	t.truth(name_label.has_theme_color_override("font_color"), "and the name lights up")
	t.truth(door.tooltip_text.contains(Office.DOOR_HINT), "with a hover")
	door.mouse_exited.emit()
	t.truth(not name_label.has_theme_color_override("font_color"), "and goes back when the pointer leaves")
	# A wide screen leaves empty header beside the name; that room is not the door.
	var narrow := door.custom_minimum_size.x
	door.custom_minimum_size.x = 700.0
	await h.frames(2)
	t.truth(door.size.x >= 700.0, "sanity: there is header beside the name")
	var elsewhere: Control = app.find_child("SaveButton", true, false)
	elsewhere.grab_focus()
	t.truth(root.gui_get_focus_owner() == elsewhere, "sanity: the keyboard is elsewhere")
	await _click_at(door.global_position + Vector2(door.size.x - 4.0, door.size.y * 0.5))
	t.truth(not stage.busy(), "a click beside the name opens nothing")
	t.truth(root.gui_get_focus_owner() == elsewhere, "and leaves the keyboard where it was")
	door.custom_minimum_size.x = narrow
	await h.frames(2)
	var screen: Node = await _open()
	t.truth(screen != null and stage.busy(), "clicking the name opens the office")
	t.truth(app._clock_held(), "and the days stop while it is open")
	await _escape()
	t.truth(not stage.busy() and not app._clock_held(), "Escape closes it and the days run again")
	door.grab_focus()
	await _key(KEY_ENTER)
	t.truth(stage.busy(), "Enter on the focused name opens it too")
	var close: Button = FocusRing.close_button(app.find_children("OfficeScreen", "", true, false).back())
	close.pressed.emit()
	await create_timer(0.4).timeout
	t.truth(not stage.busy(), "and Close closes it")
	t.truth(root.gui_get_focus_owner() == door, "with focus back on the name")


func _test_a_waiting_moment(t) -> void:
	var waiting := Waiting.new()
	stage.show_moment(waiting)
	var screen: Node = await _open()
	t.truth(screen != null, "the name still opens the office while a moment waits its turn")
	if screen != null:
		await _escape()
	stage._queue.erase(waiting)
	waiting.queue_free()


func _test_looking_changes_nothing(t) -> void:
	var before: Dictionary = game._state.to_dict()
	await _open()
	await _escape()
	t.equal(game._state.to_dict(), before, "opening an office with nothing new writes nothing")
	await _open()
	await h.tick(3)
	app._paused = true
	await _escape()
	t.equal(game._state.to_dict(), before, "nor does looking longer: no day passes")


func _test_objects_and_glint(t) -> void:
	t.truth(await _decide("haldovo_pit_failing", "keep_working"), "sanity: the pit is kept working")
	app._saved_hash = app.snapshot.hash()   # as if just saved
	var screen: Node = await _open()
	var spots: Array = screen.find_children("Object_*", "Control", true, false)
	var object: Dictionary = Office.read_model(game._state)["objects"][0]
	t.equal(spots.map(func(s: Control) -> String: return s.tooltip_text), ["%s, %s" % [Office.LAMP, object["date"]]],
		"one object for one decision, named and dated on hover")
	if spots.size() == 1:
		t.truth(Rect2(Vector2.ZERO, Vector2(root.size)).encloses((spots[0] as Control).get_global_rect()) \
			and (spots[0] as Control).size.x > 4.0, "its spot is on screen")
	t.truth(screen.glint.has("lamp"), "the new lamp glints")
	t.equal(game._state.campaign_meta.get("office", {}), {"seen": ["lamp"]}, "and is remembered as seen")
	await _key(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	t.truth(focus != null and screen.is_ancestor_of(focus), "Tab walks the room")
	t.truth(focus != null and _explained(focus).contains(Office.LAMP), "and F1 reads the focused object")
	await _escape()
	t.truth(not app._has_unsaved_progress(), "looking leaves nothing unsaved")
	var again: Node = await _open()
	t.equal(again.glint, {}, "it does not glint a second time")
	t.truth(again.view.is_processing(), "sanity: the room moves")
	await _escape()


func _test_reduced_motion(t) -> void:
	var settings := root.get_node("Settings")
	var was: Variant = settings.get_value("display/reduced_motion")
	settings.set_value("display/reduced_motion", true)
	t.truth(await _decide("vasca_last_stand", "negotiate_exit"), "sanity: Vasca leaves")
	var screen: Node = await _open()
	t.equal(screen.find_children("Object_*", "Control", true, false).size(), 2, "the file joins the lamp")
	t.equal(screen.glint, {}, "with reduced motion nothing glints")
	t.truth(not screen.view.is_processing(), "and the room holds still")
	var seen: Array = game._state.campaign_meta["office"]["seen"]
	t.truth(seen.any(func(id: String) -> bool: return id.begins_with("vasca")), "the file still counts as seen")
	await _escape()
	settings.set_value("display/reduced_motion", was)


func _test_a_small_window(t) -> void:
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	t.truth(not (app.find_child("OfficeLabel", true, false) as Label).visible, "sanity: the small header hides the office line")
	t.truth(door.size.x >= 48.0, "and the country name is still wide enough to click")
	var screen: Node = await _open()
	t.truth(screen != null and stage.busy(), "the country name still opens the office")
	var window := Rect2(Vector2.ZERO, Vector2(root.size))
	for spot in screen.find_children("Object_*", "Control", true, false):
		t.truth(window.encloses((spot as Control).get_global_rect()), "%s stays on screen" % spot.name)
	await _escape()


## Every kind of object paints, glint and all (a painting error fails the run).
func _test_every_object_paints(t) -> void:
	var objects: Array = ["book", "front", "plaque", "flag", "lamp", "vasca"].map(func(k: String) -> Dictionary:
		return {"id": k, "kind": k, "won": true, "treaty": "defense", "country": "veldoria", "status": "unresolved"})
	for status in Office.VETRENKA_NAMES:
		objects.append({"id": status, "kind": "vetrenka", "status": status})
	var painted := [0]
	var view := DeskView.new()
	view.painter = func(v: DeskView, _t: float, d: Dictionary) -> void:
		RoomOffice.paint(v, 1.0, d)
		painted[0] += 1
	view.data = {"slots": RoomOffice.layout(objects), "glint": {"book": true, "lamp": true}}
	view.size = Vector2(1280, 840)
	root.add_child(view)
	await h.frames(3)
	t.truth(painted[0] > 0, "every kind of object paints")
	view.queue_free()
