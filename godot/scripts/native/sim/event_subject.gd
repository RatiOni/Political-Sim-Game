class_name EventSubject
extends RefCounted
## Who or what a situation is about: a minister, a deputy, a law clause. Picked
## once when the situation lands, saved on it, carried to its follow-ups, and
## read by both the text ({minister}, {deputy}, {clause}...) and the option that
## acts on it, so the story and the consequence name the same person. Picks are
## deterministic and draw no random numbers.

const HANDLERS := ["expose_defend", "expose_resign", "defector_joins_us",
	"defector_joins_rival", "court_strikes_clause", "trade_terms_yield", "trade_terms_refuse",
	"governor_cap_accept", "governor_cap_overrule"]
const MINISTER_EVENTS := ["cabinet_corruption_expose"]
const SCHEMER_EVENTS := ["a_schemer_stirs", "a_schemer_confronted", "a_schemer_moves", "a_schemer_triumphant"]
const DEPUTIES := ["Teodor Varga", "Mila Hrast", "Pavel Lenk", "Irena Sobek", "Goran Tesla",
	"Vesna Kral", "Oskar Brann", "Lidia Morav", "Emil Zoric", "Dana Pell", "Radek Novan", "Nina Ostrow"]
const DEFEND_LOYALTY := 0.10
## A grievance this severe can bring people onto the streets (the unrest condition).
const SERIOUS_GRIEVANCE := 0.45
## Trade demands: the goods sectors a foreign firm can want into, the share of
## the duty it asks you to drop, the share of trade it cuts if refused, and how
## much the sector's parties resent letting it in.
const GOODS_SECTORS := ["industry", "agriculture"]
const DUTY_CUT := 0.5
const TRADE_CUT := 0.25
const SECTOR_RESENTMENT := 0.04
## A governor's cap on land claims: how long it lasts, and how much unrest it
## calms if accepted (or stirs if overruled).
const GOVERNOR_CAP_MONTHS := 12
const GOVERNOR_PRESSURE := 0.05


static func pick(state: GameState, event: Dictionary, target := "") -> Dictionary:
	var id := String(event.get("id", ""))
	if id in MINISTER_EVENTS:
		return _minister_row(_least_loyal(state))
	if id in SCHEMER_EVENTS:
		return _minister_row(Arcs.arc_schemer(state))
	if id in RegionDecisions.EVENTS:
		return RegionDecisions.subject(state, id)
	match id:
		"defection_drama":
			return _deputy(state)
		"judicial_crisis":
			return _clause(state)
		"labour_unrest_spreads":
			return _grievance(state)
		"approach_trade_demand":
			return _trade_terms(state, target)
		"governor_caps_land":
			return land_claims(state)
	return {}


## An event whose text names its subject cannot land without one.
static func needs(event: Dictionary) -> bool:
	var id := String(event.get("id", ""))
	return id in MINISTER_EVENTS or id in SCHEMER_EVENTS or id in RegionDecisions.EVENTS or id in ["defection_drama", "judicial_crisis", "labour_unrest_spreads", "approach_trade_demand", "governor_caps_land"]


## A named minister who has since left the cabinet, or a movement no longer asking.
static func gone(state: GameState, subject: Dictionary) -> bool:
	if subject.has("movement_id"):
		return String(MovementsSim.find(state, String(subject["movement_id"])).get("status", "")) != "live"
	return subject.has("minister_id") and minister(state, subject) == null


## What the text can name. Unknown keys stay as written.
static func fields(subject: Dictionary) -> Dictionary:
	var out := {}
	for key in ["minister", "portfolio", "deputy", "party", "law", "clause", "faction", "grievance", "sector", "duty", "region", "town", "movement", "demand"]:
		if subject.has(key):
			out[key] = String(subject[key])
	return out


static func minister(state: GameState, subject: Dictionary) -> Minister:
	var id := String(subject.get("minister_id", ""))
	for m in state.ministers:
		if m.id == id:
			return m
	return null


static func run(state: GameState, handler_id: String, subject: Dictionary) -> String:
	match handler_id:
		"expose_defend":
			var m := minister(state, subject)
			if m == null:
				return ""
			CauseLedger.set_value(state, m, "loyalty", minf(0.95, m.loyalty + DEFEND_LOYALTY), CauseLedger.cause("gave", "minister_defended", m.id, m.name))
			return "%s hangs on to the %s portfolio and is in your debt." % [m.name, m.portfolio]
		"expose_resign":
			var m := minister(state, subject)
			if m == null:
				return ""
			state.ministers.erase(m)
			return "%s has resigned, leaving the %s portfolio vacant." % [m.name, m.portfolio]
		"defector_joins_us":
			return _move_seat(state, subject, _faction(state, state.player.faction_id))
		"defector_joins_rival":
			return _move_seat(state, subject, _rival(state, String(subject.get("party_id", ""))))
		"court_strikes_clause":
			return strike_clause(state, String(subject.get("law_id", "")), String(subject.get("clause_id", "")))
		"trade_terms_yield", "trade_terms_refuse":
			return _trade(state, handler_id, subject)
		"governor_cap_accept", "governor_cap_overrule":
			return _governor(state, handler_id, subject)
	return ""


