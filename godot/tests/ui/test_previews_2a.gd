extends SceneTree

## Plan 2a, previews everywhere: the pledge campaign and drop hovers, promise
## offers and regional campaigns, how Records will judge a promise, the
## confidence rules, a minister's threat against its line, how far a promise has
## got, and a short glossary line under a preview. Rows and figures come from the
## engine; the glossary's words from its file.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var h
var app: Node
var state: GameState


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new()
	_glossary(t)
	_progress(t)
	h = AppHarness.new(self, "test_previews_2a")
	await _pledges(t)
	await _promises(t)
	await _campaign(t)
	_confidence(t)
	await _threat(t)
	await _records(t)
	h.finish()
	quit(t.finish())


func _entry(name: String) -> String:
	for term: Dictionary in ContentRepository.load_all()["lore"]["glossary"]["terms"]:
		if String(term["name"]) == name:
			return "%s: %s" % [name, term["body"]]
	return ""


func _glossary(t) -> void:
	var lines := EffectTooltip.glossary_lines("Budget line raised; credibility +1.0 pts; stability falls")
	t.equal(lines.size(), EffectTooltip.MOST_TERMS, "no more terms than the cap")
	t.truth(_entry("Budget line").begins_with(lines[0]), "the longer term, not 'Budget' (%s)" % lines[0])
	t.truth(_entry("Credibility").begins_with(lines[1]), "then the next one used (%s)" % lines[1])
	t.truth(lines[0].ends_with(".") and lines[0].length() < _entry("Budget line").length(), "one sentence of it, not the entry")
	t.truth(EffectTooltip.glossary_lines("Nothing here is a term").is_empty(), "no term, no line")
	var shown := EffectTooltip.make("Campaign", "", [{"text": "Credibility +2.0 pts", "tone": 1}])
	t.truth(shown.find_child("Term0", true, false) != null, "a preview that uses a term explains it")
	shown.free()
	var plain := EffectTooltip.make("Act", "", [{"text": "Nothing changes", "tone": 0}])
	t.truth(plain.find_child("Term0", true, false) == null, "and one that uses none adds nothing")
	plain.free()


func _progress(t) -> void:
	t.equal(DomesticPoliticsDesk.promise_progress({"status": "open", "kind": "campaign", "progress": 1, "threshold": 2.0}),
		", 1 of 2 regional campaigns counted", "regional campaigns counted")
	t.equal(DomesticPoliticsDesk.promise_progress({"status": "open", "kind": "budget", "progress": 2}),
		", 2 of %d funded months counted" % DomesticPolitics.REQUIRED_FUNDING_MONTHS, "funded months")
	t.equal(DomesticPoliticsDesk.promise_progress({"status": "open", "kind": "law"}), "", "a law is passed or not")
	t.equal(DomesticPoliticsDesk.promise_progress({"status": "kept", "kind": "campaign", "progress": 2}), "",
		"a settled promise gives its verdict alone")


func _rows(button: Button) -> Array:
	return button.get_meta("effect_hover", ["", "", []])[2]


func _pledges(t) -> void:
	app = await h.fresh("opposition")
	state = app._game._state
	state.player.political_capital = 100.0
	app.apply_snapshot(app._game.snapshot())
	app.find_child("LegislationButton", true, false).pressed.emit()
	await h.frames(3)
	var panel: Control = app.find_child("OppositionPanel", true, false)
	(panel.find_child("AddPledgeButton", true, false) as Button).pressed.emit()
	await h.frames(3)
	var pledge: Dictionary = app.snapshot["opposition"]["pledges"][0]
	var campaign: Button = panel.find_child("CampaignButton1", true, false)
	var drop: Button = panel.find_child("DropButton1", true, false)
	t.truth(not (pledge["campaign_preview"] as Array).is_empty(), "sanity: a campaign would earn something")
	t.equal(_rows(campaign), pledge["campaign_preview"], "Campaign's hover is what a campaign earns")
	t.equal(_rows(drop), pledge["drop_preview"], "Drop's hover is what dropping costs")
	var empty: Button = panel.find_child("CampaignButton2", true, false)
	t.truth(_rows(empty).is_empty() and empty.tooltip_text.contains("An empty place"), "an empty place previews nothing")
	campaign.mouse_entered.emit()
	t.truth(EffectTooltip.shown() != null, "the pointer over Campaign opens its hover")
	campaign.pressed.emit()
	await h.frames(3)
	t.truth(campaign.disabled and _rows(campaign).is_empty() and campaign.tooltip_text.contains("Rests for"),
		"resting, it says why instead (%s)" % campaign.tooltip_text)
	t.truth(EffectTooltip.shown() == null, "and the open hover closes with its rows")
	t.equal(_rows(drop), app.snapshot["opposition"]["pledges"][0]["drop_preview"], "and dropping now costs what it would now")


