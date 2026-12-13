extends SceneTree
## Trail slice 2, S2-1: a regional programme is a commitment. Its claim is the
## preview the player saw; it delivers month by month at the quality it was
## promised; a stall or a weakened ministry shows; it is judged at its end.

const T = preload("res://scripts/native/testing/test_support.gd")
const P = preload("res://tests/native/test_regional_program_actions.gd")

const REGION := "anera"
const PROGRAMME := "public_works"


func _initialize() -> void:
	var t := T.new()
	_opens(t)
	_kept_and_weakened(t)
	_stalls(t)
	_vanishes(t)
	quit(t.finish())


static func _started(content: Dictionary) -> GameState:
	var state := P._state(content)
	RegionalProgramActions.start(state, REGION, PROGRAMME, content)
	return state


static func _month(state: GameState) -> void:
	state.turn += 1
	RegionsSim.simulate(state)
	Trail.monthly(state)


func _opens(t) -> void:
	var content := ContentRepository.load_all()
	var state := P._state(content)
	var shown: Array = []
	for o in RegionalProgramActions.options_for(state, REGION, content):
		if String(o["id"]) == PROGRAMME:
			shown = o["effects_preview"]
	RegionalProgramActions.start(state, REGION, PROGRAMME, content)
	var row: Dictionary = state.trail.records[-1]
	t.equal(String(row.kind), "programme", "starting a programme opens a commitment")
	t.equal(row.claim.preview, shown, "whose claim is the preview the player saw")
	t.equal(int(row.claim.review_turn), state.turn + state.regional_programs[-1].duration, "judged when the programme should finish")
	t.truth(row.claim.who.any(func(w: Dictionary) -> bool: return String(w.kind) == "region" and String(w.id) == REGION), "naming its region")
	var refused := P._state(content)
	var count := refused.trail.records.size()
	RegionalProgramActions.start(refused, REGION, "customs_enforcement", content)
	t.equal(refused.trail.records.size(), count, "a refused start opens nothing")


## A programme run start to finish by a minister of the given quality.
static func _run(content: Dictionary, competence: float, loyalty: float) -> Dictionary:
	var state := P._state(content)
	var portfolio := String(RegionsSim._program_definitions()[PROGRAMME]["portfolio"])
	RegionalProgramActions.start(state, REGION, PROGRAMME, content)
	# Set after the start: a weak minister also shrinks capacity and would refuse it.
	for m in state.ministers:
		if m.portfolio == portfolio:
			m.competence = competence
			m.loyalty = loyalty
	for i in state.regional_programs[-1].duration:
		_month(state)
	return state.trail.records.filter(func(r: Dictionary) -> bool: return String(r.kind) == "programme")[0]


func _kept_and_weakened(t) -> void:
	var content := ContentRepository.load_all()
	var strong := _run(content, 0.95, 0.95)
	var weak := _run(content, 0.15, 0.2)
	var portfolio := String(RegionsSim._program_definitions()[PROGRAMME]["portfolio"])
	t.near(float(strong.claim.up_to), RegionsSim._delivery_ceiling(P._state(content), portfolio), 1e-9, "the claim says how far a perfect minister could take it")
	t.truth(float(strong.reading.share) > float(weak.reading.share), "a strong ministry reaches a higher share than a weak one over the same months (%.2f vs %.2f)" % [float(strong.reading.share), float(weak.reading.share)])
	t.equal(String(strong.status), "kept", "the strong one is kept (%.2f of what was achievable)" % Trail.measured(strong))
	t.truth(String(weak.status) != "kept", "the weak one is not (%s, %.2f of what was achievable)" % [weak.status, Trail.measured(weak)])
	t.equal(String(weak.reviews[0].verdict), Trail.verdict_for(float(weak.reviews[0].measured)), "each is judged on what it delivered against what was achievable (%s)" % weak.reviews[0].verdict)
	# A ministry that loses its minister after the start delivers less than one that keeps it.
	var steady := _started(content)
	var weakened := _started(content)
	weakened.ministers = weakened.ministers.filter(func(m: Minister) -> bool: return m.portfolio != portfolio)
	for i in steady.regional_programs[-1].duration:
		_month(steady)
		_month(weakened)
	var a: Dictionary = steady.trail.records.filter(func(r: Dictionary) -> bool: return String(r.kind) == "programme")[0]
	var b: Dictionary = weakened.trail.records.filter(func(r: Dictionary) -> bool: return String(r.kind) == "programme")[0]
	t.truth(float(b.reading.share) < float(a.reading.share), "losing the minister after the start delivers less (%.2f vs %.2f)" % [float(b.reading.share), float(a.reading.share)])


func _stalls(t) -> void:
	var content := ContentRepository.load_all()
	var state := _started(content)
	_month(state)
	var row: Dictionary = state.trail.records[-1]
	var share := float(row.reading.share)
	t.truth(share > 0.0, "a governed region gets its first month's share")
	(state.regions[REGION] as RegionState).control = "separatist"
	_month(state)
	_month(state)
	t.near(float(row.reading.share), share, 1e-9, "a region the state does not govern stalls the programme")


func _vanishes(t) -> void:
	var content := ContentRepository.load_all()
	var state := _started(content)
	_month(state)
	var row: Dictionary = state.trail.records[-1]
	state.regional_programs.clear()
	_month(state)
	t.equal(String(row.status), "broken", "a programme gone before it finished is broken")
	t.truth(int(row.settled_turn) == state.turn, "on the month it went")
	var old := GameState.from_dict(state.to_dict())
	t.equal(old.trail.records.size(), state.trail.records.size(), "programme rows survive a reload")