## What an option will do to its subject, for the option's hover; [] when the
## option has no subject handler or the subject is gone.
static func preview_rows(state: GameState, handler_id: String, subject: Dictionary) -> Array:
	if handler_id in RegionDecisions.HANDLERS:
		return RegionDecisions.preview_rows(state, handler_id, subject)
	if handler_id in MovementsSim.HANDLERS:
		return MovementsSim.preview_rows(state, handler_id, subject)
	if handler_id.begins_with("by_election_"):
		return OppositionSim.by_election_preview(state, handler_id)
	match handler_id:
		"expose_defend":
			if minister(state, subject) != null:
				return [{"text": "%s keeps the job and is in your debt" % String(subject["minister"]), "tone": 0}]
		"expose_resign":
			if minister(state, subject) != null:
				return [{"text": "%s resigns and the %s portfolio falls vacant" % [String(subject["minister"]), String(subject["portfolio"])], "tone": 0}]
		"defector_joins_us", "defector_joins_rival":
			var to := _faction(state, state.player.faction_id) if handler_id == "defector_joins_us" else _rival(state, String(subject.get("party_id", "")))
			var from := _faction(state, String(subject.get("party_id", "")))
			if from != null and to != null and from != to and from.seats > 0:
				return [{"text": "One seat moves from the %s to the %s" % [from.name, to.name], "tone": 1 if to.id == state.player.faction_id else 0}]
		"governor_cap_accept":
			if subject.has("region_id"):
				return [{"text": "Land claims in %s move at half speed for %d months" % [String(subject.region), GOVERNOR_CAP_MONTHS], "tone": -1},
					{"text": "Unrest in %s -%.0f" % [String(subject.region), GOVERNOR_PRESSURE * 100.0], "tone": 1}]
		"governor_cap_overrule":
			if subject.has("region_id"):
				return [{"text": "Land claims in %s carry on at full pace" % String(subject.region), "tone": 1},
					{"text": "Unrest in %s +%.0f" % [String(subject.region), GOVERNOR_PRESSURE * 100.0], "tone": -1}]
		"trade_terms_yield":
			if subject.has("duty_m"):
				var out: Array = [{"text": "Revenue -%s M a year: the duty on their goods is halved" % String(subject["duty"]), "tone": -1}]
				for id in _sector_factions(state, String(subject["sector_id"])):
					var f := _faction(state, String(id))
					if f != null:
						out.append({"text": "%s loyalty -%.0f: their firms enter %s" % [f.name, SECTOR_RESENTMENT * 100.0, String(subject["sector"]).to_lower()], "tone": -1})
				return out
		"trade_terms_refuse":
			var rel: Country.BilateralRelation = state.country.relations.get(String(subject.get("country_id", "")))
			if rel != null:
				return [{"text": "Trade -%.0f M: they cut a quarter of it" % (rel.trade_volume * TRADE_CUT), "tone": -1}]
		"court_strikes_clause":
			var clause := Clauses.find(String(subject.get("clause_id", "")))
			if clause.is_empty():
				return []
			var undone := {}
			var fragment: Dictionary = clause.get("effects", {})
			for key in Clauses.NUMERIC_KEYS:
				if fragment.has(key):
					undone[key] = -float(fragment[key])
			for key in Clauses.DICT_KEYS:
				var negated := {}
				for id in fragment.get(key, {}):
					negated[id] = -float(fragment[key][id])
				undone[key] = negated
			var out: Array = [{"text": "The %s clause comes out of the %s" % [String(subject["clause"]), String(subject["law"])], "tone": 0}]
			out.append_array(OptionPreview.rows(state, {"effects": undone}, ""))
			return out
	return []


static func _minister_row(m: Minister) -> Dictionary:
	return {} if m == null else {"minister_id": m.id, "minister": m.name, "portfolio": m.portfolio}


static func _least_loyal(state: GameState) -> Minister:
	var best: Minister = null
	for m in state.ministers:
		if best == null or m.loyalty < best.loyalty or (m.loyalty == best.loyalty and m.id < best.id):
			best = m
	return best


