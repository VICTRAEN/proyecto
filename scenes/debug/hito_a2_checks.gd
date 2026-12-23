extends Node

## COMPROBACIONES v32: PACTOS (riesgo y recompensa opcionales). SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg41   (escribe res://dbg41_resultados.txt)

const BattleManager := preload("res://core/battle_manager.gd")
const RESULTS_PATH := "res://dbg41_resultados.txt"
const T0 := 1793620800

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
	_out("[DBG41] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG41] --- v32: pactos ---")
	_app.call("_backup_save")
	_fresh()
	_check_data()
	_check_rules()
	await _check_battle()
	_check_save()
	await _check_screens()
	_app.call("_restore_save")
	_out("[DBG41] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _fresh() -> void:
	GameState.roster = GameState.STARTING_ROSTER.duplicate()
	GameState.progress = {}
	GameState.inventory = {}
	GameState.party = GameState.roster.slice(0, 4)
	GameState.coins = 0
	GameState.gems = 100
	GameState.materials = 0
	GameState.ensure_defaults()
	GameState.modes.from_dict({})
	GameState.pacts.from_dict({})
	GameState.tutorial_seen = true
	for id in GameState.roster:
		GameState.set_level(String(id), 100)
	GameState.save_game()


func _check_data() -> void:
	var p = GameState.pacts
	var problems: Array = p.data_problems()
	for x in problems:
		_out("[DBG41] problema: %s" % x)
	_check("los datos no tienen problemas", problems.is_empty())
	_check("hay 8 pactos y maximo 3 activos", p.list().size() == 8 and p.max_active() == 3)
	var risky := true
	for d in p.list():
		if float(d["bonus"]) <= 0.0:
			risky = false
	_check("todos los pactos dan bonus de monedas", risky)


func _check_rules() -> void:
	var p = GameState.pacts
	_check("sin pactos todo es x1 y bonus 0", p.enemy_mult()["hp"] == 1.0 and p.bonus() == 0.0 and not p.is_any_active())
	_check("activar un pacto", p.toggle("colosso") and p.is_active("colosso"))
	_check("vida x1.5 y bonus +20%", is_equal_approx(p.enemy_mult()["hp"], 1.5) and is_equal_approx(p.bonus(), 0.2))
	_check("activar un segundo y un tercero", p.toggle("sangre") and p.toggle("hierro"))
	_check("no se puede activar un cuarto", not p.toggle("viento") and p.active.size() == 3)
	_check("pacto inexistente no se activa", not p.toggle("nope"))
	_check("los bonus se suman (+60%)", is_equal_approx(p.bonus(), 0.6))
	_check("los multiplicadores de stats son independientes", is_equal_approx(p.enemy_mult()["atk"], 1.4) and is_equal_approx(p.enemy_mult()["def"], 1.5) and p.enemy_mult()["spd"] == 1.0)
	_check("quitar un pacto lo desactiva", p.toggle("hierro") and not p.is_active("hierro"))
	p.clear()
	p.toggle("colosso")
	p.toggle("titan")
	_check("los multiplicadores del mismo stat se multiplican (1.5 x 2.5)", is_equal_approx(p.enemy_mult()["hp"], 3.75))
	p.clear()
	var base: Dictionary = DB.get_enemy("raid_sukuna")
	var same: Dictionary = p.scale_enemy(base)
	_check("sin pactos el enemigo no cambia", same["stats"] == base["stats"])
	p.toggle("abismo")
	var sc: Dictionary = p.scale_enemy(base)
	_check("el abismo escala vida, ataque, defensa y velocidad", is_equal_approx(float(sc["stats"]["max_hp"]), roundf(float(base["stats"]["max_hp"]) * 1.5)) and is_equal_approx(float(sc["stats"]["speed"]), roundf(float(base["stats"]["speed"]) * 1.2)) and is_equal_approx(float(sc["stats"]["atk"]), roundf(float(base["stats"]["atk"]) * 1.5)))
	_check("escalar no modifica los datos originales", float(DB.get_enemy("raid_sukuna")["stats"]["max_hp"]) == float(base["stats"]["max_hp"]))
	p.clear()


func _check_battle() -> void:
	var p = GameState.pacts
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var plain_hp := float(GameState.enemy_data()[0]["stats"]["max_hp"])
	p.toggle("titan")
	var big_hp := float(GameState.enemy_data()[0]["stats"]["max_hp"])
	_check("en historia el Pacto del Titan sube la vida x2.5", is_equal_approx(big_hp, roundf(plain_hp * 2.5)))
	GameState.battle_source = GameState.BATTLE_TOWER
	_check("en torre los pactos NO escalan", is_equal_approx(float(GameState.enemy_data()[0]["stats"]["max_hp"]), plain_hp))
	GameState.battle_source = GameState.BATTLE_MODE
	_check("los modos no usan pactos", not GameState.pacts_apply_here())
	GameState.battle_source = GameState.BATTLE_STORY
	_check("historia, stage y evento si", GameState.pacts_apply_here())
	p.clear()
	# 1) victoria SIN pactos: referencia
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var c0: int = GameState.coins
	var r0: Dictionary = await _play()
	_check("combate real sin pactos: victoria", bool(r0["victory"]))
	var base_coins: int = GameState.coins - c0
	_check("sin pactos el informe no trae pactos", (r0["report"].get("pact_names", []) as Array).is_empty())
	# 2) victoria CON 2 pactos
	GameState.modes.from_dict({})
	GameState.story_progress_reset_for_tests() if GameState.has_method("story_progress_reset_for_tests") else null
	p.toggle("cristal")
	p.toggle("sangre")
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var cr: float = float(GameState.enemy_data()[0]["stats"]["atk"])
	var gems0: int = GameState.gems
	var c1: int = GameState.coins
	var r1: Dictionary = await _play()
	_check("combate real con pactos termina", bool(r1["finished"]))
	if bool(r1["victory"]):
		var rep: Dictionary = r1["report"]
		_check("el informe lista los pactos activos", (rep["pact_names"] as Array).size() == 2)
		_check("las monedas extra = base x (+30% +25%)", int(rep["pact_coins"]) == int(roundf(float(int(rep["coins"]) - int(rep["pact_coins"])) * 0.55)))
		_check("las monedas ingresadas coinciden con el informe", GameState.coins - c1 >= int(rep["pact_coins"]))
		_check("primera victoria con cada pacto: 20 gemas", int(rep["pact_gems"]) == 20 and GameState.gems - gems0 >= 20)
		_check("se cuentan las victorias de cada pacto", int(p.wins.get("cristal", 0)) == 1 and int(p.wins.get("sangre", 0)) == 1)
		_check("contador victorias_con_pacto", int(GameState.counters.get("victorias_con_pacto", 0)) == 1)
		var r2: Dictionary = await _replay()
		if bool(r2["victory"]):
			_check("la segunda victoria no repite las gemas de primera vez", int(r2["report"].get("pact_gems", -1)) == 0 and int(p.wins["cristal"]) == 2)
	else:
		_out("[DBG41] info: no se gano el combate con pactos (variacion de combate); se omiten comprobaciones de pago")
		_check("derrota con pactos: no paga bonus", int(r1["report"].get("pact_coins", 0)) == 0)
	_check("el ataque enemigo con Cristal+Sangre es x2.8", is_equal_approx(cr, roundf(float(DB.get_enemy(String(GameState.current_stage_enemies[0]))["stats"]["atk"]) * 2.8)))
	p.clear()
	GameState.reset_battle_context()


func _replay() -> Dictionary:
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	return await _play()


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


func _check_save() -> void:
	var p = GameState.pacts
	p.from_dict({})
	p.toggle("viento")
	p.wins["viento"] = 3
	var snap: Dictionary = p.to_dict()
	GameState.save_game()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(GameState.SAVE_PATH))
	_check("el archivo de guardado contiene los pactos", saved is Dictionary and saved.has("pacts") and (saved["pacts"]["active"] as Array).has("viento"))
	p.from_dict({})
	_check("from_dict vacio limpia", p.active.is_empty() and p.wins.is_empty())
	p.from_dict(snap)
	_check("to_dict/from_dict conserva activos y victorias", p.is_active("viento") and int(p.wins["viento"]) == 3)
	p.from_dict({ "active": "x", "wins": 7 })
	_check("datos corruptos no rompen", p.active.is_empty() and p.wins.is_empty())
	p.from_dict({ "active": ["nope", "colosso", "colosso", "sangre", "hierro", "viento"], "wins": { "nope": 5, "colosso": -2 } })
	_check("se descartan invalidos, repetidos y el exceso del maximo", p.active == ["colosso", "sangre", "hierro"] and p.wins.get("colosso", 0) == 0 and not p.wins.has("nope"))
	p.clear()


