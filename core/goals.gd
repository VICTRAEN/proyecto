extends RefCounted

## GUIA DE OBJETIVOS (v23). Lee data/guide/goals.json y dice cual es el primer objetivo sin cumplir.
## Solo LEE el estado (contadores, coleccion, nivel de cuenta): no da premios ni guarda nada.

const DATA_PATH := "res://data/guide/goals.json"


static func all_goals() -> Array:
	if not FileAccess.file_exists(DATA_PATH):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	var out: Array = []
	if parsed is Dictionary:
		for g in (parsed as Dictionary).get("goals", []):
			if g is Dictionary and (g as Dictionary).get("cond", null) is Dictionary and not String((g as Dictionary).get("id", "")).is_empty():
				out.append(g)
	return out


static func is_met(goal: Dictionary, gs) -> bool:
	var cond: Dictionary = goal.get("cond", {})
	var minimum := int(cond.get("min", 1))
	match String(cond.get("type", "")):
		"counter":
			return int(gs.counters.get(String(cond.get("key", "")), 0)) >= minimum
		"owned":
			return int(gs.owned_count()) >= minimum
		"account_level":
			return int(gs.account.level()) >= minimum
		"stars":
			return int(gs.total_stars()) >= minimum
		"challenge_total":
			return int(gs.modes.challenge.get("total", 0)) >= minimum
		"daily_claims":
			return int(gs.daily.total_claims) >= minimum
	return true


## Primer objetivo sin cumplir ({} si ya esta todo hecho).
static func next_goal(gs) -> Dictionary:
	for goal in all_goals():
		if not is_met(goal, gs):
			return goal
	return {}


static func progress(gs) -> Array:
	var all := all_goals()
	var done := 0
	for goal in all:
		if is_met(goal, gs):
			done += 1
	return [done, all.size()]