## A deputy of the least loyal party other than the player's own, named from
## the turn so the same month always names the same person.
static func _deputy(state: GameState) -> Dictionary:
	var from: Faction = null
	for f in state.country.factions:
		if f.id == state.player.faction_id or f.seats < 2:
			continue
		if from == null or f.loyalty < from.loyalty or (f.loyalty == from.loyalty and f.id < from.id):
			from = f
	if from == null:
		return {}
	return {"deputy": DEPUTIES[state.turn % DEPUTIES.size()], "party_id": from.id, "party": from.name}


## The largest party that is neither the deputy's old party nor the player's.
static func _rival(state: GameState, old_id: String) -> Faction:
	var best: Faction = null
	for f in state.country.factions:
		if f.id in [old_id, state.player.faction_id]:
			continue
		if best == null or f.seats > best.seats or (f.seats == best.seats and f.id < best.id):
			best = f
	return best


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null


static func _move_seat(state: GameState, subject: Dictionary, to: Faction) -> String:
	var from := _faction(state, String(subject.get("party_id", "")))
	if from == null or to == null or from == to or from.seats < 1:
		return ""
	from.seats -= 1
	to.seats += 1
	return "%s walks out of the %s to sit with the %s." % [String(subject.get("deputy", "The deputy")), from.name, to.name]


## The grievance the unrest is about. The labour party's own worst one when it
## is serious, since the options act on that party; otherwise the worst
## grievance anywhere (the event's condition). {grievance} is its source text.
static func _grievance(state: GameState) -> Dictionary:
	var labour := EffectBundle.resolve_faction(state, "@labour")
	var picked := _worst_grievance([labour] if labour != null else [])
	if picked.is_empty() or float(picked["severity"]) < SERIOUS_GRIEVANCE:
		picked = _worst_grievance(state.country.factions)
	if picked.is_empty():
		return {}
	var f: Faction = picked["faction"]
	return {"faction_id": f.id, "faction": f.name, "grievance": String(picked["source"])}


static func _worst_grievance(factions: Array) -> Dictionary:
	var best := {}
	for f: Faction in factions:
		for g in f.grievances:
			if best.is_empty() or g.severity > float(best["severity"]):
				best = {"faction": f, "source": g.source, "severity": g.severity}
	return best


## A trade demand's terms: the Ardenian sector their firms want into (one of
## the goods sectors, fixed per country) and the duty they want halved, priced
## at half the customs their trade would pay a year.
static func _trade_terms(state: GameState, country_id: String) -> Dictionary:
	var rel: Country.BilateralRelation = state.country.relations.get(country_id)
	var sector: Variant = _goods_sector(state, country_id)
	if rel == null or sector == null:
		return {}
	var duty := roundf(rel.trade_volume * EconomySim.TRADE_CUSTOMS_RATE * DUTY_CUT)
	return {"country_id": country_id, "sector_id": sector.id, "sector": sector.name, "duty": "%.0f" % duty, "duty_m": duty}


static func _goods_sector(state: GameState, country_id: String) -> Variant:
	var goods: Array = state.country.economy.sectors.filter(func(s) -> bool: return s.id in GOODS_SECTORS)
	if goods.is_empty():
		return null
	goods.sort_custom(func(a, b) -> bool: return a.id < b.id)
	return goods[absi(hash(country_id)) % goods.size()]


static func _sector_factions(state: GameState, sector_id: String) -> Array:
	for s in state.country.economy.sectors:
		if s.id == sector_id:
			return s.aligned_faction_ids
	return []


## Yielding halves the duty for good (revenue falls by the stated amount) and
## lets their firms into the sector, which its parties resent. Refusing costs
## the share of trade they threatened.
static func _trade(state: GameState, handler_id: String, subject: Dictionary) -> String:
	var rel: Country.BilateralRelation = state.country.relations.get(String(subject.get("country_id", "")))
	var c := state.world_country(String(subject.get("country_id", "")))
	if rel == null or c == null:
		return ""
	if handler_id == "trade_terms_refuse":
		DiplomacySim.set_trade(state, c.id, rel.trade_volume * (1.0 - TRADE_CUT))
		return "%s cuts a quarter of its trade with %s." % [c.name, state.country.name]
	var duty := float(subject.get("duty_m", 0.0))
	state.country.economy.structural_revenue -= duty
	state.country.economy.budget.revenue -= duty
	for id in _sector_factions(state, String(subject.get("sector_id", ""))):
		var f := _faction(state, String(id))
		if f != null:
			CauseLedger.shift(state, f, "loyalty", -SECTOR_RESENTMENT, CauseLedger.cause("event", "sector_resentment", c.id, c.name))
	return "%s halves the duty on %s's goods and opens its %s to %s firms." % [state.country.name, c.name, String(subject.get("sector", "")).to_lower(), c.name]