func _promises(t) -> void:
	app = await h.fresh("government")
	state = app._game._state
	state.player.political_capital = 100.0
	app.apply_snapshot(app._game.snapshot())
	app._open_politics()
	await h.frames(3)
	var offers: Array = app._politics_desk.find_children("Offer_*", "Button", true, false)
	t.truth(not offers.is_empty(), "sanity: promises on offer")
	var told: Array = []
	for offer: Button in offers:
		var spec := Explain.hover_of(offer)
		var box: Control = EffectTooltip.make(String(spec[0]), String(spec[1]), spec[2])
		var loyalty: Array = box.find_children("Term*", "Label", true, false) \
			.map(func(l: Label) -> String: return l.text) \
			.filter(func(s: String) -> bool: return s.begins_with("Loyalty: "))
		t.truth(loyalty.size() <= 1 and not String(spec[1]).contains("Loyalty: "),
			"the hover and F1 explain from the same words, so no line twice (%s)" % offer.name)
		told += loyalty
		box.free()
	t.truth(not told.is_empty(), "a promise's hover says what loyalty is (%d offers)" % offers.size())
	if not told.is_empty():
		t.truth(_entry("Loyalty").begins_with(told[0]), "in the glossary's words (%s)" % told[0])
	_offer_rows(t, false)
	state.player.political_capital = 0.0
	app.apply_snapshot(app._game.snapshot())
	app._refresh_politics_desk()
	await h.frames(2)
	_offer_rows(t, true)
	state.player.political_capital = 100.0
	app.apply_snapshot(app._game.snapshot())
	app._refresh_politics_desk()
	await h.frames(2)

	# A promise made at the desk that the ledger counts towards shows its count.
	var pick := {}
	for counterpart: Dictionary in app.snapshot["domestic"]["counterparts"]:
		for offer: Dictionary in counterpart.get("offers", []):
			if pick.is_empty() and bool(offer.get("enabled", false)) and String(offer["kind"]) in ["campaign", "budget"]:
				pick = {"counterpart_id": counterpart["id"], "offer_id": offer["id"]}
	t.truth(not pick.is_empty(), "sanity: a counted promise is on offer")
	if pick.is_empty():
		return
	app._politics_desk.action_requested.emit("promise", pick)
	await h.frames(3)
	var row: Label = app._politics_desk.find_child("PromiseRows", true, false).get_child(0)
	t.truth(row.text.contains(" counted ("), "and the ledger line says how far it has got (%s)" % row.text)


## Each offer's hover: what it would do while it can be made, and in words under
## the reason while it cannot.
func _offer_rows(t, refused: bool) -> void:
	var checked := 0
	for counterpart: Dictionary in app.snapshot["domestic"]["counterparts"]:
		var card: Node = app._politics_desk.find_child("Counterpart_%s" % String(counterpart["id"]).replace(":", "_"), true, false)
		var buttons: Array = card.find_child("Offers", true, false).get_children()
		for i in buttons.size():
			var button: Button = buttons[i]
			if button.disabled != refused:
				continue
			checked += 1
			var offer: Dictionary = counterpart["offers"][i]
			var spec := Explain.hover_of(button)
			if not refused:
				t.equal(spec[2], offer["effects_preview"], "%s says what it would do" % button.name)
				continue
			var words: Array = (offer["effects_preview"] as Array).map(func(r: Dictionary) -> String: return String(r["text"]))
			t.truth((spec[2] as Array).is_empty() and String(offer["reason"]) != "" and String(spec[1]).contains(String(offer["reason"])) \
				and words.all(func(w: String) -> bool: return String(spec[1]).contains(w)), "%s, refused: the reason, and what it would do" % button.name)
	t.truth(checked > 0, "sanity: offers %s" % ("refused" if refused else "open"))


