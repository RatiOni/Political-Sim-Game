class_name LawDelivery
extends RefCounted
## What a law that delivers something to people is doing: who it covers, how
## much of that actually reaches them now, and when it starts or is complete.
## Three plain lines read from PolicyConsequences and the bill catalogue.

const TARGETS := {"minimum_wage_act": "minimum_wage_enforcement", "land_reform_act": "land_reform_rollout",
	"press_freedom_act": "press_scrutiny", "central_bank_independence_act": "central_bank_autonomy"}


## [{label, text}] x3 for an enacted law (enacted = true) or a bill; [] for a law with no delivery channel.
static func readout(state: GameState, law_id: String, enacted: bool) -> Array:
	if not TARGETS.has(law_id) or state == null:
		return []
	var gets := _gets(state, law_id) if enacted else "Nobody until it passes. Up to %s once it works." % _pct(ceiling(state, law_id))
	return [{"label": "Covers", "text": _covers(law_id)}, {"label": "Gets it", "text": gets},
		{"label": "When", "text": _when(state, law_id, enacted)}]


static func _covers(law_id: String) -> String:
	match law_id:
		"minimum_wage_act":
			var parts := PackedStringArray()
			for d: Dictionary in _groups():
				var share := PolicyConsequences.wage_coverage(d)
				if share > 0.0:
					parts.append("%s %.0f%%" % [String(d.get("name", "")).to_lower(), share * 100.0])
			return "Wage earners: %s." % ", ".join(parts)
		"land_reform_act":
			return "Rural families who farm estate land."
		"press_freedom_act":
			return "Reporting on ministers and state contracts."
	return "The central bank's lending to the state."


static func _gets(state: GameState, law_id: String) -> String:
	var strength := PolicyConsequences.delivery(state, TARGETS[law_id])
	match law_id:
		"minimum_wage_act":
			return "%.0f%% of them get the higher wage now." % (100.0 * _wage_share(state))
		"land_reform_act":
			return "%.0f%% of them hold their land titles now." % (100.0 * _land_share(state))
	return "Working at %.0f%% of full strength now." % (100.0 * strength / maxf(0.000001, float(_channel(law_id).get("magnitude", 1.0))))


## The catalogue's modifier for the law's channel: magnitude, onset_delay, ramp_duration.
static func _channel(law_id: String) -> Dictionary:
	var law := LawActions.catalog_law(law_id)
	if law != null:
		for m: Dictionary in law.effects.get("modifiers", []):
			if String(m.get("target", "")) == TARGETS[law_id]:
				return m
	return {}


static func _when(state: GameState, law_id: String, enacted: bool) -> String:
	var channel := _channel(law_id)
	var onset := int(channel.get("onset_delay", 0))
	var ramp := _ramp_months(law_id)
	if not enacted:
		var start := "Starts when it passes" if onset == 0 else "Starts %s after it passes" % _months(onset)
		return "%s, complete %s after." % [start, _months(onset + ramp)]
	var age := 0
	for m in state.modifiers:
		if m.source_id == law_id and m.target == TARGETS[law_id]:
			age = m.age
	if age < onset:
		return "Starts in %s." % _months(onset - age)
	if age < onset + ramp:
		return "Complete in %s if the ministry delivers." % _months(onset + ramp - age)
	return "In full force."


static func _months(n: int) -> String:
	return "1 month" if n == 1 else "%d months" % n


static func _groups() -> Array:
	return HouseholdsSim._definitions(HouseholdsSim._catalogs()).values()


static func _ramp_months(law_id: String) -> int:
	# Land titles pass over at the sim's rollout pace, not the modifier's one-month ramp.
	if law_id == "land_reform_act":
		return int(PolicyConsequences.LAND_ROLLOUT_MONTHS)
	return maxi(1, int(_channel(law_id).get("ramp_duration", 1)))


static func share(state: GameState, law_id: String) -> float:
	if state == null or not _in_force(state, law_id):
		return -1.0
	match law_id:
		"minimum_wage_act":
			return _wage_share(state)
		"land_reform_act":
			return _land_share(state)
	if is_one_off(law_id):
		return 1.0
	var total := 0.0
	var weight := 0.0
	var regions := by_region(state, law_id)
	for id in regions:
		if not controlled(state, String(id)):
			continue
		weight += RegionsSim.population_weight(state, String(id))
		total += RegionsSim.population_weight(state, String(id)) * float(regions[id])
	return clampf(total / weight, 0.0, 1.0) if weight > 0.0 else 0.0


