extends SceneTree

## The lines a player reads every month have four or more wordings, and the
## three great powers speak in their own voice (18 November review, W10).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MONTHLY := ["digest_approval_up", "digest_approval_down", "digest_stability_up", "digest_stability_down",
	"digest_ministry_up", "digest_ministry_down", "digest_region_up", "digest_region_down",
	"digest_household_worse", "digest_household_better", "digest_budget_worse", "digest_budget_better",
	"sanctions_imposed", "sanctions_lifted", "summit", "defense_pact", "world_axis", "world_feud",
	"law_repealed", "vote_rebellion", "leader_statement"]
const HEADLINES := ["situation", "situation_resolved", "situation_lapsed", "economy_move",
	"vote_passed", "law_repealed", "world_responds",
	"power_improve", "power_pressure", "power_sanction", "sanctions_imposed", "summit", "world_condemn", "world_deepen"]
const VOICES := ["krasova", "solheim", "columbria"]
const KEYS := ["improve", "pressure", "sanction", "destabilise", "guarantee", "condemned", "sanctioned",
	"betrayed", "summit", "signed", "lent", "welcomes"]


static func _thin(pools: Dictionary, keys: Array, floor: int) -> Array:
	var out := []
	for key in keys:
		if (pools.get(key, []) as Array).size() < floor:
			out.append(key)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var statements := LeaderSim.statements()
	t.equal(_thin(Voice.templates(), MONTHLY, 4), [], "monthly and diplomatic dispatches have four wordings")
	t.equal(_thin(Press.headlines(), HEADLINES, 4), [], "repeatable headlines have four wordings")
	var missing := []
	for country in VOICES:
		for key in KEYS:
			if (statements.get("%s_%s" % [key, country], []) as Array).size() < 3:
				missing.append("%s_%s" % [key, country])
	t.equal(missing, [], "Krasova, Solheim and Columbria have their own lines")
	var dead := []
	for key in ["exec_order", "address_reassuring", "vote_reaction_pleased", "background_move", "modifier_expired"]:
		if Voice.templates().has(key) or Press.headlines().has(key):
			dead.append(key)
	t.equal(dead, [], "pools for mechanics the game lacks are gone (W11)")
	var no_subject := []
	for key in ["rival_jibe", "rival_jibe_sharp", "rival_jibe_bitter"]:
		var pool: Array = Voice.templates().get(key, [])
		if pool.size() < 4 or not pool.all(func(l: String) -> bool: return l.contains("{subject}")):
			no_subject.append(key)
	t.equal(no_subject, [], "the three rival jibe tiers name their subject in every line")
	t.equal(_thin({"a": ["x"]}, ["a"], 4), ["a"], "and a thin pool is caught")
	quit(t.finish())
