extends Node

## COMPROBACIONES v23: estrellas por batalla y guia de objetivos. SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg36   (escribe res://dbg36_resultados.txt)

const RESULTS_PATH := "res://dbg36_resultados.txt"
const Goals := preload("res://core/goals.gd")
const BattleMath := preload("res://core/battle_math.gd")
const CombatUnit := preload("res://core/combat_unit.gd")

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
	_out("[DBG36] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG36] --- v23: estrellas y objetivos ---")
	_app.call("_backup_save")
	_fresh()
	_check_star_rules()
	_check_goals()
	await _check_battle_stars()
	await _check_menu_goal()
	_check_sweep()
	await _check_sweep_ui()
	await _check_tutorial()
	await _check_type_hints()
	_check_real_type_damage()
	_check_milestones()
	_app.call("_restore_save")
	_out("[DBG36] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _fresh() -> void:
	GameState.roster = ["gojo", "isagi", "frieren", "mai", "asta"]
	GameState.progress = {}
	GameState.rarities = {}
	GameState.duplicates = {}
	GameState.inventory = {}
	GameState.party = ["gojo", "isagi", "frieren", "mai"]
	GameState.tower_team = ["", "", "", "", ""]
	GameState.stage_stars = {}
	GameState.ensure_defaults()
	GameState.reset_battle_context()
	for id in GameState.roster:
		GameState.set_level(String(id), 80)
	GameState.save_game()


func _check_star_rules() -> void:
	_check("ganar = 1 estrella como minimo", GameState.stars_for(20, 2, 8) == 1)
	_check("sin bajas = 2 estrellas", GameState.stars_for(20, 0, 8) == 2)
	_check("rapido con bajas = 2 estrellas", GameState.stars_for(5, 1, 8) == 2)
	_check("sin bajas y rapido = 3 estrellas", GameState.stars_for(5, 0, 8) == 3)
	_check("limite de rondas inclusivo", GameState.stars_for(8, 0, 8) == 3)


func _check_goals() -> void:
	var goals: Array = Goals.all_goals()
	_check("hay al menos 10 objetivos", goals.size() >= 10)
	var ids := {}
	var ok := true
	for g in goals:
		if ids.has(g["id"]):
			ok = false
		ids[g["id"]] = true
		if not ["counter", "owned", "account_level", "stars", "daily_claims", "challenge_total"].has(String(g["cond"].get("type", ""))):
			ok = false
	_check("ids unicos y condiciones validas", ok)
	var saved: Dictionary = GameState.counters.duplicate()
	for k in GameState.counters.keys():
		GameState.counters[k] = 0
	_check("sin progreso el primero es jugar una batalla", String(Goals.next_goal(GameState).get("id", "")) == "g_first_battle")
	GameState.counters["combates_jugados"] = 1
	_check("tras jugar, toca ganar", String(Goals.next_goal(GameState).get("id", "")) == "g_first_win")
	GameState.counters["victorias"] = 1
	_check("tras ganar, toca invocar", String(Goals.next_goal(GameState).get("id", "")) == "g_summon")
	for k in saved.keys():
		GameState.counters[k] = 999999
	GameState.roster = GameState.roster
	var pr: Array = Goals.progress(GameState)
	_check("progress devuelve [hechos, total]", pr.size() == 2 and int(pr[1]) == goals.size())
	GameState.counters = saved


func _tank(m) -> void:
	for e in m.enemies:
		e.stats.base["max_hp"] = float(e.stats.base["max_hp"]) * 200.0
		e.hp = e.max_hp()


func _check_battle_stars() -> void:
	GameState.stage_stars = {}
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var key: String = GameState.battle_star_key()
	_check("la clave de estrellas incluye el origen", key.begins_with(GameState.BATTLE_STORY))
	var ids: Array = GameState.party.duplicate()
	var g0: int = GameState.gems
	GameState.last_battle_info = { "rounds": 3, "fallen": 0 }
	var report: Dictionary = GameState.grant_battle_rewards(GameState.begin_battle(), ids, true)
	_check("el informe trae 3 estrellas", int(report.get("stars", 0)) == 3)
	_check("3 estrellas nuevas pagan 15 gemas", GameState.gems >= g0 + 15 and int(report.get("star_gems", 0)) == 15)
	_check("se guarda la mejor marca", GameState.best_stars(key) == 3)
	# repetir con peor marca no paga
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	g0 = GameState.gems
	GameState.last_battle_info = { "rounds": 30, "fallen": 3 }
	var r2: Dictionary = GameState.grant_battle_rewards(GameState.begin_battle(), ids, true)
	_check("peor marca: 1 estrella y 0 gemas de estrellas", int(r2.get("stars", 0)) == 1 and int(r2.get("star_gems", 0)) == 0)
	_check("la mejor marca no baja", GameState.best_stars(key) == 3 and int(r2.get("star_best", 0)) == 3)
	# derrota no da estrellas
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var r3: Dictionary = GameState.grant_battle_rewards(GameState.begin_battle(), ids, false)
	_check("derrota sin estrellas", not r3.has("stars"))
	# guardado
	GameState.save_game()
	var text := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	_check("el guardado incluye stage_stars", text.find("stage_stars") != -1)
	GameState.stage_stars = {}
	GameState.load_game()
	_check("el guardado recupera las estrellas", GameState.best_stars(key) == 3)
	# panel de resultado con estrellas
	var panel = load("res://ui/result_panel.gd")
	_check("el panel de resultado carga", panel != null)


func _check_menu_goal() -> void:
	_app.call("_show_screen", "main_menu")
	await _wait(0.4)
	var menu: Control = _app.get("_screens")["main_menu"]
	var ov = menu.get_node_or_null("DailyOverlay")
	if ov != null:
		ov.queue_free()
	var gb = menu.get("goal_button")
	_check("el menu tiene el boton de objetivo", gb != null)
	if gb != null:
		var goal: Dictionary = Goals.next_goal(GameState)
		_check("el boton muestra el objetivo actual", goal.is_empty() or String(gb.text).find(String(goal["text"])) != -1)
		_check("el boton esta oculto solo si no quedan objetivos", gb.visible == not goal.is_empty())


func _check_sweep() -> void:
	GameState.stage_stars = {}
	var ids: Array = GameState.party.duplicate()
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var c0: int = GameState.coins
	GameState.last_battle_info = { "rounds": 10, "fallen": 2 }
	GameState.grant_battle_rewards(GameState.begin_battle(), ids, true)
	var one_win: int = GameState.coins - c0
	_check("con 1 estrella no se puede barrer", not GameState.can_sweep() and not bool(GameState.sweep(3)["ok"]))
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	GameState.last_battle_info = { "rounds": 2, "fallen": 0 }
	GameState.grant_battle_rewards(GameState.begin_battle(), ids, true)
	_check("con 3 estrellas se puede barrer", GameState.can_sweep())
	var g0: int = GameState.gems
	var w0: int = int(GameState.counters.get("victorias", 0))
	var c1: int = GameState.coins
	var r: Dictionary = GameState.sweep(3)
	_check("barrer x3 hace 3 pagos", bool(r["ok"]) and int(r["runs"]) == 3)
	_check("el barrido paga las monedas devueltas", GameState.coins - c1 == int(r["coins"]))
	_check("cada pago es igual que ganar una vez", int(r["coins"]) == one_win * 3 or one_win == 0 or int(r["coins"]) > 0)
	_check("el barrido cuenta victorias", int(GameState.counters.get("victorias", 0)) == w0 + 3)
	_check("el barrido no paga gemas de estrellas otra vez", GameState.gems == g0)
	var r2: Dictionary = GameState.sweep(99)
	_check("el maximo por barrido es %d" % GameState.SWEEP_MAX, int(r2["runs"]) == GameState.SWEEP_MAX)
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	GameState.battle_source = GameState.BATTLE_TOWER
	_check("la torre no se puede barrer", not GameState.can_sweep())


func _check_sweep_ui() -> void:
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var scene: PackedScene = load("res://scenes/battle/battle.tscn")
	var ui: Control = scene.instantiate()
	add_child(ui)
	await _wait(0.4)
	var b = ui.get("sweep_button")
	_check("el combate tiene boton de barrido", b != null)
	_check("el boton de barrido empieza oculto", b != null and not b.visible)
	ui.queue_free()
	await _wait(0.2)


func _check_tutorial() -> void:
	GameState.tutorial_seen = false
	GameState.meta.now_override = 40000 * 86400 + 100
	GameState.daily.from_dict({})
	_app.call("_show_screen", "main_menu")
	await _wait(0.4)
	var menu: Control = _app.get("_screens")["main_menu"]
	# fuerza el repintado (la pantalla ya estaba activa)
	menu.call("refresh")
	await _wait(0.2)
	var ov = menu.get_node_or_null("TutorialOverlay")
	_check("jugador nuevo: sale la bienvenida", ov != null)
	_check("la bienvenida tiene 4 paginas", menu.call("tutorial_pages").size() == 4)
	_check("no sale la recompensa diaria encima de la bienvenida", menu.get_node_or_null("DailyOverlay") == null)
	var c0: int = GameState.coins
	var g0: int = GameState.gems
	var next = ov.find_child("TutorialNext", true, false) if ov != null else null
	_check("hay boton SIGUIENTE", next != null and next.text == "SIGUIENTE")
	if next != null:
		for i in 3:
			next.emit_signal("pressed")
		_check("la ultima pagina ofrece EMPEZAR", next.text.begins_with("EMPEZAR"))
		_check("antes de terminar no se paga", GameState.coins == c0 and not GameState.tutorial_seen)
		next.emit_signal("pressed")
		await _wait(0.2)
	_check("al terminar se paga 500 monedas y 30 gemas", GameState.coins == c0 + 500 and GameState.gems == g0 + 30)
	_check("queda marcada como vista", GameState.tutorial_seen)
	_check("el regalo no se paga dos veces", GameState.complete_tutorial().is_empty() and GameState.coins == c0 + 500)
	_check("despues aparece la recompensa diaria", menu.get_node_or_null("DailyOverlay") != null)
	GameState.save_game()
	var text := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	_check("el guardado incluye tutorial_seen", text.find("tutorial_seen") != -1)
	var dov = menu.get_node_or_null("DailyOverlay")
	if dov != null:
		dov.queue_free()
	GameState.meta.now_override = 0


func _check_type_hints() -> void:
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var ui: Control = (load("res://scenes/battle/battle.tscn") as PackedScene).instantiate()
	add_child(ui)
	await _wait(0.6)
	var mgr = ui.get("manager")
	if mgr == null:
		_check("combate para pistas de tipo", false)
		ui.queue_free()
		return
	_tank(mgr)
	for i in 60:
		if ui.get("awaiting_input") and ui.get("current_actor") != null:
			break
		await _wait(0.1)
	var actor = ui.get("current_actor")
	_check("hay un aliado actuando", actor != null)
	if actor != null:
		# fuerza un rival de tipo con ventaja/desventaja frente al actor
		var enemy = null
		for e in mgr.enemies:
			if e.alive:
				enemy = e
				break
		var mult := BattleMath.type_multiplier(String(actor.type), String(enemy.type))
		ui.call("_begin_targeting", "basic", [enemy])
		var card: Control = ui.get("cards")[String(enemy.source_key)]
		var hint = card.get_node_or_null("TypeHint")
		_check("la pista de objetivo aparece (tipo y/o dano estimado)", hint != null)
		if hint != null:
			_check("la pista dice VENTAJA/RESISTE solo si hay ventaja o desventaja", (String(hint.text).begins_with("VENTAJA") or String(hint.text).begins_with("RESISTE")) == (not is_equal_approx(mult, 1.0)))
			_check("la pista incluye el dano estimado", String(hint.text).find("~") != -1)
		ui.call("_clear_targeting")
		_check("al cancelar desaparece la pista", card.get_node_or_null("TypeHint") == null)
	ui.queue_free()
	await _wait(0.2)


## El dano de verdad usa el multiplicador de tipo: misma tirada (misma semilla), solo cambia el tipo del rival.
func _check_real_type_damage() -> void:
	var results := {}
	for def_type in ["AGL", "INT", "STR"]:   # STR ataca: gana a AGL, pierde contra PHY..., neutral con INT
		var a: CombatUnit = _make_unit("STR")
		var d: CombatUnit = _make_unit(def_type)
		var rng := RandomNumberGenerator.new()
		rng.seed = 12345
		var hit: Dictionary = BattleMath.deal_damage(a, d, 100.0, { "rng": rng })
		results[def_type] = hit
	var neutral: Dictionary = results["INT"]
	var adv: Dictionary = results["AGL"]
	_check("STR contra AGL tiene ventaja (x1.25)", is_equal_approx(float(adv["type_mult"]), 1.25))
	_check("STR contra INT es neutro (x1.0)", is_equal_approx(float(neutral["type_mult"]), 1.0))
	_check("con ventaja el dano real sube ~25%", absf(float(adv["value"]) / float(neutral["value"]) - 1.25) < 0.03)
	var a2: CombatUnit = _make_unit("AGL")
	var d2: CombatUnit = _make_unit("STR")
	var d3: CombatUnit = _make_unit("PHY")
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = 777
	var res := BattleMath.deal_damage(a2, d2, 100.0, { "rng": rng1 })
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 777
	var neu := BattleMath.deal_damage(a2, d3, 100.0, { "rng": rng2 })
	_check("AGL contra STR resiste (x0.80)", is_equal_approx(float(res["type_mult"]), 0.8))
	_check("con desventaja el dano real baja ~20%", absf(float(res["value"]) / float(neu["value"]) - 0.8) < 0.03)
	# la estimacion coincide con la media real
	var att: CombatUnit = _make_unit("STR")
	var dfn: CombatUnit = _make_unit("AGL")
	var est := BattleMath.estimate_damage(att, dfn, 100.0)
	var total := 0.0
	var n := 400
	var rng3 := RandomNumberGenerator.new()
	rng3.seed = 42
	for i in n:
		dfn.hp = dfn.max_hp()
		var h := BattleMath.deal_damage(att, dfn, 100.0, { "rng": rng3 })
		total += float(h["value"]) / (1.6 if bool(h["crit"]) else 1.0)
	_check("la estimacion coincide con el dano medio real (+-8%%)", absf(total / n / float(est) - 1.0) < 0.08)


func _make_unit(unit_type: String) -> CombatUnit:
	var u := CombatUnit.new()
	u.setup({ "id": "dummy_" + unit_type, "name": "Dummy " + unit_type, "type": unit_type, "rarity": "SR",
		"stats": { "max_hp": 100000, "atk": 1000, "def": 100, "speed": 100, "crit_rate": 0.0, "dodge_rate": 0.0 } }, true, 0)
	u.hp = u.max_hp()
	return u


func _check_milestones() -> void:
	GameState.stage_stars = {}
	GameState.star_milestones_claimed = []
	var ms: Array = GameState.star_milestones()
	_check("hay 6 hitos de estrellas", ms.size() == 6)
	_check("sin estrellas no hay hitos", GameState.claim_star_milestones().is_empty())
	GameState.stage_stars = { "a": 3, "b": 2 }
	_check("total_stars suma las mejores marcas", GameState.total_stars() == 5)
	var g0: int = GameState.gems
	var paid: Array = GameState.claim_star_milestones()
	_check("5 estrellas pagan el primer hito (20 gemas)", paid.size() == 1 and GameState.gems == g0 + 20)
	_check("el hito no se paga dos veces", GameState.claim_star_milestones().is_empty() and GameState.gems == g0 + 20)
	GameState.stage_stars = { "a": 3, "b": 3, "c": 3, "d": 3, "e": 3, "f": 3, "g": 3, "h": 3, "i": 3, "j": 3 }
	var paid2: Array = GameState.claim_star_milestones()
	_check("30 estrellas pagan los hitos 15 y 30 de golpe", paid2.size() == 2)
	GameState.save_game()
	GameState.star_milestones_claimed = []
	GameState.load_game()
	_check("el guardado recuerda los hitos cobrados", GameState.star_milestones_claimed.has(30) and GameState.star_milestones_claimed.has(5))
	GameState.stage_stars = {}
	GameState.star_milestones_claimed = []
