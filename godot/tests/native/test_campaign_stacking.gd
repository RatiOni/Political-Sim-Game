extends SceneTree

## A regional campaign and a national platform campaign in the same month must
## not both credit credibility and pledge progress.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const BILL := "minimum_wage_act"

func _initialize() -> void:
	var t := T.new()
	var base := _opposition()
	var region_id: String = base.regions.keys().filter(func(id): return Elections.access(base.regions[id]) > 0.0)[0]

	# Regional alone: local support moves, credibility and the pledge do not.
	var regional := _opposition()
	var cred := regional.opposition.credibility
	var local_before := float(Elections.local_support(regional, regional.regions[region_id]).get(regional.player.faction_id, 0.0))
	t.truth(DomesticPoliticsActions.act(regional, "campaign", {"region_id": region_id}).ok, "regional campaign runs alone")
	t.truth(float(Elections.local_support(regional, regional.regions[region_id]).get(regional.player.faction_id, 0.0)) > local_before,
		"regional campaign still raises local support")
	t.equal(regional.opposition.credibility, cred, "regional campaign leaves credibility alone")
	t.equal(int(regional.opposition.pledge_for(BILL).campaigns), 0, "regional campaign leaves pledge progress alone")

	# National alone: credibility and pledge progress move by the engine's own figure.
	var national := _opposition()
	cred = national.opposition.credibility
	var fx := OppositionActions._campaign_fx(national, BILL)
	t.truth(OppositionActions.campaign(national, BILL).ok, "national campaign runs alone")
	var national_gain := national.opposition.credibility - cred
	t.truth(national_gain > 0.0, "national campaign raises credibility")
	t.near(national_gain, float(fx["credibility"]), 0.000001, "national credibility gain is the computed figure")
	t.equal(int(national.opposition.pledge_for(BILL).campaigns), 1, "national campaign advances the pledge once")

	# Both in one month: exactly the national credit, once.
	var both := _opposition()
	cred = both.opposition.credibility
	t.truth(OppositionActions.campaign(both, BILL).ok, "national campaign runs in the shared month")
	t.truth(DomesticPoliticsActions.act(both, "campaign", {"region_id": region_id}).ok, "regional campaign runs in the shared month")
	t.near(both.opposition.credibility - cred, national_gain, 0.000001, "doing both does not double-count credibility")
	t.equal(int(both.opposition.pledge_for(BILL).campaigns), 1, "doing both advances the pledge once")
	quit(t.finish())

func _opposition() -> GameState:
	var state: GameState = Fixtures._state("opposition")
	state.player.political_capital = 100.0
	var added := OppositionActions.add_pledge(state, BILL)
	assert(added.ok, "fixture pledge: %s" % added)
	DomesticPoliticsActions.act(state, "priority", {"bill_id": BILL})
	return state
