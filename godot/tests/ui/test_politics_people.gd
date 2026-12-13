extends SceneTree

## Politics leads with people. A card
## per counterpart (serif name, muted party, what they ask, how they feel and
## what their seats are, and the promises you can make) replaces the
## counterpart dropdown, and comes before the campaign controls.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new()
	t.equal(DomesticPoliticsDesk.person_mood({"loyalty": 0.42}, 110), "Open · loyalty 42% · 110 seats", "mood reads as a word, a figure and seats")
	t.equal(DomesticPoliticsDesk.person_mood({"loyalty": 0.1}, -1), "Hostile · loyalty 10%", "a wing has no seats of its own")
	t.equal(DomesticPoliticsDesk.offer_verb("law"), "Promise the law", "a law offer is a promise of the law")
	t.equal(DomesticPoliticsDesk.offer_verb("unknown"), "Make an offer", "an unknown kind still reads as an offer")

	var state: GameState = Fixtures._state()
	var factions: Array = []
	for f in state.country.factions:
		factions.append({"id": f.id, "seats": f.seats})
	var desk := DomesticPoliticsDesk.new()
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var results: Array = []
	desk.action_requested.connect(func(kind: String, args: Dictionary): results.append(DomesticPoliticsActions.act(state, kind, args)))
	var model: Dictionary = DomesticPolitics.read_model(state)
	desk.apply_snapshot(model, factions)
	await process_frame
	t.truth(desk.find_child("CounterpartChoice", true, false) == null, "the counterpart dropdown is gone")
	var people: Node = desk.find_child("Counterparts", true, false)
	var counterparts: Array = model.get("counterparts", [])
	t.equal(people.get_child_count(), counterparts.size(), "one card per counterpart")
	t.truth(people.get_index() < desk.find_child("PriorityChoice", true, false).get_index(), "people come before the campaign controls")
	for i in counterparts.size():
		var row: Dictionary = counterparts[i]
		var card: Node = people.get_child(i)
		var tag := String(row["id"])
		var name_label: Label = card.find_child("PersonName", true, false)
		t.truth(name_label.text == String(row["name"]) and name_label.theme_type_variation == &"Headline", "%s: the name in the serif" % tag)
		t.truth((card.find_child("PersonParty", true, false) as Label).text.contains(String(row["title"])), "%s: then the party, muted" % tag)
		var offers: Array = row.get("offers", [])
		var asks: Label = card.find_child("PersonAsks", true, false)
		t.equal(asks.text, "Asks: %s." % String(offers[0]["label"]) if not offers.is_empty() else "Asks nothing of you yet.", "%s: what they ask is their first offer" % tag)
		var seats := -1
		if String(row.get("wing_id", "")) == "":
			for f in factions:
				if f["id"] == row["faction_id"]:
					seats = int(f["seats"])
		t.equal((card.find_child("PersonMood", true, false) as Label).text, DomesticPoliticsDesk.person_mood(row, seats), "%s: mood and seats" % tag)
		var buttons: Array = card.find_child("Offers", true, false).get_children()
		t.equal(buttons.size(), offers.size(), "%s: a button per promise they would take" % tag)
		for j in buttons.size():
			var b: Button = buttons[j]
			t.truth(b.text.begins_with(DomesticPoliticsDesk.offer_verb(String(offers[j]["kind"]))), "%s: named by its verb (%s)" % [tag, b.text])
			t.equal(b.disabled, not bool(offers[j]["enabled"]), "%s: and open only when the model allows" % tag)
			t.truth(not CellFit.elided(b), "%s: reading whole" % tag)
	var open_offer: Button = null
	for b in desk.find_children("Offer_*", "Button", true, false):
		if not (b as Button).disabled:
			open_offer = b
			break
	t.truth(open_offer != null, "sanity: some promise can be made")
	if open_offer != null:
		open_offer.pressed.emit()
	t.truth(not state.domestic.promises.is_empty() and results.back().ok, "making it records the promise")
	desk.queue_free()

	# In the game at 1280x720: the first person is on screen when the desk opens.
	var h = AppHarness.new(self, "test_politics_people")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	app._open_politics()
	await h.frames(4)
	var first: Control = app.find_child("Counterparts", true, false).get_child(0)
	var scroll: Control = app.find_child("DomesticPoliticsScroll", true, false)
	t.truth(scroll.get_global_rect().encloses(first.find_child("Offers", true, false).get_global_rect()), "at 720 the first card, offers and all, shows without scrolling")
	for b in first.find_child("Offers", true, false).get_children():
		t.truth(not CellFit.elided(b) and (b as Control).size.x >= CellFit.label_width(b), "in the game font each offer reads whole (%s, %.0f px)" % [CellFit.full_text(b), (b as Control).size.x])
	for n in ["PersonName", "PersonParty", "PersonAsks", "PersonMood"]:
		t.truth(not (first.find_child(n, true, false) as Label).uppercase, "%s keeps its case" % n)
	h.finish()
	quit(t.finish())
