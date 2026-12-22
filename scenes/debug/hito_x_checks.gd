extends Node

## COMPROBACIONES v29: DESAFIO DIARIO (modo nuevo). Combates REALES. SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg38   (escribe res://dbg38_resultados.txt)

const RESULTS_PATH := "res://dbg38_resultados.txt"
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
	_out("[DBG38] %s -> %s" % [label, "OK" if ok else "FALLO"])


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
	_out("[DBG38] --- v29: desafio diario ---")
	_app.call("_backup_save")
	_fresh()
	_check_data()
	_check_rotation()
	await _check_battles()
	await _check_screen()
	_app.call("_restore_save")
	_out("[DBG38] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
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
	var cfg: Dictionary = GameState.modes.challenge_config()
	_check("hay al menos 5 grupos y 5 modificadores", (cfg["groups"] as Array).size() >= 5 and (cfg["modifiers"] as Array).size() >= 5)
	var ok := true
	for g in cfg["groups"]:
		for eid in g["enemies"]:
			if not DB.enemies.has(String(eid)):
				ok = false
				_out("[DBG38] enemigo inexistente: %s" % eid)
	_check("todos los enemigos de los grupos existen", ok)
	_check("hay 3 niveles con recompensa", (cfg["tiers"] as Array).size() == 3)
	var rising := true
	for i in range(1, 3):
		if int(cfg["tiers"][i]["reward"]["coins"]) <= int(cfg["tiers"][i - 1]["reward"]["coins"]):
			rising = false
	_check("la recompensa sube con el nivel", rising)


func _check_rotation() -> void:
	var m = GameState.modes
	var a: Dictionary = m.challenge_today(100)
	var b: Dictionary = m.challenge_today(100)
	_check("mismo dia = mismo desafio", a["group"]["id"] == b["group"]["id"] and a["modifier"]["id"] == b["modifier"]["id"])
	var seen := {}
	var seen_mods := {}
	for d in 30:
		var t: Dictionary = m.challenge_today(d)
		seen[String(t["group"]["id"])] = true
		seen_mods[String(t["modifier"]["id"])] = true
	_check("en 30 dias salen todos los grupos", seen.size() == (m.challenge_config()["groups"] as Array).size())
	_check("en 30 dias salen todos los modificadores", seen_mods.size() == (m.challenge_config()["modifiers"] as Array).size())
	var changes := 0
	for d in range(1, 30):
		if m.challenge_today(d)["group"]["id"] != m.challenge_today(d - 1)["group"]["id"]:
			changes += 1
	_check("el grupo cambia casi cada dia", changes >= 25)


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
	var mm = GameState.modes
	_set_day(3)
	var today: Dictionary = mm.challenge_today()
	_check("start_challenge prepara el combate", mm.start_challenge("normal"))
	_check("el modo activo es challenge", mm.active_mode() == "challenge")
	var enemies: Array = GameState.enemy_data()
	_check("los enemigos son los del grupo de hoy", enemies.size() == (today["group"]["enemies"] as Array).size())
	# el modificador escala de verdad los stats respecto a los base
	var mod: Dictionary = today["modifier"]["scale"]
	var base: Dictionary = DB.get_enemy(String(today["group"]["enemies"][0]))
	var e0: Dictionary = enemies[0]["stats"]
	var expect_hp := roundf(float(base["stats"]["max_hp"]) * 1.0 * float(mod.get("hp", 1.0)))
	_check("el modificador de hoy escala la vida del enemigo", is_equal_approx(float(e0["max_hp"]), maxf(1.0, expect_hp)))
	var expect_spd := roundf(float(base["stats"]["speed"]) * float(mod.get("spd", 1.0)))
	_check("y la velocidad cuando el modificador la toca", is_equal_approx(float(e0["speed"]), maxf(1.0, expect_spd)))
	var coins0: int = GameState.coins
	var r: Dictionary = await _play()
	_check("el combate real termina", bool(r["finished"]))
	_check("con equipo nivel 90 se supera el nivel Normal", bool(r["victory"]))
	if bool(r["victory"]):
		var normal_reward: int = int(mm.challenge_config()["tiers"][0]["reward"]["coins"])
		var gained: int = GameState.coins - coins0
		_check("se paga la recompensa (con o sin bonus x1.5)", gained == normal_reward or gained == int(roundf(normal_reward * 1.5)))
		_check("el nivel queda superado hoy", mm.challenge_cleared("normal"))
		_check("no se puede repetir el mismo nivel hoy", not mm.start_challenge("normal"))
		_check("la racha es 1", mm.challenge_streak() == 1)
		# otros niveles siguen libres
		_check("los otros niveles siguen disponibles", mm.start_challenge("hard"))
		mm.end_context()
	# derrota: sin pagar y se puede reintentar
	for id in GameState.roster:
		GameState.set_level(String(id), 1)
	_check("preparar el nivel extremo", mm.start_challenge("extreme"))
	var coins1: int = GameState.coins
	var lose: Dictionary = await _play()
	_check("con equipo nivel 1 el nivel extremo se pierde", bool(lose["finished"]) and not bool(lose["victory"]))
	_check("derrota: no paga y no marca superado", GameState.coins == coins1 and not mm.challenge_cleared("extreme"))
	_check("se puede reintentar tras perder", mm.start_challenge("extreme"))
	mm.end_context()
	# siguiente dia: todo se reinicia y la racha continua
	_set_day(4)
	_check("al dia siguiente el nivel Normal vuelve a estar libre", not mm.challenge_cleared("normal"))
	_check("la racha sigue viva al dia siguiente", mm.challenge_streak() == 1)
	_set_day(7)
	_check("saltando dias la racha se rompe", mm.challenge_streak() == 0)
	# bonus de tipo
	_set_day(3)
	for id in GameState.roster:
		GameState.set_level(String(id), 90)
	var bt: String = String(mm.challenge_today()["bonus_type"])
	var typed: Array = []
	var others: Array = []
	for id in GameState.roster:
		if String(GameState.character_data(String(id)).get("type", "")) == bt:
			typed.append(id)
		else:
			others.append(id)
	if typed.size() >= 2:
		_check("bonus activo con 2+ personajes del tipo", mm.challenge_bonus_active(typed.slice(0, 2)))
	_check("bonus inactivo sin personajes del tipo", not mm.challenge_bonus_active(others.slice(0, 2)))
	# guardado
	GameState.save_game()
	var snapshot: Dictionary = mm.challenge.duplicate(true)
	mm.from_dict({})
	_check("from_dict vacio limpia el desafio", mm.challenge.is_empty())
	mm.from_dict({ "challenge": snapshot })
	_check("to_dict/from_dict conserva el progreso", mm.challenge == snapshot and int(mm.challenge.get("total", 0)) >= 1)
	mm.from_dict({ "challenge": "basura" })
	_check("datos corruptos no rompen", mm.challenge.is_empty())


func _check_screen() -> void:
	_set_day(10)
	GameState.modes.from_dict({})
	_app.call("open_screen", "mode_challenge")
	await _wait(0.5)
	var scr: Control = _app.get("_screens")["mode_challenge"]
	_check("la pantalla del desafio abre", scr.visible)
	_check("muestra la tarjeta de hoy", scr.find_child("TodayCard", true, false) != null)
	for t in ["normal", "hard", "extreme"]:
		_check("hay boton de entrada %s" % t, scr.find_child("Chl_" + t, true, false) != null)
	_app.call("go_back")
	await _wait(0.2)
	_app.call("open_screen", "modes")
	await _wait(0.4)
	var hub: Control = _app.get("_screens")["modes"]
	_check("el hub de modos tiene el desafio diario", hub.find_child("BtnChallenge", true, false) != null)
	_app.call("go_back")
	GameState.meta.now_override = 0
