extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Polls = preload("res://tests/native/test_polls.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

## A poor government mostly loses its first election: the bar this file held
## from 47895e7 until the budget vote went (8453993).
const POOR_CEILING := 0.35
## A government that cuts spending by this much every October.
const CUTS := -0.15


static func ruling_share(policy_step: float, able: bool, scale: float, seeds: Array = [11, 22, 33, 44, 55, 66]) -> float:
	PollsSim.record_scale = scale
	var total := 0.0
	var n := 0
	for seed in seeds:
		var state := Polls._state("government", seed)
		if able:
			for m in state.ministers:
				m.competence = 0.95
				m.loyalty = 0.95
				m.trait_id = "technocrat"
		for _m in range(Elections.TERM_MONTHS):
			Polls.budget_policy(state, policy_step)
			Polls.ordinary_programme(state)
			NativeGameScript.next_month(state)
		var r: ElectionResult = state.election_history[-1]
		total += float(r.vote_share[state.player.faction_id])
		n += 1
	PollsSim.record_scale = 1.0
	return total / n


## Polls.first_election with the programme optional: a present player who answers
## situations, keeping or losing office at the first election, over the calibration seeds.
static func first_kept(step: float, legislates: bool) -> Dictionary:
	var out := {"held": 0, "kept": 0}
	for seed in Polls.CALIBRATION_SEEDS:
		var state := Polls._state("government", seed)
		var ruling := state.ruling_faction_id
		for _m in range(Elections.TERM_MONTHS):
			Polls.budget_policy(state, step)
			if legislates:
				Polls.ordinary_programme(state)
			Polls.present_month(state)
		out["held"] += 1
		out["kept"] += 1 if state.ruling_faction_id == ruling else 0
	return out


static func _rate(out: Dictionary) -> float:
	return float(out["kept"]) / maxf(1.0, float(out["held"]))


func _test_an_ordinary_government_can_win_a_poor_one_mostly_loses(t) -> void:
	var ordinary: Dictionary = Polls.first_election("government", 0.0, false)
	var poor := first_kept(CUTS, false)
	var floor_rate := float(Polls.FIRST_TERM_STEADY_RULING["floor"])
	print("first election kept: ordinary %d of %d (%.2f), poor %d of %d (%.2f)" % [
		ordinary["kept"], ordinary["held"], _rate(ordinary), poor["kept"], poor["held"], _rate(poor)])
	t.truth(_rate(ordinary) >= floor_rate, "an ordinary programme government keeps office at the first election at least %.0f%% of the time (%d of %d)" \
		% [floor_rate * 100.0, ordinary["kept"], ordinary["held"]])
	t.truth(_rate(poor) <= POOR_CEILING, "one that passes nothing and cuts every year mostly loses (%d of %d)" % [poor["kept"], poor["held"]])
	t.truth(_rate(poor) < _rate(ordinary), "so the record, not the seed, decides it")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_an_ordinary_government_can_win_a_poor_one_mostly_loses(t)
	quit(t.finish())
