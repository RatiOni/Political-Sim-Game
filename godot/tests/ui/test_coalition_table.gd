extends SceneTree

## The morning-after table on the real dashboard. It comes with a government to
## form and not otherwise; Escape hands over to the desk list and changes
## nothing; forming at the table equals the list's own call; the ministries slide
## to their parties and two can be swapped; reduced motion keeps everything still.

const DomesticDesk = preload("res://scripts/ui/domestic_politics_desk.gd")
const T = preload("res://scripts/native/testing/test_support.gd")
const Harness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = Harness.new(self, "test_coalition_table")
	await _test_the_table_comes_and_goes(t, h, await h.fresh("government"))
	await _test_a_ribbon_waits_for_the_table(t, h, await h.fresh("government"))
	await _test_forming_at_the_table(t, h, await h.fresh("government"))
	await _test_reduced_motion(t, h, await h.fresh("government"))
	await _test_staying_in_opposition(t, h, await h.fresh("government"))
	await _test_coming_from_opposition(t, h, await h.fresh("opposition"))
	h.finish()
	quit(t.finish())


static func _table(app: Node) -> Control:
	for frame in app.get_tree().get_nodes_in_group(Overlay.GROUP):
		var moment: Variant = frame.get("moment")
		if moment != null and moment.name == &"CoalitionTable":
			return moment
	return null


## Every line on a party's card stays on the card and shows whole, and so do the buttons.
static func _nothing_cut_off(t, view: Control) -> void:
	for card: Button in view.find_children("Seat_*", "Button", true, false):
		for label: Label in card.find_children("*", "Label", true, false):
			var whole := label.get_visible_line_count() >= label.get_line_count() \
				if label.autowrap_mode != TextServer.AUTOWRAP_OFF else not CellFit.elided(label)
			t.truth(label.text == "" or (whole and label.position.x + label.size.x <= card.size.x),
				"%s: '%s' fits its card" % [card.name, label.text])
	for node_name in ["TableForm", "TableDecline"]:
		var button := _find(view, node_name) as Button
		t.truth(button == null or not CellFit.elided(button), "%s shows whole" % node_name)


## Ministry chips stay clear of each other and of the words on the cards.
static func _chips_clear(t, view: Control) -> void:
	var chips := view.find_children("Ministry_*", "Button", true, false).filter(func(c: Button) -> bool: return c.visible)
	var words: Array[Rect2] = []
	for card: Button in view.find_children("Seat_*", "Button", true, false):
		for label: Label in card.find_children("*", "Label", true, false):
			if label.text != "":
				var tall := label.get_visible_line_count() * label.get_line_height()
				words.append(Rect2(card.position + label.position, Vector2(label.size.x, tall)))
	for i in chips.size():
		var area: Rect2 = chips[i].get_rect()
		t.truth(not words.any(func(w: Rect2) -> bool: return w.intersects(area)), "%s covers no words" % chips[i].name)
		for j in range(i + 1, chips.size()):
			t.truth(not area.intersects(chips[j].get_rect()), "%s clear of %s" % [chips[i].name, chips[j].name])


static func _find(view: Control, node_name: String) -> Control:
	return view.find_child(node_name, true, false) as Control


static func _chip(view: Control, portfolio: String) -> Button:
	return view.find_child("Ministry_%s" % portfolio.replace(" ", "_"), true, false) as Button


static func _within(card: Control, chip: Control) -> bool:
	return card != null and chip != null \
		and Rect2(card.position, card.size).encloses(Rect2(chip.position, chip.size))


static func _minister(app: Node, portfolio: String) -> Minister:
	return CabinetActions._minister_for(app._game._state, portfolio)


static func _portfolio_held_by(app: Node, own: bool) -> String:
	var s: GameState = app._game._state
	for m in s.ministers:
		if (m.faction_id == s.player.faction_id) == own:
			return m.portfolio
	return ""


static func _shared_offer(s: GameState) -> Dictionary:
	for option in Elections.coalition_options(s):
		if not bool(option.willing) or (option.faction_ids as Array).size() < 2:
			continue
		var trial := GameState.from_dict(s.to_dict())
		Elections.settle(trial, option.faction_ids)
		var holders := {}
		for m in trial.ministers:
			holders[m.faction_id] = true
		if holders.size() >= 2:
			return option
	return {}


