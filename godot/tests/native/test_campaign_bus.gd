extends SceneTree

## The campaign bus: stops only in the month before a vote, by road, at most
## four, one a region, never a separatist one; each lifts the player's local
## share from its arrival day until the election is held; no stops, no change;
## the stops survive save and load.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const Bus = preload("res://scripts/native/actions/stage/campaign_bus.gd")
const Read = preload("res://scripts/native/presentation/stage/campaign_bus.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SLOT := "test_campaign_bus"
const BILL := "minimum_wage_act"


func _initialize() -> void:
	var t := T.new()
	_closed_outside_the_campaign_month(t)
	_route_rules(t)
	_lift_counts_from_arrival(t)
	_no_stops_no_change(t)
	_election_uses_then_clears_it(t)
	_campaign_action_keeps_the_lift_out(t)
	_cancel_and_reschedule(t)
	_survives_save_and_load(t)
	_read_model(t)
	_through_the_game(t)
	quit(t.finish())


## The month before a scheduled vote, on the first day of a 28-day February.
func _campaign() -> GameState:
	var s: GameState = Fixtures._state("government")
	s.turn = 47
	s.year = 1997
	s.month = 2
	s.day = 1
	s.active_budget.year = s.year  # else the save check refuses the jumped date
	return s


## Days pass; the bus rules only read the date.
func _wait(s: GameState, day_index: int) -> void:
	s.day += day_index - s.day_index
	s.day_index = day_index


func _own(s: GameState, id: String) -> float:
	return float(Elections.local_support(s, s.regions[id])[s.player.faction_id])


func _go(s: GameState, id: String) -> Dictionary:
	return Bus.act(s, "route", {"region_id": id})


func _closed_outside_the_campaign_month(t) -> void:
	var s := _campaign()
	s.turn = 46
	var before := s.to_dict()
	t.truth(not _go(s, "zavost").ok, "no bus two months before the vote")
	t.equal(s.to_dict(), before, "and the refusal writes nothing")
	t.equal(Read.read_model(s), {}, "nothing to show either")
	s.turn = 47
	t.truth(not Read.read_model(s).is_empty(), "the month before the vote, the bus is offered")
	s.domestic.pending_formation = {"history_index": 0}
	t.equal(Read.read_model(s), {}, "not while a government is being formed")


func _route_rules(t) -> void:
	var s := _campaign()
	t.equal(String(s.regions["vetrenka"].control), "separatist", "sanity: Vetrenka is separatist at the start")
	var r := _go(s, "vashtera")
	t.truth(r.ok, "the capital can be a stop")
	t.truth(bool(r.get("quiet", false)), "and draws no reaction line")
	var stop: Dictionary = s.campaign_meta[Elections.BUS_KEY].stops[0]
	t.equal([stop.region_id, stop.depart, stop.arrive], ["vashtera", s.day_index, s.day_index + 1],
		"it leaves today and is there tomorrow")
	t.truth(not _go(s, "vashtera").ok, "one visit a region")
	t.truth(not _go(s, "vetrenka").ok, "no stop in a separatist region")
	t.truth(not _go(s, "nowhere").ok, "nor in a place that does not exist")
	t.truth(_go(s, "zavost").ok and _go(s, "darev").ok and _go(s, "kostrel").ok, "three more stops")
	var full := s.to_dict()
	t.truth(not _go(s, "sela").ok, "four stops a campaign")
	t.equal(s.to_dict(), full, "a refused stop writes nothing")
	var stops: Array = s.campaign_meta[Elections.BUS_KEY].stops
	for i in range(1, stops.size()):
		t.equal(stops[i].depart, stops[i - 1].arrive, "stop %d leaves when the one before arrives" % (i + 1))
		t.truth(int(stops[i].arrive) > int(stops[i].depart), "and takes at least a day")
	var late := _campaign()
	_wait(late, late.day_index + 27)
	t.truth(not _go(late, "anera").ok, "a stop the bus cannot reach before the vote is refused")


func _lift_counts_from_arrival(t) -> void:
	var s := _campaign()
	var before := _own(s, "zavost")
	var other := _own(s, "kelvet")
	var tally_before := Elections.tally(s)
	t.truth(_go(s, "zavost").ok, "to Zavost")
	var arrive := int(s.campaign_meta[Elections.BUS_KEY].stops[0].arrive)
	_wait(s, arrive - 1)
	t.equal(_own(s, "zavost"), before, "nothing moves while the bus is on the road")
	_wait(s, arrive)
	var lift := Elections.BUS_BONUS * Elections.access(s.regions["zavost"])
	t.near(_own(s, "zavost"), before + lift, 1e-9, "the lift counts on arrival")
	t.equal(_own(s, "kelvet"), other, "only where the bus stopped")
	var total := 0.0
	for v in Elections.local_support(s, s.regions["zavost"]).values():
		total += float(v)
	t.near(total, 1.0, 1e-9, "the region's shares still add to one")
	t.truth(Elections.BUS_BONUS <= DomesticPolitics.LOCAL_GAIN, "a stop is no larger than a regional campaign")
	var tally_after := Elections.tally(s)
	t.truth(float(tally_after.vote_share[s.player.faction_id]) > float(tally_before.vote_share[s.player.faction_id]),
		"and the count would move with it")


func _no_stops_no_change(t) -> void:
	var a := _campaign()
	var b := GameState.from_dict(a.to_dict())
	for id in a.regions:
		t.equal(Elections.local_support(a, a.regions[id]), Elections.base_support(b, b.regions[id]),
			"no stops, the same local figures in %s" % id)
	t.truth(_go(a, "zavost").ok, "a stop still on the road")
	t.equal(Elections.tally(a), Elections.tally(b), "leaves the count alone until it is reached")


func _election_uses_then_clears_it(t) -> void:
	var a := _campaign()
	var b := GameState.from_dict(a.to_dict())
	t.truth(_go(a, "zavost").ok and _go(a, "vashtera").ok, "two stops")
	_wait(a, int(a.campaign_meta[Elections.BUS_KEY].stops[1].arrive))
	_wait(b, a.day_index)
	var ra := Elections.hold(a, false)
	var rb := Elections.hold(b, false)
	t.truth(float(ra.vote_share[a.player.faction_id]) > float(rb.vote_share[b.player.faction_id]),
		"the election counts the stops")
	t.truth(not a.campaign_meta.has(Elections.BUS_KEY), "and the plan is dropped once it is held")
	t.equal(Elections.local_support(a, a.regions["zavost"]), Elections.base_support(a, a.regions["zavost"]),
		"so nothing more is added to the region's figures")


func _campaign_action_keeps_the_lift_out(t) -> void:
	var a := _campaign()
	DomesticPoliticsActions.act(a, "priority", {"bill_id": BILL})
	var b := GameState.from_dict(a.to_dict())
	t.truth(_go(a, "zavost").ok, "a stop in Zavost")
	_wait(a, int(a.campaign_meta[Elections.BUS_KEY].stops[0].arrive))
	_wait(b, a.day_index)
	var shown := _own(a, "zavost")
	var report: Dictionary = DomesticPoliticsActions.act(a, "campaign", {"region_id": "zavost"})
	t.truth(report.ok, "a regional campaign after the bus")
	t.truth(String(report.message).contains("%.1f%% → %.1f%%" % [shown * 100.0, _own(a, "zavost") * 100.0]),
		"its report reads as the strip does: %s" % report.message)
	t.truth(DomesticPoliticsActions.act(b, "campaign", {"region_id": "zavost"}).ok, "and the same without it")
	t.equal(a.regions["zavost"].party_support, b.regions["zavost"].party_support,
		"the temporary lift never gets written into the region's lasting support")
	# Near the ceiling the lift must not use up the room to campaign either.
	var near := _campaign()
	var region: RegionState = near.regions["zavost"]
	for f in near.country.factions:
		region.support_anchor[f.id] = f.support
		region.party_support[f.id] = 0.74 if f.id == near.player.faction_id else 0.26 / (near.country.factions.size() - 1)
	t.truth(_go(near, "zavost").ok, "a stop near the ceiling")
	_wait(near, int(near.campaign_meta[Elections.BUS_KEY].stops[0].arrive))
	t.truth(DomesticPolitics.campaign_gain(near, region) > 0.0, "the passing lift does not use up the room to campaign")


func _cancel_and_reschedule(t) -> void:
	var s := _campaign()
	t.truth(_go(s, "zavost").ok and _go(s, "anera").ok and _go(s, "sela").ok, "a three-stop route")
	t.truth(not Bus.act(s, "cancel", {"region_id": "kelvet"}).ok, "nothing to cancel there")
	t.truth(Bus.act(s, "cancel", {"region_id": "anera"}).ok, "a stop not yet started can be cancelled")
	var stops: Array = s.campaign_meta[Elections.BUS_KEY].stops
	t.equal(stops.map(func(x): return x.region_id), ["zavost", "sela"], "the others keep their order")
	t.equal(stops[1].depart, stops[0].arrive, "and the next one leaves from where the bus will be")
	t.equal(stops[1].arrive, int(stops[1].depart) + Bus.leg_days("zavost", "sela"), "by the road it now takes")
	t.truth(Bus.act(s, "cancel", {"region_id": "zavost"}).ok, "a leg that started today has not moved yet")
	stops = s.campaign_meta[Elections.BUS_KEY].stops
	t.equal([stops[0].region_id, stops[0].depart], ["sela", s.day_index], "the bus turns straight to the next one")
	t.truth(Bus.act(s, "cancel", {"region_id": "sela"}).ok, "the last stop can go too")
	t.truth(not s.campaign_meta.has(Elections.BUS_KEY), "with none left nothing is kept")
	t.truth(Bus.leg_days("vashtera", "anera") > 1, "sanity: Anera is more than a day away")
	t.truth(_go(s, "anera").ok, "a longer drive")
	var arrive := int(s.campaign_meta[Elections.BUS_KEY].stops[0].arrive)
	_wait(s, s.day_index + 1)
	t.truth(not Bus.act(s, "cancel", {"region_id": "anera"}).ok, "cannot be cancelled once it is on the road")
	_wait(s, arrive)
	var refused: Dictionary = Bus.act(s, "cancel", {"region_id": "anera"})
	t.truth(not refused.ok and refused.error != Bus.TEXT.under_way, "nor after it has been there, in other words")
	t.equal(refused.error, Bus.TEXT.visited, "it says the bus has been there")


func _survives_save_and_load(t) -> void:
	var s := _campaign()
	t.truth(_go(s, "zavost").ok and _go(s, "karsen").ok, "two stops")
	_wait(s, int(s.campaign_meta[Elections.BUS_KEY].stops[0].arrive))
	var saved := SaveStore.save_slot(SLOT, s)
	var loaded := SaveStore.load_slot(SLOT)
	t.truth(saved.get("ok", false), "the validator accepts the stops: %s" % saved.get("error", ""))
	t.truth(loaded.get("ok", false), "and they load")
	if loaded.get("ok", false):
		var back: GameState = loaded["state"]
		t.equal(back.to_dict(), s.to_dict(), "save then load leaves the campaign as it was")
		t.equal(Elections.local_support(back, back.regions["zavost"]), Elections.local_support(s, s.regions["zavost"]),
			"with the lift still counted")
	for suffix in ["", ".bak", ".tmp"]:
		var path := "user://saves/%s.json%s" % [SLOT, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _read_model(t) -> void:
	var s := _campaign()
	var before := s.to_dict()
	var m := Read.read_model(s)
	t.equal(s.to_dict(), before, "reading writes nothing")
	t.equal([m.days_left, m.max_stops, m.stops.size()], [28, 4, 0], "28 days, four stops, none planned")
	var ids: Array = m.choices.map(func(c): return c.region_id)
	t.truth(ids.has("zavost") and not ids.has("vetrenka"), "every open region is offered, no separatist one")
	t.truth(m.choices.all(func(c): return c.date != Bus.TEXT.after_vote), "with four weeks left every date is real")
	var last := _campaign()
	_wait(last, last.day_index + 27)
	var late: Array = Read.read_model(last).choices
	t.truth(not late.is_empty() and late.all(func(c): return c.date == Bus.TEXT.after_vote and c.reason == Bus.TEXT.late),
		"on the last day nothing reads as a date past the month")
	t.truth(_go(s, "zavost").ok, "one stop")
	m = Read.read_model(s)
	t.truth(not m.choices.map(func(c): return c.region_id).has("zavost"), "a planned region is not offered twice")
	t.equal([m.stops[0].arrived, m.stops[0].removable], [false, true], "planned, not yet there")
	_wait(s, int(s.campaign_meta[Elections.BUS_KEY].stops[0].arrive))
	var stop: Dictionary = Read.read_model(s).stops[0]
	t.equal([stop.arrived, stop.removable], [true, false], "arrived, and it stays")
	t.truth(float(stop.after) > float(stop.before), "its poll moved")
	var rival: Dictionary = Read.read_model(s).rival
	t.truth(not rival.is_empty() and rival.party != s.player.faction_id, "the rival has a bus too")
	t.truth(rival.stops.size() > 1 and not rival.stops.map(func(x): return x.region_id).has("vetrenka"),
		"it tours open regions")
	t.equal(Read.read_model(s).rival, rival, "the same way every time")


## Through NativeGame, as the dashboard uses it: the stop is taken, the
## snapshot carries it and no reaction line is added.
func _through_the_game(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	game._state.turn = 47
	var lines: Array = game._state.campaign_meta.get("reactions", []).duplicate()
	var r: Dictionary = game.stage_action("campaign_bus", "route", {"region_id": "zavost"})
	t.truth(r.get("ok", false), "the dashboard route: %s" % r.get("error", ""))
	t.equal(game.snapshot().get("stage", {}).get("campaign_bus", {}).get("stops", []).size(), 1, "the snapshot carries it")
	t.equal(game._state.campaign_meta.get("reactions", []), lines, "with no reaction line")
	t.truth(not game.stage_action("campaign_bus", "route", {"region_id": "zavost"}).get("ok", true), "refusals come back as errors")
	game.free()
