extends SceneTree

## Lesson L5: "Plan and course". Read only; each bearing starts even, one law or
## one programme stays in the middle band (lean <= 25), a pattern leaves it, and
## the movers' shares sum to 100. Both branches throughout.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MIDDLE := 25


static func _state(role := "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	return state


static func _bearing(state: GameState, id: String) -> Dictionary:
	for b in PlanCourse.course(state):
		if String(b["id"]) == id:
			return b
	return {}


static func _enact(state: GameState, bill_id: String) -> void:
	var law := LawActions.catalog_law(bill_id)
	law.status = "enacted"
	law.enacted_turn = state.turn
	state.enacted_laws.append(law)


static func _sums(b: Dictionary) -> bool:
	var movers: Array = b["movers"]
	if movers.is_empty():
		return true
	var total := 0
	for m in movers:
		total += int(m["share"])
	return total == 100


func _test_a_new_campaign_reads_even(t) -> void:
	var state := _state()
	var course := PlanCourse.course(state)
	t.equal(course.map(func(b: Dictionary) -> String: return String(b["id"])), ["market_state", "centre_regions", "concert_krasova"],
		"three bearings, by their catalogue ids")
	t.truth(course.all(func(b: Dictionary) -> bool: return int(b["lean"]) == 0 and String(b["pole"]) == "" and String(b["reading"]).begins_with("Even")),
		"before anything has moved, none names a pole: %s" % [course.map(func(b): return b["reading"])])
	t.truth(PlanCourse.plan(state).is_empty(), "and the plan has no objective until one is adopted")


func _test_market_or_state(t) -> void:
	var state := _state()
	_enact(state, "telecom_privatization_act")
	var one := _bearing(state, "market_state")
	t.truth(int(one["lean"]) > 0 and String(one["pole"]) == "market", "a market law leans toward the market (%s)" % one["reading"])
	t.truth(int(one["lean"]) <= MIDDLE, "but one law alone stays in the middle band (%d)" % int(one["lean"]))
	t.truth((one["movers"] as Array).size() == 1 and String(one["movers"][0]["label"]) == LawActions.catalog_law("telecom_privatization_act").name,
		"and it names the law that moved it")
	var other := _state()
	_enact(other, "minimum_wage_act")
	t.equal(String(_bearing(other, "market_state")["pole"]), "state", "a state law leans the other way")
	var pattern := _state()
	for i in 5:
		_enact(pattern, "telecom_privatization_act")
	t.truth(int(_bearing(pattern, "market_state")["lean"]) > MIDDLE, "a pattern of five leaves the middle band (%d)" % int(_bearing(pattern, "market_state")["lean"]))
	_enact(state, "minimum_wage_act")
	t.truth(_sums(_bearing(state, "market_state")), "the movers' shares sum to 100")


func _test_central_or_regional(t) -> void:
	var state := _state()
	var definitions: Dictionary = PlanCourse._programmes()
	var biggest := ""
	for id in definitions:
		if biggest == "" or float(definitions[id].get("monthly_cost", 0.0)) > float(definitions[biggest].get("monthly_cost", 0.0)):
			biggest = id
	var p := RegionState.RegionalProgram.new()
	p.id = "%s:test" % biggest
	p.program_id = biggest
	p.monthly_cost = float(definitions[biggest]["monthly_cost"])
	state.regional_programs.append(p)
	var one := _bearing(state, "centre_regions")
	t.truth(String(one["pole"]) == "the regions" and int(one["lean"]) > 0, "a programme leans toward the regions (%s)" % one["reading"])
	t.truth(int(one["lean"]) <= MIDDLE, "but the largest programme alone stays in the middle band (%d)" % int(one["lean"]))
	t.truth(PlanCourse.SPENDING_FLOOR >= 3.0 * 12.0 * float(definitions[biggest]["monthly_cost"]), "the floor is three of the largest programme's years")
	t.equal(int(_bearing(_state(), "centre_regions")["lean"]), 0, "with nothing started it holds the middle")
	for i in 4:
		state.regional_programs.append(p)
	t.truth(int(_bearing(state, "centre_regions")["lean"]) > MIDDLE, "five programmes leave the band")
	t.truth(_sums(_bearing(state, "centre_regions")), "and the shares sum to 100")


func _test_concert_or_krasova(t) -> void:
	var state := _state()
	var shares: Dictionary = state.foreign.influence[state.country.id]
	shares["concert"] = float(shares["concert"]) + 0.2
	var west := _bearing(state, "concert_krasova")
	t.truth(String(west["pole"]) == "the Concert" and String(west["reading"]).contains("toward the Concert"), "drift toward the Concert reads so (%s)" % west["reading"])
	shares["concert"] = float(shares["concert"]) - 0.2
	shares["krasova"] = float(shares["krasova"]) + 0.1
	t.equal(String(_bearing(state, "concert_krasova")["pole"]), "Krasova", "and toward Krasova the other way")
	shares["krasova"] = float(shares["krasova"]) - 0.1
	t.truth(String(_bearing(state, "concert_krasova")["reading"]).begins_with("Even"), "back where it started, even again")


func _test_the_plan(t) -> void:
	var state := _state()
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"]["reform_objectives"]
	var objective: Dictionary = (catalog["objectives"] as Array).filter(func(o: Dictionary) -> bool: return String(o["portfolio"]) == "Economy")[0]
	ReformSim.adopt(state, String(objective["id"]))
	_enact(state, "minimum_wage_act")
	var press := LawActions.catalog_law("press_freedom_act")
	if press.portfolio != "Economy":
		_enact(state, "press_freedom_act")
	var plan := PlanCourse.plan(state)
	t.truth(plan.size() == 1 and String(plan[0]["state"]) == "active", "the active objective is listed, marked active")
	var names: Array = (plan[0]["serving"] as Array).map(func(s: Dictionary) -> String: return String(s["name"]))
	t.truth(names.has(LawActions.catalog_law("minimum_wage_act").name), "with a law of its portfolio")
	t.truth(not names.has(press.name) or press.portfolio == "Economy", "and not a law of another portfolio")
	var opp := _state("opposition")
	var platform := PlanCourse.plan(opp)
	t.truth(platform.size() == 1 and String(platform[0]["state"]) == "platform", "in opposition, the programme is the platform")


func _test_stores_nothing(t) -> void:
	var state := _state()
	_enact(state, "telecom_privatization_act")
	var before := PlanCourse.build(state)
	var saved := state.to_dict()
	t.truth(not JSON.stringify(saved).contains("plan_course") and not JSON.stringify(saved).contains("market_state"), "the save holds nothing of it")
	var back := GameState.from_dict(saved)
	t.equal(PlanCourse.build(back), before, "and a loaded game rebuilds the same view")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_new_campaign_reads_even(t)
	_test_market_or_state(t)
	_test_central_or_regional(t)
	_test_concert_or_krasova(t)
	_test_the_plan(t)
	_test_stores_nothing(t)
	quit(t.finish())
