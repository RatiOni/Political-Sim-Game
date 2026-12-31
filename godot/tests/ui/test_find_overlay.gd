extends SceneTree

## Find (Early Access 2 Dec: search and filter): F3 or the Record desk's Find
## button opens it, typing and the kind dropdown narrow the rows, and choosing a
## row opens what it names, on the item itself. It is one size however many rows
## there are, at 1280x720 and 1920x1080, and it never opens over another overlay.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const ENACT := "minimum_wage_act"

var h
var app: Node


func _initialize() -> void:
	_run.call_deferred()


func _press(keycode: Key, unicode := 0) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.physical_keycode = keycode
	down.unicode = unicode
	down.pressed = true
	root.push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)
	await h.frames(3)


## The Find overlay still open: one that is closing has left the group.
func _overlay() -> FindOverlay:
	for node in get_nodes_in_group(Overlay.GROUP):
		if node is FindOverlay:
			return node
	return null


func _rows(overlay: FindOverlay) -> Array:
	return overlay.find_child("FindRows", true, false).get_children().filter(func(c: Node) -> bool: return c is CellButton)


func _type(overlay: FindOverlay, text: String, kind := 0) -> void:
	(overlay.find_child("FindKind", true, false) as OptionButton).select(kind)
	var field: LineEdit = overlay.find_child("FindField", true, false)
	field.text = text
	field.text_changed.emit(text)
	overlay._refresh()
	await h.frames(2)


## "/" is a character: typed into a text field it types and opens nothing (Find's
## own field, or a field a later change adds to a desk); with none focused it opens
## Find.
func _slash_in_fields(t) -> void:
	await _press(KEY_SLASH, "/".unicode_at(0))
	var overlay := _overlay()
	t.truth(overlay != null, "\"/\" with no field focused opens Find")
	if overlay == null:
		return
	var field: LineEdit = overlay.find_child("FindField", true, false)
	await _press(KEY_SLASH, "/".unicode_at(0))
	t.equal(field.text, "/", "a second \"/\" types into the Find field")
	t.equal(get_nodes_in_group(Overlay.GROUP).size(), 1, "and opens no second overlay")
	await _close_overlays()

	app._go_to_desk("legislation")
	await h.frames(3)
	var desk_field := LineEdit.new()
	app.find_child("LegislationPanel", true, false).add_child(desk_field)
	desk_field.grab_focus()
	await h.frames(2)
	await _press(KEY_SLASH, "/".unicode_at(0))
	t.equal(desk_field.text, "/", "\"/\" types into a focused desk field")
	t.truth(_overlay() == null and not Overlay.any_open(self), "and opens nothing")
	desk_field.unedit()
	await _press(KEY_SLASH, "/".unicode_at(0))
	t.truth(_overlay() == null, "a focused field that is not editing does not open Find either")
	desk_field.free()
	app._close_all_desks()
	await _close_overlays()


## The frame and the result area: what must not change with the results.
func _extent(overlay: FindOverlay) -> Array:
	return [overlay.find_child("OverlayScroll", true, false).size, overlay.find_child("FindResults", true, false).size]


func _close_overlays() -> void:
	for overlay in get_nodes_in_group(Overlay.GROUP):
		(overlay as Overlay).close()
	await h.frames(3)


func _kind_index(id: String) -> int:
	return FindIndex.KINDS.map(func(k: Array) -> String: return k[0]).find(id)


## Open Find, type `text` under `kind`, and press the row whose route is `route`.
func _choose(t, text: String, kind: String, route: Dictionary) -> void:
	await _press(KEY_F3)
	var overlay := _overlay()
	t.truth(overlay != null, "sanity: F3 opens Find for %s" % [route])
	if overlay == null:
		return
	await _type(overlay, text, _kind_index(kind))
	var rows := _rows(overlay).filter(func(r: CellButton) -> bool: return r.get_meta("route") == route)
	t.equal(rows.size(), 1, "sanity: Find offers %s" % [route])
	if rows.is_empty():
		await _close_overlays()
	else:
		(rows[0] as CellButton).pressed.emit()
	await h.frames(6)


## The first bill the choice can pick other than `shown`, or {}.
func _another_bill(choice: OptionButton, shown: String) -> Dictionary:
	for index in choice.item_count:
		var bill: Dictionary = choice.get_item_metadata(index)
		if not choice.is_item_disabled(index) and String(bill["id"]) != shown:
			return bill
	return {}


func _commitment_shown(id: int) -> bool:
	return app.find_child("TrailRow%d" % id, true, false) != null or app.find_child("TrailSettled%d" % id, true, false) != null


