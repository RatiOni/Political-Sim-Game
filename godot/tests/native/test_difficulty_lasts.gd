extends SceneTree

## Review S3: difficulty and background are not wiped by the first month close.
## Their economic deltas fade over CampaignSetup.FADE_MONTHS; Normal (all zeros)
## adds nothing, so a Normal campaign is unchanged.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NG = preload("res://scripts/native/native_game.gd")


func _run(content: Dictionary, difficulty: String, background := "none") -> Dictionary:
	var s: GameState = GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": background,
		"difficulty_id": difficulty, "opening_role": "contextual", "seed": 424242})
	var at := {"modifiers": s.modifiers.size()}
	for m in range(1, 49):
		NG.close_month(s)
		if m in [1, 24, 48]:
			var e := s.country.economy
			at[m] = {"growth": e.growth_rate, "inflation": e.inflation, "unemployment": e.unemployment,
				"debt": e.public_debt_pct, "approval": s.player.approval}
	return at


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var easy := _run(content, "easy")
	var hard := _run(content, "hard")
	var normal := _run(content, "normal")
	t.equal(normal.modifiers, GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242}).modifiers.size(), "Normal adds no modifier")
	t.truth(easy.modifiers > normal.modifiers and hard.modifiers > normal.modifiers, "Easy and Hard each add their fading modifiers")
	t.truth(hard[1].growth < easy[1].growth - 0.01, "month 1: Hard grows slower than Easy (%.3f vs %.3f)" % [hard[1].growth, easy[1].growth])
	t.truth(hard[1].unemployment > easy[1].unemployment + 0.02, "month 1: Hard has more jobless (%.3f vs %.3f)" % [hard[1].unemployment, easy[1].unemployment])
	for m in [24, 48]:
		t.truth(hard[m].debt > easy[m].debt + 0.1, "month %d: Hard carries more debt (%.2f vs %.2f)" % [m, hard[m].debt, easy[m].debt])
		t.truth(hard[m].approval < easy[m].approval, "month %d: Hard is less popular (%.3f vs %.3f)" % [m, hard[m].approval, easy[m].approval])
		t.truth(hard[m].unemployment > easy[m].unemployment, "month %d: Hard has more jobless (%.3f vs %.3f)" % [m, hard[m].unemployment, easy[m].unemployment])
	var economist := _run(content, "normal", "economist")
	t.truth(economist[1].growth > normal[1].growth, "the economist's growth survives the first close (%.4f vs %.4f)" % [economist[1].growth, normal[1].growth])
	quit(t.finish())
