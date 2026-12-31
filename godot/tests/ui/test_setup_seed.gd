extends SceneTree

## Plan 2e, a seed you can see: the setup screen shows the campaign's seed and
## takes one. A typed seed reaches GameFlow and the campaign; an empty field
## draws a fresh one; anything but digits is refused, and no edit is ever
## turned into a different seed.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
## The top of randi()'s range, the highest seed the field takes.
const TOP := 4294967295

var t = TestSupportScript.new()


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int = 2) -> void:
	for _i in count:
		await process_frame


func _key(keycode: Key, unicode := 0) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.unicode = unicode
	key.pressed = true
	root.push_input(key)


## Real keystrokes, one a frame, so the field does what a player would see it
## do (LineEdit delivers text_changed deferred).
func _type(field: LineEdit, text: String) -> void:
	field.grab_focus()
	field.edit()
	for i in text.length():
		_key(KEY_NONE, text.unicode_at(i))
		await _frames(1)


func _enter(field: LineEdit) -> void:
	field.grab_focus()
	field.edit()
	_key(KEY_ENTER)


## A paste over the whole field: the text arrives at once.
func _paste(field: LineEdit, text: String) -> void:
	field.text = text
	field.text_changed.emit(text)


func _part(screen: Node, part: String) -> Control:
	return screen.find_child(part, true, false) as Control


func _run() -> void:
	var options: Dictionary = NativeGameScript.campaign_options()
	await _field_rules(options)
	await _reaches_campaign()
	await _fits_720(options)
	_replays()
	quit(t.finish())


## The field's tooltip promises that the same seed plays the same campaign.
func _replays() -> void:
	var first := _half_year(777)
	t.truth(_half_year(777) == first, "the same seed plays the same half year")
	t.truth(_half_year(778) != first, "and another seed does not")


func _half_year(campaign_seed: int) -> String:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": campaign_seed})
	for i in 180:
		game.advance_day()
	var played := JSON.stringify(game.snapshot())
	game.queue_free()
	return played


func _field_rules(options: Dictionary) -> void:
	var setup := CampaignSetupScreen.open(root, options, "contextual")
	await _frames()
	var field := _part(setup, "SeedField") as LineEdit
	var name_field := _part(setup, "PlayerName") as LineEdit
	var begin := _part(setup, "BeginButton") as Button
	var began := [0]
	setup.begin.connect(func(_d: String, _b: String) -> void: began[0] += 1)
	t.truth(field != null, "the setup shows a seed field")
	var shown := field.text
	t.truth(shown.is_valid_int() and shown.to_int() >= 0 and shown.to_int() <= TOP, "prefilled with a seed (%s)" % shown)
	t.equal(setup.campaign_seed, shown.to_int(), "which is the one Begin would use")
	t.truth(field.tooltip_text != "", "and it says what it is on hover")
	t.truth(setup.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "Seed"), "beside a Seed label")

	_paste(field, "")
	t.truth(setup.campaign_seed == -1 and not begin.disabled, "an empty field leaves the seed to the campaign, and can begin")
	await _type(field, "1234")
	t.equal(field.text, "1234", "typed digits go in")
	t.equal(setup.campaign_seed, 1234, "and are the seed")
	await _type(field, "ab-. x")
	t.equal(field.text, "1234", "typed letters, signs and spaces do not")
	field.caret_column = 2
	await _type(field, "x9")
	t.equal(field.text, "12934", "and a refused key leaves the caret where it was")

	_paste(field, " %d " % TOP)
	t.truth(field.text == str(TOP) and setup.campaign_seed == TOP and not begin.disabled, "the highest seed is taken, the spaces round it dropped")
	for bad in ["-42", "1,234", "12 34", "0x1F"]:
		_paste(field, bad)
		t.truth(field.text == str(TOP) and setup.campaign_seed == TOP, "pasting '%s' changes nothing, so it never becomes another seed" % bad)

	for big in [str(TOP + 1), "99999999999999999999", "00000000001"]:
		_paste(field, big)
		t.equal(field.text, big, "%s is shown whole, never cut to fit" % big)
		t.truth(begin.disabled and begin.tooltip_text != "", "%s stops Begin, and says why" % big)
	_paste(name_field, "Ada")
	t.truth(begin.disabled, "editing the name does not re-open Begin while the seed is bad")
	_enter(field)
	t.equal(began[0], 0, "nor does Enter begin")
	_paste(field, "7")
	t.truth(not begin.disabled and begin.tooltip_text == "", "a good seed re-opens it")
	_paste(name_field, "")
	t.truth(begin.disabled and begin.tooltip_text != "", "and a blank name still stops it")
	_paste(name_field, "Ada")
	# A last key and Enter in one frame, before text_changed is delivered.
	field.text = ""
	field.grab_focus()
	field.edit()
	_key(KEY_NONE, "8".unicode_at(0))
	_key(KEY_ENTER)
	t.equal(began[0], 1, "Enter in the seed field begins")
	t.equal(setup.campaign_seed, 8, "with what is in the field then")

	var again := CampaignSetupScreen.open(root, options, "contextual")
	await _frames()
	t.truth((_part(again, "SeedField") as LineEdit).text != shown, "each new campaign draws a fresh one")
	again.close()
	await _frames()


