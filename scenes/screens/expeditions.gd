extends "res://scenes/screens/mode_base.gd"

## EXPEDICIONES (v31): envia personajes a misiones por tiempo real y cobra al volver.
## Reglas en GameState.expeditions (core/expeditions.gd). Nodos estables: Slot_<n>, Claim_<n>, Rush_<n>,
## ClaimAll, Pick_<expedicion> (elegir equipo), Member_<id>, SendButton, CancelPick.

var _picking := ""            # id de la expedicion cuyo equipo se esta eligiendo
var _chosen: Array = []
var _timer: Timer = null
var _time_labels: Dictionary = {}   # slot -> Label


func _screen_title() -> String:
	return "EXPEDICIONES"


func _ready() -> void:
	super._ready()
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.autostart = true
	_timer.timeout.connect(_tick)
	add_child(_timer)


func _tick() -> void:
	if not is_visible_in_tree() or _picking != "":
		return
	var exps = GameState.expeditions
	for slot in _time_labels.keys():
		var lab: Label = _time_labels[slot]
		if not is_instance_valid(lab):
			continue
		if exps.is_ready(int(slot)):
			refresh()
			return
		lab.text = "Quedan %s" % _fmt(exps.seconds_left(int(slot)))


static func _fmt(sec: int) -> String:
	var h := sec / 3600
	var m := (sec % 3600) / 60
	var s := sec % 60
	return "%dh %02dm %02ds" % [h, m, s] if h > 0 else "%dm %02ds" % [m, s]


func refresh() -> void:
	if list == null:
		return
	clear_list()
	_time_labels = {}
	if _picking != "":
		_show_pick()
	else:
		_show_main()


func _names(ids: Array) -> String:
	var parts: Array = []
	for id in ids:
		parts.append(String(GameState.character_data(String(id)).get("name", id)))
	return ", ".join(parts)


func _reward_text(r: Dictionary) -> String:
	return Rewards.describe(r)


const Rewards := preload("res://core/rewards.gd")


func _show_main() -> void:
	var exps = GameState.expeditions
	var intro := make_card("IntroCard", "MISIONES POR TIEMPO REAL", VI.CYAN)
	intro.add_child(make_label("Envia personajes y vuelve mas tarde: siguen corriendo aunque cierres el juego. Los FAVORECIDOS (tipo o categoria) y el nivel medio multiplican el premio.", VI.FONT_SMALL, VI.INK_SOFT))
	var ready: int = exps.ready_count()
	if ready > 0:
		list.add_child(make_button("ClaimAll", "COBRAR TODO (%d)" % ready, VI.GREEN, _claim_all, 76.0))
	for slot in exps.slots_total():
		var a: Dictionary = exps.entry_for_slot(slot)
		var card := make_card("Slot_%d" % slot, "HUECO %d" % (slot + 1), VI.BLUE)
		if a.is_empty():
			card.add_child(make_label("Libre. Elige una expedicion abajo.", VI.FONT_SMALL, VI.INK_DIM))
			continue
		var def: Dictionary = exps.get_expedition(String(a["id"]))
		card.add_child(make_label(String(def.get("name", a["id"])), VI.FONT_BODY, VI.GOLD))
		card.add_child(make_label("Equipo: %s" % _names(a["members"]), VI.FONT_SMALL, VI.INK))
		card.add_child(make_label("Premio: %s  (x%.2f)" % [_reward_text(exps.scaled_reward(def, a["members"])), exps.multiplier(def, a["members"])], VI.FONT_TINY, VI.INK_SOFT))
		if exps.is_ready(slot):
			card.add_child(make_button("Claim_%d" % slot, "COBRAR", VI.GREEN, _claim.bind(slot), 72.0))
		else:
			var lab := make_label("Quedan %s" % _fmt(exps.seconds_left(slot)), VI.FONT_SMALL, VI.CYAN)
			lab.name = "Time_%d" % slot
			card.add_child(lab)
			_time_labels[slot] = lab
			var rb := make_button("Rush_%d" % slot, "TERMINAR YA (%d gemas)" % exps.rush_cost(slot), VI.MAGENTA, _rush.bind(slot), 60.0)
			rb.disabled = GameState.gems < exps.rush_cost(slot)
			card.add_child(rb)
	var head := make_card("AvailableCard", "EXPEDICIONES DISPONIBLES", VI.VIOLET)
	for def in exps.list():
		var id := String(def["id"])
		var running := false
		for a in exps.active:
			if String(a["id"]) == id:
				running = true
		head.add_child(make_label("%s - %s   |   %d-%d personajes   |   %s" % [String(def["name"]), _dur(int(def["minutes"])), int(def["members_min"]), int(def["members_max"]), _reward_text(def["reward"])], VI.FONT_SMALL, VI.INK))
		head.add_child(make_label(String(def.get("description", "")), VI.FONT_TINY, VI.INK_DIM))
		var b := make_button("Pick_" + id, "EN MARCHA" if running else "ELEGIR EQUIPO", VI.GREEN if running else VI.VIOLET, _begin_pick.bind(id), 64.0)
		b.disabled = running or exps.free_slot() < 0
		head.add_child(b)
	if not GameState.last_expedition_report.is_empty():
		var rep: Dictionary = GameState.last_expedition_report
		var last := make_card("LastCard", "ULTIMA EXPEDICION", VI.GOLD)
		last.add_child(make_label("%s: %s%s" % [String(rep.get("name", "")), _reward_text(rep.get("reward", {})), ("   +HALLAZGO RARO: %s" % _reward_text(rep["rare_reward"])) if bool(rep.get("rare", false)) else ""], VI.FONT_SMALL, VI.INK))


