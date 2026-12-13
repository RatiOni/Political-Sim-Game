extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Game = preload("res://scripts/native/native_game.gd")

func _state(status: String) -> GameState:
	var s := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "seed": 73})
	BudgetSim.ensure_budget_state(s)
	MinistriesSim.ensure_ministries(s)
	s.campaign_meta["vetrenka_status"] = status
	s.security.readiness = 0.85
	return s

func _complete(s: GameState, kind: String) -> bool:
	var action := SecurityActions.act(s, kind, {})
	if not action.get("ok", false):
		return false
	s.security.operation.progress = float(SecuritySim.SPECS[kind].months) - 0.01
	s.turn += 1
	SecuritySim.monthly(s)
	return s.security.operation == null and String(s.security.reports.back().outcome) == "completed"

func _initialize() -> void:
	var t := T.new()
	var pending := _state("talks_failed")
	pending.scheduled_events.append({"event_id": "vetrenka_test_followup"})
	var before := pending.to_dict()
	t.truth(not SecurityActions.act(pending, "talks", {}).get("ok", true), "new talks refuse while a prior Vetrenka follow-up is pending")
	t.equal(pending.to_dict(), before, "pending follow-up refusal changes no state")
	var isolate := _state("talks_failed")
	t.truth(_complete(isolate, "isolate"), "diplomatic isolation reaches completion")
	t.truth(isolate.security.diplomatic_leverage > 0.0, "diplomatic isolation creates leverage")
	t.equal(String(isolate.campaign_meta.vetrenka_status), "talks_failed", "diplomatic isolation does not transfer territory")
	var campaign := _state("talks_failed")
	t.truth(_complete(campaign, "campaign"), "military operation reaches completion")
	t.equal(String(campaign.campaign_meta.vetrenka_status), "retaken", "completed military operation restores control")
	t.truth(campaign.security.civilian_hardship > 0.0 and campaign.security.displaced > 0.0, "military operation records civilian costs")
	var stabilise := _state("retaken")
	var reach: float = stabilise.regions["vetrenka"].state_reach
	t.truth(_complete(stabilise, "stabilise"), "stabilisation reaches completion")
	t.truth(stabilise.regions["vetrenka"].state_reach > reach, "stabilisation improves state reach")
	var rebuild := _state("retaken")
	SecuritySim._observe_aftermath(rebuild, rebuild.security)
	var hardship := rebuild.security.civilian_hardship
	t.truth(_complete(rebuild, "reconstruct"), "civilian reconstruction reaches completion")
	t.truth(rebuild.security.civilian_hardship < hardship, "reconstruction lowers civilian hardship")
	var returns := _state("retaken")
	SecuritySim._observe_aftermath(returns, returns.security)
	var displacement := returns.security.displaced
	t.truth(_complete(returns, "returns"), "return assistance reaches completion")
	t.truth(returns.security.displaced < displacement, "return assistance lowers displacement")
	var settled := _state("settled")
	t.truth(not SecurityActions.act(settled, "campaign", {}).get("ok", true), "military campaign is unavailable after settlement")
	_test_final_cost(t)
	quit(t.finish())

func _test_final_cost(t) -> void:
	var funded := _state("talks_failed")
	SecurityActions.act(funded, "talks", {})
	funded.security.operation.progress = 3.99
	var op_id := funded.security.operation.id
	var cost := funded.security.operation.annual_cost
	var without := GameState.from_dict(funded.to_dict())
	SecuritySim.remove_cost(without, op_id)
	Game.close_month(funded)
	Game.close_month(without)
	t.truth(funded.security.operation == null, "operation completes during fiscal close")
	t.near(funded.country.economy.budget.expenditure - without.country.economy.budget.expenditure, cost, 0.001, "last month charges the operation in the annual expenditure rate")
	t.near(funded.country.economy.public_debt - without.country.economy.public_debt, cost / 12.0, 0.001, "last month charges one twelfth of its annual cost to debt")
	t.truth(not funded.modifiers.any(func(m): return m.source_id == op_id), "completed operation cost does not remain after closing books")