## A regional campaign says what it would do while it can be run, and why not while it cannot.
func _campaign(t) -> void:
	app = await h.fresh("government")
	state = app._game._state
	state.player.political_capital = 100.0
	app.apply_snapshot(app._game.snapshot())
	app._open_politics()
	await h.frames(3)
	# No campaign without a priority to campaign on.
	var priority: OptionButton = app._politics_desk.find_child("PriorityChoice", true, false)
	priority.select(1)
	priority.item_selected.emit(1)
	await h.frames(3)
	var choice: OptionButton = app._politics_desk.find_child("CampaignRegionChoice", true, false)
	var button: Button = app._politics_desk.find_child("CampaignButton", true, false)
	var regions: Array = app.snapshot["domestic"]["regions"]
	var at := -1
	for i in regions.size():
		if bool(regions[i]["enabled"]) and not (regions[i]["effects_preview"] as Array).is_empty():
			at = i
			break
	t.truth(at >= 0, "sanity: a region is open to campaign in")
	if at < 0:
		return
	choice.select(at + 1)
	choice.item_selected.emit(at + 1)
	t.equal(Explain.hover_of(button)[2], regions[at]["effects_preview"], "the campaign says what it would do")
	state.player.political_capital = 0.0
	app.apply_snapshot(app._game.snapshot())
	app._refresh_politics_desk()
	await h.frames(2)
	var reason := String(app.snapshot["domestic"]["regions"][at]["reason"])
	t.truth(button.disabled and (Explain.hover_of(button)[2] as Array).is_empty() and reason != "" and button.tooltip_text == reason,
		"refused, it says why instead (%s)" % button.tooltip_text)


## The confidence rules hover the call while it can be made, and the tally always.
func _confidence(t) -> void:
	var row := ConfidenceRow.new()
	root.add_child(row)
	var rules := [{"text": "When a vote can be forced", "tone": 0}]
	var button: Button = row.find_child("ConfidenceButton", true, false)
	var tally: Label = row.find_child("ConfidenceTally", true, false)
	row.show_model({"call_eligible": true, "rules": rules}, true)
	t.equal(Explain.hover_of(button)[2], rules, "an open call says when a vote can come")
	t.equal(Explain.hover_of(tally)[2], rules, "and so does the tally")
	t.equal(tally.focus_mode, Control.FOCUS_ALL, "which F1 can reach")
	row.show_model({"call_eligible": false, "call_reason": "Not yet.", "rules": rules}, true)
	t.truth((Explain.hover_of(button)[2] as Array).is_empty() and button.tooltip_text == "Not yet.", "a blocked call says why instead")
	t.equal(Explain.hover_of(tally)[2], rules, "the tally still tells")
	row.queue_free()


## A minister's threat is worded and coloured against the line the model carries.
func _threat(t) -> void:
	app = await h.fresh("government")
	await app._go_to_desk("cabinet")
	await h.frames(3)
	var desk: Node = app.find_child("CabinetPanel", true, false)
	var model: Dictionary = app.snapshot["cabinet"].duplicate(true)
	var post: Dictionary = model["portfolios"][0]
	t.truth(post["incumbent"] is Dictionary, "sanity: the first post is filled")
	var minister: Dictionary = post["incumbent"]
	t.equal(minister["threat_threshold"], Arcs.SCHEMER_THRESHOLD, "the read model carries the line")
	for case: Array in [[0.6, 0.5, "high", UiPalette.BAD], [0.6, 0.7, "rising", UiPalette.WARN], [0.2, 0.5, "low", null]]:
		minister["threat"] = case[0]
		minister["threat_threshold"] = case[1]
		desk.selected = String(post["portfolio"])
		desk.refresh(model, app.snapshot.get("factions", []), app._is_compact())
		await h.frames(2)
		var cell: Label = desk.find_child("PortfolioRows", true, false).get_child(0).find_child("Threat", false, false)
		t.equal(cell.text, case[2], "%.0f against %.0f reads %s" % [case[0] * 100.0, case[1] * 100.0, case[2]])
		if case[2] == "low":
			t.truth(not cell.has_theme_color_override("font_color"), "and is not coloured")
		else:
			t.equal(cell.get_theme_color("font_color"), case[3], "in its colour")
		var said := "%s (%.0f, trouble above %.0f)" % [case[2], case[0] * 100.0, case[1] * 100.0]
		t.truth(cell.tooltip_text.contains(said) and cell.mouse_filter == Control.MOUSE_FILTER_STOP, "the threat's hover names the line (%s)" % cell.tooltip_text)
		t.truth((cell.get_parent().find_child("Row_*", false, false) as Button).tooltip_text.contains(said), "and so does the row's")
		var filed: Label = desk.find_child("Incumbent", true, false).find_child("FileThreat", true, false)
		t.equal(filed.text, "Threat to you: %s" % case[2], "the file keeps the word alone")
		t.truth(filed.tooltip_text.contains(said), "with the line on hover")
	var draw: Button = desk.find_child("DrawShortlistButton", true, false)
	t.truth(not draw.disabled, "sanity: a shortlist can be drawn")
	draw.pressed.emit()
	await h.frames(3)
	var cards: Array = desk.find_child("Candidates", true, false).get_children()
	var named := cards.filter(func(card: Node) -> bool: return card.find_children("*", "Label", false, false).any(func(l: Label) -> bool:
		return l.mouse_filter == Control.MOUSE_FILTER_STOP and l.tooltip_text.contains("trouble above %.0f" % (Arcs.SCHEMER_THRESHOLD * 100.0))))
	t.truth(not cards.is_empty() and named.size() == cards.size(), "and every candidate's hover names it")


