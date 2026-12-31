class_name ForeignArcs
extends RefCounted


const TARGETS := ["__rival__", "__western__", "__union_anchor__",
	"__in_civil_war__", "__fragile__", "__concert_foe__", "__warmest__"]
const HANDLERS: Array[String] = ["isf_crisis_renegotiate", "concert_embrace", "union_accept",
	"union_play_west", "union_comply", "coup_recognise", "coup_condemn", "coup_wait", "sanctions_join",
	"sanctions_abstain", "sanctions_oppose", "arms_buy", "interests_acknowledge", "interests_internationalise",
	"crisis_back_asker", "crisis_back_other"]
const CONDITIONS: Array[String] = ["concert_delegation_due",
	"union_invites", "union_member_pressed", "western_aid_offered", "neighbour_coup_ripe",
	"sanctions_coalition_forming", "arms_offer_open", "rival_presses_interests", "association_conditions_due"]
const EVENT_IDS: Array[String] = ["isf_review_crisis",
	"concert_delegation", "union_invitation", "union_pressure", "western_aid_strings", "aid_conditions_due",
	"neighbour_coup", "sanctions_coalition", "arms_offer", "rival_interests"]
const GATES := ["orientation_verb", "diplomacy_verb"]
const AID_STRAIN_SHARE := 0.7
const COUP_STABILITY := 0.3
const COUP_MAX_WAR_RISK := 0.5
const CONCERT_FOE_LINE := -0.6
const DELEGATION_MONTHS := 3
const PLAY_WEST := 0.03
const COMPLY_WEST := -0.03
const COUP_REGIME := "authoritarian"
const COUP_ORDER := 0.35
const COUP_CONDEMN_WEST := 0.02
const SANCTIONS_WEST := 0.05
const ABSTAIN_WEST := -0.03
const OPPOSE_WEST := -0.06
const ARMS_INSURGENCY := 0.2
const ARMS_RIVAL_LINE := -0.5
const ARMS_CALM := 0.05
const ARMS_RIVAL := -0.04
const INTERESTS_LINE := -0.4
const INTERESTS_MEMORY := 12
const INTERESTS_WEST := 0.04

static var probes: Dictionary = {}


static func resolve_target(state: GameState, key: String) -> String:
	match key:
		"__rival__":
			return _coldest(state, func(c: Country) -> bool: return DiplomacySim.is_rival_of_player(state, c))
		"__western__":
			return _anchor(state, "concert")
		"__union_anchor__":
			return _anchor(state, "union")
		"__in_civil_war__":
			return _first(state, func(c: Country) -> bool: return c.in_civil_war)
		"__fragile__":
			return _first(state, func(c: Country) -> bool: return _fragile(c))
		"__concert_foe__":
			return _concert_foe(state)
		"__warmest__":
			return _warmest(state)
	return ""


static func _world(state: GameState) -> Array[Country]:
	var out: Array[Country] = []
	for c in state.world:
		if c.id != state.country.id:
			out.append(c)
	out.sort_custom(func(a: Country, b: Country) -> bool: return a.id < b.id)
	return out


static func _first(state: GameState, test: Callable) -> String:
	for c in _world(state):
		if test.call(c):
			return c.id
	return ""


static func _score(state: GameState, id: String) -> float:
	var rel: Country.BilateralRelation = state.country.relations.get(id)
	return 0.0 if rel == null else rel.score


static func _coldest(state: GameState, test: Callable) -> String:
	var best := ""
	for c in _world(state):
		if test.call(c) and (best == "" or _score(state, c.id) < _score(state, best)):
			best = c.id
	return best


static func _warmest(state: GameState) -> String:
	var best := ""
	for c in _world(state):
		if state.country.relations.has(c.id) and (best == "" or _score(state, c.id) > _score(state, best)):
			best = c.id
	return best


static func _anchor(state: GameState, power_id: String) -> String:
	var id := String(ForeignSim.power(power_id).get("anchor", ""))
	return id if state.world_country(id) != null else ""


static func _fragile(c: Country) -> bool:
	return not c.in_civil_war and c.stability < COUP_STABILITY and c.civil_war_risk < COUP_MAX_WAR_RISK \
		and String(Country.REGIME_FAMILIES.get(c.regime_type, "")) != "autocracy"


static func _concert_foe(state: GameState) -> String:
	var west := state.world_country(_anchor(state, "concert"))
	if west == null:
		return ""
	var best := ""
	var best_score := CONCERT_FOE_LINE
	for c in _world(state):
		var rel: Country.BilateralRelation = c.get_relation(west.id)
		var own: Country.BilateralRelation = state.country.relations.get(c.id)
		if c == west or rel == null or own == null or own.sanctioned:
			continue
		if rel.score < best_score:
			best = c.id
			best_score = rel.score
	return best


static func gate_reason(state: GameState, gate: Dictionary, target: String) -> String:
	if gate.has("orientation_verb"):
		return OrientationActions.reason_for(state, String(gate["orientation_verb"]))
	if gate.has("diplomacy_verb"):
		return DiplomacyActions.reason_for(state, String(gate["diplomacy_verb"]), target)
	return ""


static func schedule(state: GameState, event_id: String, target: String) -> void:
	EventsSim.queue(state, event_id, state.turn, target)


