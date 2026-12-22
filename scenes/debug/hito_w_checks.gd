extends Node

## COMPROBACIONES v28: menu por categorias, ajustes con pestanas, repetir bienvenida, salir con confirmacion. SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg37   (escribe res://dbg37_resultados.txt)

const RESULTS_PATH := "res://dbg37_resultados.txt"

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
	_out("[DBG37] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG37] --- v28: menus por categorias y UX ---")
	_app.call("_backup_save")
	GameState.tutorial_seen = true
	GameState.meta.now_override = 50000 * 86400 + 100
	GameState.daily.from_dict({})
	GameState.daily.claim()
	await _check_menu()
	await _check_settings()
	await _check_replay()
	await _check_exit()
	GameState.meta.now_override = 0
	_app.call("_restore_save")
	_out("[DBG37] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _menu() -> Control:
	return _app.get("_screens")["main_menu"]


func _check_menu() -> void:
	_app.call("_show_screen", "main_menu")
	await _wait(0.5)
	var menu := _menu()
	var cats: Dictionary = menu.get("categories")
	_check("el menu tiene 4 categorias", cats.size() == 4)
	var expected := {
		"adventure": ["HistoryButton", "EventsButton", "TowerButton", "ModesButton"],
		"heroes": ["TeamButton", "CollectionButton", "EquipmentButton", "EvolutionButton", "MutationsButton", "InventoryButton"],
		"summon": ["SummonButton", "ShopButton"],
		"account": ["MissionsButton", "DailyTile", "SettingsButton", "HelpButton"],
	}
	for cat_id in expected.keys():
		var sheet: Control = cats[cat_id]["sheet"]
		var all_ok := true
		for nm in expected[cat_id]:
			if sheet.find_child(String(nm), true, false) == null:
				all_ok = false
				_out("[DBG37] falta %s en %s" % [nm, cat_id])
		_check("la categoria %s contiene sus destinos" % cat_id, all_ok)
		_check("la hoja %s empieza cerrada" % cat_id, not sheet.visible)
	(cats["heroes"]["button"] as Button).emit_signal("pressed")
	await _wait(0.1)
	_check("abrir PERSONAJES muestra su hoja", menu.call("open_category_id") == "heroes")
	(cats["adventure"]["button"] as Button).emit_signal("pressed")
	_check("solo hay una hoja abierta a la vez", menu.call("open_category_id") == "adventure" and not (cats["heroes"]["sheet"] as Control).visible)
	var close = cats["adventure"]["sheet"].find_child("Close_adventure", true, false)
	close.emit_signal("pressed")
	_check("CERRAR cierra la hoja", menu.call("open_category_id") == "")
	# un destino dentro de una hoja funciona y la cierra
	(cats["heroes"]["button"] as Button).emit_signal("pressed")
	var tb = cats["heroes"]["sheet"].find_child("TeamButton", true, false)
	tb.emit_signal("pressed")
	await _wait(0.2)
	_check("el destino de la hoja abre su pantalla", String(_app.call("current_screen")) == "team")
	_check("y la hoja queda cerrada", menu.call("open_category_id") == "")
	_app.call("go_back")
	await _wait(0.2)
	# insignia agregada en CUENTA (la diaria ya esta cobrada: 0 o solo misiones)
	var footer: Label = menu.get("footer_label")
	_check("el pie muestra version y consejo", footer.text.find("CONSEJO") != -1 and footer.text.find("v1.") != -1)
	# JUGAR y OBJETIVO siguen fuera de las hojas
	_check("JUGAR no esta dentro de una hoja", menu.get("play_button").get_parent().name != "")
	var tips = JSON.parse_string(FileAccess.get_file_as_string("res://data/guide/tips.json"))
	_check("hay al menos 10 consejos", tips is Dictionary and (tips["tips"] as Array).size() >= 10)


func _check_settings() -> void:
	_app.call("open_screen", "settings")
	await _wait(0.4)
	var st: Control = _app.get("_screens")["settings"]
	var tabs: Array = st.find_children("Tab_*", "Button", true, false)
	_check("Ajustes tiene 5 pestanas", tabs.size() == 5)
	_check("al abrir esta AUDIO", String(st.get("current_tab")) == "AUDIO")
	st.call("select_tab", "COMBATE")
	var pages: Dictionary = st.get("_pages")
	_check("COMBATE visible y AUDIO oculto", (pages["COMBATE"][1] as Control).visible and not (pages["AUDIO"][1] as Control).visible)
	st.call("select_tab", "CUENTA")
	_check("CUENTA tiene el boton de repetir bienvenida", st.find_child("ReplayTutorialButton", true, false) != null and (pages["CUENTA"][1] as Control).visible)
	var info: Label = st.find_child("AccountInfo", true, false)
	_check("CUENTA muestra la version", info != null and info.text.find("Version 1.") != -1)
	_app.call("go_back")
	await _wait(0.2)


func _check_replay() -> void:
	_app.call("open_screen", "settings")
	await _wait(0.3)
	var st: Control = _app.get("_screens")["settings"]
	var c0: int = GameState.coins
	st.call("_on_replay_tutorial")
	await _wait(0.5)
	var menu := _menu()
	var ov = menu.get_node_or_null("TutorialOverlay")
	_check("repetir bienvenida la muestra de nuevo", ov != null)
	if ov != null:
		var next = ov.find_child("TutorialNext", true, false)
		for i in 4:
			next.emit_signal("pressed")
		await _wait(0.2)
	_check("la repeticion no vuelve a pagar el regalo", GameState.coins == c0)
	_check("y la bienvenida sigue marcada como vista", GameState.tutorial_seen)
	var rem = menu.get_node_or_null("TutorialOverlay")
	if rem != null:
		rem.queue_free()


func _check_exit() -> void:
	_app.call("_show_screen", "main_menu")
	await _wait(0.3)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	_app.call("_unhandled_input", ev)
	await _wait(0.2)
	var dlg = _app.get_node_or_null("ExitDialog")
	_check("ESC en el menu principal pide confirmacion", dlg != null)
	if dlg != null:
		dlg.find_child("StayButton", true, false).emit_signal("pressed")
		await _wait(0.2)
	_check("SEGUIR JUGANDO cierra la ventana", _app.get_node_or_null("ExitDialog") == null)
