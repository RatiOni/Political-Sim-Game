extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const PC = preload("res://tests/native/test_policy_consequences.gd")


func _initialize() -> void:
	var t := T.new()
	_wage(t)
	_land(t)
	_generic(t)
	_one_off(t)
	quit(t.finish())


func _others(s: GameState) -> Array:
	var ids: Array = s.regions.keys().filter(func(k): return String(k) != "vetrenka")
	ids.sort()
	return ids


func _wage(t) -> void:
	var s: GameState = PC._state()
	PC._strength(s, 1.0)
	t.equal(LawDelivery.share(s, "minimum_wage_act"), -1.0, "a law that is not in force has no share")
	t.equal(LawDelivery.by_region(s, "minimum_wage_act").size(), 0, "and no regional split")
	PC._enact(s, "minimum_wage_act")
	var share := LawDelivery.share(s, "minimum_wage_act")
	var printed: String = LawDelivery.readout(s, "minimum_wage_act", true)[1]["text"]
	t.equal(printed, "%.0f%% of them get the higher wage now." % (share * 100.0), "the number is the one the law desk prints")
	var regions := LawDelivery.by_region(s, "minimum_wage_act")
	var ids := _others(s)
	var strength := PolicyConsequences.delivery(s, "minimum_wage_enforcement")
	t.near(float(regions[ids[0]]), strength * s.regions[ids[0]].state_reach, 0.000001, "a region gets the law's strength times its reach")
	s.regions[ids[0]].state_reach = 0.05
	var weaker := LawDelivery.by_region(s, "minimum_wage_act")
	t.truth(float(weaker[ids[0]]) < float(regions[ids[0]]) and absf(float(weaker[ids[1]]) - float(regions[ids[1]])) < 0.000001,
		"one region stalling lowers that region and no other")
	t.truth(LawDelivery.share(s, "minimum_wage_act") < share, "and lowers the national share")
	s.regions["vetrenka"].control = "separatist"
	t.equal(float(LawDelivery.by_region(s, "minimum_wage_act")["vetrenka"]), 0.0, "a region the state does not govern gets nothing")
	t.truth(LawDelivery.beneficiary_groups("minimum_wage_act").has("urban_workers"), "the wage law names the urban wage earners")
	t.equal(LawDelivery.completion_months("minimum_wage_act"), 7, "the wage law is complete 7 months after it passes (1 to start, 6 to ramp)")


func _land(t) -> void:
	var s: GameState = PC._state()
	PC._strength(s, 1.0)
	PC._enact(s, "land_reform_act")
	t.equal(LawDelivery.share(s, "land_reform_act"), 0.0, "no titles on the day it passes")
	for i in 30:
		PC._pulse(s)
	var share := LawDelivery.share(s, "land_reform_act")
	t.truth(share > 0.3, "titles pass over once the ministry delivers")
	var printed: String = LawDelivery.readout(s, "land_reform_act", true)[1]["text"]
	t.equal(printed, "%.0f%% of them hold their land titles now." % (share * 100.0), "the land number is the one the desk prints")
	t.equal(LawDelivery.completion_months("land_reform_act"), 26, "land titles take the sim's 24 month rollout plus the 2 month start")
	t.equal(LawDelivery.beneficiary_groups("land_reform_act"), ["rural_households"], "the land law names rural families")


func _generic(t) -> void:
	var strong: GameState = PC._state()
	var weak: GameState = PC._state()
	PC._strength(strong, 1.0)
	PC._strength(weak, 0.1)
	PC._enact(strong, "infrastructure_investment_act")
	PC._enact(weak, "infrastructure_investment_act")
	var a := LawDelivery.share(strong, "infrastructure_investment_act")
	var b := LawDelivery.share(weak, "infrastructure_investment_act")
	t.truth(a > 0.0 and a <= 1.0, "a law with modifiers has a share between nothing and all")
	t.truth(a > b, "a strong ministry delivers more of the same law than a weak one")
	t.truth(LawDelivery.completion_months("infrastructure_investment_act") > 0, "and it has a delivery time")
	t.equal(LawDelivery.beneficiary_groups("infrastructure_investment_act"), [], "it names no household group")
	var regions := LawDelivery.by_region(strong, "infrastructure_investment_act")
	t.equal(regions.size(), strong.regions.size(), "and a share for every region")


func _one_off(t) -> void:
	var instants := LawActions.catalog_laws().filter(func(l: Law) -> bool:
		return LawDelivery.is_one_off(l.id))
	t.truth(not instants.is_empty(), "the catalogue has at least one bill with no delivery over time")
	if instants.is_empty():
		return
	var id: String = instants[0].id
	var s: GameState = PC._state()
	t.equal(LawDelivery.share(s, id), -1.0, "a one-off bill that is not in force has no share")
	PC._enact(s, id)
	t.equal(LawDelivery.share(s, id), 1.0, "once in force a one-off has landed in full")
	t.equal(LawDelivery.completion_months(id), 0, "and takes no time")
	t.truth(not LawDelivery.is_one_off("minimum_wage_act"), "the wage law is not a one-off")
