extends SceneTree

## Trail slice 2a on screen (plan S2-5, S2-7, S2-9): every obstacle's lever is
## a button in the catalogue's words that opens the desk (or the region's dossier)
## that can move it; a row with no lever has no button; a coalition deal lists
## what each partner asked; a kind filter (a dropdown) narrows the list without
## moving anything; coalition offers show each partner's demand.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const DEMAND := {"faction_id": "agrarian_union", "party": "Agrarian Union", "kind": "programme", "region_id": "sela", "region": "Sela",
	"text": "land registration funding for Sela", "deadline_turn": 30, "status": "open", "if_unmet": "If not, they hold back their votes."}


func _initialize() -> void:
	_run.call_deferred()


func _row(base: Dictionary, id: int, kind: String, title: String, extra: Dictionary) -> Dictionary:
	var row := base.duplicate(true)
	row["id"] = id
	row["kind"] = kind
	row["title"] = title
	row.merge(extra, true)
	return row


func _run() -> void:
	var t = T.new()
	t.equal(TrailView.demand_line(DEMAND), "Agrarian Union: land registration funding for Sela · open", "a demand reads party, ask and where it stands")
	t.equal(TrailView.demand_line(DEMAND.merged({"status": "withholding"}, true)), "Agrarian Union: land registration funding for Sela · withholding its votes", "withholding in words")
	t.equal(TrailList.filtered([{"kind": "law"}, {"kind": "deal"}], "deal"), [{"kind": "deal"}], "a kind filter keeps that kind")
	t.equal(TrailList.filtered([{"kind": "law"}, {"kind": "deal"}], "").size(), 2, "and every kind when none is chosen")
	var touching := {"who": [{"kind": "party", "id": "agr", "name": "Agrarian Union"}, {"kind": "nation", "id": "", "name": "The whole country"}], "where": [{"id": "kelvet", "name": "Kelvet"}]}
	t.equal(TrailList.touched([touching]), {"party:agr": "Agrarian Union", "region:kelvet": "Kelvet"}, "the who filter offers named parties, groups and regions, not the nation")
	t.truth(TrailList.touches(touching, "region:kelvet") and TrailList.touches(touching, ""), "a row touching Kelvet passes the Kelvet filter and the empty one")
	t.truth(not TrailList.touches(touching, "region:sela"), "and fails another region's")

	var h = AppHarness.new(self, "test_trail_2a")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 120.0
	t.truth(game.propose_law("minimum_wage_act").get("ok", false), "sanity: a bill is tabled")
	app.apply_snapshot(game.snapshot())
	var base: Dictionary = app.snapshot["trail"]["open"][0]

	# Touches You and the report link for a commitment that changed standing.
	var tid := int(base["id"])
	t.equal(MonthlyTouches.diff({}, {}, game._state), [], "no changed commitment, no touch")
	game._state.campaign_meta["trail_changed"] = [tid]
	var touch: Array = MonthlyTouches.diff({}, {}, game._state)
	t.truth(touch.size() == 1 and touch[0]["route"] == {"desk": "records", "trail_id": tid}, "a changed commitment is a touch that opens it on the Record desk")
	t.equal(Relevance.tier(touch[0], {"in_government": true}), Relevance.TOUCHES, "and it sits in Touches You")
	t.equal(Relevance.tier({"source": "touch", "effects": {}}, {"in_government": true}), Relevance.WORLD, "an ordinary touch without effects does not")
	var trail_snap: Dictionary = {"changed": [tid], "open": [base], "settled": []}
	t.equal(int(app.report_trail_link(trail_snap).get("id", 0)), tid, "the report links the changed commitment")
	t.equal(app.report_trail_link(trail_snap.merged({"changed": []}, true)), {}, "and nothing when none changed")
	app._follow_route(touch[0]["route"])
	await h.frames(3)
	t.equal(app._open_desk_name(), "records", "following the touch opens the Record desk")
	t.truth(app.find_child("TrailList", true, false).find_child("TrailView", true, false) != null, "with that commitment open")
	game._state.campaign_meta["trail_changed"] = []
	t.equal(base.get("demands", null), [], "the model gives every row a demands list, empty for a law")
	var portfolio := String(app.snapshot["cabinet"]["portfolios"][1]["portfolio"])
	var levers := [
		{"id": "load", "label": "The ministry is over capacity.", "size": 0.3, "lever": {"desk": "cabinet", "target": portfolio}},
		{"id": "funds", "label": "The ministry is short of money.", "size": 0.2, "lever": {"desk": "budget", "target": portfolio}},
		{"id": "reach", "label": "It barely reaches Kelvet.", "size": 0.1, "lever": {"desk": "region", "target": "kelvet"}},
	]
	var programme := _row(base, 901, "programme", "Public Works in Kelvet", {"status": "lagging", "obstacles": levers, "who": [], "where": [{"id": "kelvet", "name": "Kelvet"}]})
	var nothing := _row(base, 902, "law", "A law with no cause", {"status": "lagging", "obstacles": [{"id": "none", "label": "No single cause. The effect is still arriving.", "size": 0.0, "lever": {}}], "who": [], "where": []})
	var deal := _row(base, 903, "deal", "The coalition deal", {"status": "open", "obstacles": [], "demands": [DEMAND], "who": [{"kind": "party", "id": "agr", "name": "Agrarian Union"}], "where": []})

	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		app._resize_layout()
		await h.frames(3)
		var snap: Dictionary = app.snapshot.duplicate(true)
		snap["trail"]["open"] = [programme, nothing, deal, base]
		app.apply_snapshot(snap)
		if app._open_desk_name() != "records":
			await app._go_to_desk("records")
		await h.frames(3)
		var list: TrailList = app.find_child("TrailList", true, false)
		var panel: Control = app.find_child("RecordsPanel", true, false)
		var width := panel.size.x
		var dashboard_min: Vector2 = app.get_combined_minimum_size()
		var row_h := (list.find_child("TrailRow901", true, false) as Control).size.y

		# The kind filter: a plain dropdown; narrowing moves nothing.
		var filter: OptionButton = list.find_child("TrailKindFilter", true, false)
		t.truth(filter != null and filter.get_script() == null, "%s: the list offers a kind filter, a dropdown" % tag)
		var deals := TrailList.KINDS.map(func(k: Array) -> String: return k[0]).find("deal")
		filter.select(deals)
		filter.item_selected.emit(deals)
		await h.frames(2)
		var shown: Array = list.find_children("TrailRow*", "PanelContainer", true, false)
		t.equal(shown.map(func(r: Node) -> String: return String(r.name)), ["TrailRow903"], "%s: Coalition deals shows the deal alone" % tag)
		t.truth(is_equal_approx(panel.size.x, width) and app.get_combined_minimum_size() == dashboard_min, "%s: filtering moves nothing" % tag)
		filter.select(0)
		filter.item_selected.emit(0)
		await h.frames(2)
		t.equal(list.find_children("TrailRow*", "PanelContainer", true, false).size(), 4, "%s: Every kind shows all four again" % tag)
		t.truth(is_equal_approx((list.find_child("TrailRow901", true, false) as Control).size.y, row_h), "%s: and rows keep their height" % tag)

		# The who filter: a dropdown of what the rows touch; narrowing moves nothing.
		var who: OptionButton = list.find_child("TrailWhoFilter", true, false)
		t.truth(who != null and who.get_script() == null, "%s: the list offers a who filter, a dropdown" % tag)
		var kelvet := list._who_keys.find("region:kelvet")
		t.truth(kelvet > 0 and who.get_item_text(kelvet) == "Kelvet", "%s: Kelvet is offered by name" % tag)
		who.select(kelvet)
		who.item_selected.emit(kelvet)
		await h.frames(2)
		var kelvet_rows: Array = list.find_children("TrailRow*", "PanelContainer", true, false).map(func(r: Node) -> String: return String(r.name))
		t.truth("TrailRow901" in kelvet_rows and not "TrailRow902" in kelvet_rows and not "TrailRow903" in kelvet_rows, "%s: Kelvet keeps the Kelvet programme and drops the rest" % tag)
		t.truth(is_equal_approx(panel.size.x, width) and app.get_combined_minimum_size() == dashboard_min, "%s: the who filter moves nothing" % tag)
		who.select(0)
		who.item_selected.emit(0)
		await h.frames(2)
		t.equal(list.find_children("TrailRow*", "PanelContainer", true, false).size(), 4, "%s: Everyone shows all four again" % tag)

		# The deal lists what the partner asked.
		list.open(903)
		await h.frames(3)
		var view: Node = list.find_child("TrailView", true, false)
		var texts := ""
		for label in view.find_children("*", "Label", true, false):
			texts += (label as Label).text + "\n"
		t.truth(texts.contains(TrailView.demand_line(DEMAND)), "%s: the deal lists each partner's demand" % tag)

		# No lever, no button.
		list.open(902)
		await h.frames(3)
		view = list.find_child("TrailView", true, false)
		t.equal(view.find_children("Lever", "Button", true, false).size(), 0, "%s: a row with no cause offers no button" % tag)

		# Each lever is a button in the catalogue's words, whole, that does its job.
		list.open(901)
		await h.frames(3)
		view = list.find_child("TrailView", true, false)
		var buttons: Array = view.find_children("Lever", "Button", true, false)
		t.equal(buttons.size(), levers.size(), "%s: a button per lever" % tag)
		for i in buttons.size():
			var b: Button = buttons[i]
			t.equal(b.text, TrailText.lever_text(levers[i]["lever"]), "%s: worded by TrailText (%s)" % [tag, b.text])
			t.truth(not CellFit.elided(b) and b.size.y >= 24.0, "%s: whole, and a 24 px target" % tag)
		buttons[1].pressed.emit()
		await h.frames(4)
		t.equal(app._open_desk_name(), "budget", "%s: the budget lever opens the budget" % tag)
		await app._go_to_desk("records")
		await h.frames(3)
		list.open(901)
		await h.frames(3)
		list.find_child("TrailView", true, false).find_children("Lever", "Button", true, false)[0].pressed.emit()
		await h.frames(4)
		t.truth(app._open_desk_name() == "cabinet" and app._cabinet.selected == portfolio, "%s: the cabinet lever opens that minister's post (%s)" % [tag, app._cabinet.selected])
		await app._go_to_desk("records")
		await h.frames(3)
		list.open(901)
		await h.frames(3)
		list.find_child("TrailView", true, false).find_children("Lever", "Button", true, false)[2].pressed.emit()
		await h.frames(4)
		t.truth(app._region_panel_open and app.selected_region_id == "kelvet", "%s: the region lever opens Kelvet's dossier" % tag)
		app._close_region_panel()
		await h.frames(2)
	h.finish()

	# Coalition offers show each partner's demand, whole on hover.
	var desk := DomesticPoliticsDesk.new()
	root.add_child(desk)
	desk.apply_snapshot({"formation": {"title": "Choose", "count": "", "turnout": 0.6, "can_decline": true, "options": [
		{"label": "Liberal Democrats + Agrarian Union", "faction_ids": ["a", "b"], "willing": true, "refusals": [], "demands": [DEMAND]},
		{"label": "Liberal Democrats + Workers' Front", "faction_ids": ["a", "c"], "willing": true, "refusals": [], "demands": []}]}})
	await process_frame
	var asks: Array = desk.find_children("CoalitionDemand", "Label", true, false)
	t.equal(asks.size(), 1, "only an offer with a pivotal partner's demand shows one")
	if not asks.is_empty():
		t.equal((asks[0] as Label).text, "Agrarian Union asks: land registration funding for Sela", "the partner and its ask")
		t.truth((asks[0] as Label).tooltip_text.contains(String(DEMAND["if_unmet"])), "and what happens if it is not met, on hover")
	desk.queue_free()
	quit(t.finish())
