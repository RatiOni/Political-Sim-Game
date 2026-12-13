class_name SaveMigrations
extends RefCounted

## Version 1 -> 2: the eight annual envelopes become the twelve live lines.
## Never edit a shipped step: players' saves have already been read through it.

## Each old envelope's money, as fractions of the new lines it feeds
## (from the starting split: .130/.108/.052 of .29, .025/.045 of .07, and
## Regional Development's .028 + .022).
const OLD_SPLIT := {
	"state_administration": {"state_administration": 1.0},
	"foreign_affairs": {"foreign_affairs": 1.0},
	"justice_and_policing": {"courts": 25.0 / 70.0, "police": 45.0 / 70.0},
	"national_defense": {"defence": 1.0},
	"infrastructure": {"infrastructure": 92.0 / 120.0, "regional_development": 28.0 / 120.0},
	"industry_and_jobs": {"industry_and_jobs": 68.0 / 90.0, "regional_development": 22.0 / 90.0},
	"education": {"education": 1.0},
	"health_and_welfare": {"healthcare": 130.0 / 290.0, "pensions": 108.0 / 290.0, "social_support": 52.0 / 290.0},
}
const MIN_LEVEL := 0.15
const MAX_LEVEL := 3.0


static func v1_to_v2(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	# A malformed save is refused by GameState.from_dict; the step must not crash first.
	var country: Variant = out.get("country")
	var econ_data: Variant = country.get("economy") if country is Dictionary else null
	var econ: Dictionary = econ_data if econ_data is Dictionary else {}
	var budget_data: Variant = econ.get("budget")
	var revenue := float(budget_data.get("revenue", 0.0)) if budget_data is Dictionary else 0.0
	var interest := float(econ.get("debt_service", 0.0))
	if out.get("active_budget") is Dictionary:
		out["active_budget"] = _active(out["active_budget"], revenue, interest)
		# The level is clamped; whatever it cannot carry stays as law spending,
		# so the pool still reproduces the saved total.
		var active: Dictionary = out["active_budget"]
		econ["law_expenditure"] = _sum(active["allocations"]) + interest - float(active["spending_level"]) * revenue
	if out.get("pending_budget") is Dictionary:
		out["pending_budget"] = _plan(out["pending_budget"], revenue, interest)
	var history: Array = []
	var old_history: Variant = out.get("budget_history", [])
	for entry in (old_history if old_history is Array else []):
		history.append(_plan(entry, revenue, interest) if entry is Dictionary else entry)
	if old_history is Array:
		out["budget_history"] = history
	return out


static func _split(old: Dictionary) -> Dictionary:
	var out := {}
	for old_id in old:
		for new_id in OLD_SPLIT.get(old_id, {}):
			out[new_id] = float(out.get(new_id, 0.0)) + float(old[old_id]) * float(OLD_SPLIT[old_id][new_id])
	return out


static func _sum(d: Dictionary) -> float:
	var total := 0.0
	for v in d.values():
		total += float(v)
	return total


static func _level(total: float, revenue: float, interest: float) -> float:
	if revenue <= 0.0:
		return 1.0
	return clampf((total + interest) / revenue, MIN_LEVEL, MAX_LEVEL)


static func _plan(old: Dictionary, revenue: float, interest: float) -> Dictionary:
	var out := old.duplicate(true)
	var old_lines: Variant = old.get("allocations", {})
	var allocations := _split(old_lines if old_lines is Dictionary else {})
	var plan_revenue := float(old.get("forecast_revenue", revenue))
	out["allocations"] = allocations
	out["spending_level"] = _level(_sum(allocations), plan_revenue if plan_revenue > 0.0 else revenue, interest)
	out.erase("emergency_months")
	out.erase("economy_basis")
	return out


static func _active(old: Dictionary, revenue: float, interest: float) -> Dictionary:
	var out := _plan(old, revenue, interest)
	var allocations: Dictionary = out["allocations"]
	var total := _sum(allocations)
	var shares := {}
	for id in allocations:
		shares[id] = float(allocations[id]) / total if total > 0.0 else 0.0
	out["shares"] = shares
	out["targets"] = shares.duplicate()
	out["locks"] = {}
	out["spending_level"] = _level(total, revenue, interest)
	out["level_actual"] = out["spending_level"]
	if String(out.get("source", "")) == "continuing":
		out["source"] = "inherited"
	return out


## Version 2 -> 3: the budget vote is gone and the level is set live. A tabled
## or passed level becomes the live target (the money eases toward it); a
## rejected or lapsed one just clears. Vote fields are dropped.
const VOTE_FIELDS := ["votes_for", "votes_against", "lobbying_bonus", "supplement"]


static func v2_to_v3(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	var pending: Variant = out.get("pending_budget")
	out.erase("pending_budget")
	var active: Variant = out.get("active_budget")
	if active is Dictionary:
		if pending is Dictionary and String(pending.get("status", "")) in ["proposed", "approved"]:
			active["spending_level"] = clampf(float(pending.get("spending_level", active.get("spending_level", 1.0))), MIN_LEVEL, MAX_LEVEL)
			active["source"] = "player"
		_drop_vote_fields(active)
	var history: Variant = out.get("budget_history")
	if history is Array:
		for entry in history:
			if entry is Dictionary:
				_drop_vote_fields(entry)
	var meta: Variant = out.get("campaign_meta")
	if meta is Dictionary:
		meta.erase("budget_failed_year")
		meta.erase("supplement_year")
	return out


static func _drop_vote_fields(budget: Dictionary) -> void:
	for key in VOTE_FIELDS:
		budget.erase(key)


static func v3_to_v4(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	var meta: Variant = out.get("campaign_meta")
	if not meta is Dictionary:
		meta = {}
		out["campaign_meta"] = meta
	meta["_policy_delivery_upgrade"] = true
	return out


## Version 4 -> 5: the assembly grows from 100 seats to 343.
## Party seats, recorded election results and recorded vote totals are rescaled
## by largest remainder, so every share and every passed majority survives.
const CHAMBER := 343


static func v4_to_v5(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	var country: Variant = out.get("country")
	var factions: Variant = country.get("factions") if country is Dictionary else null
	if not factions is Array:
		return out
	var seats := {}
	for f in factions:
		if f is Dictionary:
			seats[String(f.get("id", ""))] = int(f.get("seats", 0))
	var old_total := _total(seats)
	if old_total <= 0 or old_total == CHAMBER:
		return out
	var scaled := apportion(seats, CHAMBER)
	for f in factions:
		if f is Dictionary:
			f["seats"] = scaled[String(f.get("id", ""))]
	var laws: Array = [out.get("pending_law")]
	for key in ["enacted_laws", "law_history"]:
		var list: Variant = out.get(key)
		if list is Array:
			laws.append_array(list)
	for law in laws:
		if law is Dictionary and int(law.get("votes_for", 0)) + int(law.get("votes_against", 0)) == old_total:
			var votes := apportion({"for": int(law["votes_for"]), "against": int(law["votes_against"])}, CHAMBER)
			law["votes_for"] = votes["for"]
			law["votes_against"] = votes["against"]
	var history: Variant = out.get("election_history")
	for r in (history if history is Array else []):
		if not r is Dictionary or not r.get("final_seats") is Dictionary:
			continue
		var before := {}
		for id in r["final_seats"]:
			before[id] = int(r["final_seats"][id]) - int(r.get("seat_changes", {}).get(id, 0))
		var after: Dictionary = apportion(r["final_seats"], CHAMBER) if _total(r["final_seats"]) == old_total else r["final_seats"]
		var prior: Dictionary = apportion(before, CHAMBER) if _total(before) == old_total else before
		r["final_seats"] = after
		var changes := {}
		for id in after:
			changes[id] = int(after[id]) - int(prior.get(id, 0))
		r["seat_changes"] = changes
	return out


static func _total(d: Dictionary) -> int:
	var total := 0
	for v in d.values():
		total += maxi(0, int(v))
	return total


## Largest-remainder apportionment of `n` seats in proportion to `counts`;
## ties go to the larger original count, then to the earlier key.
static func apportion(counts: Dictionary, n: int) -> Dictionary:
	var total := _total(counts)
	var out := {}
	var rest: Array = []
	var assigned := 0
	var i := 0
	for id in counts:
		var quota := float(maxi(0, int(counts[id]))) * n / total if total > 0 else 0.0
		out[id] = floori(quota)
		assigned += out[id]
		rest.append([quota - out[id], int(counts[id]), -i, id])
		i += 1
	rest.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and (a[1] > b[1] or (a[1] == b[1] and a[2] > b[2]))))
	for k in range(n - assigned if total > 0 else 0):
		out[rest[k % rest.size()][3]] += 1
	return out


## Version 5 -> 6: Ardenia's population becomes 6.4 million. The country takes the new figure and every stored region is
## scaled by the same ratio, so a region divided by the ratio (the map's basis,
## growth_layers.gd) is what it was: an old save draws the same map. Only an
## Ardenia save still at the old figure is touched.
const OLD_ARDENIA_POPULATION := 8500000
const NEW_ARDENIA_POPULATION := 6400000


static func v5_to_v6(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	var country: Variant = out.get("country")
	if not country is Dictionary or String(country.get("id", "")) != "ardenia" \
			or int(country.get("population", 0)) != OLD_ARDENIA_POPULATION:
		return out
	country["population"] = NEW_ARDENIA_POPULATION
	var ratio := float(NEW_ARDENIA_POPULATION) / float(OLD_ARDENIA_POPULATION)
	var regions: Variant = out.get("regions")
	for region in (regions.values() if regions is Dictionary else []):
		if region is Dictionary and region.has("population"):
			region["population"] = float(region["population"]) * ratio
	return out


## Version 6 -> 7: the upgrades that used to run lazily, keyed on a save's shape,
## now run once, here (review S10). After this step a file has today's shape.
## - Parliament: a vote kept under campaign_meta.scheduled_vote (from before the
##   agenda) becomes dated beats, exactly as NativeGame used to do on every day.
## - Situations: a deadline counted in months (deadline_turn) becomes the last
##   day of that month (deadline_day_index), as GameState.from_dict used to do.
## The keys are written out here, not read from Agenda or LawActions, so a later
## rename there cannot change what this shipped step does.
static func v6_to_v7(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	_schedule_to_beats(out)
	_month_deadlines_to_days(out)
	return out


static func _schedule_to_beats(out: Dictionary) -> void:
	var meta: Variant = out.get("campaign_meta")
	if not meta is Dictionary or not meta.get("scheduled_vote") is Dictionary:
		return
	var old: Dictionary = meta["scheduled_vote"]
	meta.erase("scheduled_vote")
	var verdicts: Variant = old.get("partner_verdicts", [])
	if verdicts is Array and not verdicts.is_empty():
		meta["partner_verdicts"] = verdicts
	else:
		_add_beat(meta, int(old.get("verdict_day_index", 0)), "bill_verdicts", String(old.get("bill_id", "")))
	_add_beat(meta, int(old.get("vote_day_index", 0)), "bill_vote", String(old.get("bill_id", "")))


static func _add_beat(meta: Dictionary, day_index: int, kind: String, bill_id: String) -> void:
	var seq := int(meta.get("agenda_seq", 0)) + 1
	meta["agenda_seq"] = seq
	var beats: Variant = meta.get("agenda", [])
	var list: Array = beats if beats is Array else []
	list.append({"id": "%s:%d" % [kind, seq], "day_index": day_index, "kind": kind, "seq": seq,
		"data": {"bill_id": bill_id}})
	meta["agenda"] = list


static func _month_deadlines_to_days(out: Dictionary) -> void:
	var rows: Variant = out.get("pending_situations")
	if not rows is Array:
		return
	var year := int(out.get("year", 0))
	var month := int(out.get("month", 0))
	var turn := int(out.get("turn", 0))
	for row in rows:
		if not row is Dictionary or int(row.get("deadline_day_index", -1)) >= 0:
			continue
		if month < 1 or month > 12:
			continue
		# A deadline in month N is the last day of that month.
		var index := int(out.get("day_index", 0)) + _month_days(year, month) - int(out.get("day", 1))
		var y := year
		var m := month
		for _i in range(maxi(0, int(row.get("deadline_turn", -1)) - turn)):
			m += 1
			if m > 12:
				m = 1
				y += 1
			index += _month_days(y, m)
		row["deadline_day_index"] = index
		row.erase("deadline_turn")


static func _month_days(year: int, month: int) -> int:
	if month == 2 and ((year % 4 == 0 and year % 100 != 0) or year % 400 == 0):
		return 29
	return [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]


## The upgrades that need the live simulation and not only the dictionary. Runs
## once at load, after the stepwise chain (SaveStore._load_file); nothing outside
## this file upgrades an old save.
## - Laws enacted before delivery over time gain it (flag set by v3_to_v4).
## - A file from before format 7 may lack the budget or the foreign state a
##   later build added. It gains them here, so it leaves the loader complete and
##   the game's own ensure calls at load change nothing.
static func finish(state: GameState, from_version: int) -> void:
	if bool(state.campaign_meta.get("_policy_delivery_upgrade", false)):
		PolicyConsequences.upgrade_legacy(state)
		state.campaign_meta.erase("_policy_delivery_upgrade")
	if from_version < 7:
		BudgetSim.ensure_budget_state(state)
		ForeignSim.ensure(state)
	if from_version < 8:
		CauseLedger.sync(state)
	if from_version < 10:
		split_twelve_regions(state)


## Version 7 -> 8: the cause ledger (lesson L1). An older file has none; it gains
## an empty one here, and SaveMigrations.finish opens every figure at the value
## it holds, so the reasons start from the moment the save is read.
static func v7_to_v8(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	if not out.get("cause_ledger") is Dictionary:
		out["cause_ledger"] = {}
	return out


## Version 8 -> 9: the assembly shrinks from 343 seats to 177,
## so a majority is 89. The same rescale as 4 -> 5 (whose shipped
## body stays as it is), but only a chamber still at exactly 343 is touched.
## Loyalty and support are not seats, so the cause ledger needs nothing.
const CHAMBER_177 := 177


static func v8_to_v9(state: Dictionary) -> Dictionary:
	return rescale_chamber(state, CHAMBER_177, CHAMBER)


## Rescales party seats, recorded vote totals and election results to an
## `n`-seat chamber by largest remainder, as v4_to_v5 does for 343, so every
## share and every passed majority survives. Only a chamber of exactly
## `from` seats is touched.
static func rescale_chamber(state: Dictionary, n: int, from: int) -> Dictionary:
	var out := state.duplicate(true)
	var country: Variant = out.get("country")
	var factions: Variant = country.get("factions") if country is Dictionary else null
	if not factions is Array:
		return out
	var seats := {}
	for f in factions:
		if f is Dictionary:
			seats[String(f.get("id", ""))] = int(f.get("seats", 0))
	var old_total := _total(seats)
	if old_total != from or old_total == n:
		return out
	var scaled := apportion(seats, n)
	for f in factions:
		if f is Dictionary:
			f["seats"] = scaled[String(f.get("id", ""))]
	var laws: Array = [out.get("pending_law")]
	for key in ["enacted_laws", "law_history"]:
		var list: Variant = out.get(key)
		if list is Array:
			laws.append_array(list)
	for law in laws:
		if law is Dictionary and int(law.get("votes_for", 0)) + int(law.get("votes_against", 0)) == old_total:
			var votes := apportion({"for": int(law["votes_for"]), "against": int(law["votes_against"])}, n)
			law["votes_for"] = votes["for"]
			law["votes_against"] = votes["against"]
	var history: Variant = out.get("election_history")
	for r in (history if history is Array else []):
		if not r is Dictionary or not r.get("final_seats") is Dictionary:
			continue
		var before := {}
		for id in r["final_seats"]:
			before[id] = int(r["final_seats"][id]) - int(r.get("seat_changes", {}).get(id, 0))
		var after: Dictionary = apportion(r["final_seats"], n) if _total(r["final_seats"]) == old_total else r["final_seats"]
		var prior: Dictionary = apportion(before, n) if _total(before) == old_total else before
		r["final_seats"] = after
		var changes := {}
		for id in after:
			changes[id] = int(after[id]) - int(prior.get(id, 0))
		r["seat_changes"] = changes
	return out


## Version 9 -> 10: ten regions become twelve. The dictionary needs nothing;
## the carve below runs in `finish` for every file older than 10, once the
## regions and households are objects (as the cause ledger does for 8).
static func v9_to_v10(state: Dictionary) -> Dictionary:
	return state.duplicate(true)


## Ten regions -> twelve. Lower Kesla and the
## Southern Mining Basin are carved out of the regions their people lived in,
## so a ten-region campaign keeps its national population: without this the
## first tick would seed both at catalogue weight on top of everyone already
## counted (RegionsSim.ensure_region_states). Each new region takes these
## fractions of each donor's saved population (catalogue shift / old weight:
## Kelvet .11 -> .09, Sela .10 -> .07, Kostrel .06 -> .05). Frozen here, never
## read from the catalogue. `finish` runs it for every file older than format
## 10 (so format 7, 8 and 9 saves alike); it also does nothing once both
## regions exist, so a second pass can never carve twice.
const TWELVE_SPLIT := {
	"lower_kesla": {"kelvet": 2.0 / 11.0, "sela": 2.0 / 10.0},
	"mining_basin": {"sela": 1.0 / 10.0, "kostrel": 1.0 / 6.0},
}
const HOUSEHOLD_FIELDS := ["nominal_income_index", "living_cost_index", "real_income_index",
	"employment_security", "service_access", "hardship", "confidence", "last_real_income_index",
	"policy_income_bonus", "land_transfer_share", "land_credit_remaining"]


## Returns {new region id: {donor id: people taken (thousands)}}; {} when nothing was carved.
static func split_twelve_regions(state: GameState) -> Dictionary:
	if state.country == null or state.country.id != "ardenia":
		return {}
	var takes := {}
	for new_id: String in TWELVE_SPLIT:
		if state.regions.has(new_id):
			continue
		var from := {}
		for donor: String in TWELVE_SPLIT[new_id]:
			var region: RegionState = state.regions.get(donor)
			if region == null or region.population <= 0.0:
				# Not a populated ten-region save (a fresh or hand-made state): lazy seeding is right.
				return {}
			from[donor] = region.population * float(TWELVE_SPLIT[new_id][donor])
		takes[new_id] = from
	if takes.is_empty():
		return {}
	var catalogs: Dictionary = ContentRepository.load_all().get("catalogs", {})
	var profiles: Dictionary = catalogs.get("regions_and_programs", {}).get("region_profiles", {})
	var shares: Dictionary = catalogs.get("household_groups", {}).get("regional_shares", {})
	# Every take is read from the populations as saved, then all are subtracted.
	for new_id: String in takes:
		state.regions[new_id] = _carved_region(state, new_id, takes[new_id], profiles.get(new_id, {}))
		_carve_households(state, new_id, takes[new_id], shares.get(new_id, {}))
	for new_id: String in takes:
		for donor: String in takes[new_id]:
			(state.regions[donor] as RegionState).population -= float(takes[new_id][donor])
	return takes


## A new region as the people it was carved from: every live figure is the
## donors' own, weighted by how many people each gave; only what the region
## is (its control, its issue) comes from the catalogue.
static func _carved_region(state: GameState, id: String, from: Dictionary, profile: Dictionary) -> RegionState:
	var region := RegionState.new()
	region.id = id
	region.control = String(profile.get("control", "state"))
	region.issue_id = String(profile.get("issue_id", ""))
	var total := 0.0
	for donor: String in from:
		total += float(from[donor])
	region.population = total
	var support := {}
	var anchor := {}
	for donor: String in from:
		var d: RegionState = state.regions[donor]
		var w := float(from[donor]) / total
		region.unemployment += d.unemployment * w
		region.state_reach += d.state_reach * w
		region.pressure += d.pressure * w
		region.development += d.development * w
		for f in d.party_support:
			support[f] = float(support.get(f, 0.0)) + float(d.party_support[f]) * w
		for f in d.support_anchor:
			anchor[f] = float(anchor.get(f, 0.0)) + float(d.support_anchor[f]) * w
	region.party_support = RegionsSim._normalise_support(support)
	region.support_anchor = anchor
	return region


## Six groups at the catalogue's shares; each group's state is the same
## group's in the donors, weighted by the people of that group carved from each.
static func _carve_households(state: GameState, id: String, from: Dictionary, shares: Dictionary) -> void:
	for gid: String in shares:
		var key := "%s:%s" % [id, gid]
		var sums := {}
		var weight := 0.0
		for donor: String in from:
			var d: HouseholdGroupState = state.households.get("%s:%s" % [donor, gid])
			if d == null:
				continue
			var w := float(from[donor]) * d.population_share
			weight += w
			for field: String in HOUSEHOLD_FIELDS:
				sums[field] = float(sums.get(field, 0.0)) + float(d.get(field)) * w
		if weight <= 0.0:
			continue  # no donor group to copy: HouseholdsSim seeds it from the region instead
		var h := HouseholdGroupState.new()
		h.id = key
		h.region_id = id
		h.group_id = gid
		h.population_share = float(shares[gid])
		for field: String in HOUSEHOLD_FIELDS:
			h.set(field, float(sums[field]) / weight)
		state.households[key] = h
