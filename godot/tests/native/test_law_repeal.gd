extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")


static func _state(role: String = "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 100.0
	return state


static func _enact(state: GameState) -> Law:
	var law: Law = LawActionsScript.catalog_laws()[0]
	law.status = "proposed"
	law.proposed_by = state.player.faction_id
	law.enacted_turn = state.turn
	law.status = "enacted"
	EffectBundle.apply(state, law.effects, law.name, law.id)
	state.enacted_laws.append(law)
	return law


func _test_repeal(t) -> void:
	var state := _state()
	var law := _enact(state)
	var with_law := state.modifiers.filter(func(m): return m.source_id == law.id).size()
	var model: Dictionary = LawActionsScript.read_model(state)
	var row: Dictionary = model["repeal"][0]
	t.truth(row["eligible"] and row["id"] == law.id, "an enacted law is offered for repeal")
	var capital := state.player.political_capital
	var spending := state.country.economy.law_expenditure
	var result := LawActionsScript.repeal(state, law.id)
	t.near(state.country.economy.law_expenditure,
		spending - float(law.effects.get("budget_expenditure_delta", 0.0)), 0.001, "repeal withdraws the law's structural spending")
	t.truth(result["ok"], "the government can repeal a law")
	t.truth(state.enacted_laws.is_empty(), "the law leaves the statute book")
	t.equal(state.modifiers.filter(func(m): return m.source_id == law.id).size(), 0, "its lingering effects lapse (had %d)" % with_law)
	t.equal(state.player.political_capital, capital - float(row["cost"]), "repeal costs capital")
	t.equal(state.law_history[-1].status, "repealed", "repeal is recorded in history")
	t.truth(LawActionsScript.read_model(state)["bills"][0]["eligible"], "a repealed law can be proposed again")


func _test_loyalty_runs_backwards(t) -> void:
	var state := _state()
	var law := _enact(state)
	var deltas: Dictionary = law.effects.get("faction_loyalty_deltas", {})
	if deltas.is_empty():
		t.pending("loyalty reversal", "first catalogue bill has no loyalty deltas")
		return
	var key := String(deltas.keys()[0])
	var f := EffectBundle.resolve_faction(state, key)
	var before := f.loyalty
	LawActionsScript.repeal(state, law.id)
	t.truth(signf(f.loyalty - before) == -signf(float(deltas[key])) or is_equal_approx(f.loyalty, before), "repeal reverses the law's loyalty effect on %s" % key)


func _test_guards(t) -> void:
	var state := _state()
	var before := state.to_dict()
	t.truth(not LawActionsScript.repeal(state, "nonsense")["ok"] and state.to_dict() == before, "unknown law refused atomically")
	_enact(state)
	state.player.political_capital = 0.0
	before = state.to_dict()
	t.truth(not LawActionsScript.repeal(state, state.enacted_laws[0].id)["ok"] and state.to_dict() == before, "unaffordable repeal is atomic")
	var opp := _state("opposition")
	_enact(opp)
	t.truth(not LawActionsScript.repeal(opp, opp.enacted_laws[0].id)["ok"], "the opposition cannot repeal laws")


const SLOT := "test_repeal_save"


## Through the real propose and vote; a loyal chamber so the bill can carry.
static func _pass(state: GameState, bill_id: String) -> bool:
	for f in state.country.factions:
		f.loyalty = 1.0
	state.player.political_capital = 100.0
	return LawActionsScript.propose(state, bill_id).get("ok", false) and LawActionsScript.vote(state).get("passed", false)


static func _first_passed(state: GameState) -> String:
	for bill in LawActionsScript.catalog_laws():
		if _pass(state, bill.id):
			return bill.id
	return ""


static func _laws(state: GameState) -> Array:
	return [state.enacted_laws.map(func(l: Law) -> String: return l.id),
		state.law_history.map(func(l: Law) -> String: return "%s %s" % [l.id, l.status])]


func _check_save(t, state: GameState, when: String) -> void:
	var saved := SaveStore.save_slot(SLOT, state)
	t.truth(saved.get("ok", false), "%s: the campaign saves %s" % [when, saved.get("error", "")])
	var loaded := SaveStore.load_slot(SLOT)
	t.truth(loaded.get("ok", false), "%s: the save loads %s" % [when, loaded.get("error", "")])
	if loaded.get("ok", false):
		t.equal(_laws(loaded["state"]), _laws(state), "%s: the statute book and its record come back" % when)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists("user://saves/%s.json%s" % [SLOT, suffix]):
			DirAccess.remove_absolute("user://saves/%s.json%s" % [SLOT, suffix])


## 24 Dec: after any repeal every later save was refused, over the new record and over the
## earlier enactment with no law left in force.
func _test_a_repeal_still_saves(t) -> void:
	var passed := 0
	for bill in LawActionsScript.catalog_laws():
		var state := _state()
		if not _pass(state, bill.id):
			continue
		passed += 1
		t.truth(LawActionsScript.repeal(state, bill.id).get("ok", false), "sanity: %s is repealed" % bill.id)
		t.equal(StateValidator.validate(state), PackedStringArray(), "%s: a repeal leaves a valid campaign" % bill.id)
		if passed == 1:
			_check_save(t, state, "repealed")
		t.truth(_pass(state, bill.id), "sanity: %s passes again" % bill.id)
		t.equal(StateValidator.validate(state), PackedStringArray(), "%s: passed again, still valid" % bill.id)
		if passed == 1:
			_check_save(t, state, "passed again")
	t.truth(passed >= 5, "sanity: enough of the catalogue carries (%d)" % passed)


func _test_the_record_still_has_to_match(t) -> void:
	var state := _state()
	var id := _first_passed(state)
	state.enacted_laws.clear()
	t.truth(", ".join(StateValidator.validate(state)).contains("no matching active law '%s'" % id), "an enactment with no law and no repeal is refused")

	state = _state()
	id = _first_passed(state)
	var forged := Law.from_dict(state.law_history[-1].to_dict())
	forged.status = "repealed"
	state.law_history.append(forged)
	t.truth(", ".join(StateValidator.validate(state)).contains("no matching history '%s'" % id), "a law in force after its repeal record is refused")

	state = _state()
	id = _first_passed(state)
	LawActionsScript.repeal(state, id)
	state.law_history[-1].votes_against += state.law_history[-1].votes_for
	state.law_history[-1].votes_for = 0
	t.truth(", ".join(StateValidator.validate(state)).contains("impossible enactment outcome"), "a repeal record must still show the vote that passed it")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_repeal(t)
	_test_loyalty_runs_backwards(t)
	_test_guards(t)
	_test_a_repeal_still_saves(t)
	_test_the_record_still_has_to_match(t)
	quit(t.finish())
