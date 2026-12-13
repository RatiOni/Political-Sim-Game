extends SceneTree

## Representation promises go only to coalition parties, and government-only
## promises lapse (no verdict) when the player leaves office.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")

func _initialize() -> void:
	var t := T.new()
	_test_representation_offer(t)
	_test_lapse(t)
	quit(t.finish())

func _party_cp(state: GameState, faction_id: String) -> Dictionary:
	return DomesticPolitics.counterpart(state, "party:" + faction_id)

func _has_representation(state: GameState, faction_id: String) -> bool:
	return DomesticPolitics.offers(state, _party_cp(state, faction_id)).any(
		func(o: Dictionary) -> bool: return String(o.kind) == "representation")

func _test_representation_offer(t) -> void:
	var state: GameState = Fixtures._state("government")
	var partner: Faction = null
	var outsider: Faction = null
	for f in state.country.factions:
		if f.id == state.player.faction_id:
			continue
		if partner == null:
			partner = f
		elif outsider == null:
			outsider = f
	partner.in_coalition = true
	outsider.in_coalition = false
	state.ministers = state.ministers.filter(func(m: Minister) -> bool: return m.faction_id != partner.id and m.faction_id != outsider.id)
	t.truth(_has_representation(state, partner.id), "a coalition party without a minister is offered representation")
	t.truth(not _has_representation(state, outsider.id), "a non-coalition party is not offered representation")

func _make_budget_promise(state: GameState) -> Dictionary:
	var cp: Dictionary = DomesticPolitics.read_model(state).counterparts[0]
	var offer: Dictionary = cp.offers.filter(func(o): return o.kind == "budget")[0]
	t_ok = DomesticPoliticsActions.act(state, "promise", {"counterpart_id": cp.id, "offer_id": offer.id}).ok
	return state.domestic.promises[-1]

var t_ok := false

func _test_lapse(t) -> void:
	# Leaving office: the promise lapses with no loyalty or approval cost.
	var left: GameState = Fixtures._state()
	var lp := _make_budget_promise(left)
	t.truth(t_ok, "a budget promise is made in government")
	var lf := Elections._faction(left, String(DomesticPolitics.counterpart(left, String(lp.counterpart_id)).faction_id))
	var loyalty := lf.loyalty
	var approval := left.player.approval
	OppositionSim.leave_office(left)
	left.turn = int(lp.due_turn)
	left.active_budget.allocations[String(lp.target)] = 0.0
	DomesticPolitics.monthly(left)
	t.equal(String(lp.status), "lapsed", "leaving office lapses a government-only promise")
	t.equal(lf.loyalty, loyalty, "a lapsed promise costs no loyalty")
	t.equal(left.player.approval, approval, "a lapsed promise costs no approval")
	var promise_errors: Array = Array(StateValidator.validate(left)).filter(func(e) -> bool: return String(e).contains("domestic promise"))
	t.truth(promise_errors.is_empty(), "a lapsed promise validates: %s" % [promise_errors])
	# Staying in office and missing the target: a real break still breaks.
	var stayed: GameState = Fixtures._state()
	var sp := _make_budget_promise(stayed)
	var sf := Elections._faction(stayed, String(DomesticPolitics.counterpart(stayed, String(sp.counterpart_id)).faction_id))
	loyalty = sf.loyalty
	stayed.turn = int(sp.due_turn)
	stayed.active_budget.allocations[String(sp.target)] = 0.0
	DomesticPolitics.monthly(stayed)
	t.equal(String(sp.status), "broken", "an undelivered promise in office still breaks")
	t.near(sf.loyalty, clampf(loyalty + DomesticPolitics.BROKEN_LOYALTY, -1.0, 1.0), 0.000001, "a break still costs the computed loyalty")