## The demand a party's card shows, or "".
static func _asks(card: Control) -> String:
	for label: Label in card.find_children("*", "Label", true, false):
		if label.text.begins_with("Wants") or label.text.begins_with("Programme"):
			return label.text
	return ""


## The count on the real clock. Election night goes first.
func _reach_election(t, h, app: Node) -> void:
	var s: GameState = app._game._state
	s.turn = 47
	s.year = 1997
	s.month = 2
	s.day = 28
	s.active_budget.year = s.year  # the settlement moves with the date, so it saves
	app._apply_day_result(app._game.advance_day())
	await h.frames(4)
	var night: Array = get_nodes_in_group(Overlay.GROUP).filter(func(n: Node) -> bool: return n.get("moment") != null)
	t.truth(not night.is_empty() and _table(app) == null, "election night goes first and the table waits for it")
	t.truth(not is_instance_valid(app._politics_desk), "and the desk list waits for the table")
	t.truth(app._clock_held(), "and so does the clock")
	for frame: Node in night:
		frame.close()
	await h.frames(8)


func _test_the_table_comes_and_goes(t, h, app: Node) -> void:
	var game: Node = app._game
	t.truth(app._stage.features.has("coalition_table"), "the stage loads the table")
	await h.tick(2)
	t.truth(_table(app) == null, "an ordinary day brings no table")

	await _reach_election(t, h, app)
	t.truth(_table(app) != null, "a government to form brings the table")
	t.truth(not is_instance_valid(app._politics_desk), "the desk list is not opened under it")
	t.truth(app._clock_held(), "the clock is held")
	var before: Dictionary = game._state.to_dict()
	var esc := InputEventAction.new()
	esc.action = "back"
	esc.pressed = true
	root.push_input(esc)
	await h.frames(10)
	t.truth(_table(app) == null, "Escape leaves the table")
	t.truth(is_instance_valid(app._politics_desk), "and the desk list opens as before")
	t.equal(game._state.to_dict(), before, "leaving it decides nothing")
	app.apply_snapshot(game.snapshot())
	await h.frames(4)
	t.truth(_table(app) == null, "the same election does not bring it back")

	var saved: Dictionary = game.save(h.slot)
	t.truth(saved.get("ok", false), "an unsettled election saves: %s" % saved.get("error", ""))
	var read: Dictionary = SaveStore.load_slot(h.slot)
	t.truth(read.get("ok", false), "and reads back: %s" % read.get("error", ""))
	app._politics_overlay.close()
	t.truth(app._do_load(), "the unsettled election loads")
	await h.frames(8)
	t.truth(_table(app) != null, "a loaded campaign with a government to form sets the table again")


## A programme that finishes at the election close waits until the table is done.
func _test_a_ribbon_waits_for_the_table(t, h, app: Node) -> void:
	var program := RegionState.RegionalProgram.new()
	program.region_id = "zavost"
	program.program_id = "industrial_recovery"
	program.id = "industrial_recovery:zavost:ribbon"
	program.duration = 6
	program.months_active = 5
	app._game._state.regional_programs.append(program)
	await _reach_election(t, h, app)
	t.truth(_table(app) != null, "the table comes before a ribbon due the same day")


