extends SceneTree

## L9 review revision 1: does it bite? For each of the 36 calibration seeds, in
## both roles, the count at the opening position with five kept laws, then five
## broken ones, against the same count with the reactor's input empty (reactor
## off). Two shapes: each law felt evenly ("spread") and each law felt wholly in
## one region ("concentrated"). Prints figures; asserts nothing.
## The term itself is not simulated: the opening position stands in for the
## position at the election (calibration journeys measure the real term).
## The opposition rows feed records in directly: in play nothing is read in
## opposition until AI-government laws get trail records (L10).

const Polls = preload("res://tests/native/test_polls.gd")
const LAWS := 5


func _initialize() -> void:
	for role in ["government", "opposition"]:
		for shape in ["spread", "concentrated"]:
			var rows := {"kept": [], "broken": [], "share_kept": [], "share_broken": []}
			for seed in Polls.CALIBRATION_SEEDS:
				_measure(role, shape, int(seed), rows)
			_print(role, shape, rows)
	quit(0)


static func _records(state: GameState, shape: String, verdict: String) -> Array:
	var ids: Array = state.regions.keys()
	ids.sort()
	var out: Array = []
	for i in range(LAWS):
		var reach := {} if shape == "spread" else {String(ids[i % ids.size()]): 1.0}
		out.append({"kind": "law", "source_id": "probe_%d" % i, "title": "Probe %d" % i, "verdict": verdict,
			"by_region": reach, "size": VerdictReactor.FULL_SIZE})
	return out


static func _count(state: GameState, total: int, party: String) -> Array:
	var count := Elections.tally(state)
	var seats := Elections.allocate_seats(count["votes"], total)
	return [int(seats.get(party, 0)), float(count["vote_share"].get(party, 0.0))]


static func _measure(role: String, shape: String, seed: int, rows: Dictionary) -> void:
	var state: GameState = Polls._state(role, seed)
	var party := VerdictReactor.party_id(state)
	var total := 0
	for f in state.country.factions:
		total += f.seats
	var saved := {}
	for id in state.regions:
		saved[id] = (state.regions[id] as RegionState).party_support.duplicate(true)
	var off := _count(state, total, party)
	for verdict in ["kept", "broken"]:
		VerdictReactor.apply(state, VerdictReactor.deltas(state, _records(state, shape, verdict)), party)
		var on := _count(state, total, party)
		rows[verdict].append(int(on[0]) - int(off[0]))
		rows["share_" + verdict].append(float(on[1]) - float(off[1]))
		for id in saved:
			var region: RegionState = state.regions[id]
			region.party_support = (saved[id] as Dictionary).duplicate(true)


static func _stats(values: Array) -> String:
	var total := 0.0
	var lo := INF
	var hi := -INF
	for v in values:
		total += float(v)
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	return "mean %+.2f min %+.2f max %+.2f" % [total / maxf(1.0, values.size()), lo, hi]


static func _print(role: String, shape: String, rows: Dictionary) -> void:
	var swing: Array = []
	for i in range(rows["kept"].size()):
		swing.append(int(rows["kept"][i]) - int(rows["broken"][i]))
	print("L9 PROBE %-10s %-12s seats kept %s | broken %s | kept-broken %s" % [role, shape,
		_stats(rows["kept"]), _stats(rows["broken"]), _stats(swing)])
	print("L9 PROBE %-10s %-12s vote share kept %s | broken %s (points x100)" % [role, shape,
		_stats(rows["share_kept"].map(func(v): return float(v) * 100.0)),
		_stats(rows["share_broken"].map(func(v): return float(v) * 100.0))])
