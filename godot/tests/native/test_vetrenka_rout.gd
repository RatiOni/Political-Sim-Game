extends SceneTree
## A funded Vetrenka campaign can fail: rout odds follow actual Defence
## funding, readiness, the Defence minister and stability; retries are bounded.

const T = preload("res://scripts/native/testing/test_support.gd")

func _state(readiness: float, stability: float, funded: bool) -> GameState:
	var s := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "seed": 73})
	BudgetSim.ensure_budget_state(s)
	MinistriesSim.ensure_ministries(s)
	s.campaign_meta["vetrenka_status"] = "talks_failed"
	s.security.readiness = readiness
	s.stability_value = stability
	if not funded:
		for id in MinistriesSim.envelope_ids("Defense"):
			s.active_budget.allocations[id] = 0.0
	return s

func _fight_month(s: GameState) -> void:
	s.turn += 1
	SecuritySim.monthly(s)

func _initialize() -> void:
	var t := T.new()
	var strong := _state(0.85, 0.75, true)
	t.truth(SecuritySim.campaign_strength(strong) >= SecuritySim.ROUT_THRESHOLD, "a funded, ready army is strong enough to fight")
	t.truth(SecurityActions.act(strong, "campaign", {}).get("ok", false), "the strong campaign launches")
	_fight_month(strong)
	t.truth(strong.security.operation != null, "the strong campaign is still fighting after a month")
	strong.security.operation.progress = float(SecuritySim.SPECS["campaign"].months) - 0.01
	_fight_month(strong)
	t.equal(SecuritySim.status(strong), "retaken", "the well-funded, ready campaign retakes Vetrenka")
	t.equal(SecuritySim.routs(strong), 0, "a won campaign records no rout")

	var weak := _state(0.56, 0.15, false)
	t.truth(SecuritySim.campaign_strength(weak) < SecuritySim.ROUT_THRESHOLD, "an unfunded army in an unstable country is too weak")
	t.truth(SecurityActions.act(weak, "campaign", {}).get("ok", false), "readiness alone still lets the weak campaign launch")
	var stability := weak.stability_value
	var readiness := weak.security.readiness
	var digest := weak.monthly_digest.size()
	_fight_month(weak)
	t.truth(weak.security.operation == null, "the weak campaign ends in its first month")
	t.equal(SecuritySim.status(weak), "routed", "the underfunded, unstable campaign is routed")
	t.equal(String(weak.security.reports.back().outcome), "routed", "the report records the rout")
	t.truth(weak.monthly_digest.size() > digest and weak.monthly_digest.back().contains("routed"), "the digest carries the rout")
	t.truth(weak.stability_value < stability, "a rout costs stability")
	t.truth(weak.security.readiness < readiness - 0.2, "a rout costs readiness")
	t.equal(SecuritySim.routs(weak), 1, "the rout is counted")

	weak.security.readiness = 0.85
	t.truth(not SecurityActions.act(weak, "campaign", {}).get("ok", true), "no new offensive during the cooldown")
	weak.turn += SecuritySim.ROUT_COOLDOWN_MONTHS
	t.truth(SecurityActions.act(weak, "campaign", {}).get("ok", false), "an offensive is possible again after the cooldown")
	weak.campaign_meta["vetrenka_status"] = "routed"
	_fight_month(weak)
	t.equal(SecuritySim.routs(weak), 2, "a second weak offensive is routed too")
	weak.turn += SecuritySim.ROUT_COOLDOWN_MONTHS
	weak.security.readiness = 0.85
	t.truth(SecuritySim.reason_for(weak, "campaign").contains("will not attempt"), "after the cap the army refuses another offensive")
	t.equal(SecuritySim.reason_for(weak, "talks").contains("still open"), false, "Vetrenka stays playable after the arc ends")
	quit(t.finish())
