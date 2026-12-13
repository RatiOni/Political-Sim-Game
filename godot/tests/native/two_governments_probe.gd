extends SceneTree
## Trail slice 2 acceptance (S2-8), a probe, not a suite test: two governments
## from the same start, one staking its term on Zavost industrial jobs, one on
## land and rural credit, played to the month before the election over 12
## seeds. Fails unless their end states differ in allies, unfinished records
## and regions that would re-elect them, each in at least DIFFERENT_IN seeds.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const SEEDS := [11, 23, 37, 41, 53, 67, 71, 89, 97, 101, 113, 127]
const DIFFERENT_IN := 9
## A party this loyal or more counts as an ally.
const ALLY_LOYALTY := 0.3


func _initialize() -> void:
	var t := T.new()
	var differs := {"allies": 0, "unfinished": 0, "regions": 0}
	print("seed | industry: allies / unfinished / regions | land: allies / unfinished / regions")
	for seed in SEEDS:
		var a := _play(int(seed), "industry")
		var b := _play(int(seed), "land")
		for key in differs:
			if a[key] != b[key]:
				differs[key] += 1
		print("%d | %s / %s / %s | %s / %s / %s" % [seed, a.allies, a.unfinished, a.regions, b.allies, b.unfinished, b.regions])
	for key in differs:
		print("%s differ in %d of %d seeds" % [key, differs[key], SEEDS.size()])
		t.truth(int(differs[key]) >= DIFFERENT_IN, "the two governments end with different %s (%d of %d seeds)" % [key, differs[key], SEEDS.size()])
	_extras()
	quit(t.finish())


static func _play(seed: int, plan: String) -> Dictionary:
	var s: GameState = Fixtures._state("government", seed)
	s.player.political_capital = 150.0
	HouseholdsSim.ensure_households(s)
	BudgetSim.ensure_budget_state(s)
	MinistriesSim.ensure_ministries(s)
	var content := ContentRepository.load_all()
	var acted_in := "zavost" if plan == "industry" else ("kostrel" if plan == "land_kostrel" else TrailDemands._stronghold(s, "agrarian_union"))
	if plan == "industry":
		RegionalProgramActions.start(s, "zavost", "industrial_recovery", content)
		_pass(s, "minimum_wage_act")
	else:
		RegionalProgramActions.start(s, acted_in, "land_survey", content)
		_pass(s, "agricultural_credit_act")
	var month := 0
	while Elections.months_until(s) > 1 and month < 60:
		# S15: next_month walks the days (situations, beats, draws); close_month alone gave every seed the same run.
		NativeGameScript.next_month(s)
		month += 1
		if month == 3 and plan.begins_with("land"):
			_pass(s, "land_reform_act")
	return {"allies": _allies(s), "unfinished": _unfinished(s), "regions": _regions(s), "margins": _margins(s), "acted_in": acted_in}


static func _pass(s: GameState, bill: String) -> void:
	if bool(LawActions.propose(s, bill).get("ok", false)):
		LawActions.vote(s)


static func _allies(s: GameState) -> Array:
	var out: Array = []
	for f in s.country.factions:
		if f.id != s.player.faction_id and f.loyalty >= ALLY_LOYALTY:
			out.append(f.id)
	out.sort()
	return out


static func _unfinished(s: GameState) -> Array:
	var out: Array = []
	for r in s.trail.records:
		if int(r.settled_turn) < 0 or String(r.status) in ["partly_kept", "broken"]:
			out.append(String(r.title))
	out.sort()
	return out


static func _regions(s: GameState) -> Array:
	var out: Array = []
	for id in s.regions:
		var local := Elections.local_support(s, s.regions[id])
		var mine := float(local.get(s.player.faction_id, 0.0))
		if local.values().all(func(v) -> bool: return float(v) <= mine):
			out.append(String(id))
	out.sort()
	return out


## Player's local share minus the strongest other party's, per region.
static func _margins(s: GameState) -> Dictionary:
	var out := {}
	for id in s.regions:
		var local := Elections.local_support(s, s.regions[id])
		var mine := float(local.get(s.player.faction_id, 0.0))
		var best := 0.0
		for k in local:
			if k != s.player.faction_id:
				best = maxf(best, float(local[k]))
		out[String(id)] = mine - best
	return out


## Printed, not asserted: does acting in a region earn a better margin
## there than the other government gets; and a land variant acting in Kostrel.
static func _extras() -> void:
	var industry_wins := 0
	var land_wins := 0
	var kostrel_wins := 0
	var kostrel_regions := 0
	for seed in SEEDS:
		var a := _play(int(seed), "industry")
		var b := _play(int(seed), "land")
		var k := _play(int(seed), "land_kostrel")
		var za := float(a.margins[a.acted_in])
		var zb := float(b.margins[a.acted_in])
		var la := float(a.margins[b.acted_in])
		var lb := float(b.margins[b.acted_in])
		var ka := float(a.margins["kostrel"])
		var kk := float(k.margins["kostrel"])
		industry_wins += 1 if za > zb else 0
		land_wins += 1 if lb > la else 0
		kostrel_wins += 1 if kk > ka else 0
		kostrel_regions += 1 if k.regions != a.regions else 0
		print("EXTRA %d | %s: industry %+.3f land %+.3f | %s: land %+.3f industry %+.3f | kostrel: land-in-kostrel %+.3f industry %+.3f" % [seed, a.acted_in, za, zb, b.acted_in, lb, la, kk, ka])
	print("EXTRA industry's margin in %s beats land's there in %d of %d seeds" % ["zavost", industry_wins, SEEDS.size()])
	print("EXTRA land's margin where it surveyed beats industry's there in %d of %d seeds" % [land_wins, SEEDS.size()])
	print("EXTRA land surveying Kostrel: its Kostrel margin beats industry's in %d of %d; regions led differ from industry's in %d of %d" % [kostrel_wins, SEEDS.size(), kostrel_regions, SEEDS.size()])