## Design rule: "kept" is measured against what is achievable.
## The share this law could reach with a perfect minister, given the state's
## institutions, its reach in the regions it controls, and the law as
## authored (full ramp, full magnitude). Not gated on the law being in force,
## so a bill's claim can say "up to" before the vote.
static func ceiling(state: GameState, law_id: String) -> float:
	if state == null:
		return -1.0
	match law_id:
		"minimum_wage_act":
			return _wage_share(state, _ceiling_strength(state, law_id))
		"land_reform_act":
			return 1.0
	if is_one_off(law_id):
		return 1.0
	var strength := _ceiling_strength(state, law_id)
	var total := 0.0
	var weight := 0.0
	for id in state.regions:
		if not controlled(state, String(id)):
			continue
		var w := RegionsSim.population_weight(state, String(id))
		weight += w
		total += w * clampf(strength * _region_reach(state, String(id)), 0.0, 1.0)
	return clampf(total / weight, 0.0, 1.0) if weight > 0.0 else 0.0


## The share as a fraction of what is achievable (0..1): what the verdict reads.
## -1 while the law is not in force; 0 when nothing at all is achievable.
static func measured(state: GameState, law_id: String) -> float:
	return of_ceiling(share(state, law_id), ceiling(state, law_id))


static func of_ceiling(got: float, most: float) -> float:
	if got < 0.0:
		return got
	return clampf(got / most, 0.0, 1.0) if most > 0.0 else 0.0


## A perfect minister's strength for this law: institutional modifiers reach
## the portfolio's ceiling, the rest their full magnitude.
static func _ceiling_strength(state: GameState, law_id: String) -> float:
	var mods: Array = [_channel(law_id)] if TARGETS.has(law_id) else _declared_modifiers(law_id)
	if mods.is_empty():
		return 1.0
	var total := 0.0
	for m: Dictionary in mods:
		total += EconomySim._implementation_ceiling_for(state, m.get("portfolio") if m.get("portfolio") is String else "") if bool(m.get("institutional", false)) else 1.0
	return total / float(mods.size())


static func by_region(state: GameState, law_id: String) -> Dictionary:
	var out := {}
	if state == null or not _in_force(state, law_id):
		return out
	for id in state.regions:
		var rid := String(id)
		match law_id:
			"minimum_wage_act":
				out[rid] = _wage_region(state, rid)
			"land_reform_act":
				out[rid] = _land_region(state, rid)
			_:
				out[rid] = 1.0 if is_one_off(law_id) else clampf(_strength(state, law_id) * _region_reach(state, rid), 0.0, 1.0)
	return out


## How far through its authored schedule (onset delay, then ramp) a law should
## be after `months` in force, 0..1, read from the catalogue, not simulated; -1
## for a law with no schedule. Several modifiers average, as `_strength` does.
static func scheduled(law_id: String, months: int) -> float:
	if TARGETS.has(law_id):
		return _progress(months, int(_channel(law_id).get("onset_delay", 0)), _ramp_months(law_id))
	var mods := _declared_modifiers(law_id)
	if mods.is_empty():
		return -1.0
	var total := 0.0
	for m: Dictionary in mods:
		total += _progress(months, int(m.get("onset_delay", 0)), maxi(1, int(m.get("ramp_duration", 1))))
	return total / float(mods.size())


static func _progress(months: int, onset: int, ramp: int) -> float:
	return clampf(float(months - onset) / float(maxi(1, ramp)), 0.0, 1.0)


static func completion_months(law_id: String) -> int:
	if TARGETS.has(law_id):
		return int(_channel(law_id).get("onset_delay", 0)) + _ramp_months(law_id)
	var longest := 0
	for m: Dictionary in _declared_modifiers(law_id):
		longest = maxi(longest, int(m.get("onset_delay", 0)) + maxi(1, int(m.get("ramp_duration", 1))))
	return longest


static func beneficiary_groups(law_id: String) -> Array[String]:
	var out: Array[String] = []
	match law_id:
		"minimum_wage_act":
			for d: Dictionary in _groups():
				if PolicyConsequences.wage_coverage(d) > 0.0:
					out.append(String(d.get("id", "")))
		"land_reform_act":
			out.append("rural_households")
	return out


