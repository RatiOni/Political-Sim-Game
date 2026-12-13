class_name GameState
extends RefCounted

const EconomicSampleScript = preload("res://scripts/native/state/economic_sample.gd")


class Player extends RefCounted:
	var name: String
	var title: String
	var faction_id: String
	var ideology_economic: float = 0.0
	var ideology_social: float = 0.0
	var approval: float = 0.5
	var political_capital: float = 50.0
	var pc_regen_base: float = 10.0
	var in_government: bool = true
	var elections_won: int = 0


	func to_dict() -> Dictionary:
		return {
			"name": name,
			"title": title,
			"faction_id": faction_id,
			"ideology_economic": ideology_economic,
			"ideology_social": ideology_social,
			"approval": approval,
			"political_capital": political_capital,
			"pc_regen_base": pc_regen_base,
			"in_government": in_government,
			"elections_won": elections_won,
		}


	static func from_dict(data: Dictionary) -> Player:
		if not (data is Dictionary):
			push_error("Player.from_dict: expected a Dictionary, got %s" % [data])
			return null
		var p := Player.new()
		p.name = String(data.get("name", ""))
		p.title = String(data.get("title", ""))
		p.faction_id = String(data.get("faction_id", ""))
		p.ideology_economic = float(data.get("ideology_economic", 0.0))
		p.ideology_social = float(data.get("ideology_social", 0.0))
		p.approval = float(data.get("approval", 0.5))
		p.political_capital = float(data.get("political_capital", 50.0))
		p.pc_regen_base = float(data.get("pc_regen_base", 10.0))
		p.in_government = GameState._bool_field(data, "in_government", true)
		p.elections_won = GameState._int_field(data, "elections_won", 0)
		return p


var year: int
var month: int
var day: int = 1
var day_index: int = 0
var turn: int = 0

var player: Player
var country: Country
var world: Array[Country] = []

var regions: Dictionary = {}
var regional_programs: Array = []

var ministries: Dictionary = {}
var households: Dictionary = {}

var active_budget: AnnualBudget = null
var budget_history: Array[AnnualBudget] = []

var pending_law: Law = null
var enacted_laws: Array[Law] = []
var law_history: Array[Law] = []

var ministers: Array[Minister] = []
var cabinet_shortlists: Dictionary = {}

var modifiers: Array[Modifier] = []

var ruling_faction_id: String = ""

var civil_war_risk: float = 0.0
var civil_war: bool = false
var insurgency_pressure: float = 0.0

var stability_value: float = 0.55

var monthly_digest: Array[String] = []

var campaign_meta: Dictionary = {}

var pending_situations: Array[Situation] = []
var scheduled_events: Array[Dictionary] = []
var event_fire_history: Dictionary = {}
var event_history: Array[Dictionary] = []
var world_arcs: Dictionary = {}
var opposition: OppositionState = OppositionState.new()
var foreign: ForeignState = ForeignState.new()
var domestic: DomesticPoliticsState = DomesticPoliticsState.new()
var trail: TrailState = TrailState.new()
## Why each loyalty and support figure stands where it does (CauseLedger, lesson L1):
## {actor_key: {memory, dealings, <field>: {opening, opened_turn, earlier, drift, drift_months, drift_turn, rows}}}.
var cause_ledger: Dictionary = {}
var security: SecurityState = SecurityState.new()
var monthly_news: Array[Dictionary] = []
var front_page: Dictionary = {}
var last_election_turn: int = 0
var support_base: Dictionary = {}
var election_history: Array[ElectionResult] = []

# Economic history: one sample per month-rollover. Bounded: the newest
# HISTORY_RECENT_MONTHS samples are kept monthly; anything older is thinned to
# the first sample of each calendar year, so size <= 120 + years played.
const HISTORY_RECENT_MONTHS := 120
var economic_history: Array = []


