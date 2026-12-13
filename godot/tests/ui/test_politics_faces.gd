extends SceneTree

## L2 phase 1 and visual polish item 6 on the Politics desk (placement spec
## section 3): each person card shows the person's face at 64 px; a bloc
## leader's face carries the bloc's detail, so the bloc
## id reaches the portrait; a bloc leader's card has a [ DEALINGS ] button that
## pins what passed between you, newest first; nothing changes a card's height
## and every offer still reads whole.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const MEMORY := [
	{"kind": "broke", "label": "You broke a promise to them", "day": "1994-06", "ref": "land_act"},
	{"kind": "promised", "label": "You made them a promise", "day": "1994-01", "ref": "land_act"}]


func _initialize() -> void:
	_run.call_deferred()


func _with_leaders(model: Dictionary) -> Dictionary:
	var told: Dictionary = model.duplicate(true)
	for row: Dictionary in told["counterparts"]:
		if String(row.get("wing_id", "")) != "":
			row["leader"] = {"id": "leader_" + String(row["wing_id"]), "bloc_id": String(row["wing_id"]), "name": String(row["name"]),
				"gender": "f", "stance": "land before markets", "memory": MEMORY.duplicate(true)}
	return told


func _run() -> void:
	var t = T.new()
	var state: GameState = Fixtures._state()
	var factions: Array = []
	for f in state.country.factions:
		factions.append({"id": f.id, "seats": f.seats, "color": f.color})
	var model: Dictionary = DomesticPolitics.read_model(state)
	for row: Dictionary in model["counterparts"]:
		row.erase("leader")
	var desk := DomesticPoliticsDesk.new()
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.apply_snapshot(model, factions)
	await process_frame
	await process_frame
	var people: Node = desk.find_child("Counterparts", true, false)
	var heights: Array = people.get_children().map(func(c: Control) -> float: return c.size.y)
	for card: Control in people.get_children():
		var face := card.find_child("Face", true, false) as DossierPortrait
		t.truth(face != null and face.custom_minimum_size == DomesticPoliticsDesk.FACE, "%s: a face at 64 px" % card.name)
		t.truth(card.find_child("DealingsButton", true, false) == null, "%s: no DEALINGS without a leader" % card.name)

	desk.apply_snapshot(_with_leaders(model), factions)
	await process_frame
	await process_frame
	t.equal(people.get_children().map(func(c: Control) -> float: return c.size.y), heights, "with leaders every card keeps its height")
	var bloc_cards := 0
	for i in people.get_child_count():
		var row: Dictionary = _with_leaders(model)["counterparts"][i]
		var card: Control = people.get_child(i)
		var face := card.find_child("Face", true, false) as DossierPortrait
		var dealings := card.find_child("DealingsButton", true, false) as Button
		if row.has("leader"):
			bloc_cards += 1
			var colour := DomesticPoliticsDesk.party_colour(factions, String(row["faction_id"]))
			var leader: Dictionary = row["leader"]
			var with_bloc := PortraitGen.generate(String(leader["id"]), colour, "f", String(leader["bloc_id"]))
			var without := PortraitGen.generate(String(leader["id"]), colour, "f", "")
			t.truth(face.picture().get_data() == with_bloc.get_data() and with_bloc.get_data() != without.get_data(), "%s: the leader's face carries the bloc's detail" % card.name)
			t.truth(dealings != null and not dealings.disabled and dealings.custom_minimum_size.y >= 24, "%s: a [ DEALINGS ] button, at least 24 px" % card.name)
		else:
			t.truth(dealings == null, "%s: a party negotiator has no DEALINGS" % card.name)
	t.truth(bloc_cards > 0, "sanity: the model has bloc leaders (%d)" % bloc_cards)

	# DEALINGS pins what passed between you, newest first, in the cause-list frame.
	var first_bloc: Button = desk.find_child("DealingsButton", true, false)
	first_bloc.pressed.emit()
	await process_frame
	var pinned := CauseList.pinned()
	t.truth(pinned != null, "DEALINGS pins the list")
	if pinned != null:
		var rows: Array = pinned.find_children("Row*", "Label", true, false)
		t.equal(rows.size(), MEMORY.size(), "one line per dealing")
		t.truth((rows[0] as Label).text.contains("You broke a promise to them") and (rows[0] as Label).text.ends_with("Jun 94"), "newest first, with its month (%s)" % (rows[0] as Label).text)
		t.equal((rows[0] as Label).get_theme_color("font_color"), UiPalette.BAD, "a broken promise inks bad")
		t.equal((rows[1] as Label).get_theme_color("font_color"), UiPalette.TEXT, "a promise made inks plain")
		CauseList.unpin()
		await process_frame
	var empty: Dictionary = _with_leaders(model)
	for row: Dictionary in empty["counterparts"]:
		if row.has("leader"):
			row["leader"]["memory"] = []
	desk.apply_snapshot(empty, factions)
	await process_frame
	t.truth((desk.find_child("DealingsButton", true, false) as Button).disabled, "with nothing passed between you, DEALINGS waits")
	desk.queue_free()
	await process_frame

	# In the game at 1280x720 the first card, offers and all, still shows whole.
	var h = AppHarness.new(self, "test_politics_faces")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	app.apply_snapshot(app.snapshot.merged({"domestic": _with_leaders(app.snapshot.get("domestic", {}))}, true))
	app._open_politics()
	await h.frames(4)
	var first: Control = app.find_child("Counterparts", true, false).get_child(0)
	var scroll: Control = app.find_child("DomesticPoliticsScroll", true, false)
	t.truth(scroll.get_global_rect().encloses(first.find_child("Offers", true, false).get_global_rect()), "720: the first card, offers and all, shows without scrolling")
	for b in first.find_child("Offers", true, false).get_children():
		t.truth(not CellFit.elided(b), "720: each offer reads whole beside the face (%s)" % CellFit.full_text(b))
	h.finish()
	quit(t.finish())
