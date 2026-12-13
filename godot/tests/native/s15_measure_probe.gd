extends SceneTree
## Review S15, a probe, not a suite test: measures and prints, asserts nothing,
## changes nothing. Pick a section after "--":
##   steady | strong | first | opposition | bank | ratchet | confidence
## (no argument runs all; "steady" and "strong" are the slow ones).

const Polls = preload("res://tests/native/test_polls.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const SEEDS_12 := [11, 22, 33, 44, 55, 66, 77, 88, 99, 110, 121, 132]
const PC_RESERVE := 10.0
const HIGH_LEVEL := 1.25
const BANK_ACT := "central_bank_independence_act"
const CAMPAIGN_MONTHS := 144


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var all := args.is_empty()
	if all or "steady" in args:
		_steady(false)
	if all or "strong" in args:
		_steady(true)
	if all or "first" in args:
		_first()
	if all or "opposition" in args:
		_opposition()
	if all or "bank" in args:
		_bank()
	if all or "ratchet" in args:
		_ratchet()
	if all or "confidence" in args:
		_confidence()
	quit(0)


static func _r(kept: int, held: int) -> String:
	return "%d/%d (%.2f)" % [kept, held, float(kept) / maxf(1.0, float(held))]


## 1. The 29 October journeys on 36 seeds, both starts, neutral budgets, ordinary programme.
static func _steady(able: bool) -> void:
	var g := Polls.journeys(["government"], 0.0, true, able)
	var o := Polls.journeys(["opposition"], 0.0, true, able)
	var tag := "STRONG" if able else "STEADY"
	print("%s player governments returned: %s" % [tag, _r(g["player_kept"] + o["player_kept"], g["player_held"] + o["player_held"])])
	print("%s player who won from opposition: %s" % [tag, _r(o["player_kept"], o["player_held"])])
	print("%s AI party that won power: %s" % [tag, _r(g["ai_won_kept"] + o["ai_won_kept"], g["ai_won_held"] + o["ai_won_held"])])
	print("%s opening governments (first election): gov start %s, opp start %s" % [tag, _r(g["first_kept"], g["first_held"]), _r(o["first_kept"], o["first_held"])])
	print("%s mean incumbent approval lost %.3f kept %.3f; valid %s" % [tag, Polls.mean(g["lost"] + o["lost"]), Polls.mean(g["kept"] + o["kept"]), g["valid"] and o["valid"]])


## 1b. The 1997 first elections (present player, answers situations), as test_polls does.
static func _first() -> void:
	var steady := Polls.first_election("government", 0.0, false)
	var opening := Polls.first_election("opposition", 0.0, false)
	print("FIRST 1997 steady government kept: %s" % _r(steady["kept"], steady["held"]))
	print("FIRST opposition start, opening AI government kept: %s" % _r(opening["kept"], opening["held"]))


## Runs one campaign from a start, calling hook(state) at the top of each month.
static func _play(role: String, seed: int, months: int, hook: Callable, present := true) -> GameState:
	var s := Polls._state(role, seed)
	for _m in range(months):
		hook.call(s)
		if present:
			Polls.present_month(s)
		else:
			NativeGameScript.next_month(s)
	return s


static func _until_first_election(role: String, seed: int, hook: Callable, present := true) -> GameState:
	var s := Polls._state(role, seed)
	var guard := 0
	while s.election_history.is_empty() and guard < 72:
		hook.call(s)
		if present:
			Polls.present_month(s)
		else:
			NativeGameScript.next_month(s)
		guard += 1
	return s


static func _share(s: GameState) -> float:
	if s.election_history.is_empty():
		return 0.0
	return float((s.election_history[0] as ElectionResult).vote_share.get(s.player.faction_id, 0.0))


## 2. Opposition player at the first election: passive (no acts, situations left to
## default) against engaged (pledges, shadows, campaigns, monthly moves, answers).
static func _opposition() -> void:
	for arm in ["passive", "engaged"]:
		var won := 0
		var gov_kept := 0
		var shares: Array = []
		var start_shares: Array = []
		for seed in Polls.CALIBRATION_SEEDS:
			var probe := Polls._state("opposition", seed)
			start_shares.append(_party(probe, probe.player.faction_id).support)
			var ruling := probe.ruling_faction_id
			var s: GameState
			if arm == "passive":
				s = _until_first_election("opposition", seed, func(_x): pass, false)
			else:
				s = _until_first_election("opposition", seed, _engage, true)
			won += 1 if s.player.in_government else 0
			gov_kept += 1 if s.ruling_faction_id == ruling else 0
			shares.append(_share(s))
		print("OPPOSITION %s: player takes office %s; opening government kept %s; player vote share mean %.3f (start support %.3f)" % [
			arm, _r(won, Polls.CALIBRATION_SEEDS.size()), _r(gov_kept, Polls.CALIBRATION_SEEDS.size()), Polls.mean(shares), Polls.mean(start_shares)])


static func _party(s: GameState, id: String) -> Faction:
	for f in s.country.factions:
		if f.id == id:
			return f
	return null


static func _engage(s: GameState) -> void:
	if s.player.in_government:
		return
	if s.opposition.pledges.size() < OppositionActions.MAX_PLEDGES:
		for o in OppositionActions.read_model(s)["pledge_options"]:
			if bool(o["eligible"]) and s.player.political_capital - OppositionActions.PLEDGE_COST >= PC_RESERVE:
				OppositionActions.add_pledge(s, String(o["id"]))
				break
	for p in s.opposition.pledges.duplicate():
		var portfolio := OppositionActions.pledge_portfolio(String(p["bill_id"]))
		if s.opposition.shadow_for(portfolio) == null and s.player.political_capital - OppositionActions.SHADOW_COST >= PC_RESERVE:
			OppositionActions.appoint_shadow(s, portfolio)
		if s.player.political_capital - OppositionActions.CAMPAIGN_COST >= PC_RESERVE:
			OppositionActions.campaign(s, String(p["bill_id"]))
	for o in MonthlyMoves.offered(s):
		if String(o.get("currency", "pc")) == "pc" and s.player.political_capital - float(o.get("cost", 0.0)) < PC_RESERVE:
			continue
		if bool(MonthlyMoves.take(s, String(o["id"])).get("ok", false)):
			break


static func _enacted(s: GameState, id: String) -> bool:
	for law in s.law_history:
		if law.id == id and law.status == "enacted":
			return true
	return false


## 3. Pass the central bank law, then hold a high level, against the same level
## without the law and a neutral government, over a 12-year campaign.
static func _bank() -> void:
	for arm in ["neutral", "high", "bank+high"]:
		var rows := {48: [], 96: [], 144: []}
		var kept := 0
		var held := 0
		var enacted := 0
		var governing_end := 0
		var passed_month: Array = []
		for seed in SEEDS_12:
			var s := Polls._state("government", seed)
			s.player.political_capital = 150.0
			var got := -1
			for m in range(CAMPAIGN_MONTHS):
				if arm == "bank+high" and got < 0 and s.player.in_government and s.pending_law == null:
					if bool(LawActions.propose(s, BANK_ACT).get("ok", false)):
						LawActions.vote(s)
				if got < 0 and _enacted(s, BANK_ACT):
					got = m
				if arm == "neutral":
					Polls.budget_policy(s, 0.0)
				elif s.player.in_government and s.active_budget != null and s.active_budget.spending_level < HIGH_LEVEL:
					BudgetActions.set_level(s, HIGH_LEVEL)
				Polls.ordinary_programme(s)
				var governing := s.player.in_government
				var elections := s.election_history.size()
				NativeGameScript.next_month(s)
				if governing and s.election_history.size() > elections:
					held += 1
					kept += 1 if s.player.in_government else 0
				if rows.has(m + 1):
					var e := s.country.economy
					rows[m + 1].append([e.inflation, e.effective_interest_rate, e.public_debt_pct, s.player.approval])
			enacted += 1 if _enacted(s, BANK_ACT) else 0
			governing_end += 1 if s.player.in_government else 0
			passed_month.append(got)
		print("BANK %-9s bank act in force at end %d/%d (first enacted at month, -1 never: %s); player governing at month 144 %d/%d; elections fought as government kept %s" % [
			arm, enacted, SEEDS_12.size(), str(passed_month), governing_end, SEEDS_12.size(), _r(kept, held)])
		for at in [48, 96, 144]:
			var list: Array = rows[at]
			print("BANK %-9s month %3d: inflation %.3f  rate %.3f  debt %.2f  approval %.3f" % [arm, at,
				_col(list, 0), _col(list, 1), _col(list, 2), _col(list, 3)])


static func _col(list: Array, i: int) -> float:
	var t := 0.0
	for row in list:
		t += float(row[i])
	return t / maxf(1.0, list.size())


## 4. Cabinet ratchet: refill every core post the moment its cooldown allows, taking
## the most competent candidate (or, for loyalty, one from another party).
static func _ratchet() -> void:
	for arm in ["steady", "competence", "loyalty"]:
		var kept := 0
		var held := 0
		var appointments := 0
		var refusals := 0
		var pc_spent := 0.0
		var comp_start: Array = []
		var comp_end: Array = []
		var loyal_end: Array = []
		var approval: Array = []
		var delivery: Array = []
		for seed in Polls.CALIBRATION_SEEDS.slice(0, 12):
			var s := Polls._state("government", seed)
			var ruling := s.ruling_faction_id
			comp_start.append(_cabinet_competence(s))
			for _m in range(Elections.TERM_MONTHS):
				Polls.budget_policy(s, 0.0)
				Polls.ordinary_programme(s)
				if arm != "steady" and s.player.in_government:
					for portfolio in CabinetActions.CORE_PORTFOLIOS:
						var pc := s.player.political_capital
						if not bool(CabinetActions.issue_shortlist(s, portfolio).get("ok", false)):
							continue
						var pick := _pick(s, portfolio, arm)
						if pick == "":
							continue
						if bool(CabinetActions.appoint(s, portfolio, pick).get("ok", false)):
							appointments += 1
						else:
							refusals += 1
						pc_spent += pc - s.player.political_capital
				Polls.present_month(s)
			held += 1
			kept += 1 if s.ruling_faction_id == ruling else 0
			comp_end.append(_cabinet_competence(s))
			loyal_end.append(_others_loyalty(s))
			approval.append(s.player.approval)
			delivery.append(_delivery(s))
		print("RATCHET %-10s first election kept %s; appointments %d (refused %d); PC spent on them %.1f; cabinet competence %.3f -> %.3f; other parties' loyalty %.3f; approval %.3f; ministry delivery %.3f" % [
			arm, _r(kept, held), appointments, refusals, pc_spent, Polls.mean(comp_start), Polls.mean(comp_end), Polls.mean(loyal_end), Polls.mean(approval), Polls.mean(delivery)])


static func _pick(s: GameState, portfolio: String, arm: String) -> String:
	var best: Minister = null
	for c in s.cabinet_shortlists.get(portfolio, []):
		var m := c as Minister
		if arm == "loyalty":
			var f := _party(s, m.faction_id)
			if f == null or m.faction_id == s.player.faction_id:
				continue
			if best == null or (not f.in_coalition and _party(s, best.faction_id).in_coalition):
				best = m
		elif best == null or m.effective_competence() > best.effective_competence():
			best = m
	return "" if best == null else best.id


static func _cabinet_competence(s: GameState) -> float:
	var xs: Array = []
	for m in s.ministers:
		xs.append((m as Minister).effective_competence())
	return Polls.mean(xs)


static func _others_loyalty(s: GameState) -> float:
	var xs: Array = []
	for f in s.country.factions:
		if f.id != s.player.faction_id and f.seats > 0:
			xs.append(f.loyalty)
	return Polls.mean(xs)


static func _delivery(s: GameState) -> float:
	var xs: Array = []
	for k in s.ministries:
		xs.append((s.ministries[k] as MinistryState).delivery)
	return Polls.mean(xs)


## 5. A confidence vote called N months before the first election, against none.
static func _confidence() -> void:
	for role in ["government", "opposition"]:
		for lead in [0, 1, 3]:
			var kept := 0
			var votes := {"called": 0, "survived": 0}  # lambdas copy ints; a dict is shared
			var shares: Array = []
			var stab: Array = []
			var snap := 0
			for seed in Polls.CALIBRATION_SEEDS:
				var s := Polls._state(role, seed)
				var ruling := s.ruling_faction_id
				var tried := [false]
				var hook := func(x: GameState) -> void:
					if role == "government":
						Polls.budget_policy(x, 0.0)
						Polls.ordinary_programme(x)
					if lead > 0 and not tried[0] and x.election_history.is_empty() and Elections.months_until(x) == lead:
						tried[0] = true
						x.player.political_capital = maxf(x.player.political_capital, ConfidenceSim.CALL_COST)
						var r := ConfidenceSim.call_vote(x)
						if bool(r.get("ok", false)):
							votes["called"] += 1
							votes["survived"] += 1 if bool(r["survived"]) else 0
							stab.append(x.stability_value)
				var st := _until_first_election(role, seed, hook, true)
				kept += 1 if st.ruling_faction_id == ruling else 0
				shares.append(_share(st))
				snap += 1 if not st.election_history.is_empty() and (st.election_history[0] as ElectionResult).turn < Elections.TERM_MONTHS else 0
			print("CONFIDENCE %-10s call %d months before: called %d, survived %d, stability after %.3f; ruling party kept at first election %s; player share %.3f; early (snap) elections %d" % [
				role, lead, votes["called"], votes["survived"], Polls.mean(stab), _r(kept, Polls.CALIBRATION_SEEDS.size()), Polls.mean(shares), snap])
