class_name VerdictReactor
extends RefCounted
## Verdicts that bite (L9 / S22). At a general election, just before the
## tally, the term's settled verdicts on laws and programmes move local support
## for the governing side where they were felt. Reads the trail; writes only
## region.party_support, once, at election time. No saved state of its own.

## Support moved per verdict, before its sign, reach share and size.
const VERDICT_WEIGHT := 0.01
const SIGNS := {"kept": 1.0, "partly_kept": 0.4, "broken": -1.0}
## A statutory law or a programme counts whole; an executive order counts half.
const FULL_SIZE := 1.0
const EXECUTIVE_SIZE := 0.5
## The most one election moves one region, either way.
const REGION_CAP := 0.025
## Only these trail kinds are read: deals, budgets, demands and favours have their own reactors (review revision 2).
const KINDS := ["law", "programme"]
## Records the campaign desk lists before the election.
const SHOWN := 3


## The party the verdicts move: the player's in government, the ruling party in opposition.
static func party_id(state: GameState) -> String:
	return state.player.faction_id if state.player.in_government else state.ruling_faction_id


## The verdicts settled since the last election, as
## [{kind, source_id, title, verdict, by_region, size}]. Recorded trail items
## only: the trail holds the player's records, so in opposition nothing is read
## until the AI government's laws get trail records (L10).
static func records(state: GameState) -> Array:
	var out: Array = []
	if state.trail == null or not state.player.in_government:
		return out
	for r: Dictionary in state.trail.records:
		var kind := String(r.get("kind", ""))
		var verdict := String(r.get("verdict", ""))
		if not kind in KINDS or not SIGNS.has(verdict) or int(r.get("settled_turn", -1)) <= state.last_election_turn:
			continue
		var reach: Dictionary = {String(r.claim.get("region_id", "")): 1.0} if kind == "programme" \
			else r.get("reading", {}).get("by_region", {})
		out.append({"kind": kind, "source_id": String(r.source_id), "title": String(r.title), "verdict": verdict,
			"by_region": reach, "size": size_of(kind, String(r.source_id))})
	return out


static func size_of(kind: String, source_id: String) -> float:
	if kind != "law":
		return FULL_SIZE
	var law := LawActions.catalog_law(source_id)
	return EXECUTIVE_SIZE if law != null and law.tier == "executive_order" else FULL_SIZE


## Each region's share of a record's reach, summing to 1. A record that reached
## nowhere (a law that delivered nothing) is felt evenly across the country.
static func weights(state: GameState, by_region: Dictionary) -> Dictionary:
	var out := {}
	var total := 0.0
	for id in by_region:
		if state.regions.has(String(id)):
			out[String(id)] = maxf(0.0, float(by_region[id]))
			total += float(out[String(id)])
	if total <= 0.0:
		out.clear()
		for id in state.regions:
			out[String(id)] = 1.0 / float(state.regions.size())
		return out
	for id in out.keys():
		out[id] = float(out[id]) / total
	return out


## One record's signed amount per region, before the cap.
static func amounts(state: GameState, record: Dictionary) -> Dictionary:
	var out := {}
	var each := float(SIGNS[record.verdict]) * VERDICT_WEIGHT * float(record.size)
	var w := weights(state, record.by_region)
	for id in w:
		out[id] = each * float(w[id])
	return out


## {region_id: delta}, summed over the records and capped at REGION_CAP either way.
static func deltas(state: GameState, recs: Array) -> Dictionary:
	var out := {}
	for record: Dictionary in recs:
		var moved := amounts(state, record)
		for id in moved:
			out[id] = float(out.get(id, 0.0)) + float(moved[id])
	for id in out.keys():
		out[id] = clampf(float(out[id]), -REGION_CAP, REGION_CAP)
	return out


## Moves `party`'s share in each region by its delta; the other parties are
## rescaled so the shares keep their total. Reuses the regional shift helper.
static func apply(state: GameState, moves: Dictionary, party: String) -> void:
	var ids: Array = moves.keys()
	ids.sort()
	for id in ids:
		var region: RegionState = state.regions.get(id)
		if region == null or not region.party_support.has(party) or is_zero_approx(float(moves[id])):
			continue
		var total := 0.0
		for key in region.party_support:
			total += maxf(0.0, float(region.party_support[key]))
		var others := total - maxf(0.0, float(region.party_support[party]))
		if total <= 0.0 or others <= 0.0:
			continue
		var d := float(moves[id]) * total
		var shift := {party: d}
		for key in region.party_support:
			if String(key) != party:
				shift[key] = -d * maxf(0.0, float(region.party_support[key])) / others
		RegionsSim._shift_party_support(region, shift, 1.0)


## The records with the largest effect, each at the region it was felt most:
## [{title, kind, verdict, region_id, region, delta}]. Computed, never stored.
static func largest(state: GameState, recs: Array, n: int) -> Array:
	var rows: Array = []
	for record: Dictionary in recs:
		var moved := amounts(state, record)
		var best := ""
		for id in moved:
			if best == "" or absf(float(moved[id])) > absf(float(moved[best])) \
					or (absf(float(moved[id])) == absf(float(moved[best])) and String(id) < best):
				best = id
		if best != "":
			rows.append({"title": record.title, "kind": record.kind, "verdict": record.verdict,
				"region_id": best, "region": region_name(best), "delta": float(moved[best])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return absf(a.delta) > absf(b.delta) or (absf(a.delta) == absf(b.delta) and String(a.title) < String(b.title)))
	return rows.slice(0, n)


## The campaign desk's list before the election.
static func preview(state: GameState) -> Array:
	return largest(state, records(state), SHOWN)


## The election's step: move support, then return the record most felt ({} if none).
static func react(state: GameState) -> Dictionary:
	var recs := records(state)
	apply(state, deltas(state, recs), party_id(state))
	var top := largest(state, recs, 1)
	return {} if top.is_empty() else top[0]


## After the result: one press lead naming the record most felt and its region.
static func report(state: GameState, felt: Dictionary) -> void:
	if felt.is_empty():
		return
	var fields := {"law": String(felt.title), "region": String(felt.region)}
	var pool: Array = Press.leads().get("verdict_felt", [])
	Voice.record(state, "verdict_felt", fields, "" if pool.is_empty() else String(pool[0]).format(fields))


static func region_name(region_id: String) -> String:
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	return String(profiles.get(region_id, {}).get("name", region_id.capitalize()))
