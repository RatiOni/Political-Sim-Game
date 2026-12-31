extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")

func _initialize() -> void:
	var t := T.new()
	var state: GameState = Fixtures._state()
	var before := state.to_dict()
	var result: Dictionary = DomesticPoliticsActions.act(state, "campaign", {"region_id": "unknown"})
	t.truth(not result.ok, "unknown campaign region refuses")
	t.equal(state.to_dict(), before, "refused campaign is atomic")
	var region_id: String = state.regions.keys().filter(func(id): return Elections.access(state.regions[id]) > 0.0)[0]
	var old_credibility := state.opposition.credibility
	var old_pc := state.player.political_capital
	t.truth(DomesticPoliticsActions.act(state, "priority", {"bill_id": "minimum_wage_act"}).ok, "government chooses legislative priority")
	t.truth(DomesticPoliticsActions.act(state, "campaign", {"region_id": region_id}).ok, "regional campaign runs through production action")
	t.truth(state.player.political_capital < old_pc, "campaign spends political capital")
	t.equal(state.opposition.credibility, old_credibility, "government campaigning awards no opposition credibility")
	before = state.to_dict()
	t.truth(not DomesticPoliticsActions.act(state, "campaign", {"region_id": region_id}).ok, "second campaign this month refuses")
	t.equal(state.to_dict(), before, "monthly limit refusal is atomic")
	var sum := 0.0
	for support in state.regions[region_id].party_support.values():
		sum += float(support)
	t.near(sum, 1.0, 0.000001, "campaign leaves local support normalized")
	var model: Dictionary = DomesticPolitics.read_model(state)
	var cp: Dictionary = model.counterparts[0]
	t.truth(String(cp.name) != "", "counterpart has a persistent personal name")
	var offer: Dictionary = cp.offers.filter(func(o): return o.kind == "budget")[0]
	t.truth(DomesticPoliticsActions.act(state, "promise", {"counterpart_id": cp.id, "offer_id": offer.id}).ok, "specific actual-budget promise is negotiated")
	var promise: Dictionary = state.domestic.promises[-1]
	var f: Faction = Elections._faction(state, String(cp.faction_id))
	var loyalty := f.loyalty
	t.equal(String(promise.status), "open", "promise alone has no verdict")
	t.equal(f.loyalty, loyalty, "promise alone gives no loyalty")
	state.active_budget.allocations[String(promise.target)] = float(promise.threshold)
	for month in range(DomesticPolitics.REQUIRED_FUNDING_MONTHS):
		state.turn += 1
		DomesticPolitics.monthly(state)
		if month < DomesticPolitics.REQUIRED_FUNDING_MONTHS - 1:
			t.equal(String(promise.status), "open", "funding must be sustained before the promise is kept")
	t.equal(String(promise.status), "kept", "actual funding meets the promise")
	t.truth(f.loyalty > loyalty, "kept promise improves counterpart loyalty")
	loyalty = f.loyalty
	DomesticPolitics.monthly(state)
	t.equal(f.loyalty, loyalty, "promise consequence applies only once")
	var broken: GameState = Fixtures._state()
	var bcp: Dictionary = DomesticPolitics.read_model(broken).counterparts[0]
	var boffer: Dictionary = bcp.offers.filter(func(o): return o.kind == "budget")[0]
	DomesticPoliticsActions.act(broken, "promise", {"counterpart_id": bcp.id, "offer_id": boffer.id})
	var bp: Dictionary = broken.domestic.promises[-1]
	var bf: Faction = Elections._faction(broken, String(bcp.faction_id))
	loyalty = bf.loyalty
	broken.turn = int(bp.due_turn)
	broken.active_budget.allocations[String(bp.target)] = 0.0
	DomesticPolitics.monthly(broken)
	t.equal(String(bp.status), "broken", "undelivered actual funding breaks promise")
	t.truth(bf.loyalty < loyalty, "broken promise has opposite loyalty outcome")
	_test_formation(t)
	_test_consent(t)
	_test_a_promised_campaign_counts_the_pledge_button(t)
	quit(t.finish())