## A result lands on the thing it names, not only on its desk: a bill in the
## choice, a law in force on its row, a minister's post, a country, a region's
## dossier from a desk or the world map, a commitment past a kept filter.
func _targets(t) -> void:
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)

	await app._go_to_desk("legislation")
	await h.frames(4)
	var choice: OptionButton = app.find_child("LegislationPanel", true, false).find_child("BillChoice", true, false)
	var shown := String((choice.get_item_metadata(choice.selected) as Dictionary)["id"])
	var bill := _another_bill(choice, shown)
	t.truth(not bill.is_empty(), "sanity: a second bill can be tabled")
	if not bill.is_empty():
		await _choose(t, String(bill["name"]), "law", {"desk": "legislation", "target": bill["id"]})
		t.equal(String((choice.get_item_metadata(choice.selected) as Dictionary)["id"]), String(bill["id"]), "a law row picks that bill on the desk already open")
	await app._go_to_desk("legislation")
	await h.frames(3)

	var state: GameState = app._game._state
	state.player.political_capital = 500.0
	LawActions.propose(state, ENACT)
	for faction in state.country.factions:
		state.pending_law.lobbying_bonus[faction.id] = 1.0
	LawActions.vote(state)
	app.apply_snapshot(app._game.snapshot())
	await h.frames(3)
	t.truth(ENACT in app.snapshot.get("enacted_law_ids", []), "sanity: the law passed")
	var law: Array = (app.snapshot["legislation"]["bills"] as Array).filter(func(b: Dictionary) -> bool: return b["id"] == ENACT)
	await _choose(t, String(law[0]["name"]), "law", {"desk": "legislation", "target": ENACT})
	var repeal: Control = app.find_child("Repeal_%s" % ENACT, true, false)
	t.truth(repeal != null and root.gui_get_focus_owner() == repeal, "a law in force is shown on its row on the books")
	var scroll: Control = app.find_child("BillScroll", true, false)
	t.truth(repeal != null and scroll.get_global_rect().encloses(repeal.get_global_rect()), "and scrolled into view")

	# The US spelling finds Defence, which reads as the desk spells it.
	var found := FindIndex.search(FindIndex.build(app.snapshot, []), "defense", "minister")
	t.truth(found.size() == 1 and String(found[0]["line"]).begins_with("Defence · "), "the Defence minister, spelled as the desk spells it")
	if not found.is_empty():
		await _choose(t, String(found[0]["name"]), "minister", {"desk": "cabinet", "target": "Defense"})
		t.truth(app._open_desk_name() == "cabinet" and app._cabinet.selected == "Defense", "a minister row opens the cabinet desk on the post")
		t.truth(not app._cabinet.find_children("LoadBar", "", true, false).is_empty(), "with the ministries' loads still shown")

	var country: Dictionary = (app.snapshot["diplomacy"] as Array)[-1]
	await _choose(t, String(country["name"]), "country", {"desk": "diplomacy", "target": country["id"]})
	var list: OptionButton = app.find_child("CountryChoice", true, false)
	t.truth(app._open_desk_name() == "diplomacy" and list.get_selected_metadata() == country["id"], "a country row opens diplomacy on that country")

	var region := {"region_id": "anera"}
	await _choose(t, "anera", "region", region)
	t.truth(app._region_panel_open and app.selected_region_id == "anera", "from a desk, a region row opens its dossier")
	app._close_region_panel()
	app._set_scope("world")
	await h.frames(3)
	await _choose(t, "anera", "region", region)
	t.truth(app._scope == "ardenia" and app._region_panel_open, "and from the world map")
	app._close_region_panel()

	var items: Array = app.snapshot["trail"]["open"] + app.snapshot["trail"]["settled"]
	var kept: Array = items.filter(func(r: Dictionary) -> bool: return r.get("kind", "") == "law")
	t.truth(not kept.is_empty(), "sanity: the new law is a commitment")
	if not kept.is_empty():
		var id := int(kept[0]["id"])
		await app._go_to_desk("records")
		await h.frames(3)
		var filter: OptionButton = app._trail_list._filter
		filter.select(4)  # Promises
		filter.item_selected.emit(4)
		await h.frames(3)
		t.truth(not _commitment_shown(id), "sanity: the Promises filter hides the law")
		await app._go_to_desk("records")
		await h.frames(3)
		await _choose(t, String(kept[0]["title"]), "commitment", {"trail_id": id})
		t.truth(_commitment_shown(id), "a commitment row shows past a kept filter")

	# Enter with no match keeps the field, so the next letters still type.
	await _press(KEY_F3)
	var overlay := _overlay()
	if overlay != null:
		var field: LineEdit = overlay.find_child("FindField", true, false)
		await _type(overlay, "zzzzzz")
		await _press(KEY_ENTER)
		t.truth(_overlay() != null and field.is_editing(), "Enter with no match keeps the field editing")
	await _close_overlays()


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_find_overlay")
	app = await h.fresh("government")
	t.equal(Keys.label("find"), "F3", "the key the button's tooltip names is bound")
	var button: Button = app.find_child("FindButton", true, false)
	t.truth(button != null and button.tooltip_text.contains("F3"), "the dashboard has a Find button that names the key")
	await _slash_in_fields(t)

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var where := "at %d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(4)

		await _press(KEY_F3)
		var overlay := _overlay()
		t.truth(overlay != null and Overlay.any_open(self), "F3 opens Find " + where)
		if overlay == null:
			continue
		t.equal(root.gui_get_focus_owner(), overlay.find_child("FindField", true, false), "the cursor is in the field " + where)
		t.equal(_rows(overlay).size(), 0, "nothing typed lists nothing " + where)
		var extent := _extent(overlay)
		var frame: Rect2 = Rect2(overlay.find_child("OverlayScroll", true, false).global_position, extent[0])
		t.truth(frame.position.y >= 0.0 and frame.end.y <= float(size.y) and frame.end.x <= float(size.x),
			"the frame sits inside the window " + where + " (%s)" % [frame])

		# Typing narrows; the overlay does not change size.
		await _type(overlay, "wage")
		var rows := _rows(overlay)
		t.truth(rows.size() >= 1, "a word finds rows " + where)
		t.truth(rows[0].text.to_lower().contains("wage") and rows[0].text.begins_with("Law / "),
			"the best row names the word and leads with its kind (%s) %s" % [rows[0].text, where])
		t.equal(_extent(overlay), extent, "the overlay keeps its size with results " + where)
		await _type(overlay, "zzzzzz")
		t.equal(_rows(overlay).size(), 0, "no match, no rows " + where)
		t.equal(_extent(overlay), extent, "the overlay keeps its size with none " + where)
		# Enter with nothing found does nothing: the overlay stays.
		(overlay.find_child("FindField", true, false) as LineEdit).text_submitted.emit("zzzzzz")
		await h.frames(2)
		t.truth(_overlay() != null and Overlay.any_open(self), "Enter with no result leaves Find open " + where)

		# A kind with nothing typed is a filter, and a long one is capped.
		await _type(overlay, "", _kind_index("country"))
		var countries := (app.snapshot["diplomacy"] as Array).size()
		t.equal(_rows(overlay).size(), mini(countries, FindOverlay.MAX_ROWS), "Countries with nothing typed lists them all " + where)
		t.equal(_extent(overlay), extent, "the overlay keeps its size with a full list " + where)
		await _type(overlay, "", _kind_index("law"))
		t.equal(_rows(overlay).size(), (app.snapshot["legislation"]["bills"] as Array).size(), "Laws lists every bill " + where)

		# Enter opens the first row: a law opens the Legislation desk.
		await _type(overlay, "minimum wage")
		(overlay.find_child("FindField", true, false) as LineEdit).text_submitted.emit("minimum wage")
		await h.frames(4)
		t.equal(_overlay(), null, "choosing a row closes Find " + where)
		t.equal(app._open_desk_name(), "legislation", "a law opens the Legislation desk " + where)
		app._close_all_desks()
		await _close_overlays()

		# A click: a region selects itself on the map.
		await _press(KEY_F3)
		overlay = _overlay()
		await _type(overlay, "anera", _kind_index("region"))
		rows = _rows(overlay)
		t.truth(rows.size() >= 1, "a region is found by name " + where)
		(rows[0] as CellButton).pressed.emit()
		await h.frames(4)
		t.equal(app.selected_region_id, "anera", "a region row selects that region " + where)
		await _close_overlays()

		# A party opens the Politics desk.
		await _press(KEY_F3)
		overlay = _overlay()
		await _type(overlay, "", _kind_index("party"))
		rows = _rows(overlay)
		t.equal(rows.size(), (app.snapshot["factions"] as Array).size(), "Parties lists every party " + where)
		(rows[0] as CellButton).pressed.emit()
		await h.frames(4)
		t.truth(is_instance_valid(app._politics_desk) and Overlay.any_open(self), "a party opens the Politics desk " + where)
		await _close_overlays()

		# A codex entry opens the codex on that entry.
		var sections: Array = app._codex_sections()
		t.truth(not sections.is_empty(), "sanity: the codex has sections " + where)
		var last: int = sections.size() - 1
		var entry: Dictionary = sections[last]["entries"][0]
		await _press(KEY_F3)
		overlay = _overlay()
		await _type(overlay, String(entry["title"]), _kind_index("codex"))
		# Its own row, not whichever ranks first: another entry may share the word.
		rows = _rows(overlay).filter(func(r: CellButton) -> bool: return r.get_meta("route") == {"codex": [last, 0]})
		t.equal(rows.size(), 1, "a codex entry is found by its title " + where)
		if rows.is_empty():
			continue
		(rows[0] as CellButton).pressed.emit()
		await h.frames(4)
		var title: Label = app.find_child("EntryTitle", true, false)
		t.truth(title != null and title.text == String(entry["title"]).to_upper(), "the codex opens on the entry " + where)
		# F3 does nothing over another overlay.
		await _press(KEY_F3)
		t.equal(_overlay(), null, "Find does not open over the codex " + where)
		await _close_overlays()

		# Escape closes it; so does the button.
		await _press(KEY_F3)
		t.truth(_overlay() != null, "F3 opens Find again " + where)
		await _press(KEY_ESCAPE)
		t.equal(Overlay.any_open(self), false, "Escape closes Find " + where)
		await h.frames(3)
		button.pressed.emit()
		await h.frames(3)
		t.truth(_overlay() != null and Overlay.any_open(self), "the Find button opens it " + where)
		await _close_overlays()

	await _targets(t)
	h.finish()
	quit(t.finish())