static func _dur(minutes: int) -> String:
	return "%d h" % (minutes / 60) if minutes % 60 == 0 and minutes >= 60 else ("%d h %d min" % [minutes / 60, minutes % 60] if minutes > 60 else "%d min" % minutes)


func _show_pick() -> void:
	var exps = GameState.expeditions
	var def: Dictionary = exps.get_expedition(_picking)
	var card := make_card("PickHeader", String(def.get("name", _picking)).to_upper(), VI.VIOLET)
	card.add_child(make_label("Elige entre %d y %d personajes. Con * = favorecido (+%d%% premio)." % [int(def["members_min"]), int(def["members_max"]), int(roundf(float(exps.config().get("favored_bonus", 0.25)) * 100.0))], VI.FONT_SMALL, VI.INK_SOFT))
	card.add_child(make_label("Favorecen: tipos %s  |  categorias %s" % [", ".join(def.get("favored_types", [])), ", ".join(def.get("favored_categories", []))], VI.FONT_TINY, VI.CYAN))
	var preview := make_label("", VI.FONT_SMALL, VI.GOLD)
	preview.name = "Preview"
	card.add_child(preview)
	var busy: Array = exps.busy_ids()
	var ids: Array = GameState.roster.duplicate()
	ids.sort_custom(func(x, y):
		var fx: bool = exps.is_favored(def, String(x))
		var fy: bool = exps.is_favored(def, String(y))
		if fx != fy:
			return fx
		return GameState.level_of(String(x)) > GameState.level_of(String(y)))
	for id in ids:
		var sid := String(id)
		var data: Dictionary = GameState.character_data(sid)
		var fav: bool = exps.is_favored(def, sid)
		var b := make_button("Member_" + sid, "%s%s  (%s, nv %d)%s" % ["* " if fav else "", String(data.get("name", sid)), String(data.get("type", "")), GameState.level_of(sid), "  - EN EXPEDICION" if busy.has(sid) else ""], VI.GREEN if _chosen.has(sid) else (VI.GOLD if fav else VI.BLUE), _toggle.bind(sid), 60.0)
		b.disabled = busy.has(sid)
		list.add_child(b)
	list.add_child(make_button("SendButton", "ENVIAR", VI.GREEN, _send, 76.0))
	list.add_child(make_button("CancelPick", "CANCELAR", VI.RED, _cancel_pick, 64.0))
	_update_preview()


func _update_preview() -> void:
	var exps = GameState.expeditions
	var def: Dictionary = exps.get_expedition(_picking)
	var preview := find_child("Preview", true, false) as Label
	if preview == null:
		return
	var problem: String = exps.problem(_picking, _chosen)
	preview.text = "Equipo: %d  |  Premio: %s (x%.2f)%s" % [_chosen.size(), _reward_text(exps.scaled_reward(def, _chosen)), exps.multiplier(def, _chosen), "" if problem.is_empty() else "\n" + problem]
	var send := find_child("SendButton", true, false) as Button
	if send != null:
		send.disabled = not problem.is_empty()


func _begin_pick(id: String) -> void:
	_picking = id
	_chosen = []
	say("")
	refresh()


func _toggle(id: String) -> void:
	if _chosen.has(id):
		_chosen.erase(id)
	else:
		var def: Dictionary = GameState.expeditions.get_expedition(_picking)
		if _chosen.size() >= int(def.get("members_max", 1)):
			say("Maximo %d personajes." % int(def.get("members_max", 1)), false)
			return
		_chosen.append(id)
	# solo repinta colores y vista previa (no reconstruye la lista: no pierde el scroll)
	for n in list.get_children():
		if n is Button and String(n.name).begins_with("Member_"):
			var sid := String(n.name).substr(7)
			var def2: Dictionary = GameState.expeditions.get_expedition(_picking)
			VI.tint_button(n, VI.GREEN if _chosen.has(sid) else (VI.GOLD if GameState.expeditions.is_favored(def2, sid) else VI.BLUE))
	_update_preview()


func _send() -> void:
	if GameState.expeditions.start(_picking, _chosen):
		say("Expedicion en marcha.")
		_picking = ""
		_chosen = []
		refresh()
	else:
		say(GameState.expeditions.problem(_picking, _chosen), false)


func _cancel_pick() -> void:
	_picking = ""
	_chosen = []
	refresh()


func _claim(slot: int) -> void:
	var rep: Dictionary = GameState.expeditions.claim(slot)
	if bool(rep.get("ok", false)):
		GameState.last_expedition_report = rep
		say("Cobrado: %s" % _reward_text(rep["reward"]))
	refresh()


func _claim_all() -> void:
	var reps: Array = GameState.expeditions.claim_all()
	if not reps.is_empty():
		GameState.last_expedition_report = reps[reps.size() - 1]
		say("Cobradas %d expediciones." % reps.size())
	refresh()


func _rush(slot: int) -> void:
	if GameState.expeditions.rush(slot):
		say("Expedicion terminada.")
	else:
		say("No tienes gemas suficientes.", false)
	refresh()
