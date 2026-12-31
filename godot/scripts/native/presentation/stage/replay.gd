extends RefCounted

## Only how many months are recorded. The records themselves stay out of the
## daily snapshot; the replay asks for them when it is opened.


static func read_model(state: GameState) -> Dictionary:
	return {"months": ReplayRecord.months(state).size()}
