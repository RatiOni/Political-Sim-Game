class_name EngagedPlayer
extends RefCounted

## A scripted government that keeps Foreign Affairs busy: each month it tries the
## next item of a fixed list and ignores a refusal, as a player who clicks a
## button the page has greyed out would. Used by probes, never by play.

const PLAN := [
	["improve", "krasova", ""], ["improve", "aldermark", ""], ["trade", "hanlin", ""], ["meet", "columbria", ""],
	["aid", "aldermark", ""], ["improve", "hanlin", ""], ["guarantee", "veldoria", ""],
	["bloc", "solheim", "meridian_partnership"], ["sanction", "krasova", "condemn"], ["play_off", "krasova", ""],
	["improve", "veldoria", ""], ["bloc", "solheim", "concert_agreement"],
]


static func play(state: GameState, month: int) -> void:
	if state.player == null or not state.player.in_government:
		return
	var item: Array = PLAN[month % PLAN.size()]
	InitiativeSim.start(state, String(item[0]), String(item[1]), String(item[2]))
