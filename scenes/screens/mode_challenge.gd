extends "res://scenes/screens/mode_base.gd"

## DESAFIO DIARIO (v29): cada dia un grupo de enemigos + un modificador + un tipo bonus.
## Tres niveles; cada uno se cobra una vez al dia. Datos: data/challenges/daily_challenge.json.

func _screen_title() -> String:
	return "DESAFIO DIARIO"


func refresh() -> void:
	if list == null:
		return
	clear_list()
	var m = GameState.modes
	var today: Dictionary = m.challenge_today()
	if today.is_empty():
		list.add_child(make_label("No hay desafio disponible hoy.", VI.FONT_SMALL, VI.RED))
		return
	var problem: String = GameState.team_problem()
	if not problem.is_empty():
		list.add_child(make_label(problem, VI.FONT_SMALL, VI.RED))
	var mod: Dictionary = today["modifier"]
	var group: Dictionary = today["group"]
	var head := make_card("TodayCard", "HOY: %s" % String(mod["name"]), VI.GOLD)
	head.add_child(make_label(String(mod["description"]), VI.FONT_SMALL, VI.INK))
	head.add_child(make_label("Enemigos: %s" % String(group["name"]), VI.FONT_SMALL, VI.INK_SOFT))
	head.add_child(make_label("Bonus: lleva %d o mas personajes de tipo %s y la recompensa se multiplica x%.1f." % [int(m.challenge_config().get("bonus_min", 2)), String(today["bonus_type"]), float(m.challenge_config().get("bonus_mult", 1.5))], VI.FONT_SMALL, VI.CYAN))
	head.add_child(make_label("Racha de dias: %d   |   Mejor: %d   |   Desafios superados: %d" % [m.challenge_streak(), int(m.challenge.get("best_streak", 0)), int(m.challenge.get("total", 0))], VI.FONT_TINY, VI.INK_DIM))
	for tier in today["tiers"]:
		var tid := String(tier["id"])
		var done: bool = m.challenge_cleared(tid)
		var col := make_card("Tier_" + tid, String(tier["name"]).to_upper(), VI.GREEN if done else VI.VIOLET)
		col.add_child(make_label("Premio: %s" % _reward_text(tier["reward"]), VI.FONT_TINY, VI.INK_SOFT))
		var b := make_button("Chl_" + tid, "SUPERADO HOY" if done else "ENTRAR", VI.GREEN if done else VI.VIOLET, _enter.bind(tid), 72.0)
		b.disabled = done or not problem.is_empty()
		col.add_child(b)
	var last := make_card("LastCard", "", VI.BLUE)
	add_last_report(last)
	if last.get_child_count() == 0:
		last.get_parent().queue_free()


func _reward_text(reward: Dictionary) -> String:
	var parts: Array = []
	if int(reward.get("coins", 0)) > 0:
		parts.append("%d monedas" % int(reward["coins"]))
	if int(reward.get("gems", 0)) > 0:
		parts.append("%d gemas" % int(reward["gems"]))
	if int(reward.get("materials", 0)) > 0:
		parts.append("%d materiales" % int(reward["materials"]))
	return ", ".join(parts)


func _enter(tier_id: String) -> void:
	if not GameState.modes.start_challenge(tier_id):
		say("No se puede entrar: ya superado hoy o equipo incompleto.", false)
		return
	say("")
	open_battle()