func record_economic_sample() -> void:
	if country == null or country.economy == null:
		return
	var e: Economy = country.economy
	var s: RefCounted = EconomicSampleScript.new()
	s.turn = turn
	s.year = year
	s.month = month
	s.growth = e.growth_rate
	s.inflation = e.inflation
	s.unemployment = e.unemployment
	s.debt = e.public_debt_pct
	s.gdp = e.gdp
	s.revenue = e.budget.revenue if e.budget != null else 0.0
	s.expenditure = e.budget.expenditure if e.budget != null else 0.0
	s.approval = player.approval if player != null else 0.0
	s.stability = stability_value
	if active_budget != null:
		s.shares = active_budget.shares.duplicate()
	economic_history.append(s)
	_thin_economic_history()


func _thin_economic_history() -> void:
	var cut := economic_history.size() - HISTORY_RECENT_MONTHS
	if cut <= 0:
		return
	var kept: Array = []
	var last_year := -1
	for i in range(cut):
		var y: int = economic_history[i].year
		if y != last_year:
			kept.append(economic_history[i])
			last_year = y
	kept.append_array(economic_history.slice(cut))
	economic_history = kept

var rng: SimRng = SimRng.from_seed(0)


func coalition_faction_ids() -> Array[String]:
	var out: Array[String] = []
	for f in country.factions:
		if f.in_coalition:
			out.append(f.id)
	return out


var _world_index: Dictionary = {}
var _pairs_for: Array = []
var _pairs: Array = []


func country_pairs() -> Array:
	var everyone: Array = [country]
	everyone.append_array(world)
	if everyone == _pairs_for:
		return _pairs
	_pairs_for = everyone
	_pairs = []
	for i in range(everyone.size()):
		for j in range(i + 1, everyone.size()):
			var a: Country = everyone[i]
			var b: Country = everyone[j]
			if a.relations.has(b.id) and b.relations.has(a.id):
				_pairs.append([a, b, a.relations[b.id], b.relations[a.id], i == 0, i, j])
	return _pairs


func world_country(country_id: String) -> Country:
	var i := int(_world_index.get(country_id, -1))
	if i >= 0 and i < world.size() and world[i].id == country_id:
		return world[i]
	_world_index.clear()
	for j in range(world.size()):
		_world_index[world[j].id] = j
	i = int(_world_index.get(country_id, -1))
	return world[i] if i >= 0 else null


func to_dict() -> Dictionary:
	var world_dicts: Array = []
	for c in world:
		world_dicts.append(c.to_dict())
	var region_dicts := {}
	for key in regions:
		region_dicts[key] = regions[key].to_dict()
	var program_dicts: Array = []
	for p in regional_programs:
		program_dicts.append(p.to_dict())
	var ministry_dicts := {}
	for key in ministries:
		ministry_dicts[key] = ministries[key].to_dict()
	var household_dicts := {}
	for key in households:
		household_dicts[key] = households[key].to_dict()
	var history_dicts: Array = []
	for b in budget_history:
		history_dicts.append(b.to_dict())
	var enacted_law_dicts: Array = []
	for law in enacted_laws:
		enacted_law_dicts.append(law.to_dict())
	var law_history_dicts: Array = []
	for law in law_history:
		law_history_dicts.append(law.to_dict())
	var minister_dicts: Array = []
	for m in ministers:
		minister_dicts.append(m.to_dict())
	var modifier_dicts: Array = []
	for m in modifiers:
		modifier_dicts.append(m.to_dict())
	var rng_snapshot := {"state": "0", "inc": "1"}
	if rng != null:
		var raw_rng := rng.to_dict()
		rng_snapshot = {"state": str(raw_rng["state"]), "inc": str(raw_rng["inc"])}
	return {
		"year": year,
		"month": month,
		"day": day,
		"day_index": day_index,
		"turn": turn,
		"player": null if player == null else player.to_dict(),
		"country": null if country == null else country.to_dict(),
		"world": world_dicts,
		"regions": region_dicts,
		"regional_programs": program_dicts,
		"ministries": ministry_dicts,
		"households": household_dicts,
		"active_budget": null if active_budget == null else active_budget.to_dict(),
		"budget_history": history_dicts,
		"pending_law": null if pending_law == null else pending_law.to_dict(),
		"enacted_laws": enacted_law_dicts,
		"law_history": law_history_dicts,
		"ministers": minister_dicts,
		"cabinet_shortlists": _cabinet_shortlists_to_dict(),
		"modifiers": modifier_dicts,
		"ruling_faction_id": ruling_faction_id,
		"civil_war_risk": civil_war_risk,
		"civil_war": civil_war,
		"stability_value": stability_value,
		"monthly_digest": monthly_digest.duplicate(),
		"campaign_meta": campaign_meta.duplicate(true),
		"insurgency_pressure": insurgency_pressure,
		"pending_situations": _situations_to_array(),
		"scheduled_events": scheduled_events.duplicate(true),
		"event_fire_history": event_fire_history.duplicate(true),
		"event_history": event_history.duplicate(true),
		"world_arcs": world_arcs.duplicate(),
		"opposition": opposition.to_dict(),
		"foreign": null if foreign == null else foreign.to_dict(),
		"domestic": null if domestic == null else domestic.to_dict(),
		"trail": null if trail == null else trail.to_dict(),
		"cause_ledger": cause_ledger.duplicate(true),
		"security": null if security == null else security.to_dict(),
		"monthly_news": monthly_news.duplicate(true),
		"front_page": front_page.duplicate(true),
		"last_election_turn": last_election_turn,
		"support_base": support_base.duplicate(),
		"economic_history": economic_history.map(func(h: RefCounted) -> Dictionary: return h.to_dict()),
		"election_history": election_history.map(func(r: ElectionResult) -> Dictionary: return r.to_dict()),
		"rng": rng_snapshot,
	}


