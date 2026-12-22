extends Node

## COMPROBACIONES v30: CALAMIDADES (eventos de dificultad aumentada). Combates REALES. SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg39   (escribe res://dbg39_resultados.txt)

const RESULTS_PATH := "res://dbg39_resultados.txt"
const BattleManager := preload("res://core/battle_manager.gd")
const DAY0 := 1793620800
const DAY := 86400

var _app: Node = null
var _fails := 0
var _checks := 0


func _out(text: String) -> void:
	print(text)
	var file := FileAccess.open(RESULTS_PATH, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line(text)
	file.close()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	_out("[DBG39] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _set_day(n: int) -> void:
	GameState.meta.now_override = DAY0 + n * DAY


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG39] --- v30: calamidades (eventos de dificultad aumentada) ---")
	_app.call("_backup_save")
	_fresh()
	_check_data()
	_check_missions()
	await _check_battles()
	await _check_screen()
	_app.call("_restore_save")
	_out("[DBG39] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _fresh() -> void:
	GameState.roster = GameState.STARTING_ROSTER.duplicate()
	GameState.progress = {}
	GameState.rarities = {}
	GameState.duplicates = {}
	GameState.inventory = {}
	GameState.party = GameState.roster.slice(0, 4)
	GameState.tower_team = ["", "", "", "", ""]
	GameState.coins = 100000
	GameState.gems = 100000
	GameState.materials = 0
	GameState.ensure_defaults()
	GameState.equipment.from_dict({})
	GameState.modes.from_dict({})
	GameState.tutorial_seen = true
	_set_day(0)
	GameState.reset_battle_context()
	for id in GameState.roster:
		GameState.set_level(String(id), 90)
	GameState.save_game()


func _check_data() -> void:
	var m = GameState.modes
	var problems: Array = m.data_problems()
	for p in problems:
		_out("[DBG39] problema de datos: %s" % p)
	_check("los datos de calamidades no tienen problemas", problems.is_empty())
	_check("hay al menos 2 eventos", m.calamity_events().size() >= 2)
	var sukuna: Dictionary = m.calamity_event("cal_sukuna")
	_check("la Calamidad de Sukuna tiene 5 stages", (sukuna["stages"] as Array).size() == 5)
	_check("el Stage 1 es 'Derrota a Sukuna'", String(sukuna["stages"][0]["name"]).contains("Derrota a Sukuna"))
	var all_ok := true
	for ev in m.calamity_events():
		for st in ev["stages"]:
			if (st["missions"] as Array).size() < 3:
				all_ok = false
	_check("cada stage tiene 3 o mas misiones", all_ok)
	_check("la ultima fase del Stage 1 existe (jefe con fases)", (DB.get_enemy("raid_sukuna")["phases"] as Array).size() >= 3)
	_check("solo el stage 1 esta abierto al inicio", m.calamity_stage_unlocked("cal_sukuna", "s1") and not m.calamity_stage_unlocked("cal_sukuna", "s2"))
	_check("no se puede entrar a un stage bloqueado", not m.start_calamity("cal_sukuna", "s2"))
	_check("evento o stage inexistente no entra", not m.start_calamity("nope", "s1") and not m.start_calamity("cal_sukuna", "zz"))


## Misiones: composicion del equipo + resumen del combate. Se prueban con resumenes sinteticos.
func _check_missions() -> void:
	var m = GameState.modes
	var typed := { "STR": [], "AGL": [], "INT": [], "TEQ": [], "PHY": [] }
	for id in GameState.roster:
		var t := String(GameState.character_data(String(id)).get("type", ""))
		if typed.has(t):
			(typed[t] as Array).append(id)
	var s_ok := { "rounds": 4, "fallen": [], "alive": ["a", "b", "c", "d"], "crits": 9 }
	var s_bad := { "rounds": 12, "fallen": ["a", "b"], "alive": ["c", "d"], "crits": 1 }
	var team: Array = GameState.party.duplicate()
	_check("rounds_at_most se cumple si hay victoria y pocas rondas", m.calamity_mission_met({ "type": "rounds_at_most", "value": 5 }, team, s_ok, true))
	_check("rounds_at_most falla con muchas rondas", not m.calamity_mission_met({ "type": "rounds_at_most", "value": 5 }, team, s_bad, true))
	_check("ninguna mision cuenta sin victoria", not m.calamity_mission_met({ "type": "no_fallen" }, team, s_ok, false))
	_check("no_fallen se cumple sin bajas y falla con bajas", m.calamity_mission_met({ "type": "no_fallen" }, team, s_ok, true) and not m.calamity_mission_met({ "type": "no_fallen" }, team, s_bad, true))
	_check("fallen_at_most 2 admite 2 bajas y no 3", m.calamity_mission_met({ "type": "fallen_at_most", "value": 2 }, team, s_bad, true) and not m.calamity_mission_met({ "type": "fallen_at_most", "value": 1 }, team, s_bad, true))
	_check("survivors_at_least", m.calamity_mission_met({ "type": "survivors_at_least", "value": 3 }, team, s_ok, true) and not m.calamity_mission_met({ "type": "survivors_at_least", "value": 3 }, team, s_bad, true))
	_check("crits_at_least", m.calamity_mission_met({ "type": "crits_at_least", "value": 6 }, team, s_ok, true) and not m.calamity_mission_met({ "type": "crits_at_least", "value": 6 }, team, s_bad, true))
	# composicion: tipos
	var biggest := ""
	for t in typed:
		if biggest.is_empty() or (typed[t] as Array).size() > (typed[biggest] as Array).size():
			biggest = t
	var same: Array = (typed[biggest] as Array).slice(0, 2)
	_check("hay 2 personajes de un mismo tipo en el roster inicial", same.size() == 2)
	_check("team_type_min cuenta personajes del tipo", m.calamity_mission_met({ "type": "team_type_min", "type_id": biggest, "value": 2 }, same, s_ok, true))
	_check("team_type_min falla si faltan del tipo", not m.calamity_mission_met({ "type": "team_type_min", "type_id": biggest, "value": 3 }, same, s_ok, true))
	_check("team_single_type: dos del mismo tipo", m.calamity_mission_met({ "type": "team_single_type" }, same, s_ok, true))
	var mixed: Array = []
	for t in typed:
		if not (typed[t] as Array).is_empty():
			mixed.append((typed[t] as Array)[0])
	_check("team_single_type falla con tipos mezclados", not m.calamity_mission_met({ "type": "team_single_type" }, mixed, s_ok, true))
	_check("team_distinct_types cuenta los tipos distintos", m.calamity_mission_met({ "type": "team_distinct_types", "value": mixed.size() }, mixed, s_ok, true) and not m.calamity_mission_met({ "type": "team_distinct_types", "value": mixed.size() + 1 }, mixed, s_ok, true))
	var cat_id := ""
	var cats_of: Array = []
	for id in GameState.roster:
		for c in GameState.character_data(String(id)).get("categories", []):
			cat_id = String(c)
			break
		if not cat_id.is_empty():
			break
	for id in GameState.roster:
		if (GameState.character_data(String(id)).get("categories", []) as Array).has(cat_id):
			cats_of.append(id)
	_check("team_category cuenta los de la categoria", m.calamity_mission_met({ "type": "team_category", "category": cat_id, "value": cats_of.size() }, cats_of, s_ok, true) and not m.calamity_mission_met({ "type": "team_category", "category": cat_id, "value": cats_of.size() + 1 }, cats_of, s_ok, true))
	_check("tipo de mision desconocido nunca se cumple", not m.calamity_mission_met({ "type": "zzz" }, team, s_ok, true))


## Paga un combate "simulado" con un resumen dado (sin pelear), para probar el pago exacto.
func _fake_pay(event_id: String, stage_id: String, victory: bool, summary: Dictionary, team: Array) -> Dictionary:
	var m = GameState.modes
	if not m.start_calamity(event_id, stage_id):
		return {}
	m.battle_summary = summary.duplicate(true)
	var token: int = GameState.begin_battle()
	return GameState.grant_battle_rewards(token, team, victory)


func _play() -> Dictionary:
	var m := BattleManager.new()
	add_child(m)
	m.setup(GameState.battle_party_data(), GameState.enemy_data(), GameState.battle_reserve_data())
	m.pause_scale = 0.0
	m.set_auto(true)
	var res := [false, false]
	m.battle_finished.connect(func(victory, _r): res[0] = true; res[1] = victory)
	var token := GameState.begin_battle()
	m.start_battle()
	for i in 800:
		if res[0]:
			break
		await _wait(0.05)
	GameState.modes.summarize(m)
	var report: Dictionary = GameState.grant_battle_rewards(token, m.participant_ids(), bool(res[1]))
	var out := { "finished": bool(res[0]), "victory": bool(res[1]), "report": report }
	m.queue_free()
	return out


func _check_battles() -> void:
	var m = GameState.modes
	# 1) combate REAL con equipo de nivel 1: se pierde, no paga, cuenta intento
	for id in GameState.roster:
		GameState.set_level(String(id), 1)
	_check("entrar al Stage 1", m.start_calamity("cal_sukuna", "s1"))
	_check("el modo activo es calamity", m.active_mode() == "calamity")
	var enemies: Array = GameState.enemy_data()
	var base: Dictionary = DB.get_enemy("raid_sukuna")
	_check("el enemigo es Sukuna con la vida escalada x2.2", enemies.size() == 1 and is_equal_approx(float(enemies[0]["stats"]["max_hp"]), roundf(float(base["stats"]["max_hp"]) * 2.2)))
	_check("y el ataque escalado x1.5", is_equal_approx(float(enemies[0]["stats"]["atk"]), roundf(float(base["stats"]["atk"]) * 1.5)))
	var coins0: int = GameState.coins
	var lose: Dictionary = await _play()
	_check("el combate real termina", bool(lose["finished"]))
	_check("con equipo nivel 1 se PIERDE (evento serio)", not bool(lose["victory"]))
	_check("derrota: no paga ni marca superado", GameState.coins == coins0 and not m.calamity_stage_cleared("cal_sukuna", "s1"))
	_check("la derrota cuenta un intento", int(m.calamity_record("cal_sukuna")["attempts"].get("s1", 0)) == 1)
	_check("el stage 2 sigue bloqueado tras perder", not m.calamity_stage_unlocked("cal_sukuna", "s2"))
	# 2) victoria simulada: premio del stage + solo las misiones cumplidas
	var team: Array = GameState.party.duplicate()
	var st: Dictionary = m.calamity_stage("cal_sukuna", "s1")
	var summ := { "damage": 1, "phase": 4, "rounds": 4, "fallen": [], "alive": team.duplicate(), "crits": 8, "boss_defeated": true, "hp": {}, "allies": [], "enemies_down": 1, "enemy_total": 1 }
	var gems0: int = GameState.gems
	var rep: Dictionary = _fake_pay("cal_sukuna", "s1", true, summ, team)
	_check("victoria: el stage queda superado", m.calamity_stage_cleared("cal_sukuna", "s1"))
	_check("se abre el stage 2", m.calamity_stage_unlocked("cal_sukuna", "s2"))
	var claimed := 0
	var expected_gems := int(st["clear_reward"]["gems"])
	for mi in st["missions"]:
		if m.calamity_mission_claimed("cal_sukuna", "s1", String(mi["id"])):
			claimed += 1
			expected_gems += int(mi["reward"].get("gems", 0))
	_check("la mision 'en 5 turnos o menos' se cobra", m.calamity_mission_claimed("cal_sukuna", "s1", "m_fast"))
	_check("la mision 'sin bajas' se cobra", m.calamity_mission_claimed("cal_sukuna", "s1", "m_clean"))
	_check("la mision de 6 criticos se cobra", m.calamity_mission_claimed("cal_sukuna", "s1", "m_crit"))
	_check("las gemas pagadas = stage + misiones cobradas (+ estrellas)", GameState.gems - gems0 == expected_gems + int(rep.get("star_gems", 0)))
	_check("el informe cuenta las misiones", int(rep.get("calamity_missions", -1)) == claimed)
	# 3) repetir: las misiones ya cobradas no se vuelven a pagar
	var gems1: int = GameState.gems
	var coins1: int = GameState.coins
	_fake_pay("cal_sukuna", "s1", true, summ, team)
	_check("repetir el stage no paga otra vez misiones ni premio", GameState.gems == gems1 and GameState.coins == coins1)
	_check("el contador de misiones no crece al repetir", int(m.calamity_mission_progress("cal_sukuna", "s1")[0]) == claimed)
	# 4) una partida lenta y con bajas no cobra misiones de rapidez
	var slow := { "damage": 1, "phase": 4, "rounds": 15, "fallen": [team[0]], "alive": team.slice(1), "crits": 0, "boss_defeated": true, "hp": {}, "allies": [], "enemies_down": 1, "enemy_total": 1 }
	var before: int = int(m.calamity_mission_progress("cal_rencor_x" if false else "cal_sukuna", "s2")[0])
	_fake_pay("cal_sukuna", "s2", true, slow, team)
	_check("stage 2 superado aunque lento", m.calamity_stage_cleared("cal_sukuna", "s2"))
	_check("la mision de 6 turnos del stage 2 NO se cobra si tardas 15", not m.calamity_mission_claimed("cal_sukuna", "s2", "m_fast"))
	_check("la mision de 3 en pie del stage 2 SI (3 supervivientes)", m.calamity_mission_claimed("cal_sukuna", "s2", "m_surv"))
	_check("no hay misiones previas en el stage 2", before == 0)
	# misiones tarde: el stage ya superado permite cobrar la mision rapida despues
	_fake_pay("cal_sukuna", "s2", true, { "damage": 1, "phase": 4, "rounds": 5, "fallen": [], "alive": team, "crits": 0, "boss_defeated": true }, team)
	_check("repitiendo rapido ahora si se cobra la mision de rapidez", m.calamity_mission_claimed("cal_sukuna", "s2", "m_fast"))
	# derrota simulada no paga misiones
	var g2: int = GameState.gems
	_fake_pay("cal_sukuna", "s3", false, summ, team) if m.calamity_stage_unlocked("cal_sukuna", "s3") else null
	_check("una derrota no paga nada aunque el resumen sea bueno", GameState.gems == g2)
	_check("... y no supera el stage 3", not m.calamity_stage_cleared("cal_sukuna", "s3"))
	# 5) completar todo el evento: recompensas finales una sola vez
	for sid in ["s3", "s4", "s5"]:
		_fake_pay("cal_sukuna", sid, true, summ, team)
	_check("los 5 stages superados", (m.calamity_record("cal_sukuna")["cleared"] as Array).size() == 5)
	_check("el evento figura completado", bool(m.calamity_record("cal_sukuna")["completed"]))
	_check("el titulo del evento se concede", GameState.meta.titles_owned.has("title_calamity_sukuna"))
	var gems3: int = GameState.gems
	_fake_pay("cal_sukuna", "s5", true, summ, team)
	var rec2: Dictionary = m.calamity_record("cal_sukuna")
	_check("el premio de evento completo no se repite", GameState.gems == gems3)
	# 6) los eventos son independientes
	_check("el otro evento sigue en su stage 1", not m.calamity_stage_cleared("cal_rencor", "s1") and m.calamity_stage_unlocked("cal_rencor", "s1") and not m.calamity_stage_unlocked("cal_rencor", "s2"))
	# 7) guardado
	GameState.save_game()
	var snap: Dictionary = m.calamities.duplicate(true)
	m.from_dict({})
	_check("from_dict vacio limpia calamidades", m.calamities.is_empty())
	m.from_dict({ "calamities": snap })
	_check("to_dict/from_dict conserva stages y misiones", m.calamities == snap and (m.calamity_record("cal_sukuna")["cleared"] as Array).size() == 5)
	m.from_dict({ "calamities": "basura" })
	_check("datos corruptos no rompen", m.calamities.is_empty() and m.calamity_stage_unlocked("cal_sukuna", "s1"))
	m.from_dict({ "calamities": snap })
	GameState.reset_battle_context()
	# 8) combate real ganable con equipo muy preparado (stage 1)
	m.from_dict({})
	for id in GameState.roster:
		GameState.set_level(String(id), 100)
	_check("entrar otra vez al Stage 1", m.start_calamity("cal_sukuna", "s1"))
	var win: Dictionary = await _play()
	_out("[DBG39] info: Stage 1 con nivel 100 -> victoria=%s" % str(win["victory"]))
	_check("el combate real con equipo nivel 100 termina", bool(win["finished"]))
	GameState.reset_battle_context()


func _check_screen() -> void:
	var m = GameState.modes
	m.from_dict({})
	_app.call("open_screen", "mode_calamity")
	await _wait(0.5)
	var scr: Control = _app.get("_screens")["mode_calamity"]
	_check("la pantalla de calamidades abre", scr.visible)
	_check("lista los 2 eventos", scr.find_child("Ev_cal_sukuna", true, false) != null and scr.find_child("Ev_cal_rencor", true, false) != null)
	(scr.find_child("Ev_cal_sukuna", true, false) as Button).pressed.emit()
	await _wait(0.3)
	for sid in ["s1", "s2", "s3", "s4", "s5"]:
		_check("el stage %s tiene boton de misiones y de entrar" % sid, scr.find_child("Mis_" + sid, true, false) != null and scr.find_child("Ent_" + sid, true, false) != null)
	_check("el stage 1 se puede entrar y el 2 esta bloqueado", not (scr.find_child("Ent_s1", true, false) as Button).disabled and (scr.find_child("Ent_s2", true, false) as Button).disabled)
	_check("las misiones no se ven hasta pulsar el boton", scr.find_child("MissionPanel_s1", true, false) == null)
	(scr.find_child("Mis_s1", true, false) as Button).pressed.emit()
	await _wait(0.3)
	var panel: Node = scr.find_child("MissionPanel_s1", true, false)
	_check("al pulsar MISIONES aparece el panel con las misiones", panel != null)
	var txt := ""
	if panel != null:
		for n in panel.find_children("*", "Label", true, false):
			txt += (n as Label).text + "\n"
	_check("el panel lista 'en 5 turnos o menos'", txt.contains("5 turnos o menos"))
	_check("y 'tipo' y 'sin que caiga ningun aliado'", txt.contains("STR") and txt.contains("sin que caiga"))
	(scr.find_child("BackEvents", true, false) as Button).pressed.emit()
	await _wait(0.3)
	_check("volver muestra otra vez los eventos", scr.find_child("Ev_cal_sukuna", true, false) != null)
	_app.call("go_back")
	await _wait(0.2)
	_app.call("open_screen", "modes")
	await _wait(0.4)
	var hub: Control = _app.get("_screens")["modes"]
	_check("el hub de modos tiene CALAMIDADES", hub.find_child("BtnCalamity", true, false) != null)
	_app.call("go_back")
