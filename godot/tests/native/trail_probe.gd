extends SceneTree
## Probe, not a unit test: the wage law tabled and passed in month 1, then real
## months. Prints, per seed, the share curve (first reading, review date, +6),
## the verdict, the extreme regions and what the share is made of.

const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LAW := "minimum_wage_act"


## One row per seed: [seed, share at review, verdict, lowest region, its share,
## highest region, its share, share at first reading, share at review + 6,
## ramp, implementation quality, population-weighted reach, review month].
static func run(seeds: Array, months: int) -> Array:
	var out: Array = []
	for seed in seeds:
		var s: GameState = Fixtures._state("government", int(seed))
		Fixtures._make_landslide(s, s.player.faction_id)
		s.player.political_capital = 120.0
		HouseholdsSim.ensure_households(s)
		LawActions.propose(s, LAW)
		LawActions.vote(s)
		var curve := {}
		var parts := [0.0, 0.0, 0.0]
		var row: Dictionary = {}
		for i in months:
			NativeGameScript.close_month(s)
			if s.trail.records.is_empty():
				break
			row = s.trail.records[0]
			curve[s.turn] = LawDelivery.share(s, LAW)
			if not row.reviews.is_empty() and parts == [0.0, 0.0, 0.0]:
				parts = _parts(s)
		if row.is_empty() or int(row.claim.start_turn) < 0:
			continue
		var start := int(row.claim.start_turn)
		var review := start + int(row.claim.horizon_months)
		var first := start + int(ceil(Trail.FIRST_READING * float(review - start)))
		var where := TrailText.where_rows(s, row)
		var at_review: float = float(row.reviews[0].share) if not row.reviews.is_empty() else float(curve.get(review, -1.0))
		out.append([int(seed), at_review, String(row.status),
			where[0].name if not where.is_empty() else "", float(where[0].share) if not where.is_empty() else 0.0,
			where[-1].name if not where.is_empty() else "", float(where[-1].share) if not where.is_empty() else 0.0,
			float(curve.get(first, -1.0)), float(curve.get(review + 6, -1.0)),
			parts[0], parts[1], parts[2], review - start])
	return out


## What the national share is made of: the modifier's ramp, the ministry's
## implementation quality, and the population-weighted state reach.
static func _parts(s: GameState) -> Array:
	var ramp := 0.0
	var quality := 0.0
	for m in s.modifiers:
		if m.source_id == LAW and m.target == LawDelivery.TARGETS[LAW]:
			ramp = m.current_value() / maxf(0.000001, m.magnitude)
			quality = EconomySim._implementation_quality_for(s, m.portfolio)
	var reach := 0.0
	for id in s.regions:
		reach += RegionsSim.population_weight(s, String(id)) * LawDelivery._region_reach(s, String(id))
	return [ramp, quality, reach]


func _initialize() -> void:
	var seeds: Array = []
	for i in 12:
		seeds.append(818181 + 1000 * i)
	var spread := {}
	for r in run(seeds, 15):
		print("seed %d  review %.2f  %s  lowest %s %.2f  highest %s %.2f  first %.2f  +6 %.2f  ramp %.2f quality %.2f reach %.2f  review at +%d" % r)
		spread[r[2]] = int(spread.get(r[2], 0)) + 1
	print("verdict spread: %s" % [spread])
	quit(0)
