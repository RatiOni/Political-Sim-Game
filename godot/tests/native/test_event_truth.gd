extends SceneTree
## Events that name someone act on that someone (event audit, 2026-11-12):
## the exposé's minister resigns, the defector's seat moves, the court strikes
## the named clause, and a schemer story stays with the minister it began with.

const T = preload("res://scripts/native/testing/test_support.gd")
const E = preload("res://tests/native/test_events.gd")

const CLAUSE := "independent_audit"


func _initialize() -> void:
	var t := T.new()
	_expose(t)
	_defection(t)
	_court(t)
	_schemer(t)
	_unrest(t)
	_trade(t)
	_reports(t)
	_saves(t)
	quit(t.finish())


static func _land(state: GameState, event_id: String, data := {}) -> Situation:
	var beat := {"event_id": event_id, "target_country_id": "", "follows_on": not data.is_empty()}
	beat.merge(data, true)
	EventsSim.arrive_beat(state, beat)
	for s in state.pending_situations:
		if s.event_id == event_id:
			return s
	return null


static func _description(state: GameState, s: Situation) -> String:
	return EventsSim.worded(state, EventsSim.event_by_id(s.event_id), "description", s.target_country_id, s.subject)


static func _least_loyal(state: GameState) -> Minister:
	var m: Minister = state.ministers[0]
	m.loyalty = 0.2
	for other in state.ministers:
		if other != m:
			other.loyalty = maxf(other.loyalty, 0.6)
	return m


func _expose(t) -> void:
	for option in ["quiet_resignation", "defend"]:
		var state := E._state()
		state.player.political_capital = 100.0
		var m := _least_loyal(state)
		var s := _land(state, "cabinet_corruption_expose")
		t.truth(_description(state, s).contains(m.name) and _description(state, s).contains(m.portfolio), "the exposé names %s and the %s portfolio" % [m.name, m.portfolio])
		var rows: Array = OptionPreview.rows(state, EventsSim.option_by_id(EventsSim.event_by_id(s.event_id), option), "", {}, s.subject)
		t.truth(String(rows[0]["text"]).contains(m.name), "the %s hover names the minister (%s)" % [option, rows[0]["text"]])
		var count := state.ministers.size()
		var loyalty := m.loyalty
		var result := EventActions.resolve(state, "cabinet_corruption_expose", option)
		t.truth(bool(result.get("ok", false)), "%s resolves" % option)
		if option == "quiet_resignation":
			t.equal(state.ministers.size(), count - 1, "a quiet resignation takes the minister out of the cabinet")
			t.truth(not state.ministers.has(m), "and it is the named minister who goes")
			t.truth(not state.ministers.any(func(x: Minister) -> bool: return x.portfolio == m.portfolio), "leaving the %s portfolio vacant" % m.portfolio)
		else:
			t.equal(state.ministers.size(), count, "defending the minister keeps the cabinet whole")
			t.near(m.loyalty, loyalty + EventSubject.DEFEND_LOYALTY, 1e-9, "and the minister owes you for it")


func _defection(t) -> void:
	for option in ["woo_defector", "stay_out"]:
		var state := E._state()
		state.player.political_capital = 100.0
		var total: int = state.country.factions.reduce(func(a: int, f: Faction) -> int: return a + f.seats, 0)
		var s := _land(state, "defection_drama")
		var from := state.country.faction(String(s.subject["party_id"]))
		t.truth(from != null and from.id != state.player.faction_id, "the defector leaves a party other than yours (%s)" % s.subject.get("party", ""))
		t.truth(_description(state, s).contains(String(s.subject["deputy"])) and _description(state, s).contains(from.name), "the story names the deputy and the party")
		var to := state.country.faction(state.player.faction_id) if option == "woo_defector" else EventSubject._rival(state, from.id)
		var from_seats := from.seats
		var to_seats := to.seats
		EventActions.resolve(state, "defection_drama", option)
		t.equal(from.seats, from_seats - 1, "%s: the old party loses the seat" % option)
		t.equal(to.seats, to_seats + 1, "%s: the %s gains it" % [option, to.name])
		t.equal(state.country.factions.reduce(func(a: int, f: Faction) -> int: return a + f.seats, 0), total, "the chamber keeps its size")
		if option == "stay_out":
			t.truth(to.id != state.player.faction_id and to.id != from.id, "staying out hands the seat to a rival, not to you")