## A promise-opening answer, a programme and a bill say how Records will judge them.
func _records(t) -> void:
	var rule: Dictionary = Trail.record_rule()
	app = await h.fresh("government")
	state = app._game._state
	state.player.political_capital = 100.0
	EventsSim.arrive_beat(state, {"event_id": "haldovo_pit_failing", "target_country_id": "", "follows_on": false})
	app.apply_snapshot(app._game.snapshot())
	app._open_situation("haldovo_pit_failing")
	await h.frames(3)
	var cards: Array = app.snapshot["situations"].filter(func(s: Dictionary) -> bool: return s["event_id"] == "haldovo_pit_failing")
	var buttons: Array = app.find_children("OptionButton", "Button", true, false)
	t.truth(cards.size() == 1 and buttons.size() == (cards[0]["options"] as Array).size(), "sanity: a button per answer to the pit question")
	var told := 0
	for i in buttons.size() if cards.size() == 1 else 0:
		var button: Button = buttons[i]
		if button.disabled:
			continue
		var option: Dictionary = cards[0]["options"][i]
		var rows: Array = Explain.hover_of(button)[2]
		if option["id"] == "let_close":
			t.truth(not rows.has(rule), "letting the pit close promises nothing")
		else:
			t.truth(not rows.is_empty() and rows.back() == rule, "%s says how Records will judge it" % option["id"])
			told += 1
	t.truth(told > 0, "sanity: an answer that opens a record was checked")
	app._close_situation()
	await h.frames(2)

	app._select_region("anera")
	await h.frames(3)
	var choice: OptionButton = app.find_child("ProgramChoice", true, false)
	var launch: Button = app.find_child("RegionAction", true, false)
	t.truth(not choice.disabled and choice.item_count > 0 and not launch.disabled, "sanity: a programme can be launched")
	var chosen: Array = Explain.hover_of(choice)[2]
	t.truth(not chosen.is_empty() and chosen.back() == rule, "a programme says how Records will judge it")
	# A running programme leaves the dropdown off; the next region's hover must
	# still carry its rows.
	launch.pressed.emit()
	await h.frames(3)
	t.truth(choice.disabled, "sanity: the running programme leaves the dropdown off")
	app._select_region("darev")
	await h.frames(3)
	chosen = Explain.hover_of(choice)[2]
	t.truth(not choice.disabled and not chosen.is_empty() and chosen.back() == rule, "and the next region's programme keeps its rows")

	app.find_child("LegislationButton", true, false).pressed.emit()
	await h.frames(3)
	var propose: Button = app.find_child("ProposeBillButton", true, false)
	t.truth(not propose.disabled, "sanity: a bill can be tabled")
	t.equal(Explain.hover_of(propose)[2], [rule], "the Table button says how Records will judge the law")
	t.equal(Explain.hover_of(app.find_child("ConfidenceTally", true, false))[2], app.snapshot["confidence"]["rules"], "and the desk carries the confidence rules")
	propose.pressed.emit()
	await h.frames(3)
	var reason := String(app.snapshot["legislation"]["actions"]["propose"]["disabled_reason"])
	t.truth(propose.disabled and (Explain.hover_of(propose)[2] as Array).is_empty() and reason != "" and propose.tooltip_text == reason,
		"with a bill already tabled, it says why instead (%s)" % propose.tooltip_text)