static func is_one_off(law_id: String) -> bool:
	return not TARGETS.has(law_id) and _declared_modifiers(law_id).is_empty()


static func _in_force(state: GameState, law_id: String) -> bool:
	return state.enacted_laws.any(func(l: Law) -> bool: return l.id == law_id)


static func _declared_modifiers(law_id: String) -> Array:
	var law := LawActions.catalog_law(law_id)
	return [] if law == null else law.effects.get("modifiers", [])


## Design rule: a law's claim and preview measure what
## this government can deliver, so regions the state does not control (Vetrenka
## while separatist) are left out of the share, not counted as undelivered.
static func controlled(state: GameState, region_id: String) -> bool:
	var region: RegionState = state.regions.get(region_id) as RegionState
	return region != null and region.control != "separatist"


static func _region_reach(state: GameState, region_id: String) -> float:
	var region: RegionState = state.regions.get(region_id) as RegionState
	if region == null or region.control == "separatist":
		return 0.0
	return clampf(region.state_reach, 0.0, 1.0)


## 0..1 of a law's declared strength that is working now. A modifier that has
## run its course counts as complete; ministry quality scales institutional ones.
static func _strength(state: GameState, law_id: String) -> float:
	if TARGETS.has(law_id):
		return clampf(PolicyConsequences.delivery(state, TARGETS[law_id]) / maxf(0.000001, absf(float(_channel(law_id).get("magnitude", 1.0)))), 0.0, 1.0)
	var total := 0.0
	var count := 0
	for m in state.modifiers:
		if m.source_id != law_id or is_zero_approx(m.magnitude):
			continue
		var value := m.current_value()
		if m.institutional:
			value *= EconomySim._implementation_quality_for(state, m.portfolio)
		total += clampf(value / m.magnitude, 0.0, 1.0)
		count += 1
	return 1.0 if count == 0 else total / float(count)


static func _wage_definitions() -> Dictionary:
	var out := {}
	for d: Dictionary in _groups():
		out[String(d.get("id", ""))] = d
	return out


static func _wage_share(state: GameState, at_strength := -1.0) -> float:
	var covered := 0.0
	var reached := 0.0
	var strength := at_strength if at_strength >= 0.0 else PolicyConsequences.delivery(state, TARGETS["minimum_wage_act"])
	var definitions := _wage_definitions()
	for h: HouseholdGroupState in state.households.values():
		if not controlled(state, h.region_id):
			continue
		var w := RegionsSim.population_weight(state, h.region_id) * h.population_share * PolicyConsequences.wage_coverage(definitions.get(h.group_id, {}))
		covered += w
		reached += w * strength * PolicyConsequences._reach(state, h)
	return clampf(reached / maxf(0.000001, covered), 0.0, 1.0)


static func _wage_region(state: GameState, region_id: String) -> float:
	var covered := 0.0
	var reached := 0.0
	var strength := PolicyConsequences.delivery(state, TARGETS["minimum_wage_act"])
	var definitions := _wage_definitions()
	for h: HouseholdGroupState in state.households.values():
		if h.region_id != region_id:
			continue
		var w := h.population_share * PolicyConsequences.wage_coverage(definitions.get(h.group_id, {}))
		covered += w
		reached += w * strength * PolicyConsequences._reach(state, h)
	return clampf(reached / maxf(0.000001, covered), 0.0, 1.0)


static func _land_share(state: GameState) -> float:
	var total := 0.0
	var titled := 0.0
	for h: HouseholdGroupState in state.households.values():
		if not controlled(state, h.region_id):
			continue
		if h.group_id == "rural_households":
			var w := RegionsSim.population_weight(state, h.region_id) * h.population_share
			total += w
			titled += w * h.land_transfer_share
	return clampf(titled / maxf(0.000001, total), 0.0, 1.0)


static func _land_region(state: GameState, region_id: String) -> float:
	for h: HouseholdGroupState in state.households.values():
		if h.region_id == region_id and h.group_id == "rural_households":
			return clampf(h.land_transfer_share, 0.0, 1.0)
	return 0.0


static func _pct(share: float) -> String:
	return "%.0f%%" % (100.0 * clampf(share, 0.0, 1.0))