## `dropped`, when an Array is passed, gains one plain line for each record that
## could not be read and was left out (review S10: never dropped in silence).
static func from_dict(data: Dictionary, dropped: Variant = null) -> GameState:
	if not (data is Dictionary):
		push_error("GameState.from_dict: expected a Dictionary, got %s" % [data])
		return null
	var left_out: Array = dropped if dropped is Array else []
	var state := GameState.new()
	state.year = _int_field(data, "year", 0)
	state.month = _int_field(data, "month", 0)
	state.day = _int_field(data, "day", 1)
	state.day_index = _int_field(data, "day_index", 0)
	state.turn = _int_field(data, "turn", 0)
	var player_data: Variant = data.get("player", null)
	if not (player_data is Dictionary):
		push_error("GameState.from_dict: missing or malformed required 'player', got %s" % [player_data])
		return null
	state.player = Player.from_dict(player_data)
	if state.player == null:
		return null
	var country_data: Variant = data.get("country", null)
	if not (country_data is Dictionary):
		push_error("GameState.from_dict: missing or malformed required 'country', got %s" % [country_data])
		return null
	state.country = Country.from_dict(country_data)
	if state.country == null:
		return null
	var world_data: Variant = data.get("world", [])
	if data.has("world") and not (world_data is Array):
		push_error("GameState.from_dict: malformed 'world', expected an Array, got %s" % [world_data])
		return null
	if world_data is Array:
		for c_data in world_data:
			var c: Country = Country.from_dict(c_data) if c_data is Dictionary else null
			if c != null:
				state.world.append(c)
			else:
				left_out.append("A country in this save could not be read and was left out%s." % _named(c_data, "id"))
	var regions_data: Variant = data.get("regions", {})
	if data.has("regions") and not (regions_data is Dictionary):
		push_error("GameState.from_dict: malformed 'regions', expected a Dictionary, got %s" % [regions_data])
		return null
	if regions_data is Dictionary:
		for key in regions_data:
			var region: RegionState = RegionState.from_dict(regions_data[key]) if regions_data[key] is Dictionary else null
			if region != null:
				state.regions[key] = region
			else:
				left_out.append("The region '%s' in this save could not be read and was left out." % String(key))
	var programs_data: Variant = data.get("regional_programs", [])
	if data.has("regional_programs") and not (programs_data is Array):
		push_error("GameState.from_dict: malformed 'regional_programs', expected an Array, got %s" % [programs_data])
		return null
	if programs_data is Array:
		for p_data in programs_data:
			var program: RegionState.RegionalProgram = RegionState.RegionalProgram.from_dict(p_data) if p_data is Dictionary else null
			if program != null:
				state.regional_programs.append(program)
			else:
				left_out.append("A regional programme in this save could not be read and was left out%s." % _named(p_data, "id"))
	var ministries_data: Variant = data.get("ministries", {})
	if data.has("ministries") and not (ministries_data is Dictionary):
		push_error("GameState.from_dict: malformed 'ministries', expected a Dictionary, got %s" % [ministries_data])
		return null
	if ministries_data is Dictionary:
		for key in ministries_data:
			var ministry: MinistryState = MinistryState.from_dict(ministries_data[key]) if ministries_data[key] is Dictionary else null
			if ministry != null:
				state.ministries[key] = ministry
			else:
				left_out.append("The ministry '%s' in this save could not be read and was left out." % String(key))
	var households_data: Variant = data.get("households", {})
	if data.has("households") and not (households_data is Dictionary):
		push_error("GameState.from_dict: malformed 'households', expected a Dictionary, got %s" % [households_data])
		return null
	if households_data is Dictionary:
		for key in households_data:
			var household_data: Variant = households_data[key]
			if not (key is String) or not (household_data is Dictionary):
				push_error("GameState.from_dict: malformed household entry '%s'" % [key])
				return null
			var household := HouseholdGroupState.from_dict(household_data)
			if household == null or not _valid_household(household):
				push_error("GameState.from_dict: malformed household record '%s'" % [key])
				return null
			state.households[key] = household
	var active_data: Variant = data.get("active_budget", null)
	if active_data != null and not (active_data is Dictionary):
		push_error("GameState.from_dict: malformed 'active_budget', expected a Dictionary or null, got %s" % [active_data])
		return null
	if active_data is Dictionary:
		state.active_budget = AnnualBudget.from_dict(active_data)
		if state.active_budget == null:
			return null
	var history_data: Variant = data.get("budget_history", [])
	if data.has("budget_history") and not (history_data is Array):
		push_error("GameState.from_dict: malformed 'budget_history', expected an Array, got %s" % [history_data])
		return null
	if history_data is Array:
		for b_data in history_data:
			if not (b_data is Dictionary):
				push_error("GameState.from_dict: malformed 'budget_history' entry, expected Dictionary, got %s" % [b_data])
				return null
			var budget := AnnualBudget.from_dict(b_data)
			if budget == null:
				return null
			state.budget_history.append(budget)
	var pending_law_data: Variant = data.get("pending_law", null)
	if pending_law_data != null and not (pending_law_data is Dictionary):
		push_error("GameState.from_dict: malformed 'pending_law'")
		return null
	if pending_law_data is Dictionary:
		state.pending_law = Law.from_dict(pending_law_data)
		if state.pending_law == null:
			return null
	for field in ["enacted_laws", "law_history"]:
		var rows: Variant = data.get(field, [])
		if data.has(field) and not (rows is Array):
			push_error("GameState.from_dict: malformed '%s'" % field)
			return null
		for row in rows:
			if not (row is Dictionary):
				push_error("GameState.from_dict: malformed '%s' entry" % field)
				return null
			var law := Law.from_dict(row)
			if law == null:
				return null
			if field == "enacted_laws":
				state.enacted_laws.append(law)
			else:
				state.law_history.append(law)
	var ministers_data: Variant = data.get("ministers", [])
	if data.has("ministers") and not (ministers_data is Array):
		push_error("GameState.from_dict: malformed 'ministers', expected an Array, got %s" % [ministers_data])
		return null
	if ministers_data is Array:
		for m_data in ministers_data:
			var minister: Minister = Minister.from_dict(m_data) if m_data is Dictionary else null
			if minister != null:
				state.ministers.append(minister)
			else:
				left_out.append("A minister in this save could not be read and was left out%s." % _named(m_data, "name"))
	var shortlists_data: Variant = data.get("cabinet_shortlists", {})
	if data.has("cabinet_shortlists") and not (shortlists_data is Dictionary):
		push_error("GameState.from_dict: malformed cabinet_shortlists")
		return null
	if shortlists_data is Dictionary:
		for portfolio in shortlists_data:
			var list_data: Variant = shortlists_data[portfolio]
			if not (portfolio is String) or not (list_data is Array):
				push_error("GameState.from_dict: malformed cabinet shortlist")
				return null
			var shortlist: Array[Minister] = []
			for candidate_data in list_data:
				if not (candidate_data is Dictionary):
					push_error("GameState.from_dict: malformed cabinet candidate")
					return null
				var candidate := Minister.from_dict(candidate_data)
				if candidate == null:
					return null
				shortlist.append(candidate)
			state.cabinet_shortlists[portfolio] = shortlist
	var modifiers_data: Variant = data.get("modifiers", [])
	if data.has("modifiers") and not (modifiers_data is Array):
		push_error("GameState.from_dict: malformed 'modifiers', expected an Array, got %s" % [modifiers_data])
		return null
	if modifiers_data is Array:
		for m_data in modifiers_data:
			var modifier: Modifier = Modifier.from_dict(m_data) if m_data is Dictionary else null
			if modifier != null:
				state.modifiers.append(modifier)
			else:
				left_out.append("An effect in this save could not be read and was left out%s." % _named(m_data, "source"))
	state.ruling_faction_id = String(data.get("ruling_faction_id", ""))
	state.civil_war_risk = float(data.get("civil_war_risk", 0.0))
	state.civil_war = _bool_field(data, "civil_war", false)
	state.stability_value = float(data.get("stability_value", 0.55))
	var digest_data: Variant = data.get("monthly_digest", [])
	if data.has("monthly_digest") and not (digest_data is Array):
		push_error("GameState.from_dict: malformed 'monthly_digest', expected an Array, got %s" % [digest_data])
		return null
	if digest_data is Array:
		for line in digest_data:
			if not (line is String):
				push_error("GameState.from_dict: malformed 'monthly_digest' entry, expected String, got %s" % [line])
				return null
			state.monthly_digest.append(line)
	var meta_data: Variant = data.get("campaign_meta", {})
	state.campaign_meta = meta_data.duplicate(true) if meta_data is Dictionary else {}
	state.insurgency_pressure = float(data.get("insurgency_pressure", 0.0))
	var situations_data: Variant = data.get("pending_situations", [])
	if not (situations_data is Array):
		push_error("GameState.from_dict: malformed pending_situations")
		return null
	for row in situations_data:
		var situation := Situation.from_dict(row)
		if situation == null:
			return null
		state.pending_situations.append(situation)
	for key in ["scheduled_events", "event_history"]:
		var rows: Variant = data.get(key, [])
		if not (rows is Array):
			push_error("GameState.from_dict: malformed %s" % key)
			return null
		for row in rows:
			if not (row is Dictionary):
				push_error("GameState.from_dict: malformed %s entry" % key)
				return null
			var target: Array[Dictionary] = state.scheduled_events if key == "scheduled_events" else state.event_history
			target.append((row as Dictionary).duplicate(true))
	var fired: Variant = data.get("event_fire_history", {})
	if not (fired is Dictionary):
		push_error("GameState.from_dict: malformed event_fire_history")
		return null
	for key in fired:
		state.event_fire_history[String(key)] = int(fired[key])
	var arcs: Variant = data.get("world_arcs", {})
	if not (arcs is Dictionary):
		push_error("GameState.from_dict: malformed world_arcs")
		return null
	for key in arcs:
		state.world_arcs[String(key)] = String(arcs[key])
	var news: Variant = data.get("monthly_news", [])
	var page: Variant = data.get("front_page", {})
	if not (news is Array) or not (page is Dictionary):
		push_error("GameState.from_dict: malformed press record")
		return null
	for item in news:
		if not (item is Dictionary) or not (item.get("fields", null) is Dictionary):
			push_error("GameState.from_dict: malformed news item")
			return null
		state.monthly_news.append({"key": String(item.get("key", "")), "fields": (item["fields"] as Dictionary).duplicate(),
			"text": String(item.get("text", ""))})
	state.front_page = (page as Dictionary).duplicate(true)
	state.last_election_turn = _int_field(data, "last_election_turn", 0)
	var base: Variant = data.get("support_base", {})
	if not (base is Dictionary):
		push_error("GameState.from_dict: malformed support_base")
		return null
	for key in base:
		state.support_base[String(key)] = float(base[key])
	var elections: Variant = data.get("election_history", [])
	if not (elections is Array):
		push_error("GameState.from_dict: malformed election_history")
		return null
	for row in elections:
		var result := ElectionResult.from_dict(row)
		if result == null:
			return null
		state.election_history.append(result)
	var econ_hist: Variant = data.get("economic_history", [])
	if econ_hist is Array:
		for row in econ_hist:
			var sample: RefCounted = EconomicSampleScript.from_dict(row)
			if sample != null:
				state.economic_history.append(sample)
	state.opposition = OppositionState.from_dict(data.get("opposition", null))
	if state.opposition == null:
		push_error("GameState.from_dict: malformed opposition")
		return null
	state.foreign = ForeignState.from_dict(data.get("foreign", null))
	if state.foreign == null:
		push_error("GameState.from_dict: malformed foreign ledger")
		return null
	state.domestic = DomesticPoliticsState.from_dict(data.get("domestic"))
	state.security = SecurityState.from_dict(data.get("security"))
	if state.domestic == null or state.security == null:
		push_error("GameState.from_dict: malformed political career or security ledger")
		return null
	state.trail = TrailState.from_dict(data.get("trail"))
	if state.trail == null:
		push_error("GameState.from_dict: malformed commitment trail")
		return null
	var ledger: Variant = data.get("cause_ledger", {})
	if not ledger is Dictionary:
		push_error("GameState.from_dict: malformed cause ledger")
		return null
	state.cause_ledger = (ledger as Dictionary).duplicate(true)
	if not data.has("rng"):
		push_error("GameState.from_dict: missing required 'rng' (every writer since format v1 includes it)")
		return null
	var restored := _rng_from_dict(data.get("rng"))
	if restored == null:
		return null
	state.rng = restored
	return state