## The most recently enacted law that carries a clause, and its first clause.
static func _clause(state: GameState) -> Dictionary:
	var law: Law = null
	for row in state.enacted_laws:
		if not row.clause_ids.is_empty() and (law == null or row.enacted_turn > law.enacted_turn):
			law = row
	if law == null:
		return {}
	var clause_id := law.clause_ids[0]
	return {"law_id": law.id, "law": law.name, "clause_id": clause_id,
		"clause": String(Clauses.find(clause_id).get("name", clause_id))}


## Takes one clause out of an enacted law, undoing what it added the way a
## repeal undoes a whole law, and leaves the rest of the law in force. The law
## record loses the clause's share too, so a later repeal reverses only what remains.
static func strike_clause(state: GameState, law_id: String, clause_id: String) -> String:
	var law: Law = null
	for row in state.enacted_laws:
		if row.id == law_id:
			law = row
	if law == null or not law.clause_ids.has(clause_id):
		return ""
	var clause := Clauses.find(clause_id)
	var fragment: Dictionary = clause.get("effects", {})
	EffectBundle.reverse_structural(state, fragment)
	var deltas: Dictionary = fragment.get("faction_loyalty_deltas", {})
	for key in deltas:
		var f := EffectBundle.resolve_faction(state, String(key))
		if f != null:
			CauseLedger.shift(state, f, "loyalty", -float(deltas[key]), CauseLedger.cause("event", "situation_choice", law.id, law.name))
	var gone: Array = (fragment.get("modifiers", []) as Array).map(func(raw: Dictionary) -> String: return String(raw.get("id", "")))
	state.modifiers = state.modifiers.filter(func(m: Modifier) -> bool: return not (m.source_id == law.id and m.id in gone))
	var effects: Dictionary = law.effects.duplicate(true)
	for key in Clauses.NUMERIC_KEYS:
		if fragment.has(key):
			effects[key] = float(effects.get(key, 0.0)) - float(fragment[key])
	for key in Clauses.DICT_KEYS:
		var merged: Dictionary = (effects.get(key, {}) as Dictionary).duplicate()
		var take: Dictionary = fragment.get(key, {})
		for faction_id in take:
			merged[faction_id] = float(merged.get(faction_id, 0.0)) - float(take[faction_id])
		effects[key] = merged
	effects["modifiers"] = (effects.get("modifiers", []) as Array).filter(func(raw: Variant) -> bool: return not (raw is Dictionary and String(raw.get("id", "")) in gone))
	law.effects = effects
	var shift: Dictionary = clause.get("ideology", {})
	law.ideology_economic = clampf(law.ideology_economic - float(shift.get("economic", 0.0)), -1.0, 1.0)
	law.ideology_social = clampf(law.ideology_social - float(shift.get("social", 0.0)), -1.0, 1.0)
	law.clause_ids.erase(clause_id)
	return "The %s clause comes out of the %s, and the rest of the law stands." % [String(clause.get("name", clause_id)), law.name]


## The governed region with the most rural families still waiting for land,
## while the land reform is in force; {} when there is none.
static func land_claims(state: GameState) -> Dictionary:
	if not state.enacted_laws.any(func(l: Law) -> bool: return l.id == "land_reform_act"):
		return {}
	var best := ""
	var most := 0.0
	var ids: Array = state.regions.keys()
	ids.sort()
	for id in ids:
		if not LawDelivery.controlled(state, String(id)) or PolicyConsequences.cap_pace(state, String(id)) < 1.0:
			continue
		var waiting := 0.0
		for h: HouseholdGroupState in state.households.values():
			if h.region_id == String(id) and h.group_id == "rural_households":
				waiting += RegionsSim.population_weight(state, h.region_id) * h.population_share * (1.0 - h.land_transfer_share)
		if waiting > most:
			best = String(id)
			most = waiting
	return {} if best == "" else {"region_id": best, "region": TrailText.region_name(best)}


static func _governor(state: GameState, handler_id: String, subject: Dictionary) -> String:
	var region: RegionState = state.regions.get(String(subject.get("region_id", "")))
	if region == null:
		return ""
	if handler_id == "governor_cap_overrule":
		region.pressure = clampf(region.pressure + GOVERNOR_PRESSURE, 0.0, 1.0)
		return "The government has overruled the governor of %s, so land claims carry on at full pace." % String(subject.region)
	var caps: Dictionary = state.campaign_meta.get(PolicyConsequences.LAND_CAP_KEY, {})
	caps[region.id] = state.turn + GOVERNOR_CAP_MONTHS
	state.campaign_meta[PolicyConsequences.LAND_CAP_KEY] = caps
	region.pressure = clampf(region.pressure - GOVERNOR_PRESSURE, 0.0, 1.0)
	return "The governor of %s has capped this year's land claims at half, and the district has calmed down." % String(subject.region)
