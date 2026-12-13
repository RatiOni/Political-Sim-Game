extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	return state


static func _wing(state: GameState, id: String) -> Faction.Wing:
	for f in state.country.factions:
		for w in f.wings:
			if w.id == id:
				return w
	return null


static func _loyalties(state: GameState) -> Dictionary:
	var out := {}
	for f in state.country.factions:
		for w in f.wings:
			out[w.id] = w.loyalty
	return out


## Drags `id` to `share` and eases for `months` budget months.
static func _drive(state: GameState, id: String, share: float, months: int, locks: Dictionary = {}) -> void:
	var b := state.active_budget
	b.targets = BudgetSimScript.with_target(b.targets, locks, id, share)
	for i in months:
		BudgetSimScript.monthly(state)


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()

	# Hands off: twelve months of play move no loyalty.
	var idle := _state(content)
	var start := _loyalties(idle)
	for i in 12:
		NativeGameScript.close_month(idle)
	t.equal(_loyalties(idle), start, "hands-off play changes no loyalty over 12 months")

	# A 40 percent cut to Defence costs the Line, and not the shop floor.
	var cut := _state(content)
	var before := _loyalties(cut)
	_drive(cut, "defence", 0.15 * 0.6, 1)
	var pain := BudgetPushback.pain(cut, "nc_line")
	t.truth(pain > 0.0, "the Line is in pain after a Defence cut")
	t.near(_wing(cut, "nc_line").loyalty, float(before["nc_line"]) - BudgetPushback.RATE * pain, 1e-9, "its loyalty falls by the rate times the pain")
	t.truth(_wing(cut, "wf_shopfloor").loyalty >= float(before["wf_shopfloor"]) - 1e-12, "the shop floor loses nothing")
	var one_month := float(before["nc_line"]) - _wing(cut, "nc_line").loyalty
	_drive(cut, "defence", 0.15 * 0.6, 1)
	t.truth(float(before["nc_line"]) - _wing(cut, "nc_line").loyalty > one_month, "and it keeps falling each month")

	# Inside the dead band nothing happens.
	var small := _state(content)
	var small_before := _loyalties(small)
	_drive(small, "defence", 0.15 * 0.97, 3)
	t.equal(_loyalties(small), small_before, "a 3 percent trim is inside the dead band")

	# Funding a line well above its reference returns half-speed.
	var raised := _state(content)
	_wing(raised, "nc_line").loyalty = 0.2
	_drive(raised, "defence", 0.15 * 1.5, 1)
	var gain := BudgetPushback.gain(raised, "nc_line")
	t.truth(gain > 0.0, "the Line is pleased by a Defence raise")
	t.near(_wing(raised, "nc_line").loyalty, 0.2 + BudgetPushback.RECOVERY * BudgetPushback.RATE * gain, 1e-9, "and recovers at the recovery fraction of the rate")
	t.truth(BudgetPushback.RECOVERY < 1.0, "recovery is slower than loss")

	# The floor holds, and a bloc already below it is not pushed lower.
	var floored := _state(content)
	_wing(floored, "nc_line").loyalty = BudgetPushback.FLOOR + 0.001
	_drive(floored, "defence", 0.05, 6, {"police": true})
	t.near(_wing(floored, "nc_line").loyalty, BudgetPushback.FLOOR, 1e-9, "pushback stops at the floor")
	var low := _state(content)
	_wing(low, "nc_line").loyalty = -0.5
	_drive(low, "defence", 0.05, 3, {"police": true})
	t.near(_wing(low, "nc_line").loyalty, -0.5, 1e-9, "a bloc already below the floor is left alone")

	# The opposition's blocs feel it too.
	var opposed := _state(content)
	opposed.player.in_government = false
	var opp_before := _loyalties(opposed)
	_drive(opposed, "defence", 0.15 * 0.6, 1)
	t.truth(_wing(opposed, "nc_line").loyalty < float(opp_before["nc_line"]), "pushback works the same out of government")

	# Nothing is drawn from the generator.
	var rng_state := cut.rng.to_dict()
	BudgetPushback.monthly(cut)
	t.equal(cut.rng.to_dict(), rng_state, "no state.rng draw")
	quit(t.finish())
