class_name PlayerIdentity
extends RefCounted
## Who the player is (the player chooses the name and
## background as usual). The one place a name is cleaned and read, so the L8
## party choice and its predecessor line change this file only.

const MAX_LENGTH := 32


## The setup screen's rules: trimmed, inner spaces collapsed, control
## characters dropped, at most 32 characters. "" when nothing usable is left.
static func clean_name(raw: Variant) -> String:
	if not raw is String:
		return ""
	var kept := ""
	for i in (raw as String).length():
		var c := (raw as String).unicode_at(i)
		if c == 9 or c == 10 or c == 13:
			kept += " "
		elif c >= 32 and c != 127:
			kept += String.chr(c)
	var words := kept.strip_edges().split(" ", false)
	return " ".join(words).left(MAX_LENGTH).strip_edges()


## The player's name: the chosen one, set at the start of the campaign.
static func name_for(state: GameState) -> String:
	return state.player.name


## The surname a line uses for the leader of `faction`: the player's own for the
## player's party (the player leads it), the party's lore leader for the rest.
static func leader_surname(state: GameState, faction: Faction) -> String:
	var full := name_for(state) if faction.id == state.player.faction_id else faction.leader
	var parts := full.strip_edges().split(" ", false)
	return "" if parts.is_empty() else parts[-1]
