extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const Desk = preload("res://scripts/ui/domestic_politics_desk.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var t := T.new()
	var state: GameState = Fixtures._state()
	var desk := Desk.new()
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var results: Array = []
	desk.action_requested.connect(func(kind: String, args: Dictionary): results.append(DomesticPoliticsActions.act(state, kind, args)))
	desk.apply_snapshot(DomesticPolitics.read_model(state))
	var priority: OptionButton = desk.find_child("PriorityChoice", true, false)
	for i in priority.item_count:
		if priority.get_item_metadata(i) == "minimum_wage_act":
			priority.select(i)
			priority.item_selected.emit(i)
			break
	t.equal(state.domestic.priority_bill_id, "minimum_wage_act", "choosing a priority through the desk records it")
	desk.apply_snapshot(DomesticPolitics.read_model(state))
	var region: OptionButton = desk.find_child("CampaignRegionChoice", true, false)
	var button: Button = desk.find_child("CampaignButton", true, false)
	for i in range(1, region.item_count):
		region.select(i)
		region.item_selected.emit(i)
		if not button.disabled:
			break
	t.truth(not button.disabled, "an accessible region offers a campaign")
	button.pressed.emit()
	t.truth(results.back().ok and state.domestic.campaigns.size() == 1, "campaign button performs the actual campaign action")
	desk.apply_snapshot(DomesticPolitics.read_model(state))
	t.truth(button.disabled, "the monthly campaign limit is shown")
	# A card per counterpart replaces the dropdown.
	var card: Node = desk.find_child("Counterpart_*", true, false)
	t.truth(card != null, "each counterpart has a card")
	var offer: Button = card.find_child("Offer_*", true, false) if card != null else null
	t.truth(offer != null and not offer.disabled, "a counterpart exposes a real offer")
	if offer != null and not offer.disabled:
		offer.pressed.emit()
	t.truth(not state.domestic.promises.is_empty(), "accepting an offer records the promise")
	state.domestic.interactive_elections = true
	Elections.hold(state, false)
	desk.apply_snapshot(DomesticPolitics.read_model(state))
	var decline: Button = desk.find_child("DeclineOffice", true, false)
	t.truth(decline != null, "the election asks the player about office")
	if decline != null:
		decline.pressed.emit()
	t.truth(state.domestic.pending_formation.is_empty() and not state.player.in_government, "choosing opposition settles the counted election")
	var coalition_state: GameState = Fixtures._state("opposition")
	coalition_state.domestic.interactive_elections = true
	for faction in coalition_state.country.factions:
		faction.support = 1.0 / coalition_state.country.factions.size()
		for local in coalition_state.regions.values():
			local.party_support[faction.id] = faction.support
			local.support_anchor[faction.id] = faction.support
	Elections.hold(coalition_state, false)
	var coalition_desk := Desk.new()
	root.add_child(coalition_desk)
	coalition_desk.action_requested.connect(func(kind: String, args: Dictionary): DomesticPoliticsActions.act(coalition_state, kind, args))
	coalition_desk.apply_snapshot(DomesticPolitics.read_model(coalition_state))
	var coalition_button: Button = coalition_desk.find_child("CoalitionOption", true, false)
	t.truth(coalition_button != null, "a viable player-led coalition is offered")
	if coalition_button != null:
		coalition_button.pressed.emit()
	t.truth(coalition_state.player.in_government and coalition_state.domestic.pending_formation.is_empty(), "the chosen coalition takes office through the desk")
	coalition_desk.queue_free()
	var refused_desk := Desk.new()
	root.add_child(refused_desk)
	var refused_model: Dictionary = DomesticPolitics.read_model(coalition_state)
	refused_model["formation"] = {"title": "Choose", "count": "", "turnout": 0.6, "can_decline": true, "options": [
		{"label": "Willing", "faction_ids": ["a"], "willing": true, "refusals": []},
		{"label": "Refused", "faction_ids": ["b"], "willing": false, "refusals": ["The Agrarian Union will not sit with you."]}]}
	refused_desk.apply_snapshot(refused_model)
	var offers: Array = refused_desk.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text in ["Willing", "Refused"])
	var reasons: Array = refused_desk.find_children("CoalitionRefusal*", "Label", true, false)
	t.truth(offers.size() == 2 and not (offers[0] as Button).disabled, "a willing coalition can be chosen")
	t.truth((offers[1] as Button).disabled and (offers[1] as Button).tooltip_text.contains("will not sit"), "a refused one cannot, and its hover says why")
	t.truth(reasons.size() == 1 and (reasons[0] as Label).text.contains("Agrarian Union") and (reasons[0] as Label).text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, "the refusal is written under it, on one trimmed line")
	refused_desk.queue_free()
	for viewport_size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = viewport_size
		await process_frame
		await process_frame
		t.truth(desk.get_combined_minimum_size().x <= viewport_size.x and desk.get_combined_minimum_size().y <= viewport_size.y,
			"politics desk minimum fits %dx%d" % [viewport_size.x, viewport_size.y])
		t.truth(desk.find_child("DomesticPoliticsScroll", true, false) is ScrollContainer, "politics desk content remains scrollable")
	desk.queue_free()
	quit(t.finish())
