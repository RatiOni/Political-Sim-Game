extends SceneTree

## The campaign bus on the dashboard: offered only in the month before a vote,
## floating over the map without holding the clock or resizing anything; map
## clicks and the list send it; it gets there and the strip shows the poll
## move; hiding it changes nothing; a load replays nothing.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Bus = preload("res://scripts/native/actions/stage/campaign_bus.gd")

var t = TestSupportScript.new()
var h
var app: Node
var game: Node
var map: ArdeniaMap
var _strip_size := Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	h = AppHarness.new(self, "test_campaign_bus_app")
	app = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	game = app._game
	map = app.get_node("%ArdeniaMap")
	var feature: Object = app._stage.features.get("campaign_bus")
	t.truth(feature != null, "the stage loads the bus")
	if feature == null:
		h.finish()
		quit(t.finish())
		return
	t.truth(_strip() == null, "no strip outside the month before a vote")

	var settings := root.get_node("Settings")
	settings.set_value("display/reduced_motion", false)
	var map_size := map.size
	var wants: Vector2 = app.get_combined_minimum_size()
	game._state.turn = 47
	app.apply_snapshot(game.snapshot())
	await h.frames(3)
	var strip := _strip()
	t.truth(strip != null and strip.is_visible_in_tree(), "the month before the vote, the strip floats over the map")
	if strip == null:
		h.finish()
		quit(t.finish())
		return
	t.truth(Rect2(map.global_position, map.size).encloses(strip.get_global_rect()), "inside the map")
	_nothing_is_cut_off(strip)
	_strip_size = strip.size
	t.equal(map.size, map_size, "the map keeps its size")
	t.equal(app.get_combined_minimum_size(), wants, "and the dashboard asks for no more room")
	t.truth(not app._clock_held(), "the clock keeps running")

	await _ignoring_it_changes_nothing()
	await _the_list_and_the_map_send_it(feature)
	await _a_refusal_does_not_linger()
	await _it_drives_there_and_the_poll_moves(feature)
	await _reduced_motion_jumps(feature)
	await _a_load_replays_nothing(feature)
	await _the_vote_takes_it_down()
	settings.set_value("display/reduced_motion", false)
	h.finish()
	quit(t.finish())


func _text_width(control: Control, text: String) -> float:
	return control.get_theme_font("font", "Label").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		control.get_theme_font_size("font_size", "Label")).x


## At the smallest window: the longest region name shows whole, and every
## region the bus can visit can still be clicked beside the strip.
func _nothing_is_cut_off(strip: Control) -> void:
	var longest := ""
	for choice: Dictionary in game.snapshot().stage.campaign_bus.choices:
		if String(choice.name).length() > longest.length():
			longest = choice.name
	var chip := strip.find_child("BusStop4", true, false) as CellButton
	var was := chip.text
	chip.text = Bus.TEXT.stop % [4, longest] + Bus.TEXT.drop
	t.truth(_text_width(chip, chip.label_text()) <= chip.size.x - 8.0, "a stop chip holds %s whole" % longest)
	chip.text = was
	var status := strip.find_child("BusStatus", true, false) as Label
	for line in [Bus.TEXT.poll % [longest, 30.0, 31.2], Bus.TEXT.hover % [longest, 30.0, "28 Mar"],
			Bus.TEXT.hover_stop % [longest, 4], Bus.TEXT.hover_driving % [longest, 4], Bus.TEXT.hover_done % longest,
			"%s · %s" % [Bus.TEXT.vote_in % 28, Bus.TEXT.there % longest]]:
		t.truth(_text_width(status, line) <= status.size.x, "the line fits: %s" % line)
	var hidden: Array = []
	for id in map._geo.seeds:
		if String(game._state.regions[id].control) != "separatist" \
				and Rect2(strip.position, strip.size).has_point(map.map_to_local(map._geo.seeds[id])):
			hidden.append(id)
	t.equal(hidden, [], "no region the bus can visit sits under the strip")


func _strip() -> Control:
	return map.find_child("BusStrip", true, false) as Control


