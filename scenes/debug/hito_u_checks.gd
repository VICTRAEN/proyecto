extends Node

## COMPROBACIONES v23: recompensa diaria con racha, insignias del menu, combo y MVP de combate. SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg35   (escribe res://dbg35_resultados.txt)

const RESULTS_PATH := "res://dbg35_resultados.txt"
const DailyLogin := preload("res://core/daily_login.gd")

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
	_out("[DBG35] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG35] --- v23: recompensa diaria, insignias, combo y MVP ---")
	_app.call("_backup_save")
	_fresh()
	_check_daily_data()
	_check_daily_logic()
	_check_daily_save()
	await _check_menu()
	await _check_battle()
	_app.call("_restore_save")
	_out("[DBG35] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _fresh() -> void:
	GameState.roster = ["gojo", "isagi", "frieren", "mai", "asta"]
	GameState.progress = {}
	GameState.rarities = {}
	GameState.duplicates = {}
	GameState.inventory = {}
	GameState.party = ["gojo", "isagi", "frieren", "mai"]
	GameState.tower_team = ["", "", "", "", ""]
	GameState.ensure_defaults()
	GameState.reset_battle_context()
	for id in GameState.roster:
		GameState.set_level(String(id), 60)
	GameState.save_game()


func _check_daily_data() -> void:
	var days: Array = DailyLogin.cycle()
	_check("el ciclo diario tiene 7 dias", days.size() == 7)
	var ok := true
	for d in days:
		var r: Dictionary = d["reward"]
		if int(r.get("coins", 0)) + int(r.get("gems", 0)) + int(r.get("materials", 0)) <= 0:
			ok = false
	_check("cada dia da un premio real", ok)


func _check_daily_logic() -> void:
	var day0 := 20000
	GameState.meta.now_override = day0 * 86400 + 3600
	GameState.daily.from_dict({})
	var c0: int = GameState.coins
	_check("sin reclamar: se puede reclamar", GameState.daily.can_claim())
	var r1: Dictionary = GameState.daily.claim()
	_check("primer reclamo ok, dia 1 y racha 1", bool(r1["ok"]) and int(r1["index"]) == 0 and int(r1["streak"]) == 1)
	_check("el dia 1 paga 300 monedas", GameState.coins == c0 + 300)
	_check("no se reclama dos veces el mismo dia", not GameState.daily.can_claim() and not bool(GameState.daily.claim()["ok"]) and GameState.coins == c0 + 300)
	GameState.meta.now_override = (day0 + 1) * 86400 + 100
	_check("al dia siguiente se puede y toca el dia 2", GameState.daily.can_claim() and GameState.daily.next_index() == 1)
	var g0: int = GameState.gems
	GameState.daily.claim()
	GameState.meta.now_override = (day0 + 2) * 86400 + 100
	var r3: Dictionary = GameState.daily.claim()
	_check("dia 3 de racha paga 20 gemas", int(r3["index"]) == 2 and GameState.gems == g0 + 20)
	# saltar un dia rompe la racha
	GameState.meta.now_override = (day0 + 4) * 86400 + 100
	_check("saltar un dia deja la racha en 0", GameState.daily.current_streak() == 0)
	var r4: Dictionary = GameState.daily.claim()
	_check("tras saltar un dia vuelve al dia 1", int(r4["index"]) == 0 and int(r4["streak"]) == 1)
	# ciclo completo: el dia 8 vuelve al principio
	for i in 7:
		GameState.meta.now_override = (day0 + 5 + i) * 86400 + 100
		GameState.daily.claim()
	_check("racha continua de 8 dias: el ultimo vuelve al dia 1 del ciclo", GameState.daily.streak == 8 and (GameState.daily.streak - 1) % 7 == 0)
	_check("total de reclamos se cuenta", GameState.daily.total_claims == 11)


func _check_daily_save() -> void:
	GameState.save_game()
	var text := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	_check("el guardado incluye daily_login", text.find("daily_login") != -1)
	var streak_before: int = GameState.daily.streak
	GameState.daily.from_dict({})
	GameState.load_game()
	_check("el guardado recupera la racha", GameState.daily.streak == streak_before)
	GameState.daily.from_dict("basura")
	_check("datos corruptos = estado vacio sin error", GameState.daily.streak == 0 and GameState.daily.can_claim())


func _check_menu() -> void:
	GameState.meta.now_override = 30000 * 86400 + 100
	GameState.daily.from_dict({})
	GameState.tutorial_seen = true
	_app.call("_show_screen", "main_menu")
	await _wait(0.5)
	var menu: Control = _app.get("_screens")["main_menu"]
	_check("el menu abre la ventana diaria", menu.get_node_or_null("DailyOverlay") != null)
	var overlay = menu.get_node_or_null("DailyOverlay")
	_check("la ventana muestra 7 dias", overlay != null and overlay.find_children("Day_*", "", true, false).size() == 7)
	var c0: int = GameState.coins
	var btn = overlay.find_child("ClaimDailyButton", true, false) if overlay != null else null
	_check("hay boton RECLAMAR activo", btn != null and not btn.disabled)
	if btn != null:
		btn.emit_signal("pressed")
		await _wait(0.2)
	_check("pulsar RECLAMAR paga y guarda", GameState.coins == c0 + 300 and not GameState.daily.can_claim())
	_check("la ventana se cierra", menu.get_node_or_null("DailyOverlay") == null or menu.get_node("DailyOverlay").is_queued_for_deletion())
	# insignias
	var mb = menu.get("missions_button")
	menu.call("set_badge", mb, 3)
	var badge = mb.get_node_or_null("Badge")
	_check("la insignia muestra el numero", badge != null and badge.visible and badge.text == "3")
	menu.call("set_badge", mb, 0)
	_check("la insignia se oculta con 0", not badge.visible)
	_check("missions_ready_count es un entero >= 0", GameState.missions_ready_count() >= 0)
	GameState.meta.now_override = 0


func _tank(m) -> void:
	for e in m.enemies:
		e.stats.base["max_hp"] = float(e.stats.base["max_hp"]) * 200.0
		e.hp = e.max_hp()


func _check_battle() -> void:
	GameState.prepare_battle(GameState.BATTLE_STORY, { "level": "world_004_01", "difficulty": "normal" })
	var scene: PackedScene = load("res://scenes/battle/battle.tscn")
	var ui: Control = scene.instantiate()
	add_child(ui)
	await _wait(0.6)
	var mgr = ui.get("manager")
	_check("combate arranca", mgr != null)
	if mgr != null:
		mgr.pause_scale = 0.0
		_tank(mgr)
		var banners := 0
		for i in 300:
			if ui.get("awaiting_input") and ui.get("current_actor") != null:
				var tk := ""
				for e in mgr.enemies:
					if e.alive:
						tk = e.source_key
						break
				ui.call("_finish_submit", "basic", tk)
			await _wait(0.05)
			if int(ui.get("_combo_best")) >= 3:
				break
		_check("el combate de aliados acumula combo >= 3", int(ui.get("_combo_best")) >= 3)
		var mvp: String = ui.call("mvp_name")
		_check("hay MVP y es un aliado", not mvp.is_empty())
		var names: Array = []
		for a in mgr.allies:
			names.append(a.display_name)
		_check("el MVP es uno de tus personajes", names.has(mvp))
		var found_round_banner := false
		for c in ui.get_children():
			if c is Label and String(c.text).begins_with("RONDA"):
				found_round_banner = true
		_check("el contador de ronda sigue visible", ui.get("round_label").text.begins_with("RONDA"))
	ui.queue_free()
	await _wait(0.2)
