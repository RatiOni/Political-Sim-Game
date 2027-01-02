class_name ReactionsSim
extends RefCounted
## Same-day feedback (flavour only, no number moves).
## A successful player action is compared against the factions' standing just
## before it; the biggest gainer praises it, the biggest loser criticises it.
## Wording is picked deterministically from the label, turn and day.

const CAP := 10
const NOTICE := 0.005 # smaller loyalty or power shifts go unremarked

const PRAISE := [
	"\"About time,\" says %s, welcoming %s.",
	"%s is backing %s and says the government has been listening.",
	"\"It's what we were asking for,\" says %s about %s.",
	"For %s, %s is \"a good start\".",
	"According to %s, %s shows the government can deliver.",
	"%s, on %s: \"Our people are going to notice this.\"",
]
const CRITICISM := [
	"%s tears into %s, calling it \"a mistake the country will pay for\".",
	"%s argues that %s lets down the very people it claims to be helping.",
	"\"We'll fight this,\" %s says of %s.",
	"%s says %s is the wrong answer to the right question.",
	"%s complains that %s was decided without a word to the people it hits.",
	"%s, on %s: \"Nobody thought to ask us.\"",
]
const NEUTRAL := [
	"The press reports %s, and for now the parties are holding their fire.",
	"There is little heat in what commentators say about %s.",
	"The Chamber has had little to say about %s.",
	"The papers mention %s and move on.",
]
## Review S8 / the 6 November ruling: the rival's jibe on the same subject
## {rival} leads the largest party on the other side.
const RIVAL_JIBE := [
	"{rival} of {party} on {subject}: 'We were saying this months ago.'",
	"For {rival} of {party}, {subject} is 'too little, too late'.",
	"{rival} says {subject} will be judged on results, 'and so will they'.",
	"{rival} of {party} wants to know who is paying for {subject}.",
	"{rival} waves away {subject} as 'a headline, not a policy'.",
]


static func capture(state: GameState) -> Dictionary:
	var out := {}
	for f in state.country.factions:
		out[f.id] = [f.loyalty, f.power]
	return out


static func _pick(pool: Array, label: String, salt: String, state: GameState) -> String:
	return pool[abs(hash("%s|%s|%d|%d" % [label, salt, state.turn, state.day_index])) % pool.size()]


static func react(state: GameState, label: String, before: Dictionary) -> Array:
	var best: Faction = null
	var worst: Faction = null
	var best_gain := NOTICE
	var worst_loss := -NOTICE
	for f in state.country.factions:
		if not before.has(f.id) or f.seats <= 0:
			continue
		var shift := (f.loyalty - float(before[f.id][0])) + (f.power - float(before[f.id][1]))
		if shift > best_gain:
			best_gain = shift
			best = f
		if shift < worst_loss:
			worst_loss = shift
			worst = f
	var lines: Array = []
	for pair in [[best, "praise", PRAISE], [worst, "criticism", CRITICISM]]:
		var f: Faction = pair[0]
		if f == null:
			continue
		var speaker := f.leader if f.leader != "" else f.name
		if f.id == state.player.faction_id:
			speaker = "your own party"  # the player leads it, so its written leader cannot speak
		var text: String = _pick(pair[2], label, f.id, state) % [speaker, label]
		lines.append(_line(state, speaker, f.id, pair[1], text.left(1).to_upper() + text.substr(1)))
	if lines.is_empty():
		lines.append(_line(state, "the press", "", "neutral", _pick(NEUTRAL, label, "", state) % label))
	var rival := _rival(state)
	if rival != null and (best != null or worst != null) and rival != best and rival != worst:
		var who := rival.leader if rival.leader != "" else rival.name
		var jibe: String = _pick(RIVAL_JIBE, label, "rival", state)
		lines.append(_line(state, who, rival.id, "criticism",
			jibe.format({"rival": who, "party": rival.name, "subject": label})))
	var feed: Array = state.campaign_meta.get("reactions", [])
	feed.append_array(lines)
	state.campaign_meta["reactions"] = feed.slice(maxi(0, feed.size() - CAP))
	return lines


## In government: the largest seated party outside the coalition. In
## opposition: the ruling party.
static func _rival(state: GameState) -> Faction:
	var out: Faction = null
	for f in state.country.factions:
		if f.seats <= 0 or f.id == state.player.faction_id:
			continue
		if state.player.in_government:
			if not f.in_coalition and (out == null or f.seats > out.seats or (f.seats == out.seats and f.id < out.id)):
				out = f
		elif f.id == state.ruling_faction_id:
			out = f
	return out


## Adds one authored line to the feed (partners' verdicts, scheduled votes).
static func note(state: GameState, speaker: String, party_id: String, stance: String, text: String) -> void:
	var feed: Array = state.campaign_meta.get("reactions", [])
	feed.append(_line(state, speaker, party_id, stance, text))
	state.campaign_meta["reactions"] = feed.slice(maxi(0, feed.size() - CAP))


## Each line gets a stable id ("r42") from a persisted counter, so the feed can
## tell new reactions from old ones across days and saves.
static func _line(state: GameState, speaker: String, party_id: String, stance: String, text: String) -> Dictionary:
	var seq := int(state.campaign_meta.get("reaction_seq", 0)) + 1
	state.campaign_meta["reaction_seq"] = seq
	return {"id": "r%d" % seq, "turn": state.turn, "day_index": state.day_index, "speaker": speaker,
		"party_id": party_id, "stance": stance, "text": text}


## Snapshot contract: latest CAP reactions, oldest first.
static func read_model(state: GameState) -> Array:
	return (state.campaign_meta.get("reactions", []) as Array).duplicate(true)
