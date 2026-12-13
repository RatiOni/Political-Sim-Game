extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")

const IDS := ["state_administration", "foreign_affairs", "courts", "police", "defence",
	"infrastructure", "industry_and_jobs", "education", "healthcare", "pensions",
	"social_support", "regional_development"]
## Each portfolio's share before the rebuild: the opening game must fund it identically.
const OLD_PORTFOLIO_SHARES := {"Interior": 0.08, "Foreign Affairs": 0.04, "Justice": 0.07,
	"Defense": 0.15, "Economy": 0.21, "Finance": 0.45}
## Authored inputs of the welfare split (see the plan's "The numbers").
const REACH := {
	"healthcare": {"urban_workers": 0.5, "salaried_middle": 0.5, "small_business": 0.4,
		"rural_households": 0.6, "pensioners": 1.0, "insecure_households": 0.8},
	"pensions": {"pensioners": 1.0},
	"social_support": {"urban_workers": 0.15, "salaried_middle": 0.05, "small_business": 0.05,
		"rural_households": 0.2, "insecure_households": 1.0},
}


static func _national_group_shares(content: Dictionary) -> Dictionary:
	var shares: Dictionary = content["catalogs"]["household_groups"]["regional_shares"]
	var profiles: Dictionary = content["catalogs"]["regions_and_programs"]["region_profiles"]
	var out := {}
	for region_id in shares:
		var weight := float(profiles[region_id]["population_weight"])
		for group_id in shares[region_id]:
			out[group_id] = float(out.get(group_id, 0.0)) + weight * float(shares[region_id][group_id])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	var lines := BudgetSimScript.lines()
	t.equal(BudgetSimScript.line_ids(), IDS, "twelve lines, in the intended order")
	t.truth(not (content["catalogs"]["budget"] as Dictionary).has("adjustments"), "the old +/-15% steps are gone")

	var share := BudgetSimScript.start_shares()
	var total := 0.0
	var by_portfolio := {}
	for line: Dictionary in lines:
		total += float(line["share"])
		by_portfolio[line["portfolio"]] = float(by_portfolio.get(line["portfolio"], 0.0)) + float(line["share"])
		t.truth(String(line["name"]) != "" and String(line["body"]) != "", "%s has a name and a body" % line["id"])
	t.near(total, 1.0, 1e-9, "the starting split adds to 100%")
	for portfolio in OLD_PORTFOLIO_SHARES:
		t.near(float(by_portfolio[portfolio]), float(OLD_PORTFOLIO_SHARES[portfolio]), 1e-9,
			"%s is funded exactly as before" % portfolio)
	t.near(share["healthcare"] + share["pensions"] + share["social_support"], 0.29, 1e-9, "Health and Welfare is split whole")
	t.near(share["courts"] + share["police"], 0.07, 1e-9, "Justice and Policing is split whole")
	t.near(share["infrastructure"] + share["industry_and_jobs"] + share["regional_development"], 0.21, 1e-9,
		"Regional Development is carved from Infrastructure and Industry, not added")

	var head_cost := {"healthcare": 1.0, "pensions": BudgetSimScript.PENSION_HEAD_COST, "social_support": 1.0}
	var groups := _national_group_shares(content)
	var mass := {}
	var mass_total := 0.0
	for line_id in REACH:
		var m := 0.0
		for group_id in REACH[line_id]:
			m += float(groups[group_id]) * float(REACH[line_id][group_id])
		mass[line_id] = m * float(head_cost[line_id])
		mass_total += mass[line_id]
	for line_id in REACH:
		t.near(float(share[line_id]), 0.29 * float(mass[line_id]) / mass_total, 0.002,
			"%s follows the household data" % line_id)
	t.near(float(share["regional_development"]), 0.21 * float(groups["rural_households"]), 0.002,
		"Regional Development is the rural share of the pair it was carved from")
	quit(t.finish())