static func _enact_with_clause(state: GameState, law_id: String) -> Law:
	var law := Clauses.compose(LawActions.catalog_law(law_id), [CLAUSE])
	EffectBundle.apply(state, law.effects, law.name, law.id)
	law.status = "enacted"
	law.enacted_turn = state.turn
	state.enacted_laws.append(law)
	return law


func _court(t) -> void:
	var bare := E._state()
	t.truth(not EventsSim.condition_met(bare, "has_clause_law"), "no law with a clause: the court has nothing to strike")
	t.equal(_land(bare, "judicial_crisis"), null, "and the ruling does not land")
	var fragment: Dictionary = Clauses.find(CLAUSE)["effects"]
	for option in ["comply", "attack_court"]:
		var state := E._state()
		state.player.political_capital = 100.0
		var law := _enact_with_clause(state, "press_freedom_act")
		t.truth(EventsSim.condition_met(state, "has_clause_law"), "a law with a clause can be ruled on")
		var s := _land(state, "judicial_crisis")
		t.truth(_description(state, s).contains(String(Clauses.find(CLAUSE)["name"])) and _description(state, s).contains(law.name), "the ruling names the clause and the law")
		var spend := state.country.economy.law_expenditure
		var spend_on_law := float(law.effects.get("budget_expenditure_delta", 0.0))
		var ld := state.country.faction("liberal_democrats")
		var ld_before := ld.loyalty
		var reform_loyalty := float(EventsSim.option_by_id(EventsSim.event_by_id("judicial_crisis"), option)["effects"]["faction_loyalty_deltas"].get("@reform", 0.0))
		EventActions.resolve(state, "judicial_crisis", option)
		if option == "comply":
			t.truth(not law.clause_ids.has(CLAUSE), "complying strikes the clause")
			t.near(state.country.economy.law_expenditure, spend - float(fragment["budget_expenditure_delta"]), 1e-6, "and takes back the spending it added")
			t.near(float(law.effects.get("budget_expenditure_delta", 0.0)), spend_on_law - float(fragment["budget_expenditure_delta"]), 1e-6, "the law's own record loses the clause's share, so a repeal undoes only the rest")
			t.near(ld.loyalty, clampf(ld_before - float(fragment["faction_loyalty_deltas"]["liberal_democrats"]) + reform_loyalty, -1.0, 1.0), 1e-6, "and the clause's goodwill goes with it")
			t.truth(state.enacted_laws.has(law), "the rest of the law stands")
		else:
			t.truth(law.clause_ids.has(CLAUSE), "denouncing the court keeps the clause")
			t.near(state.country.economy.law_expenditure, spend, 1e-6, "and its spending")


func _schemer(t) -> void:
	var state := E._state()
	state.player.political_capital = 100.0
	var first: Minister = state.ministers[0]
	var second: Minister = state.ministers[1]
	for m in state.ministers:
		m.trait_id = ""
	first.trait_id = "schemer"
	var s := _land(state, "a_schemer_stirs")
	t.equal(String(s.subject.get("minister_id", "")), first.id, "the whips name the scheming minister")
	t.truth(_description(state, s).contains(first.name), "by name")
	var rng_before = state.to_dict()["rng"]
	EventActions.resolve(state, "a_schemer_stirs", "confront")
	# Someone else now schemes harder; the follow-up is still about the first.
	second.trait_id = "schemer"
	second.ambition = 1.0
	second.loyalty = 0.0
	first.ambition = 0.0
	first.loyalty = 0.9
	t.equal(Arcs.arc_schemer(state), second, "sanity: the hardest schemer has changed")
	var beat: Dictionary = {}
	for b in Agenda._beats(state):
		if String(b["data"].get("event_id", "")) == "a_schemer_confronted":
			beat = b["data"]
	t.equal(String(beat.get("subject", {}).get("minister_id", "")), first.id, "the follow-up carries the minister it began with")
	var follow := _land(state, "a_schemer_confronted", beat)
	t.truth(_description(state, follow).contains(first.name) and not _description(state, follow).contains(second.name), "and names them, not the new schemer")
	EventActions.resolve(state, "a_schemer_confronted", "demand_resignation")
	t.truth(not state.ministers.has(first) and state.ministers.has(second), "demanding a resignation removes the named minister only")
	# A story whose minister has gone ends there.
	state.pending_situations.clear()
	t.equal(_land(state, "a_schemer_moves", {"subject": {"minister_id": first.id, "minister": first.name, "portfolio": first.portfolio}}), null, "a follow-up about a minister who has left does not land")
	t.equal(_land(state, "a_schemer_moves", {"subject": {"minister_id": second.id, "minister": second.name, "portfolio": second.portfolio}}) != null, true, "one about a sitting minister does")
	var picked := E._state()
	var before = picked.to_dict()["rng"]
	for id in ["cabinet_corruption_expose", "defection_drama", "a_schemer_stirs"]:
		EventSubject.pick(picked, EventsSim.event_by_id(id))
	t.equal(picked.to_dict()["rng"], before, "naming a subject draws no random numbers")
	t.truth(rng_before != null, "sanity: the state has a random stream")


