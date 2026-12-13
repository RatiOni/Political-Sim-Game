extends SceneTree

## Design rule: a law's share counts only the regions
## the state controls. Vetrenka under separatists is left out of the share;
## once the state holds it again, it counts (and pulls the share down while
## the law has not reached it yet).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LAW := "minimum_wage_act"


func _enacted() -> GameState:
	var s: GameState = Fixtures._state("government", 818181)
	Fixtures._make_landslide(s, s.player.faction_id)
	s.player.political_capital = 120.0
	HouseholdsSim.ensure_households(s)
	LawActions.propose(s, LAW)
	LawActions.vote(s)
	for i in 5:
		NativeGameScript.close_month(s)
	return s


## The share over controlled regions only, worked by hand from the per-region
## readings the law exposes.
func _controlled_average(s: GameState) -> float:
	var total := 0.0
	var weight := 0.0
	var defs := LawDelivery._wage_definitions()
	var regions := LawDelivery.by_region(s, LAW)
	for id in regions:
		if not LawDelivery.controlled(s, String(id)):
			continue
		var covered := 0.0
		for h: HouseholdGroupState in s.households.values():
			if h.region_id == String(id):
				covered += h.population_share * PolicyConsequences.wage_coverage(defs.get(h.group_id, {}))
		var w := RegionsSim.population_weight(s, String(id)) * covered
		total += w * float(regions[id])
		weight += w
	return total / weight


func _test_separatist_region_is_left_out(t) -> void:
	var s := _enacted()
	var v: RegionState = s.regions["vetrenka"]
	t.equal(v.control, "separatist", "Vetrenka starts outside state control")
	t.truth(not LawDelivery.controlled(s, "vetrenka"), "so it is not a controlled region")
	var share := LawDelivery.share(s, LAW)
	t.truth(share > 0.0, "the law is reaching people (%.3f)" % share)
	t.near(share, _controlled_average(s), 1e-6, "the share is the controlled regions' average, Vetrenka left out")
	t.equal(float(LawDelivery.by_region(s, LAW)["vetrenka"]), 0.0, "Vetrenka itself still reads nothing delivered")


func _test_controlled_region_counts(t) -> void:
	var s := _enacted()
	var before := LawDelivery.share(s, LAW)
	var v: RegionState = s.regions["vetrenka"]
	v.control = "state"
	v.state_reach = 0.0
	t.truth(LawDelivery.controlled(s, "vetrenka"), "a retaken Vetrenka is controlled")
	var after := LawDelivery.share(s, LAW)
	t.truth(after < before, "and, reached by nothing yet, it now counts against the share (%.3f < %.3f)" % [after, before])
	t.near(after, _controlled_average(s), 1e-6, "the share is still the controlled regions' average")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_separatist_region_is_left_out(t)
	_test_controlled_region_counts(t)
	quit(t.finish())
