extends "res://scenes/screens/mode_base.gd"

## CALAMIDADES (v30): eventos de dificultad aumentada. Cada evento tiene varios STAGES; antes de
## entrar se consultan las MISIONES del stage. Datos: data/hard_events/calamidades.json.

const Rewards := preload("res://core/rewards.gd")

var _event_id := ""
var _mission_stage := ""


func _screen_title() -> String:
	return "CALAMIDADES"


func refresh() -> void:
	if list == null:
		return
	clear_list()
	if _event_id.is_empty():
		_show_events()
	else:
		_show_event(_event_id)


func _show_events() -> void:
	var m = GameState.modes
	var intro := make_card("IntroCard", "EVENTOS DE DIFICULTAD AUMENTADA", VI.RED)
	intro.add_child(make_label("Aqui lo normal es PERDER si no vas muy bien preparado. Cada stage tiene misiones con premios unicos: equipos de un tipo, partidas rapidas, sin bajas...", VI.FONT_SMALL, VI.INK_SOFT))
	for ev in m.calamity_events():
		var eid := String(ev["id"])
		var col := Color.html(String(ev.get("color", "#c0143c")))
		var rec: Dictionary = m.calamity_record(eid)
		var stages: Array = ev.get("stages", [])
		var mp: Array = m.calamity_mission_progress(eid)
		var card := make_card("Card_" + eid, String(ev.get("name", eid)).to_upper(), col)
		card.add_child(make_label(String(ev.get("tagline", "")), VI.FONT_SMALL, VI.INK_SOFT))
		card.add_child(make_label("Stages: %d/%d   |   Misiones: %d/%d%s" % [(rec["cleared"] as Array).size(), stages.size(), int(mp[0]), int(mp[1]), "   |   COMPLETADO" if bool(rec.get("completed", false)) else ""], VI.FONT_TINY, VI.INK_DIM))
		card.add_child(make_button("Ev_" + eid, "ABRIR EVENTO", col, _open_event.bind(eid), 80.0))
	var last := make_card("LastCard", "", VI.BLUE)
	add_last_report(last)
	if last.get_child_count() == 0:
		last.get_parent().queue_free()


func _show_event(eid: String) -> void:
	var m = GameState.modes
	var ev: Dictionary = m.calamity_event(eid)
	if ev.is_empty():
		_event_id = ""
		_show_events()
		return
	var col := Color.html(String(ev.get("color", "#c0143c")))
	list.add_child(make_button("BackEvents", "< TODOS LOS EVENTOS", VI.BLUE, _open_event.bind(""), 64.0))
	var problem: String = GameState.team_problem()
	if not problem.is_empty():
		list.add_child(make_label(problem, VI.FONT_SMALL, VI.RED))
	var head := make_card("EventHead", String(ev.get("name", eid)).to_upper(), col)
	head.add_child(make_label(String(ev.get("tagline", "")), VI.FONT_SMALL, VI.INK_SOFT))
	head.add_child(make_label("Al superar todos los stages: %s" % Rewards.describe(ev.get("complete_reward", {})), VI.FONT_TINY, VI.GOLD))
	head.add_child(make_label("Todas las misiones: %s" % Rewards.describe(ev.get("all_missions_reward", {})), VI.FONT_TINY, VI.GOLD))
	for st in ev.get("stages", []):
		var sid := String(st["id"])
		var unlocked: bool = m.calamity_stage_unlocked(eid, sid)
		var cleared: bool = m.calamity_stage_cleared(eid, sid)
		var mp: Array = m.calamity_mission_progress(eid, sid)
		var scol: Color = VI.GREEN if cleared else (col if unlocked else VI.INK_DIM)
		var card := make_card("Stage_" + sid, String(st.get("name", sid)), scol)
		var rec: Dictionary = m.calamity_record(eid)
		var info := "Nivel recomendado: %d   |   Intentos: %d" % [int(st.get("recommended_level", 1)), int((rec["attempts"] as Dictionary).get(sid, 0))]
		if (rec["best_rounds"] as Dictionary).has(sid):
			info += "   |   Mejor: %d rondas" % int(rec["best_rounds"][sid])
		card.add_child(make_label(info, VI.FONT_TINY, VI.INK_DIM))
		if not unlocked:
			card.add_child(make_label("BLOQUEADO: supera el stage anterior.", VI.FONT_SMALL, VI.RED))
		else:
			card.add_child(make_label("Premio por superarlo: %s%s" % [Rewards.describe(st.get("clear_reward", {})), " (ya cobrado)" if cleared else ""], VI.FONT_TINY, VI.INK_SOFT))
		var mb := make_button("Mis_" + sid, "MISIONES  %d/%d" % [int(mp[0]), int(mp[1])], VI.GOLD, _toggle_missions.bind(sid), 64.0)
		card.add_child(mb)
		if _mission_stage == sid:
			var panel := make_card("MissionPanel_" + sid, "MISIONES DEL STAGE", VI.GOLD)
			for mi in st.get("missions", []):
				var done: bool = m.calamity_mission_claimed(eid, sid, String(mi["id"]))
				panel.add_child(make_label("%s %s\n    Premio: %s" % ["[X]" if done else "[ ]", String(mi.get("text", "")), Rewards.describe(mi.get("reward", {}))], VI.FONT_SMALL, VI.GREEN if done else VI.INK))
		var eb := make_button("Ent_" + sid, "SUPERADO - REPETIR" if cleared else "ENTRAR", VI.GREEN if cleared else col, _enter.bind(sid), 76.0)
		eb.disabled = not unlocked or not problem.is_empty()
		card.add_child(eb)
	var last := make_card("LastCard", "", VI.BLUE)
	add_last_report(last)
	if last.get_child_count() == 0:
		last.get_parent().queue_free()


func _open_event(eid: String) -> void:
	_event_id = eid
	_mission_stage = ""
	say("")
	refresh()


func _toggle_missions(sid: String) -> void:
	_mission_stage = "" if _mission_stage == sid else sid
	refresh()


func _enter(sid: String) -> void:
	if not GameState.modes.start_calamity(_event_id, sid):
		say("No se puede entrar: stage bloqueado o equipo incompleto.", false)
		return
	say("")
	open_battle()