func _test_formation(t) -> void:
	var state: GameState = Fixtures._state("opposition")
	state.domestic.interactive_elections = true
	state.turn = 48
	# Equal regional/national weights make several majority combinations viable;
	# friendly loyalties keep consent (tested in _test_consent) out of the way.
	for f in state.country.factions:
		f.loyalty = maxf(f.loyalty, 0.2)
	for f in state.country.factions:
		f.support = 1.0 / state.country.factions.size()
		for region in state.regions.values():
			region.party_support[f.id] = f.support
			region.support_anchor[f.id] = f.support
	var result := Elections.hold(state, false)
	t.truth(not state.domestic.pending_formation.is_empty(), "interactive election leaves a pending choice")
	t.truth(result.coalition_faction_ids.is_empty(), "a pending result has no coalition until settled")
	var frozen := result.votes.duplicate()
	var history_size := state.election_history.size()
	Elections.hold(state, false)
	t.equal(state.election_history.size(), history_size, "repeated count does not add an election")
	t.equal(result.votes, frozen, "votes remain frozen during bargaining")
	var choices: Array = Elections.coalition_options(state).filter(func(o: Dictionary) -> bool: return o.willing)
	t.truth(choices.size() >= 2, "same result offers two willing player-led coalition choices")
	var restored := GameState.from_dict(state.to_dict())
	t.truth(restored != null and not restored.domestic.pending_formation.is_empty(), "pending formation survives save round trip")
	t.truth(StateValidator.validate(state).is_empty(), "a counted election awaiting coalition validates: %s" % [StateValidator.validate(state)])
	t.truth(restored != null and StateValidator.validate(restored).is_empty(), "a saved pending formation validates after restore")
	var selected: Array = choices[-1].faction_ids
	var outcome := Elections.settle(state, selected)
	t.truth(outcome.ok, "chosen majority settles")
	t.equal(result.coalition_faction_ids, selected, "result records the selected coalition")
	for f in state.country.factions:
		t.equal(f.in_coalition, selected.has(f.id), "taking office preserves selected coalition membership")
	var won := state.player.elections_won
	var pc := state.player.political_capital
	t.truth(not Elections.settle(state, selected).ok, "duplicate settlement refuses")
	t.equal(state.player.elections_won, won, "mandate awarded once")
	t.equal(state.player.political_capital, pc, "mandate capital awarded once")
	var other: Array = choices[0].faction_ids
	t.truth(Elections.settle(restored, other).ok, "same seats also settle a different valid coalition")
	t.equal(restored.election_history[-1].coalition_faction_ids, other, "alternative partners survive staffing")
	var decline: GameState = Fixtures._state("government")
	decline.domestic.interactive_elections = true
	Elections.hold(decline, false)
	t.truth(Elections.settle(decline, [], true).ok, "player may decline office")
	t.truth(not decline.player.in_government, "declining leaves player in opposition")
	t.truth(not Elections._faction(decline, decline.player.faction_id).in_coalition, "declining never props up rival government")
	t.truth(not DomesticPolitics.read_model(state).record.is_empty(), "settled election exposes a political retrospective")

