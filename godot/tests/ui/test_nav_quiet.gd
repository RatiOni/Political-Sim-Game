extends SceneTree

## Every day the header used to strip and re-add the nav buttons' colour and
## stylebox overrides. The cell skin only reclaims them before the next frame,
## so the stock button showed for one frame: the header flickered daily and
## each refresh recomputed the theme. The open desk's entry is now lit with
## the "active" meta the skin already reads, and a refresh leaves themes alone.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const NAV := {"BudgetButton": "budget", "LegislationButton": "legislation",
	"DiplomacyButton": "diplomacy", "WorldButton": "world", "RecordsButton": "records"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_nav_quiet")
	var app: Node = await h.fresh()
	await h.frames(4)

	var changes := [0]
	for name in NAV:
		(app.find_child(name, true, false) as Control).theme_changed.connect(func() -> void: changes[0] += 1)
	for _i in 3:
		app._refresh_controls()
	await h.frames(2)
	t.equal(changes[0], 0, "a refresh with no desk change leaves the nav buttons' theme alone")

	await app._go_to_desk("budget")
	await h.frames(2)
	for name in NAV:
		var lit: bool = (app.find_child(name, true, false) as Button).get_meta("active", false)
		t.equal(lit, name == "BudgetButton", "%s is lit only while its desk is open" % name)
	changes[0] = 0
	for _i in 3:
		app._refresh_controls()
	await h.frames(2)
	t.equal(changes[0], 0, "and refreshing beside an open desk does not touch them either")
	for name in NAV:
		t.truth(ButtonSkin.is_here(app.find_child(name, true, false)) == (name == "BudgetButton"), "%s is drawn as where you are only while its desk is open" % name)
	await app._go_to_desk("world")
	await h.frames(2)
	t.truth(ButtonSkin.is_here(app.find_child("WorldButton", true, false)), "World affairs marks its open desk too (it never did)")
	await app._go_to_desk("cabinet")
	await h.frames(2)
	t.truth(ButtonSkin.is_here(app.find_child("LegislationButton", true, false)), "and the Cabinet is inside Legislation")
	await app._go_to_desk("budget")
	await h.frames(2)
	await app._go_to_desk("budget")
	await h.frames(2)
	t.truth(not (app.find_child("BudgetButton", true, false) as Button).get_meta("active", false), "closing the desk unlights it")
	h.finish()
	quit(t.finish())