func _in_strip(node_name: String) -> Node:
	return _strip().find_child(node_name, true, false)


func _status() -> String:
	return (_in_strip("BusStatus") as Label).text


func _stops() -> Array:
	return game._state.campaign_meta.get("campaign_bus", {}).get("stops", [])


func _advance(days: int) -> void:
	for i in days:
		app._apply_day_result(game.advance_day())
		await h.frames(1)


## Watched or hidden, days without a stop are the same days.
func _ignoring_it_changes_nothing() -> void:
	game.save(h.slot)
	var twin = NativeGameScript.new()
	root.add_child(twin)
	t.truth(twin.load(h.slot, true).get("ok", false), "a twin of the campaign loads")
	await _advance(3)
	for i in 3:
		twin.advance_day()
	t.equal(game._state.to_dict(), twin._state.to_dict(), "watching the strip changes nothing")
	(_in_strip("BusHide") as Button).pressed.emit()
	await h.frames(2)
	t.truth(not _in_strip("BusBody").visible and _in_strip("BusChip").visible, "hidden, it folds to a button")
	await _advance(2)
	for i in 2:
		twin.advance_day()
	t.equal(game._state.to_dict(), twin._state.to_dict(), "nor does hiding it")
	(_in_strip("BusChip") as Button).pressed.emit()
	await h.frames(2)
	t.truth(_in_strip("BusBody").visible, "and opens again")
	twin.free()
	h.wipe_slot()


## `second` marks the press as the second half of a double click.
func _click(at: Vector2, second := false) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.double_click = second and pressed
		event.position = map.global_position + at
		event.global_position = event.position
		root.push_input(event)
	await h.frames(3)