static func shift(state: GameState, sentinel: String, delta: float) -> void:
	var id := resolve_target(state, sentinel)
	if id != "":
		DiplomacySim.shift(state, id, delta)


static func condition_met(state: GameState, rule_id: String) -> bool:
	match rule_id:
		"concert_delegation_due":
			var r := state.foreign.reached
			return state.player.in_government and r.has("concert_application") and not r.has("concert_agreement") \
				and not r.has("union_observer") and not r.has("union_member")
		"union_invites":
			var r := state.foreign.reached
			var left := state.foreign.union_left_turn
			return state.player.in_government and not r.has("union_observer") and not r.has("union_member") \
				and _score(state, resolve_target(state, "__union_anchor__")) >= OrientationActions.OBSERVER_WARMTH \
				and (left < 0 or state.turn - left >= OrientationActions.UNION_REJOIN_MONTHS)
		"association_conditions_due":
			return state.player.in_government and state.foreign.reached.has("concert_agreement") and not state.foreign.reached.has("union_member")
		"union_member_pressed":
			return state.player.in_government and state.foreign.reached.has("union_member")
		"western_aid_offered":
			# A deficit pressing toward the ISF target counts, not only one past it, so the
			# offer is reachable by policy rather than by a lucky month.
			var strained := bool(state.foreign.isf.get("suspended", false)) \
				or state.country.economy.deficit_share_of_gdp() > AID_STRAIN_SHARE * float(OrientationSim.isf_targets(state)["deficit"])
			return state.player.in_government and not state.foreign.reached.has("union_member") and strained
		"neighbour_coup_ripe":
			return state.player.in_government and resolve_target(state, "__fragile__") != ""
		"sanctions_coalition_forming":
			return state.player.in_government and resolve_target(state, "__concert_foe__") != ""
		"arms_offer_open":
			var rival := resolve_target(state, "__rival__")
			var threatened := state.insurgency_pressure >= ARMS_INSURGENCY 				or (rival != "" and _score(state, rival) <= ARMS_RIVAL_LINE)
			return state.player.in_government and threatened and resolve_target(state, "__warmest__") != ""
		"rival_presses_interests":
			var rival := resolve_target(state, "__rival__")
			if not state.player.in_government or rival == "" or _score(state, rival) > INTERESTS_LINE:
				return false
			return state.foreign.hostile_log.any(func(r: Dictionary) -> bool:
				return String(r.get("actor", "")) == rival and state.turn - int(r.get("turn", -999)) <= INTERESTS_MEMORY)
	return false


static func handles(handler_id: String) -> bool:
	return handler_id in HANDLERS or probes.has(handler_id)


static func run(state: GameState, handler_id: String, target: String) -> String:
	if probes.has(handler_id):
		return String((probes[handler_id] as Callable).call(state, target))
	match handler_id:
		"isf_crisis_renegotiate":
			return _through(OrientationActions.act(state, "isf_renegotiate"))
		"concert_embrace":
			state.foreign.western_qualifying_months = mini(OrientationActions.QUALIFYING_MONTHS_FOR_AGREEMENT,
				state.foreign.western_qualifying_months + DELEGATION_MONTHS)
			return "The government takes up the Concert's list of reforms."
		"union_accept":
			return _through(OrientationActions.act(state, "union_observer"))
		"union_play_west":
			shift(state, "__western__", PLAY_WEST)
			return "The Western embassies have noticed the Union's letter."
		"union_comply":
			shift(state, "__western__", COMPLY_WEST)
			return "Ardenia casts the vote the Union expected."
		"coup_recognise", "coup_wait":
			return _coup(state, target)
		"coup_condemn":
			var line := _coup(state, target)
			shift(state, "__western__", COUP_CONDEMN_WEST)
			return line
		"sanctions_join":
			var line := _through(DiplomacyActions.act(state, "impose_sanctions", target))
			shift(state, "__western__", SANCTIONS_WEST)
			return line
		"sanctions_abstain":
			shift(state, "__western__", ABSTAIN_WEST)
			return "Ardenia abstains, and the Concert takes note."
		"sanctions_oppose":
			shift(state, "__western__", OPPOSE_WEST)
			return "Ardenia speaks against the coalition."
		"arms_buy":
			state.insurgency_pressure = clampf(state.insurgency_pressure - ARMS_CALM, 0.0, 1.0)
			shift(state, "__rival__", ARMS_RIVAL)
			return "The arms come in by rail, and the neighbours know about it."
		"interests_acknowledge":
			shift(state, "__western__", -INTERESTS_WEST)
			return "The West is uneasy that Ardenia's reply recognises its neighbour's interests."
		"crisis_back_asker":
			return CrisisApproach.back(state, target, "asker")
		"crisis_back_other":
			return CrisisApproach.back(state, target, "other")
		"interests_internationalise":
			shift(state, "__western__", INTERESTS_WEST)
			return "The Western press prints the note."
	return ""


static func _coup(state: GameState, target: String) -> String:
	var c := state.world_country(target)
	if c == null or not _fragile(c):
		return ""
	LeaderSim.coup(state, c, [] as Array[String])
	return "The army takes power in %s." % c.name


static func _through(result: Dictionary) -> String:
	return String(result.get("message", result.get("error", "")))
