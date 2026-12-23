extends "res://scenes/screens/mode_base.gd"

## PACTOS (v32): riesgo y recompensa opcionales para historia, stage suelto y eventos.
## Nodos estables: Pact_<id> (boton de cada pacto), ClearPacts, Summary.


func _screen_title() -> String:
	return "PACTOS"


func refresh() -> void:
	if list == null:
		return
	clear_list()
	var p = GameState.pacts
	var head := make_card("IntroCard", "RIESGO Y RECOMPENSA", VI.MAGENTA)
	head.add_child(make_label("Activa hasta %d pactos: los enemigos de HISTORIA, STAGES y EVENTOS se vuelven mas duros y, a cambio, ganas mas monedas. La primera victoria con cada pacto da %d gemas. No afectan a la torre, a los modos ni al barrido." % [p.max_active(), int(p.config().get("first_win_gems", 10))], VI.FONT_SMALL, VI.INK_SOFT))
	var m: Dictionary = p.enemy_mult()
	var sum := make_label("", VI.FONT_SMALL, VI.GOLD)
	sum.name = "Summary"
	if p.is_any_active():
		sum.text = "ACTIVOS %d/%d  |  Enemigos: vida x%.2f, ataque x%.2f, defensa x%.2f, velocidad x%.2f  |  Monedas +%d%%" % [p.active.size(), p.max_active(), m["hp"], m["atk"], m["def"], m["spd"], int(roundf(p.bonus() * 100.0))]
	else:
		sum.text = "Ningun pacto activo: batallas normales."
	head.add_child(sum)
	if p.is_any_active():
		head.add_child(make_button("ClearPacts", "DESACTIVAR TODOS", VI.RED, _clear, 60.0))
	for def in p.list():
		var id := String(def["id"])
		var on: bool = p.is_active(id)
		var card := make_card("PactCard_" + id, String(def["name"]).to_upper(), VI.GREEN if on else VI.VIOLET)
		card.add_child(make_label("%s   |   Monedas +%d%%   |   Victorias: %d" % [String(def.get("description", "")), int(roundf(float(def.get("bonus", 0.0)) * 100.0)), int(p.wins.get(id, 0))], VI.FONT_SMALL, VI.INK))
		var b := make_button("Pact_" + id, "ACTIVO - QUITAR" if on else "ACTIVAR", VI.GREEN if on else VI.VIOLET, _toggle.bind(id), 60.0)
		card.add_child(b)


func _toggle(id: String) -> void:
	if GameState.pacts.toggle(id):
		GameState.save_game()
		say("")
	else:
		say("Maximo %d pactos activos a la vez." % GameState.pacts.max_active(), false)
	refresh()


func _clear() -> void:
	GameState.pacts.clear()
	GameState.save_game()
	refresh()
