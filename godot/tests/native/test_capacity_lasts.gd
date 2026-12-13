extends SceneTree

## Review S4: the customs audit and the lawyer background used to write
## bureaucratic_capacity directly, which every month close recomputes from its
## base and modifiers. Each is now a modifier, so it survives the close.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NG = preload("res://scripts/native/native_game.gd")


func _campaign(content: Dictionary, background := "none") -> GameState:
	var s: GameState = GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": background,
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	s.player.political_capital = 200.0
	NG.close_month(s)
	return s


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var plain := _campaign(content)
	var audited := _campaign(content)
	var took := MonthlyMoves.take(audited, "corruption_audit", true)
	t.truth(took.get("ok", false), "the audit is taken: %s" % took)
	# Its effect lands when the report comes in (the move_reports beat).
	MonthlyMoves.report(audited, {"id": "corruption_audit", "gov": true})
	t.truth(audited.country.bureaucratic_capacity > plain.country.bureaucratic_capacity, "the report raises capacity at once")
	NG.close_month(plain)
	NG.close_month(audited)
	t.truth(audited.country.bureaucratic_capacity > plain.country.bureaucratic_capacity + 0.005,
		"the audit's capacity survives a month close (%.4f vs %.4f)" % [audited.country.bureaucratic_capacity, plain.country.bureaucratic_capacity])
	for i in 12:
		NG.close_month(plain)
		NG.close_month(audited)
	t.near(audited.country.bureaucratic_capacity, plain.country.bureaucratic_capacity, 0.002, "and fades once its hold is over")

	var lawyer := _campaign(content, "lawyer")
	var none := _campaign(content)
	t.truth(lawyer.country.bureaucratic_capacity > none.country.bureaucratic_capacity + 0.03,
		"the lawyer's capacity survives the first close (%.4f vs %.4f)" % [lawyer.country.bureaucratic_capacity, none.country.bureaucratic_capacity])
	for i in 24:
		NG.close_month(lawyer)
		NG.close_month(none)
	t.truth(lawyer.country.bureaucratic_capacity > none.country.bureaucratic_capacity + 0.03, "and lasts: it is the leader's own trait")
	quit(t.finish())