func _saves(t) -> void:
	var state := E._state()
	_least_loyal(state)
	var s := _land(state, "cabinet_corruption_expose")
	EventsSim.queue(state, "a_schemer_moves", state.turn + 2, "", {"minister_id": "x", "minister": "X"})
	state.scheduled_events.append({"event_id": "a_schemer_moves", "due_turn": 9, "target_country_id": "", "subject": {"minister_id": "y"}})
	var copy := GameState.from_dict(state.to_dict())
	t.equal(copy.pending_situations[0].subject, s.subject, "a situation's subject survives a reload")
	t.equal(copy.scheduled_events, state.scheduled_events, "so does a waiting follow-up's")
	t.equal(copy.campaign_meta[Agenda.KEY], state.campaign_meta[Agenda.KEY], "and a dated beat's")
	var old := Situation.from_dict({"event_id": "cabinet_corruption_expose", "deadline_day_index": 3})
	t.equal(old.subject, {}, "a situation saved before subjects reads as having none")


static func _grieve(f: Faction, source: String, severity: float) -> void:
	var g := Faction.Grievance.new()
	g.source = source
	g.severity = severity
	f.grievances.append(g)


func _unrest(t) -> void:
	var state := E._state()
	for f in state.country.factions:
		f.grievances.clear()
	var labour := EffectBundle.resolve_faction(state, "@labour")
	var other: Faction = state.country.factions.filter(func(f: Faction) -> bool: return f != labour)[0]
	_grieve(other, "Rural credit cuts", 0.9)
	_grieve(labour, "Factory closures", 0.5)
	var s := _land(state, "labour_unrest_spreads")
	t.equal([s.subject["faction"], s.subject["grievance"]], [labour.name, "Factory closures"], "the unrest is the labour party's own serious grievance, the party its options act on")
	t.truth(_description(state, s).contains(labour.name) and _description(state, s).contains("Factory closures"), "and the story names both (%s)" % _description(state, s))
	var quiet := E._state()
	for f in quiet.country.factions:
		f.grievances.clear()
	var q_labour := EffectBundle.resolve_faction(quiet, "@labour")
	var q_other: Faction = quiet.country.factions.filter(func(f: Faction) -> bool: return f != q_labour)[0]
	_grieve(q_labour, "Factory closures", 0.2)
	_grieve(q_other, "Rural credit cuts", 0.9)
	t.equal(_land(quiet, "labour_unrest_spreads").subject["faction"], q_other.name, "a mild labour grievance gives way to the worst one anywhere")