func _test_consent(t) -> void:
	var state: GameState = Fixtures._state("opposition")
	state.domestic.interactive_elections = true
	state.turn = 48
	for f in state.country.factions:
		f.support = 1.0 / state.country.factions.size()
		for region in state.regions.values():
			region.party_support[f.id] = f.support
			region.support_anchor[f.id] = f.support
	Elections.hold(state, false)
	var own := Elections._faction(state, state.player.faction_id)
	var options: Array = Elections.coalition_options(state)
	var willing: Array = options.filter(func(o: Dictionary) -> bool: return o.willing)
	var refused: Array = options.filter(func(o: Dictionary) -> bool: return not o.willing)
	t.truth(not willing.is_empty(), "some majority has only willing partners")
	t.truth(not refused.is_empty(), "some majority includes a refusing partner")
	t.truth(options[0].willing and not options[-1].willing, "willing majorities are listed before refused ones")
	for o in options:
		for id in o.faction_ids:
			if id == own.id:
				continue
			var reason := Elections.partner_refusal(own, Elections._faction(state, id))
			if reason != "":
				t.truth(not o.willing and o.refusals.has(reason), "refusal of %s is recorded on the option" % id)
	t.truth(refused.all(func(o: Dictionary) -> bool: return not o.refusals.is_empty() and String(o.refusals[0]) != ""),
		"every refused option carries a plain reason")
	# Hostility alone refuses; ideological distance alone refuses; a close loyal partner agrees.
	var probe := Faction.new()
	probe.name = "Probe"
	probe.ideology = own.ideology
	probe.loyalty = Elections.PARTNER_MIN_LOYALTY - 0.01
	t.truth(Elections.partner_refusal(own, probe).contains("hostile"), "a hostile partner refuses")
	probe.loyalty = Elections.PARTNER_MIN_LOYALTY + 0.01
	t.equal(Elections.partner_refusal(own, probe), "", "a loyal, aligned partner is willing")
	var far := Faction.Ideology.new()
	far.economic = own.ideology.economic + Elections.PARTNER_MAX_DISTANCE + 0.01
	far.social = own.ideology.social
	probe.ideology = far
	t.truth(Elections.partner_refusal(own, probe).contains("too far"), "a distant partner refuses")
	var restored := GameState.from_dict(state.to_dict())
	var bad := Elections.settle(state, refused[0].faction_ids)
	t.truth(not bad.ok, "settle cannot accept a refused option")
	t.equal(bad.message, " ".join(refused[0].refusals), "settle reports the refusal reasons")
	t.truth(not state.domestic.pending_formation.is_empty(), "a refused settlement leaves the choice open")
	var good := Elections.settle(restored, willing[0].faction_ids)
	t.truth(good.ok, "a willing partner forms the coalition")
	t.truth(restored.player.in_government, "willing coalition puts the player in office")


## A campaign promise made in opposition puts the law on the manifesto; campaigning on that
## pledge is campaigning for it.
func _test_a_promised_campaign_counts_the_pledge_button(t) -> void:
	var state: GameState = Fixtures._state("opposition")
	state.player.political_capital = 100.0
	var cp: Dictionary = DomesticPolitics.read_model(state).counterparts[0]
	var offer: Dictionary = cp.offers.filter(func(o): return o.kind == "campaign")[0]
	t.truth(DomesticPoliticsActions.act(state, "promise", {"counterpart_id": cp.id, "offer_id": offer.id}).ok, "a campaign promise made in opposition")
	var promise: Dictionary = state.domestic.promises[-1]
	var other: String = LawActions.catalog_laws().filter(func(l): return l.id != String(offer.target) and l.tier != "executive_order")[0].id
	t.truth(OppositionActions.add_pledge(state, other).ok, "a second pledge")
	t.truth(OppositionActions.campaign(state, other).ok, "campaigning on the other pledge")
	state.turn += 1
	DomesticPolitics.monthly(state)
	t.equal(int(promise.progress), 0, "is not campaigning for the promised one")
	t.truth(OppositionActions.campaign(state, String(offer.target)).ok, "the promised pledge's own campaign button")
	state.turn += 1
	DomesticPolitics.monthly(state)
	t.equal(int(promise.progress), 1, "counts towards the promise")
	t.equal(String(promise.status), "open", "one of two")
	var region: String = state.regions.keys().filter(func(id): return Elections.access(state.regions[id]) > 0.0)[0]
	t.truth(DomesticPoliticsActions.act(state, "priority", {"bill_id": offer.target}).ok, "the law is the campaign priority")
	t.truth(DomesticPoliticsActions.act(state, "campaign", {"region_id": region}).ok, "and a regional campaign for it")
	state.turn += 1
	DomesticPolitics.monthly(state)
	t.equal(String(promise.status), "kept", "the two keep it")
	t.truth(StateValidator.validate(state).is_empty(), "the promise still saves")
	var restored := DomesticPoliticsState.from_dict(state.domestic.to_dict())
	t.equal(int(restored.promises[-1].get("pledge_campaigns", 0)), 1, "and its count loads with it")
