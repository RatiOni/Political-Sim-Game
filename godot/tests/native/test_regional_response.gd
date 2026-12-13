extends SceneTree
## A delivered programme credits the governing
## party's local support in its region a little, and the credit fades back.

const T = preload("res://scripts/native/testing/test_support.gd")
const P = preload("res://tests/native/test_regional_program_actions.gd")

const REGION := "anera"


func _initialize() -> void:
	var t := T.new()
	var content := ContentRepository.load_all()
	for governing in [true, false]:
		var state := P._state(content)
		RegionalProgramActions.start(state, REGION, "public_works", content)
		state.player.in_government = governing
		for i in state.regional_programs[-1].duration:
			state.turn += 1
			RegionsSim._fade_credit(state)
			RegionsSim._advance_programs(state, RegionsSim._region_profiles(), RegionsSim._program_definitions())
		var credit := float(state.campaign_meta.get(RegionsSim.CREDIT_KEY, {}).get(REGION, {}).get("amount", 0.0))
		if governing:
			t.truth(credit > 0.0 and credit <= RegionsSim.PROGRAMME_SUPPORT_CREDIT * 1.25, "in government, the delivered programme leaves a bounded credit (%.4f)" % credit)
			for i in int(RegionsSim.CREDIT_FADE_MONTHS):
				RegionsSim._fade_credit(state)
			var left := float(state.campaign_meta.get(RegionsSim.CREDIT_KEY, {}).get(REGION, {}).get("amount", 0.0))
			t.truth(left < credit * 0.5, "and it fades over a term (%.4f left)" % left)
		else:
			t.equal(credit, 0.0, "out of office, nothing is credited")
	var cap := cap_holds()
	t.near(float(cap[0]), float(cap[1]), 1e-9, "however many programmes run in a region, its standing credit stops at the cap")
	quit(t.finish())


## Back-to-back programmes in one region stop at the cap.
static func cap_holds() -> Array:
	var state := P._state(ContentRepository.load_all())
	state.player.in_government = true
	var region: RegionState = state.regions[REGION]
	for i in 200:
		RegionsSim._credit(state, region, 0.01)
	return [float(state.campaign_meta[RegionsSim.CREDIT_KEY][REGION].amount), RegionsSim.CREDIT_CAP]
