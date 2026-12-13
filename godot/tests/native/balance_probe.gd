extends SceneTree

const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _run(label: String, step: float, pass_budget: bool, trace := false) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	var r: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": 424242})
	if not r.get("ok", false):
		print("campaign failed: ", r)
		return
	var s: GameState = game._state
	var start_unemp := s.country.economy.unemployment
	while s.year < 2013:
		_tick(s)
		if trace and s.month == 1 and s.day == 1:
			var x := s.country.economy
			print("  %d debt %.3f rev %7.0f primary %7.0f mods %6.0f int %5.0f gdp %7.0f g %.4f sg %.4f imp %.4f infl %.3f" % [s.year, x.public_debt_pct, x.budget.revenue, x.structural_expenditure, EconomySim._modifiers_sum(s, "budget_expenditure"), x.debt_service, x.gdp, x.growth_rate, x.structural_growth_rate, x.fiscal_impulse, x.inflation])
		if pass_budget and s.month == 10 and s.day == 1:
			var move := 0.0 if step == -0.05 and s.year != 1993 else step
			game.set_budget_level(s.active_budget.spending_level * (1.0 + move))
	var e := s.country.economy
	print("%-22s infl %.3f  unemp %.3f (nat %.3f, start %.3f)  debt %.2f  rate %.3f  interest %7.0f  primary %8.0f  growth %.3f  appr %.2f  stab %.2f  PC %.0f" % [
		label, e.inflation, e.unemployment, e.natural_unemployment, start_unemp, e.public_debt_pct,
		e.effective_interest_rate, e.debt_service, e.structural_expenditure, e.growth_rate,
		s.player.approval, s.stability_value, s.player.political_capital])
	print("      crisis: civil-war risk %.2f (war=%s) insurgency %.2f vasca=%s vetrenka=%s situations=%d" % [s.civil_war_risk, s.civil_war, s.insurgency_pressure, s.campaign_meta.get("vasca_status", "-"), s.campaign_meta.get("vetrenka_status", "-"), s.event_history.size()])
	print("      households: conf %.3f hardship %.3f services %.3f real_income %.3f | welfare_delivery %.2f | econ_signal %.3f | Interior delivery %.2f" % [
		HouseholdsSim.national_confidence(s), HouseholdsSim.national_hardship(s), HouseholdsSim.national_service_access(s),
		HouseholdsSim.national_real_income(s), HouseholdsSim.welfare_delivery(s), StabilitySim.economic_signal(s),
		(s.ministries["Interior"] as MinistryState).delivery])
	game.queue_free()


func _tick(s: GameState) -> void:
	if Calendar.advance_day(s):
		NativeGameScript.close_month(s)


func _initialize() -> void:
	_run("neutral budget", 0.0, true)
	_run("one -5% trim, then neutral", -0.05, true)
	_run("level never touched", 0.0, false)
	_run("austerity -15%/yr", -0.15, true)
	_run("max spend +15%/yr", 0.15, true)
	quit(0)
