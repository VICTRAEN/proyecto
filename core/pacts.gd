extends RefCounted

## PACTOS (v32): riesgo y recompensa OPCIONALES para batallas de historia, stage suelto y evento.
## Datos: data/pacts/pacts.json. Estado guardado: active (ids) y wins (victorias por pacto).

const DATA_PATH := "res://data/pacts/pacts.json"

var gs = null
var active: Array = []
var wins: Dictionary = {}


func _init(owner = null) -> void:
	gs = owner


func config() -> Dictionary:
	if not FileAccess.file_exists(DATA_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return parsed if parsed is Dictionary else {}


func list() -> Array:
	var l = config().get("pacts", [])
	return l if l is Array else []


func get_pact(id: String) -> Dictionary:
	for p in list():
		if String((p as Dictionary).get("id", "")) == id:
			return p
	return {}


func max_active() -> int:
	return maxi(1, int(config().get("max_active", 3)))


func is_active(id: String) -> bool:
	return active.has(id)


## Activa/desactiva. Devuelve false si no se puede (inexistente o ya hay el maximo).
func toggle(id: String) -> bool:
	if get_pact(id).is_empty():
		return false
	if active.has(id):
		active.erase(id)
		return true
	if active.size() >= max_active():
		return false
	active.append(id)
	return true


func clear() -> void:
	active = []


## Multiplicadores combinados de los pactos activos: { hp, atk, def, spd }.
func enemy_mult() -> Dictionary:
	var m := { "hp": 1.0, "atk": 1.0, "def": 1.0, "spd": 1.0 }
	for id in active:
		var e: Dictionary = get_pact(String(id)).get("enemy", {})
		for k in m.keys():
			m[k] = float(m[k]) * float(e.get(k, 1.0))
	return m


func bonus() -> float:
	var b := 0.0
	for id in active:
		b += float(get_pact(String(id)).get("bonus", 0.0))
	return minf(b, float(config().get("bonus_cap", 3.0)))


func is_any_active() -> bool:
	return not active.is_empty()


## Copia de un enemigo con las estadisticas escaladas por los pactos activos.
func scale_enemy(data: Dictionary) -> Dictionary:
	if active.is_empty() or data.is_empty():
		return data
	var m := enemy_mult()
	var d := data.duplicate(true)
	var s: Dictionary = (d.get("stats", {}) as Dictionary).duplicate(true)
	s["max_hp"] = maxf(1.0, roundf(float(s.get("max_hp", 100)) * float(m["hp"])))
	s["atk"] = maxf(1.0, roundf(float(s.get("atk", 10)) * float(m["atk"])))
	s["def"] = maxf(0.0, roundf(float(s.get("def", 0)) * float(m["def"])))
	s["speed"] = maxf(1.0, roundf(float(s.get("speed", 100)) * float(m["spd"])))
	d["stats"] = s
	return d


func names() -> Array:
	var out: Array = []
	for id in active:
		out.append(String(get_pact(String(id)).get("name", id)))
	return out


## Se llama tras una VICTORIA pagada con pactos activos. Devuelve { coins, gems, new_pacts }.
func register_win(coins_base: int) -> Dictionary:
	var extra := int(roundf(float(coins_base) * bonus()))
	var gems := 0
	var first: Array = []
	for id in active:
		if int(wins.get(id, 0)) == 0:
			gems += int(config().get("first_win_gems", 10))
			first.append(String(get_pact(String(id)).get("name", id)))
		wins[id] = int(wins.get(id, 0)) + 1
	return { "coins": extra, "gems": gems, "new_pacts": first }


func to_dict() -> Dictionary:
	return { "active": active.duplicate(), "wins": wins.duplicate() }


func from_dict(d: Dictionary) -> void:
	active = []
	wins = {}
	var raw_active = d.get("active", [])
	if raw_active is Array:
		for id in raw_active:
			if not get_pact(String(id)).is_empty() and not active.has(String(id)) and active.size() < max_active():
				active.append(String(id))
	var raw_wins = d.get("wins", {})
	if raw_wins is Dictionary:
		for k in raw_wins.keys():
			if not get_pact(String(k)).is_empty():
				wins[String(k)] = maxi(0, int(raw_wins[k]))


func data_problems() -> Array:
	var out: Array = []
	var ids := {}
	for p in list():
		var id := String(p.get("id", "?"))
		if ids.has(id):
			out.append("pacto %s repetido" % id)
		ids[id] = true
		for k in (p.get("enemy", {}) as Dictionary).keys():
			if not ["hp", "atk", "def", "spd"].has(String(k)) or float(p["enemy"][k]) <= 0.0:
				out.append("pacto %s: modificador '%s' invalido" % [id, k])
		if float(p.get("bonus", 0.0)) < 0.0:
			out.append("pacto %s: bonus negativo" % id)
	if list().is_empty():
		out.append("no hay pactos")
	return out