func _hover(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = map.global_position + at
	event.global_position = event.position
	root.push_input(event)
	await h.frames(3)


func _a_refusal_does_not_linger() -> void:
	var zavost: Vector2 = map.map_to_local(map._geo.seeds["zavost"])
	await _advance(1)  # the bus is on the road to Zavost
	(_in_strip("BusPick") as Button).pressed.emit()
	await h.frames(2)
	await _hover(zavost)
	var hovered := _status()
	t.truth(hovered != Bus.TEXT.hover_stop % ["Zavost", 1], "no offer to drop a stop the bus is driving to")
	await _click(zavost)
	t.equal(_status(), Bus.TEXT.under_way, "and a click on it is refused")
	await _advance(1)
	t.truth(_status() != Bus.TEXT.under_way, "the refusal is gone the next day: %s" % _status())
	t.truth((_in_strip("BusStop1") as Button).disabled, "nor can its chip be pressed")
	(_in_strip("BusPick") as Button).pressed.emit()
	await h.frames(2)
	t.equal(hovered, Bus.TEXT.hover_driving % ["Zavost", 1], "hovering says the bus is on its way")


func _the_list_and_the_map_send_it(feature: Object) -> void:
	var add := _in_strip("BusAdd") as OptionButton
	var index := -1
	for i in add.item_count:
		if String(add.get_item_metadata(i)) == "zavost":
			index = i
	t.truth(index > 0, "the list offers Zavost")
	t.truth(not add.get_item_text(index).is_empty(), "with its date and poll")
	add.item_selected.emit(index)
	await h.frames(3)
	t.equal(_stops().map(func(s): return s.region_id), ["zavost"], "choosing it sends the bus")

	var darev: Vector2 = map.map_to_local(map._geo.seeds["darev"])
	var strip_rect := Rect2(_strip().position, _strip().size)
	t.truth(Rect2(Vector2.ZERO, map.size).has_point(darev) and not strip_rect.has_point(darev),
		"sanity: Darev is on screen and not under the strip")
	(_in_strip("BusPick") as Button).pressed.emit()
	await h.frames(2)
	await _click(darev)
	t.equal(_stops().map(func(s): return s.region_id), ["zavost", "darev"], "a click on the map adds a stop")
	t.truth(not app._region_focus, "without opening the region brief")
	t.equal(_strip().size, _strip_size, "the strip keeps its size as stops fill it")
	await _click(darev)
	t.equal(_stops().size(), 1, "a second click drops it")
	await _click(darev)
	await _click(darev, true)
	t.equal(_stops().size(), 2, "a double click adds the stop once and keeps it")
	await _click(darev)
	t.equal(_stops().size(), 1, "and one more click drops it")
	(_in_strip("BusPick") as Button).pressed.emit()
	await h.frames(2)
	await _click(darev)
	t.truth(app._region_focus and app.selected_region_id == "darev", "with picking off, a click opens the brief as before")
	t.equal(_stops().size(), 1, "and adds nothing")
	app._leave_region_focus()
	await h.frames(2)


func _it_drives_there_and_the_poll_moves(feature: Object) -> void:
	var layer: Node2D = feature._buses
	t.truth(layer.player.lengths[-1] > layer.player.shown, "a road runs ahead of the bus to its stop")
	t.truth(not layer.rival.is_empty(), "the rival's bus is on the map too")
	var arrive := int(_stops()[0].arrive)
	for i in 40:
		if game._state.day_index >= arrive - 1:
			break
		await _advance(1)
	await h.frames(5)
	t.truth(not _status().contains("→"), "nothing has moved before it gets there")
	# Looked at before any frame passes: the move is still to be made.
	app._apply_day_result(game.advance_day())
	var target: float = layer.player.target
	t.truth(target > 0.0 and layer.player.shown < target, "the bus glides the day's road")
	layer._process(2.0)
	t.equal(layer.player.shown, target, "and reaches the city")
	await create_timer(1.6).timeout  # the poll moves over a little more than a second
	var stop: Dictionary = game.snapshot().stage.campaign_bus.stops[0]
	t.truth(float(stop.after) - float(stop.before) > 0.005, "the stop lifts Zavost's poll by more than half a point")
	t.equal(_status(), Bus.TEXT.poll % [stop.name, float(stop.before) * 100.0, float(stop.after) * 100.0],
		"and the strip ends on the move: %s" % _status())
	t.truth(layer.flags.size() == 1 and layer.flags[0].done, "its flag is marked done")
	(_in_strip("BusPick") as Button).pressed.emit()
	await h.frames(2)
	await _hover(map.map_to_local(map._geo.seeds["zavost"]))
	var visited := _status()
	t.truth(visited != Bus.TEXT.hover_stop % ["Zavost", 1], "no offer to drop a visited stop")
	(_in_strip("BusPick") as Button).pressed.emit()
	await h.frames(2)
	t.equal(visited, Bus.TEXT.hover_done % "Zavost", "hovering says the bus has been there")


func _reduced_motion_jumps(feature: Object) -> void:
	root.get_node("Settings").set_value("display/reduced_motion", true)
	var add := _in_strip("BusAdd") as OptionButton
	for i in add.item_count:
		if String(add.get_item_metadata(i)) == "kostrel":
			add.item_selected.emit(i)
	await h.frames(2)
	var layer: Node2D = feature._buses
	var was: float = layer.player.shown
	app._apply_day_result(game.advance_day())
	t.truth(layer.player.target > was, "sanity: the day moved the bus")
	t.equal(layer.player.shown, layer.player.target, "with reduced motion it jumps to the day's place")
	await h.frames(2)


func _a_load_replays_nothing(feature: Object) -> void:
	app.save_slot = h.slot
	game.save(h.slot)
	t.truth(app._do_load(), "the campaign loads back")
	await h.frames(5)
	t.truth(_strip() != null, "the strip is back")
	t.truth(not _status().contains("→"), "and the arrival is not replayed: %s" % _status())


func _the_vote_takes_it_down() -> void:
	var turn: int = game._state.turn
	for i in 40:
		if game._state.turn != turn:
			break
		await _advance(1)
	await h.frames(5)
	t.truth(not game._state.campaign_meta.has("campaign_bus"), "the vote clears the plan")
	t.truth(_strip() == null, "and the strip goes")