static func _valid_household(household: HouseholdGroupState) -> bool:
	if household.id == "" or household.group_id == "" or household.region_id == "":
		return false
	for value in [household.population_share, household.nominal_income_index, household.living_cost_index,
		household.real_income_index, household.employment_security, household.service_access,
		household.hardship, household.confidence, household.last_real_income_index]:
		if not is_finite(float(value)):
			return false
	return true

static func _rng_from_dict(v: Variant) -> SimRng:
	if not (v is Dictionary):
		push_error("GameState.from_dict: malformed 'rng', expected a Dictionary, got %s" % [v])
		return null
	var coerced := {}
	for key in ["state", "inc"]:
		var raw: Variant = v.get(key)
		if typeof(raw) == TYPE_INT:
			coerced[key] = raw
		elif typeof(raw) == TYPE_STRING and raw.is_valid_int():
			coerced[key] = int(raw)
		elif typeof(raw) == TYPE_FLOAT and raw == floorf(raw) and absf(raw) <= 9007199254740992.0:
			coerced[key] = int(raw)
		else:
			push_error("GameState.from_dict: malformed rng field '%s' in %s" % [key, v])
			return null
	return SimRng.from_dict(coerced)


## " (name)" for a record that at least says what it is, else "".
static func _named(row: Variant, key: String) -> String:
	var name := String(row.get(key, "")) if row is Dictionary else ""
	return "" if name == "" else " (%s)" % name


static func _int_field(data: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = data.get(key, fallback)
	if typeof(v) == TYPE_INT:
		return v
	if typeof(v) == TYPE_FLOAT and v == floorf(v) and absf(v) <= 9007199254740992.0:
		return int(v)
	return fallback


static func _bool_field(data: Dictionary, key: String, fallback: bool) -> bool:
	var v: Variant = data.get(key, fallback)
	if typeof(v) == TYPE_BOOL:
		return v
	return fallback

func _cabinet_shortlists_to_dict() -> Dictionary:
	var out := {}
	for portfolio in cabinet_shortlists:
		var rows: Variant = cabinet_shortlists[portfolio]
		var serial: Array = []
		if rows is Array:
			for candidate in rows:
				if candidate is Minister:
					serial.append((candidate as Minister).to_dict())
		out[portfolio] = serial
	return out


func _situations_to_array() -> Array:
	var out: Array = []
	for situation in pending_situations:
		out.append(situation.to_dict())
	return out
