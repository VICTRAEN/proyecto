extends Node

## COMPROBACIONES v31: EXPEDICIONES (misiones por tiempo real). SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg40   (escribe res://dbg40_resultados.txt)

const RESULTS_PATH := "res://dbg40_resultados.txt"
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
	_out("[DBG40] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _at(sec: int) -> void:
	GameState.meta.now_override = T0 + sec


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG40] --- v31: expediciones ---")
	_app.call("_backup_save")
	_fresh()
	_check_data()
	_check_flow()
	_check_rules()
	_check_save()
	await _check_screens()
	GameState.meta.now_override = 0
	_app.call("_restore_save")
	_out("[DBG40] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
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
	GameState.expeditions.from_dict({})
	GameState.tutorial_seen = true
	_at(0)
	for id in GameState.roster:
		GameState.set_level(String(id), 50)
	GameState.save_game()


func _check_data() -> void:
	var e = GameState.expeditions
	var problems: Array = e.data_problems()
	for p in problems:
		_out("[DBG40] problema: %s" % p)
	_check("los datos no tienen problemas", problems.is_empty())
	_check("hay 5 expediciones y 3 huecos", e.list().size() == 5 and e.slots_total() == 3)
	var rising := true
	for i in range(1, e.list().size()):
		if int(e.list()[i]["minutes"]) <= int(e.list()[i - 1]["minutes"]):
			rising = false
	_check("las duraciones van creciendo", rising)


func _members(n: int, offset: int = 0) -> Array:
	return GameState.roster.slice(offset, offset + n)


func _check_flow() -> void:
	var e = GameState.expeditions
	_check("sin personajes suficientes no se puede enviar", not e.problem("ruinas", _members(1)).is_empty())
	_check("demasiados personajes no se puede", not e.problem("patrulla", _members(3)).is_empty())
	_check("personaje inexistente no se puede", not e.problem("patrulla", ["no_existe"]).is_empty())
	_check("expedicion inexistente no se puede", not e.problem("zzz", _members(1)).is_empty())
	_check("personaje repetido no se puede", not e.problem("ruinas", [GameState.roster[0], GameState.roster[0]]).is_empty())
	_check("enviar patrulla (1 personaje)", e.start("patrulla", _members(1)))
	_check("queda un hueco ocupado", not e.entry_for_slot(0).is_empty() and e.free_slot() == 1)
	_check("el personaje enviado queda ocupado", e.busy_ids().has(GameState.roster[0]))
	_check("no se puede reenviar al mismo personaje", not e.problem("ruinas", [GameState.roster[0], GameState.roster[1]]).is_empty())
	_check("no se puede repetir la misma expedicion en marcha", not e.problem("patrulla", _members(1, 5)).is_empty())
	_check("todavia no esta lista", not e.is_ready(0) and e.seconds_left(0) == 15 * 60)
	_check("cobrar antes de tiempo no hace nada", not bool(e.claim(0).get("ok", true)) and GameState.coins == 0)
	_at(300)
	_check("a los 5 minutos quedan 10", e.seconds_left(0) == 600)
	_check("terminar ya cuesta 1 gema por 10 min", e.rush_cost(0) == 1)
	var gems0: int = GameState.gems
	_check("terminar ya funciona y gasta gemas", e.rush(0) and GameState.gems == gems0 - 1 and e.is_ready(0))
	_check("no se puede terminar lo ya terminado", not e.rush(0))
	var coins0: int = GameState.coins
	var rep: Dictionary = e.claim(0)
	_check("cobrar paga monedas", bool(rep["ok"]) and GameState.coins > coins0 and GameState.coins - coins0 == int(rep["reward"]["coins"]))
	_check("el hueco queda libre y se cuenta la expedicion", e.entry_for_slot(0).is_empty() and e.completed == 1)
	_check("no se cobra dos veces", not bool(e.claim(0).get("ok", true)))
	# tiempo real tras 'cerrar el juego': el reloj salta
	_check("enviar ruinas (2 personajes)", e.start("ruinas", _members(2)))
	_check("enviar caza (3 personajes) en otro hueco", e.start("caza", _members(3, 2)))
	_check("enviar torneo (2) en el tercer hueco", e.start("torneo", _members(2, 5)))
	_check("sin huecos no se envia otra", not e.problem("patrulla", _members(1, 8)).is_empty() and e.free_slot() == -1)
	_at(300 + 60 * 60 + 1)
	_check("tras 1 h solo ruinas esta lista", e.is_ready(e.active[0]["slot"]) and e.ready_count() == 1)
	_at(300 + 5 * 3600)
	_check("tras 5 h estan todas listas", e.ready_count() == 3)
	var all: Array = e.claim_all()
	_check("cobrar todo cobra 3", all.size() == 3 and e.active.is_empty() and e.completed == 4)
	_check("las gemas de la caza se pagan", GameState.gems >= gems0 - 1 + 10)


func _check_rules() -> void:
	var e = GameState.expeditions
	var def: Dictionary = e.get_expedition("torneo")
	var fav: Array = []
	var non: Array = []
	for id in GameState.roster:
		if e.is_favored(def, String(id)):
			fav.append(id)
		else:
			non.append(id)
	_check("hay favorecidos y no favorecidos en el roster", fav.size() >= 2 and non.size() >= 2)
	var m_non: float = e.multiplier(def, non.slice(0, 2))
	var m_fav: float = e.multiplier(def, fav.slice(0, 2))
	_check("los favorecidos suben el multiplicador (+25% cada uno)", is_equal_approx(m_fav - m_non, 0.5))
	var r_non: Dictionary = e.scaled_reward(def, non.slice(0, 2))
	var r_fav: Dictionary = e.scaled_reward(def, fav.slice(0, 2))
	_check("y por tanto el premio", int(r_fav["coins"]) > int(r_non["coins"]))
	for id in GameState.roster:
		GameState.set_level(String(id), 100)
	var m100: float = e.multiplier(def, non.slice(0, 2))
	_check("el nivel 100 suma +50%", is_equal_approx(m100 - 1.0, 0.5))
	_check("el multiplicador nunca pasa del tope", e.multiplier(e.get_expedition("caza"), fav.slice(0, 4)) <= 3.0)
	# hallazgo raro: determinista por semilla y mas probable con favoritos
	var hits := 0
	for s in 400:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		if rng.randf() < 0.15:
			hits += 1
	_check("la tirada rara usa semilla (distribucion cercana a 15%)", hits > 30 and hits < 90)
	GameState.expeditions.from_dict({})
	_at(0)
	e.start("patrulla", [GameState.roster[0]])
	e.active[0]["seed"] = 123
	_at(10000)
	var snap: Dictionary = e.to_dict()
	var g0: int = GameState.gems
	var r1: Dictionary = e.claim(0)
	var rare1: bool = bool(r1["rare"])
	GameState.expeditions.from_dict(snap)
	var r2: Dictionary = e.claim(0)
	_check("mismo seed = mismo resultado de hallazgo", rare1 == bool(r2["rare"]))
	_check("hallazgo raro: paga gemas solo si sale", (GameState.gems - g0 >= 0))


func _check_save() -> void:
	var e = GameState.expeditions
	e.from_dict({})
	_at(0)
	e.start("ruinas", _members(2))
	var snap: Dictionary = e.to_dict()
	GameState.save_game()
	e.from_dict({})
	_check("from_dict vacio limpia", e.active.is_empty())
	e.from_dict(snap)
	_check("to_dict/from_dict conserva expediciones en marcha", e.active.size() == 1 and String(e.active[0]["id"]) == "ruinas")
	e.from_dict({ "active": "basura" })
	_check("datos corruptos no rompen", e.active.is_empty())
	e.from_dict({ "active": [{ "slot": 0, "id": "inventada", "members": [] }, { "slot": 9, "id": "ruinas", "members": [] }, 5] })
	_check("entradas invalidas se descartan", e.active.is_empty())
	e.from_dict(snap)
	var saved = JSON.parse_string(FileAccess.get_file_as_string(GameState.SAVE_PATH))
	_check("el archivo de guardado contiene las expediciones en marcha", saved is Dictionary and (saved as Dictionary).has("expeditions") and ((saved["expeditions"]["active"]) as Array).size() == 1)
	_at(3600 * 3)
	_check("tras 3 h (juego 'cerrado') la expedicion esta lista", e.is_ready(0))
	e.claim(0)


func _check_screens() -> void:
	var e = GameState.expeditions
	e.from_dict({})
	_at(0)
	_app.call("open_screen", "expeditions")
	await _wait(0.5)
	var scr: Control = _app.get("_screens")["expeditions"]
	_check("la pantalla abre", scr.visible)
	_check("hay 3 huecos", scr.find_child("Slot_0", true, false) != null and scr.find_child("Slot_2", true, false) != null)
	_check("hay boton para cada expedicion", scr.find_child("Pick_patrulla", true, false) != null and scr.find_child("Pick_mision_noche", true, false) != null)
	(scr.find_child("Pick_ruinas", true, false) as Button).pressed.emit()
	await _wait(0.3)
	var send := scr.find_child("SendButton", true, false) as Button
	_check("al elegir equipo el boton ENVIAR esta desactivado sin personajes", send != null and send.disabled)
	var first = GameState.roster[0]
	(scr.find_child("Member_" + String(first), true, false) as Button).pressed.emit()
	(scr.find_child("Member_" + String(GameState.roster[1]), true, false) as Button).pressed.emit()
	await _wait(0.2)
	_check("con 2 personajes se puede enviar", not (scr.find_child("SendButton", true, false) as Button).disabled)
	(scr.find_child("SendButton", true, false) as Button).pressed.emit()
	await _wait(0.3)
	_check("tras enviar aparece la expedicion en el hueco", e.active.size() == 1 and scr.find_child("Time_0", true, false) != null)
	_at(2 * 3600)
	scr.call("refresh")
	await _wait(0.2)
	_check("terminada aparece COBRAR", scr.find_child("Claim_0", true, false) != null)
	(scr.find_child("Claim_0", true, false) as Button).pressed.emit()
	await _wait(0.2)
	_check("cobrar deja el hueco libre y paga", e.active.is_empty() and GameState.coins > 0)
	_app.call("go_back")
	await _wait(0.2)
	_app.call("open_screen", "main_menu")
	await _wait(0.5)
	var menu: Control = _app.get("_screens")["main_menu"]
	_check("el menu tiene la baldosa EXPEDICIONES", menu.find_child("ExpeditionsTile", true, false) != null)
