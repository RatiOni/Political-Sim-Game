extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetActionsScript = preload("res://scripts/native/actions/budget_actions.gd")
const ParliamentaryVoteScript = preload("res://scripts/native/sim/parliamentary_vote.gd")

const FIXED_SEED := 424242


static func _config(role: String = "contextual") -> Dictionary:
	return {
		"country_id": "ardenia",
		"background_id": "none",
		"difficulty_id": "normal",
		"opening_role": role,
		"seed": FIXED_SEED,
	}


static func _state(content: Dictionary, role: String = "contextual") -> GameState:
	return GameFactoryScript.new_campaign(content, _config(role))


static func _motion(ideology: Faction.Ideology, stakes: Dictionary = {}, lobbying: Dictionary = {}) -> Dictionary:
	return {
		"id": "test_motion",
		"ideology": ideology,
		"stakes": stakes,
		"lobbying_bonus": lobbying,
		"sponsor_id": "player_party",
		"player_faction_id": "player_party",
	}


static func _faction(id: String, seats: int, loyalty: float, wing_strengths: Array[float]) -> Faction:
	var faction := Faction.new()
	faction.id = id
	faction.name = id
	faction.seats = seats
	faction.loyalty = loyalty
	faction.power = 0.5
	faction.ideology = Faction.Ideology.new()
	for i in range(wing_strengths.size()):
		var wing := Faction.Wing.new()
		wing.id = "%s_w%s" % [id, i]
		wing.name = wing.id
		wing.ideology = Faction.Ideology.new()
		wing.strength = wing_strengths[i]
		wing.loyalty = 1.0
		faction.wings.append(wing)
	return faction


func _test_vote_kernel_boundaries_and_conservation(t) -> void:
	var ideology := Faction.Ideology.new()
	var a := _faction("player_party", 4, 1.0, [0.34, 0.33, 0.33])
	var b := _faction("opposition", 3, -1.0, [])
	var result: Dictionary = ParliamentaryVoteScript.project([a, b], _motion(ideology))
	t.equal(result["threshold"], 4, "seven seats require exactly four votes")
	t.equal(result["votes_for"], 4, "exact-majority support is counted")
	t.truth(result["passed"], "exact-majority passage is accepted")
	t.equal(int(result["votes_for"]) + int(result["votes_against"]), 7,
		"projection conserves every parliamentary seat")
	var a_breakdown: Dictionary = result["breakdown"][0]
	var split_total := 0
	for wing_row in a_breakdown["wings"]:
		split_total += int(wing_row["seats"])
	t.equal(split_total, a.seats, "largest-remainder wing split conserves faction seats")
	t.equal(a_breakdown["wings"][0]["seats"], 2, "largest remainder awards the tied extra seat deterministically")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content: Dictionary = ContentRepositoryScript.load_all()
	t.truth(not content.has("error"), "content loads for budget action tests")
	_test_vote_kernel_boundaries_and_conservation(t)
	quit(t.finish())