func _test_forming_at_the_table(t, h, app: Node) -> void:
	var game: Node = app._game
	await _reach_election(t, h, app)
	var view := _table(app)
	t.truth(view != null, "the table is up")
	if view == null:
		return
	var s: GameState = game._state
	var own := s.country.faction(s.player.faction_id)
	var option := _shared_offer(s)
	t.truth(not option.is_empty(), "the count leaves a government two parties share")
	if option.is_empty():
		return
	var form: Button = _find(view, "TableForm")
	_nothing_cut_off(t, view)
	t.equal(view.seats_seated(), own.seats, "only your party sits at first")
	t.truth(form.disabled, "and that is no government yet")
	for f in s.country.factions:
		if f == own or f.seats <= 0:
			continue
		var card: Button = _find(view, "Seat_%s" % f.id)
		t.equal(card.disabled, Elections.partner_refusal(own, f) != "", "%s: a party that refuses cannot sit" % f.id)
	for id in option.faction_ids:
		if id != own.id:
			(_find(view, "Seat_%s" % id) as Button).pressed.emit()
	t.equal(view.seats_seated(), option.seats, "the counter holds the seats at the table")
	t.truth(not form.disabled, "an offer the list makes can be formed")
	for f in s.country.factions:
		if f.seats > 0 and not (option.faction_ids as Array).has(f.id) and Elections.partner_refusal(own, f) == "":
			var extra: Button = _find(view, "Seat_%s" % f.id)
			extra.pressed.emit()
			t.truth(form.disabled, "%s on top is not an offer the list makes" % f.id)
			extra.pressed.emit()
			t.truth(not form.disabled, "and leaves it again")
			break

	var pending: Dictionary = s.to_dict()
	form.pressed.emit()
	await h.frames(6)
	t.truth(game._state.domestic.pending_formation.is_empty(), "the table forms the government")
	var via_table: Dictionary = game._state.to_dict()
	game._state = GameState.from_dict(pending)
	t.truth(game.domestic_action("coalition", {"faction_ids": option.faction_ids}).get("ok", false), "the list's own call")
	t.equal(via_table, game._state.to_dict(), "forming at the table equals forming from the list")

	await create_timer(1.5).timeout
	view = _table(app)
	t.truth(view != null, "the table stays for the ministries")
	if view == null:
		return
	t.equal(view.find_children("Ministry_*", "Button", true, false).size(), CabinetActions.CORE_PORTFOLIOS.size(),
		"every ministry is on the table")
	for m in game._state.ministers:
		t.truth(_within(_find(view, "Seat_%s" % m.faction_id), _chip(view, m.portfolio)),
			"%s sits with %s" % [m.portfolio, m.faction_id])
	_chips_clear(t, view)

	var mine := _portfolio_held_by(app, true)
	var theirs := _portfolio_held_by(app, false)
	var partner := _minister(app, theirs).faction_id
	t.truth(not view.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with("Click")),
		"no line explaining the swap")
	var chip := _chip(view, mine)
	t.truth((chip.get_theme_stylebox("hover") as StyleBoxFlat).border_color
		!= (chip.get_theme_stylebox("normal") as StyleBoxFlat).border_color, "a ministry answers the pointer")
	t.equal(chip.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND, "and looks clickable")
	_chip(view, mine).pressed.emit()
	_chip(view, theirs).pressed.emit()
	await create_timer(1.0).timeout
	t.equal(_minister(app, mine).faction_id, partner, "%s goes to the partner" % mine)
	t.equal(_minister(app, theirs).faction_id, own.id, "%s comes to you" % theirs)
	t.truth(_within(_find(view, "Seat_%s" % partner), _chip(view, mine)), "and its chip follows")

	var full: Dictionary = game._state.to_dict()
	t.truth(game.save(h.slot).get("ok", false), "a swapped cabinet saves")
	t.truth(game.load(h.slot).get("ok", false), "and loads")
	t.equal(game._state.to_dict(), full, "with the swap in it")

	(_find(view, "TableContinue") as Button).pressed.emit()
	await h.frames(20)
	t.truth(_table(app) == null, "Continue clears the table")
	t.truth(get_nodes_in_group(Overlay.GROUP).any(func(n: Node) -> bool: return n is TermReport),
		"the term report follows, as after the desk")