func _trade(t) -> void:
	for option in ["yield", "refuse"]:
		var state := E._state()
		var c: Country = state.world_country("krasova")
		var rel: Country.BilateralRelation = state.country.relations["krasova"]
		DiplomacySim.set_trade(state, "krasova", 800.0)
		var s := _land(state, "approach_trade_demand", {"target_country_id": "krasova"})
		t.truth(s != null, "the demand lands")
		var duty := roundf(800.0 * EconomySim.TRADE_CUSTOMS_RATE * EventSubject.DUTY_CUT)
		t.equal(float(s.subject["duty_m"]), duty, "the duty asked is half a year's customs on their trade")
		t.truth(String(s.subject["sector_id"]) in EventSubject.GOODS_SECTORS, "in one of the goods sectors (%s)" % s.subject["sector"])
		var text := _description(state, s)
		t.truth(text.contains("%.0f M" % duty) and text.contains(String(s.subject["sector"])), "the demand states its terms (%s)" % text)
		t.equal(EventSubject.pick(state, EventsSim.event_by_id("approach_trade_demand"), "krasova")["sector_id"], s.subject["sector_id"], "the same country always wants the same sector")
		var sector_factions: Array = EventSubject._sector_factions(state, String(s.subject["sector_id"]))
		var aligned := state.country.faction(String(sector_factions[0]))
		var loyalty := aligned.loyalty
		var revenue := state.country.economy.structural_revenue
		EventActions.resolve(state, "approach_trade_demand", option)
		if option == "yield":
			t.near(state.country.economy.structural_revenue, revenue - duty, 1e-6, "yielding costs the stated duty every year")
			t.near(aligned.loyalty, loyalty - EventSubject.SECTOR_RESENTMENT, 1e-6, "and the sector's party resents it")
			t.near(rel.trade_volume, 800.0, 1e-6, "and the trade is kept")
		else:
			t.near(rel.trade_volume, 800.0 * (1.0 - EventSubject.TRADE_CUT), 1e-6, "refusing loses the quarter of trade they threatened")
			t.near(state.country.economy.structural_revenue, revenue, 1e-6, "and keeps the duty")
			t.near(aligned.loyalty, loyalty, 1e-6, "and the sector stays closed")


func _reports(t) -> void:
	var outcomes := {"vetrenka_settled": "settled", "vetrenka_talks_fail": "talks_failed", "vetrenka_retaken": "retaken",
		"vetrenka_rout": "routed", "vetrenka_normalised": "partitioned"}
	for id in outcomes:
		var state := E._state()
		var out := EventsSim.arrive_beat(state, {"event_id": id, "target_country_id": "", "follows_on": true})
		t.truth(state.pending_situations.is_empty(), "%s asks for no decision" % id)
		t.equal(String(state.campaign_meta.get("vetrenka_status", "")), outcomes[id], "%s takes effect as it lands" % id)
		t.truth(String(out["line"]).begins_with(String(EventsSim.event_by_id(id)["title"])), "%s is told by its title (%s)" % [id, out["line"]])
		t.truth(state.monthly_news.any(func(n: Dictionary) -> bool: return String(n["key"]) == "report" and String(n["text"]).contains(String(EventsSim.event_by_id(id)["description"]))), "%s is in the month's news" % id)
	for e in EventsSim.catalog():
		if e.get("options", []).size() == 1:
			t.truth(bool(e.get("report", false)), "%s has one option, so it is a report, not a decision" % e["id"])
	var partition := E._state()
	EventsSim.arrive_beat(partition, {"event_id": "vetrenka_partition", "target_country_id": "", "follows_on": true})
	t.truth(partition.pending_situations.is_empty() and partition.event_history.any(func(h: Dictionary) -> bool: return String(h["event_id"]) == "vetrenka_partition" and not bool(h["lapsed"])), "the partition is a report too, applied as it lands")
	t.truth(partition.scheduled_events.any(func(r: Dictionary) -> bool: return String(r["event_id"]) in ["vetrenka_normalised", "vetrenka_backlash"]) \
		or Agenda._beats(partition).any(func(b: Dictionary) -> bool: return String(b["data"].get("event_id", "")) in ["vetrenka_normalised", "vetrenka_backlash"]), "and its aftermath still follows")
	for option in ["ride_it_out", "defend_the_line"]:
		var state := E._state()
		state.player.political_capital = 100.0
		var stability := state.stability_value
		var s := _land(state, "vetrenka_backlash", {"subject": {}})
		t.truth(s != null, "the backlash is still a decision")
		EventActions.resolve(state, "vetrenka_backlash", option)
		if option == "ride_it_out":
			t.equal(String(state.campaign_meta["vetrenka_status"]), "partitioned_contested", "riding it out leaves the line contested")
			t.near(state.stability_value, maxf(0.05, stability - 0.05), 1e-9, "and costs stability")
		else:
			t.equal(String(state.campaign_meta["vetrenka_status"]), "partitioned", "defending the line keeps it settled")
			t.near(state.stability_value, stability, 1e-9, "without the stability cost")