func _check_screens() -> void:
	var p = GameState.pacts
	p.clear()
	_app.call("open_screen", "pacts")
	await _wait(0.5)
	var scr: Control = _app.get("_screens")["pacts"]
	_check("la pantalla abre", scr.visible)
	_check("hay un boton por cada pacto", scr.find_children("Pact_*", "Button", true, false).size() == 8)
	(scr.find_child("Pact_colosso", true, false) as Button).pressed.emit()
	await _wait(0.3)
	_check("pulsar activa el pacto", p.is_active("colosso"))
	_check("el resumen muestra el bonus", (scr.find_child("Summary", true, false) as Label).text.contains("+20%"))
	for id in ["sangre", "hierro", "viento"]:
		(scr.find_child("Pact_" + id, true, false) as Button).pressed.emit()
		await _wait(0.2)
	_check("el cuarto no se activa", p.active.size() == 3 and not p.is_active("viento"))
	(scr.find_child("ClearPacts", true, false) as Button).pressed.emit()
	await _wait(0.3)
	_check("DESACTIVAR TODOS limpia", p.active.is_empty())
	_app.call("go_back")
	await _wait(0.2)
	_app.call("open_screen", "main_menu")
	await _wait(0.5)
	var menu: Control = _app.get("_screens")["main_menu"]
	_check("el menu tiene la baldosa PACTOS", menu.find_child("PactsTile", true, false) != null)