func _test_reduced_motion(t, h, app: Node) -> void:
	var settings: Node = root.get_node("Settings")
	settings.set_value("display/reduced_motion", true)
	var game: Node = app._game
	await _reach_election(t, h, app)
	var view := _table(app)
	var option := _shared_offer(game._state)
	if view == null or option.is_empty():
		t.truth(false, "reduced motion: a table with a shared offer")
		settings.set_value("display/reduced_motion", false)
		return
	var partner := ""
	for id in option.faction_ids:
		if id != game._state.player.faction_id:
			partner = id
	var card: Button = _find(view, "Seat_%s" % partner)
	var away: Vector2 = card.position
	card.pressed.emit()
	var sat: Vector2 = card.position
	t.truth(sat != away, "the party comes to the table")
	await h.frames(3)
	t.equal(card.position, sat, "at once, with no sliding")
	t.equal(view.counter_shown(), float(view.seats_seated()), "and the counter is already there")
	for id in option.faction_ids:
		if id != game._state.player.faction_id and id != partner:
			(_find(view, "Seat_%s" % id) as Button).pressed.emit()
	(_find(view, "TableForm") as Button).pressed.emit()
	var m: Minister = game._state.ministers[0]
	t.truth(_within(_find(view, "Seat_%s" % m.faction_id), _chip(view, m.portfolio)),
		"the ministries are with their parties at once")
	settings.set_value("display/reduced_motion", false)


## The desk list's own button, built from the same snapshot as the table.
func _desk_decline(app: Node) -> String:
	var desk: Control = DomesticDesk.new()
	desk.apply_snapshot(app.snapshot.domestic)
	var button := desk.find_child("DeclineOffice", true, false) as Button
	var text := "" if button == null else button.text
	desk.free()
	return text


func _test_staying_in_opposition(t, h, app: Node) -> void:
	var game: Node = app._game
	await _reach_election(t, h, app)
	var view := _table(app)
	t.truth(view != null, "the table is up")
	if view == null:
		return
	var pending: Dictionary = game._state.to_dict()
	t.equal((_find(view, "TableDecline") as Button).text, "Go into opposition", "a government is offered the way out in those words")
	t.equal(_desk_decline(app), "Go into opposition", "and so on the desk")
	(_find(view, "TableDecline") as Button).pressed.emit()
	await h.frames(20)
	t.truth(_table(app) == null, "staying in opposition clears the table")
	t.truth(not game._state.player.in_government, "and hands over the government")
	var via_table: Dictionary = game._state.to_dict()
	game._state = GameState.from_dict(pending)
	game.domestic_action("decline", {})
	t.equal(via_table, game._state.to_dict(), "declining at the table equals declining from the list")


## The cabinet of a party coming from opposition is staffed only after forming,
## so no card names an ask until the deal is recorded.
func _test_coming_from_opposition(t, h, app: Node) -> void:
	var game: Node = app._game
	await _reach_election(t, h, app)
	var view := _table(app)
	var offers := Elections.coalition_options(game._state).filter(func(o: Dictionary) -> bool:
		return bool(o.willing) and (o.faction_ids as Array).size() > 1)
	t.equal((_find(view, "TableDecline") as Button).text, "Stay in opposition", "an opposition stays where it is")
	t.equal(_desk_decline(app), "Remain in opposition", "and so on the desk")
	t.truth(view != null and not offers.is_empty(), "an opposition table with a partner to bring")
	if view == null or offers.is_empty():
		return
	var own: String = game._state.player.faction_id
	var partners: Array = offers[0].faction_ids.filter(func(id: String) -> bool: return id != own)
	for id: String in partners:
		var card: Button = _find(view, "Seat_%s" % id)
		t.equal(_asks(card), "", "%s: no ask before there is a cabinet" % id)
		t.truth(not card.tooltip_text.contains("want"), "%s: nor on hover" % id)
		card.pressed.emit()
	(_find(view, "TableForm") as Button).pressed.emit()
	await h.frames(6)
	var deals: Array = game._state.trail.records.filter(func(r: Dictionary) -> bool:
		return r.kind == "deal" and int(r.settled_turn) < 0)
	t.equal(deals.size(), 1, "the deal is recorded")
	if deals.size() != 1:
		return
	for ask: Dictionary in deals[0].claim.demands:
		var card: Button = _find(view, "Seat_%s" % ask.faction_id)
		t.truth(_asks(card) != "", "%s: the recorded ask is on the card" % ask.faction_id)
		t.truth(card.tooltip_text.contains(String(ask.text)), "%s: in the deal's own words" % ask.faction_id)
