extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")


static func _state(role: String = "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	state.turn = 30
	return state


static func _player_law(state: GameState, enacted_turn: int, index: int = 0) -> Law:
	var law: Law = LawActionsScript.catalog_laws()[0]
	law.id = "%s_%d" % [law.id, index]
	law.proposed_by = state.player.faction_id
	law.enacted_turn = enacted_turn
	law.status = "enacted"
	state.enacted_laws.append(law)
	return law


# --- Task 1: political capital ---

func _test_laws_settle_after_a_year(t) -> void:
	var state := _state()
	state.enacted_laws.clear()
	_player_law(state, state.turn - 11)
	t.near(float(PoliticalCapital.upkeep(state)["laws"]), PoliticalCapital.PC_UPKEEP_LAW, 1e-6, "a law in its 12th month still charges upkeep")
	state.turn += 1
	t.near(float(PoliticalCapital.upkeep(state)["laws"]), 0.0, 1e-6, "and settles in its 13th month")
	t.equal(PoliticalCapital.unsettled_laws(state).size(), 0, "a settled law leaves the unsettled list")
	state.turn -= 1
	t.equal(PoliticalCapital.unsettled_laws(state)[0]["settles_turn"], state.turn + 1, "the unsettled list names the settling month")


func _test_treaties_and_sanctions_cost_no_capital(t) -> void:
	var state := _state()
	state.enacted_laws.clear()
	var before := float(PoliticalCapital.regeneration_preview(state)["commitments"])
	for rel in state.country.relations.values():
		(rel as Country.BilateralRelation).sanctioned = true
		(rel as Country.BilateralRelation).treaties.append({"id": "t", "type": "trade", "name": "T"})
	t.near(float(PoliticalCapital.regeneration_preview(state)["commitments"]), before, 1e-6, "treaties and sanctions add no PC commitments")


func _test_a_long_record_does_not_strangle(t) -> void:
	var state := _state()
	state.enacted_laws.clear()
	for i in 20:
		_player_law(state, state.turn - 13, i)
	var raw := float(PoliticalCapital.regeneration_preview(state)["raw"])
	t.truth(raw > PoliticalCapital.MIN_REGEN, "twenty settled laws leave regeneration above the floor (%.2f)" % raw)


func _test_a_defeat_costs_more_than_a_vote(t) -> void:
	for passes in [true, false]:
		var state := _state()
		state.player.political_capital = 100.0
		for f in state.country.factions:
			f.loyalty = 1.0 if passes else -1.0
			f.in_coalition = passes and f.in_coalition
		var cost := LawActionsScript.proposal_cost(LawActionsScript.catalog_laws()[0])
		LawActionsScript.propose(state, LawActionsScript.catalog_laws()[0].id)
		var approval := state.player.approval
		var result: Dictionary = LawActionsScript.vote(state)
		if bool(result["passed"]) != passes:
			t.pending("defeat penalty (%s)" % passes, "the vote went the other way")
			continue
		var extra := 0.0 if passes else LawActionsScript.DEFEAT_CAPITAL_PENALTY
		t.near(state.player.political_capital, 100.0 - cost - extra, 1e-6, "a %s bill costs %.0f PC in all" % ["passed" if passes else "defeated", cost + extra])
		t.truth((state.player.approval < approval) == (not passes), "only a defeat costs approval")


func _test_pc_snapshot(t) -> void:
	var state := _state()
	_player_law(state, state.turn - 2)
	var snap := NativeGameScript._build_snapshot(state)
	var pc: Dictionary = snap["political_capital"]
	t.truth(pc.has("value") and pc.has("gain") and pc["breakdown"].has("terms"), "snapshot exposes PC with a breakdown")
	t.equal((pc["unsettled_laws"] as Array).size(), 1, "snapshot lists the unsettled law")


# --- Task 2: diplomatic standing ---

static func _relations(state: GameState) -> Array:
	var keys: Array = state.country.relations.keys()
	keys.sort()
	return keys.map(func(k): return state.country.relations[k])


static func _neighbour(state: GameState) -> String:
	var ids: Array = state.country.relations.keys()
	ids.sort()
	return String(ids[0])


func _test_opposition_may_only_condemn(t) -> void:
	var state := _state("opposition")
	var id := _neighbour(state)
	t.equal(DiplomacyActions.reason_for(state, "condemn", id), "", "the opposition may condemn")
	t.truth(DiplomacyActions.reason_for(state, "hold_summit", id) != "", "but not hold a summit")


static func _program_target(state: GameState) -> Array:
	var content := ContentRepository.load_all()
	for region_id in state.regions:
		for row in RegionalProgramActions.options_for(state, region_id, content):
			if row["eligible"]:
				return [region_id, row["id"], row["portfolio"]]
	return []


static func _overload(state: GameState, portfolio: String, share: float) -> void:
	var m := MinistryGate.load_of(state, portfolio)
	var needed := float(m["capacity"]) * share - float(m["workload"])
	MinistryGate.commit(state, portfolio, needed, 12)


static func _fund_generously(state: GameState) -> void:
	for p in state.ministries:
		(state.ministries[p] as MinistryState).baseline_funding *= 0.4 # funding ratio 2.5x baseline


## [region_id, program_id] for the first open slot of a programme owned by `portfolio`.
static func _slot(state: GameState, portfolio: String, skip_region: String = "") -> Array:
	var content := ContentRepository.load_all()
	var ids: Array = state.regions.keys()
	ids.sort()
	for region_id in ids:
		if region_id == skip_region:
			continue
		for row in RegionalProgramActions.options_for(state, region_id, content):
			if row["portfolio"] == portfolio and not String(row["disabled_reason"]).contains("not available") \
					and not String(row["disabled_reason"]).contains("cannot operate") and not String(row["disabled_reason"]).contains("already"):
				return [region_id, row["id"]]
	return []


func _test_one_programme_per_ministry_at_the_opening(t) -> void:
	var content := ContentRepository.load_all()
	for portfolio in ["Economy", "Interior"]:
		var state := _state()
		var first := _slot(state, portfolio)
		t.truth(not first.is_empty(), "%s: sanity, a programme exists" % portfolio)
		if first.is_empty():
			continue
		var pc := state.player.political_capital
		var opened := RegionalProgramActions.start(state, first[0], first[1], content)
		t.truth(opened.get("ok", false), "%s: one programme fits at the opening (%s)" % [portfolio, opened.get("error", "ok")])
		t.near(state.player.political_capital, pc, 1e-6, "%s: and costs no political capital" % portfolio)
		var second := _slot(state, portfolio, String(first[0]))
		var refused := RegionalProgramActions.start(state, second[0], second[1], content)
		t.truth(not refused.get("ok", true), "%s: a second is refused" % portfolio)
		t.truth(String(refused.get("error", "")).contains("%s would reach" % portfolio) \
			and String(refused["error"]).contains("Fund it, appoint a stronger minister, or wait."), "%s: and says why: %s" % [portfolio, refused.get("error", "")])
		_fund_generously(state)
		t.truth(RegionalProgramActions.start(state, second[0], second[1], content).get("ok", false), "%s: funding the ministry admits the second" % portfolio)


func _test_programmes_are_gated_by_capacity(t) -> void:
	var state := _state()
	_fund_generously(state)
	var target := _program_target(state)
	t.truth(not target.is_empty(), "a funded ministry offers a programme")
	if target.is_empty():
		return
	_overload(state, String(target[2]), 0.9)
	var second := _program_target(state)
	t.truth(second.is_empty() or String(second[2]) != String(target[2]), "a loaded ministry offers no further programme")


func _test_funding_opens_room(t) -> void:
	var state := _state()
	var before := float(MinistryGate.load_of(state, "Interior")["capacity"])
	var m: MinistryState = state.ministries["Interior"]
	m.baseline_funding *= 0.5
	t.truth(float(MinistryGate.load_of(state, "Interior")["capacity"]) > before, "funding a ministry above its baseline raises its capacity")


func _test_reform_and_cabinet_commit_load(t) -> void:
	var state := _state()
	var finance := float(MinistryGate.load_of(state, "Finance")["workload"])
	var pc := state.player.political_capital
	t.truth(ReformSim.adopt(state, "restore_fiscal_room")["ok"], "a reform is adopted")
	t.near(state.player.political_capital, pc, 1e-6, "for no political capital")
	t.near(float(MinistryGate.load_of(state, "Finance")["workload"]) - finance, MinistryGate.REFORM_LOAD, 1e-6, "it adds 0.10 to Finance")
	state.turn += MinistryGate.REFORM_MONTHS
	t.near(float(MinistryGate.load_of(state, "Finance")["workload"]), finance, 1e-6, "for six months only")
	var cab := _state()
	var interior := float(MinistryGate.load_of(cab, "Interior")["workload"])
	t.truth(CabinetActions.issue_shortlist(cab, "Interior")["ok"], "a shortlist is drawn without PC")
	var pick := String(CabinetActions.read_model(cab)["portfolios"][1]["candidates"][0]["id"])
	t.truth(CabinetActions.appoint(cab, "Interior", pick)["ok"], "and an appointment made")
	t.near(float(MinistryGate.load_of(cab, "Interior")["workload"]) - interior, MinistryGate.CABINET_LOAD, 0.02, "the appointment adds a month of load")
	_overload(cab, "Finance", 1.2)
	t.truth(CabinetActions.issue_shortlist(cab, "Finance").get("error", "").contains("Finance would reach"), "an overloaded ministry cannot be reshuffled")


func _test_ministry_snapshot(t) -> void:
	var snap := NativeGameScript._build_snapshot(_state())
	var load: Dictionary = snap["ministry_load"]
	t.truth(load.has("Finance") and load["Finance"].has("load") and load["Finance"].has("capacity"), "snapshot exposes ministry load")


# --- Task 5: lint, every priced action declares one currency ---

static func _priced_rows(node: Variant, path: String, out: Array) -> void:
	if node is Dictionary:
		var d: Dictionary = node
		if (d.has("eligible") or d.has("issue_eligible")) and (d.has("cost") or d.has("added_load") or d.has("pc_cost")):
			out.append([path, d])
		for k in d:
			_priced_rows(d[k], "%s.%s" % [path, k], out)
	elif node is Array:
		for i in (node as Array).size():
			_priced_rows(node[i], "%s[%d]" % [path, i], out)


func _test_every_priced_action_declares_one_currency(t) -> void:
	for role in ["government", "opposition"]:
		var state := _state(role)
		ForeignSim.ensure(state)
		var rows: Array = []
		_priced_rows(NativeGameScript._build_snapshot(state), "snapshot", rows)
		t.truth(rows.size() > 20, "%s: the lint sees the catalogue (%d priced rows)" % [role, rows.size()])
		var bad: Array = []
		for row in rows:
			var d: Dictionary = row[1]
			var currency := String(d.get("currency", ""))
			if not currency in ["pc", "ministry"]:
				bad.append("%s has no currency" % row[0])
			elif currency == "ministry" and (d.has("cost") or d.has("pc_cost")):
				bad.append("%s is ministry-gated but keeps a price" % row[0])
			elif currency != "ministry" and not d.has("cost"):
				bad.append("%s is a pool action without a cost" % row[0])
		t.equal(bad, [], "%s: every priced action declares exactly one currency" % role)

func _test_foreign_work_costs_no_political_capital(t) -> void:
	var state := _state()
	ForeignSim.ensure(state)
	state.player.political_capital = 40.0
	var started := InitiativeSim.start(state, "improve", "krasova")
	t.truth(started["ok"], "an initiative starts (%s)" % started.get("error", ""))
	t.near(state.player.political_capital, 40.0, 1e-9, "and costs no political capital")
	t.truth(DiplomacyActions.act(state, "improve_relations", "aldermark")["ok"], "an unpriced verb runs")
	t.near(state.player.political_capital, 40.0, 1e-9, "and costs no political capital either")
	var refused := InitiativeSim.start(state, "improve", "nowhere")
	t.truth(not refused["ok"], "a start with no target is refused")
	t.near(state.player.political_capital, 40.0, 1e-9, "and a refusal costs nothing")
	state.player.political_capital = 0.0
	for verb in ["meridian_partnership", "concert_agreement", "union_observer", "union_member", "isf_renegotiate"]:
		var reason := OrientationActions.reason_for(state, verb)
		t.truth(not reason.contains("political capital") and not reason.contains("capital"), "orientation never asks for PC (%s: %s)" % [verb, reason])
	t.truth(OrientationActions.reason_for(state, "union_member") != "", "a step out of order is still refused, for its own reason")



func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_foreign_work_costs_no_political_capital(t)
	_test_every_priced_action_declares_one_currency(t)
	_test_programmes_are_gated_by_capacity(t)
	_test_one_programme_per_ministry_at_the_opening(t)
	_test_funding_opens_room(t)
	_test_reform_and_cabinet_commit_load(t)
	_test_ministry_snapshot(t)
	_test_opposition_may_only_condemn(t)
	_test_laws_settle_after_a_year(t)
	_test_a_defeat_costs_more_than_a_vote(t)
	_test_treaties_and_sanctions_cost_no_capital(t)
	_test_a_long_record_does_not_strangle(t)
	_test_pc_snapshot(t)
	quit(t.finish())