## The menu hands over to the dashboard after a beat (a deferred change, or
## behind a fade), so wait for it rather than count frames.
func _dashboard() -> Node:
	var deadline := Time.get_ticks_msec() + 30000
	while current_scene == null and Time.get_ticks_msec() < deadline:
		await process_frame
	return current_scene


## Through the menu to the dashboard it opens, as a player goes.
func _reaches_campaign() -> void:
	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames()
	var flow := root.get_node("GameFlow")
	var game := root.get_node("NativeGame")
	for typed in ["3141592653", ""]:
		menu.call("_new_campaign", "contextual")
		await _frames()
		var setup: CampaignSetupScreen = get_nodes_in_group(Overlay.GROUP)[-1]
		_paste(_part(setup, "SeedField") as LineEdit, typed)
		(_part(setup, "BeginButton") as Button).pressed.emit()
		var dashboard := await _dashboard()
		if typed == "":
			t.truth(flow.pending_seed > 0 and flow.pending_seed != 3141592653, "a cleared field draws a fresh seed")
		else:
			t.equal(flow.pending_seed, typed.to_int(), "a typed seed reaches GameFlow")
		t.equal(game._state.campaign_meta["seed"], flow.pending_seed, "and the campaign that opens")
		dashboard.queue_free()
		await _frames()

	# With another panel open the menu begins without the setup screen.
	var cover := Overlay.new()
	root.add_child(cover)
	flow.pending_seed = 3141592653
	menu.call("_new_campaign", "contextual")
	var dashboard := await _dashboard()
	t.truth(flow.pending_seed > 0 and flow.pending_seed != 3141592653, "without the setup screen the seed stays random")
	cover.close()
	dashboard.queue_free()
	menu.queue_free()
	await _frames()


func _fits_720(options: Dictionary) -> void:
	# The dashboard leaves the window's own size as the layout size, so a menu
	# after a game lays out at a true 1280x720.
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var setup := CampaignSetupScreen.open(root, options, "contextual")
	await _frames()
	var window := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var name_field := _part(setup, "PlayerName")
	var field := _part(setup, "SeedField") as LineEdit
	for part in [name_field, field, _part(setup, "BackButton"), _part(setup, "BeginButton")]:
		t.truth(window.encloses(part.get_global_rect()), "720: %s sits inside the window" % part.name)
	t.truth(not (_part(setup, "OverlayScroll") as ScrollContainer).get_v_scroll_bar().visible, "720: nothing scrolls")
	t.equal(field.get_global_rect().position.y, name_field.get_global_rect().position.y, "720: on the name's row, so no line is added")
	var needed := field.get_theme_font("font").get_string_size(str(TOP), HORIZONTAL_ALIGNMENT_LEFT, -1,
		field.get_theme_font_size("font_size")).x + field.get_theme_stylebox("normal").get_minimum_size().x
	t.truth(needed <= field.size.x, "720: all ten digits show (%.0f of %.0f)" % [needed, field.size.x])
	setup.close()
