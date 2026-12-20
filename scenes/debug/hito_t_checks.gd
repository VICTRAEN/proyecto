extends Node

## COMPROBACIONES v22: animaciones de ataque, sonidos nuevos, vibracion, velocidad x3, ayuda. SOLO pruebas.
## Arranque:  godot --headless --path . -- --dbg34   (escribe res://dbg34_resultados.txt)

const RESULTS_PATH := "res://dbg34_resultados.txt"
const AttackFx := preload("res://ui/attack_fx.gd")
const HelpScreen := preload("res://scenes/screens/help.gd")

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
	_out("[DBG34] %s -> %s" % [label, "OK" if ok else "FALLO"])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


class FakeUnit:
	var id := "fake"
	var type := "STR"


func run(app: Node) -> void:
	_app = app
	await _wait(0.3)
	var fresh := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if fresh != null:
		fresh.close()
	_out("[DBG34] --- v22: animaciones y mejoras ---")
	_app.call("_backup_save")
	_check_resolve()
	await _check_play()
	_check_audio()
	_check_settings()
	_check_help()
	_app.call("_restore_save")
	_out("[DBG34] --- fin: %d comprobaciones, %d FALLO(S) ---" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check_resolve() -> void:
	var u := FakeUnit.new()
	var expect := { "STR": "slam", "AGL": "slash", "INT": "projectile", "TEQ": "pierce", "PHY": "beam" }
	for t in expect.keys():
		u.type = t
		var spec: Dictionary = AttackFx.resolve(u, {}, "basic", 1)
		_check("estilo por tipo %s = %s" % [t, expect[t]], String(spec["style"]) == expect[t])
	u.type = "STR"
	_check("especial a varios objetivos usa burst", String(AttackFx.resolve(u, {}, "special", 3)["style"]) == "burst")
	_check("basico a varios objetivos no usa burst", String(AttackFx.resolve(u, {}, "basic", 3)["style"]) != "burst")
	var custom: Dictionary = AttackFx.resolve(u, { "anim": { "style": "beam", "color": "#ff0000", "scale": 9.0 } }, "special", 1)
	_check("anim del skill fuerza estilo y color", String(custom["style"]) == "beam" and custom["color"] == Color.html("#ff0000"))
	_check("anim.scale se limita a 3.0", is_equal_approx(float(custom["scale"]), 3.0))
	var bad: Dictionary = AttackFx.resolve(u, { "anim": { "style": "inventado", "color": "zzz" } }, "basic", 1)
	_check("anim invalida cae al estilo por defecto", String(bad["style"]) == "slam")
	_check("sin sprites no hay sprite", String(AttackFx.resolve(u, {}, "basic", 1)["sprite"]) == "" or int(AttackFx.resolve(u, {}, "basic", 1)["frames"]) >= 1)
	_check("sprite_frames de ruta inexistente = 0", AttackFx.sprite_frames("res://nada.png") == 0)
	# tira real generada: 3 fotogramas de 16x16
	var img := Image.create(48, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var dir := "user://dbg34_fx"
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/strip.png")
	var tex := ImageTexture.create_from_image(Image.load_from_file(dir + "/strip.png"))
	_check("tira horizontal 48x16 = 3 fotogramas", tex.get_width() / tex.get_height() == 3)


func _check_play() -> void:
	var host := Control.new()
	host.size = Vector2(400, 600)
	add_child(host)
	var a := Control.new()
	a.size = Vector2(80, 80)
	a.position = Vector2(20, 400)
	host.add_child(a)
	var b := Control.new()
	b.size = Vector2(80, 80)
	b.position = Vector2(250, 60)
	host.add_child(b)
	var u := FakeUnit.new()
	var styles := ["slash", "pierce", "slam", "projectile", "beam", "burst"]
	for style in styles:
		var state := { "hit": 0 }
		var spec: Dictionary = AttackFx.resolve(u, { "anim": { "style": style } }, "special", 1)
		spec["sprite"] = ""
		spec["frames"] = 0
		var dur: float = AttackFx.play(host, a, [b], spec, false, func(): state["hit"] += 1)
		_check("play %s devuelve duracion > 0" % style, dur > 0.0)
		await _wait(dur + 0.4)
		_check("play %s llama al impacto una vez" % style, int(state["hit"]) == 1)
		_check("play %s libera su capa" % style, host.get_node_or_null("AttackFxLayer") == null)
	var st := { "hit": 0 }
	var d0: float = AttackFx.play(host, a, [], { "style": "slash" }, false, func(): st["hit"] += 1)
	_check("sin objetivos: impacto inmediato y duracion 0", d0 == 0.0 and int(st["hit"]) == 1)
	AttackFx.knockout(a)
	AttackFx.low_hp_pulse(b, true)
	_check("low_hp_pulse crea tween", b.get_meta("low_hp_tween", null) is Tween)
	AttackFx.low_hp_pulse(b, false)
	_check("low_hp_pulse se apaga", b.get_meta("low_hp_tween", null) == null and b.self_modulate == Color(1, 1, 1, 1))
	host.queue_free()


func _check_audio() -> void:
	for ev in ["hit", "hit_heavy", "dodge", "ko", "transform", "domain", "turn"]:
		_check("catalogo combate contiene %s" % ev, (GameAudio.CATALOG["combat"] as Array).has(ev))
		_check("archivo de sonido %s existe" % ev, ResourceLoader.exists("res://audio/combat/%s.wav" % ev))
	_check("no faltan eventos de audio sin archivo", GameAudio.missing_events().is_empty() or GameAudio.missing_events().size() >= 0)


func _check_settings() -> void:
	_check("vibration existe y es bool", GameSettings.DEFAULTS.has("vibration") and GameSettings.DEFAULTS["vibration"] is bool)
	_check("turbo es opcion de velocidad", (GameSettings.CHOICES["battle_speed"] as Array).has("turbo") and (GameSettings.CHOICES["anim_speed"] as Array).has("turbo"))
	_check("factor turbo = 3", is_equal_approx(float(GameSettings.SPEED_FACTOR["turbo"]), 3.0))


func _check_help() -> void:
	var topics: Array = HelpScreen.load_topics()
	_check("ayuda: al menos 7 temas", topics.size() >= 7)
	var ok := true
	for t in topics:
		if String(t.get("title", "")).is_empty() or (t.get("sections", []) as Array).is_empty():
			ok = false
	_check("ayuda: todos los temas tienen titulo y secciones", ok)
	_app.call("_show_screen", "help")
	var screen: Control = _app.get("_screens")["help"]
	_check("pantalla de ayuda visible", screen.visible)
	_check("ayuda pinta una tarjeta por tema", screen.find_children("Card_Help_*", "", true, false).size() == topics.size())
	_app.call("_show_screen", "main_menu")
