extends RefCounted

## EXPEDICIONES (v31): misiones por tiempo REAL. Datos: data/expeditions/expeditions.json.
## Se envian personajes a una expedicion; al terminar el tiempo (aunque el juego estuviera cerrado)
## se cobra la recompensa. Los favorecidos (tipo/categoria) y el nivel medio la multiplican.
## Los premios pasan por core/rewards.gd. El reloj es meta.now() (pruebas: meta.now_override).

const Rewards := preload("res://core/rewards.gd")
const DATA_PATH := "res://data/expeditions/expeditions.json"

var gs = null
var active: Array = []    # [ { slot, id, members: [ids], start, end, seed } ]
var completed := 0
var rushed := 0


func _init(owner = null) -> void:
	gs = owner


func config() -> Dictionary:
	if not FileAccess.file_exists(DATA_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return parsed if parsed is Dictionary else {}


func list() -> Array:
	var l = config().get("expeditions", [])
	return l if l is Array else []


func get_expedition(id: String) -> Dictionary:
	for e in list():
		if String((e as Dictionary).get("id", "")) == id:
			return e
	return {}


func slots_total() -> int:
	return maxi(1, int(config().get("slots", 3)))


func _now() -> int:
	if gs != null and gs.get("meta") != null:
		return int(gs.meta.call("now"))
	return int(Time.get_unix_time_from_system())


func busy_ids() -> Array:
	var out: Array = []
	for a in active:
		out.append_array(a["members"])
	return out


func entry_for_slot(slot: int) -> Dictionary:
	for a in active:
		if int(a["slot"]) == slot:
			return a
	return {}


func free_slot() -> int:
	for i in slots_total():
		if entry_for_slot(i).is_empty():
			return i
	return -1


func is_favored(exp_def: Dictionary, char_id: String) -> bool:
	var data: Dictionary = gs.character_data(char_id)
	if (exp_def.get("favored_types", []) as Array).has(String(data.get("type", ""))):
		return true
	for c in data.get("categories", []):
		if (exp_def.get("favored_categories", []) as Array).has(String(c)):
			return true
	return false


func favored_count(exp_def: Dictionary, members: Array) -> int:
	var n := 0
	for id in members:
		if is_favored(exp_def, String(id)):
			n += 1
	return n


func multiplier(exp_def: Dictionary, members: Array) -> float:
	if members.is_empty():
		return 1.0
	var cfg := config()
	var total_level := 0
	for id in members:
		total_level += int(gs.level_of(String(id)))
	var avg := float(total_level) / float(members.size())
	var m := 1.0 + float(favored_count(exp_def, members)) * float(cfg.get("favored_bonus", 0.25)) \
		+ clampf(avg / 100.0, 0.0, 1.0) * float(cfg.get("level_bonus_max", 0.5))
	return minf(m, float(cfg.get("mult_cap", 3.0)))


func scaled_reward(exp_def: Dictionary, members: Array) -> Dictionary:
	var m := multiplier(exp_def, members)
	var out := {}
	for k in ["coins", "gems", "materials"]:
		var base := int((exp_def.get("reward", {}) as Dictionary).get(k, 0))
		if base > 0:
			out[k] = int(roundf(float(base) * m))
	return out


## "" si se puede enviar; si no, el motivo.
func problem(exp_id: String, members: Array) -> String:
	var def := get_expedition(exp_id)
	if def.is_empty():
		return "Expedicion desconocida."
	if free_slot() < 0:
		return "No quedan huecos libres de expedicion."
	for a in active:
		if String(a["id"]) == exp_id:
			return "Esa expedicion ya esta en marcha."
	if members.size() < int(def.get("members_min", 1)):
		return "Hacen falta al menos %d personajes." % int(def.get("members_min", 1))
	if members.size() > int(def.get("members_max", 1)):
		return "Maximo %d personajes." % int(def.get("members_max", 1))
	var seen := {}
	var busy := busy_ids()
	for id in members:
		if not gs.roster.has(String(id)):
			return "Personaje no disponible."
		if seen.has(id):
			return "Personaje repetido."
		seen[id] = true
		if busy.has(String(id)):
			return "%s ya esta en otra expedicion." % String(gs.character_data(String(id)).get("name", id))
	return ""


func start(exp_id: String, members: Array) -> bool:
	if not problem(exp_id, members).is_empty():
		return false
	var def := get_expedition(exp_id)
	var now := _now()
	active.append({ "slot": free_slot(), "id": exp_id, "members": members.duplicate(), "start": now,
		"end": now + int(def.get("minutes", 1)) * 60, "seed": now % 1000003 + members.size() * 97 + exp_id.length() })
	if gs != null:
		gs.save_game()
	return true


func seconds_left(slot: int) -> int:
	var a := entry_for_slot(slot)
	return 0 if a.is_empty() else maxi(0, int(a["end"]) - _now())


func is_ready(slot: int) -> bool:
	return not entry_for_slot(slot).is_empty() and seconds_left(slot) <= 0


func ready_count() -> int:
	var n := 0
	for a in active:
		if seconds_left(int(a["slot"])) <= 0:
			n += 1
	return n


func rush_cost(slot: int) -> int:
	var per := maxi(1, int(config().get("rush_minutes_per_gem", 10)))
	return maxi(1, int(ceil(float(seconds_left(slot)) / 60.0 / float(per))))


## Termina al instante pagando gemas. Devuelve true si se hizo.
func rush(slot: int) -> bool:
	var a := entry_for_slot(slot)
	if a.is_empty() or seconds_left(slot) <= 0:
		return false
	var cost := rush_cost(slot)
	if not gs.spend_gems(cost):
		return false
	a["end"] = _now()
	rushed += 1
	gs.save_game()
	return true


## Cobra una expedicion terminada. Devuelve { ok, reward, rare, rare_reward, members, name, mult }.
func claim(slot: int) -> Dictionary:
	var a := entry_for_slot(slot)
	if a.is_empty() or seconds_left(slot) > 0:
		return { "ok": false }
	var def := get_expedition(String(a["id"]))
	var members: Array = a["members"]
	var reward := scaled_reward(def, members)
	var report := { "ok": true, "name": String(def.get("name", a["id"])), "members": members.duplicate(),
		"mult": multiplier(def, members), "reward": reward, "rare": false, "rare_reward": {} }
	if not reward.is_empty():
		Rewards.pay(gs, reward)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a["seed"])
	var chance := float(def.get("rare_chance", 0.0)) + float(favored_count(def, members)) * float(def.get("rare_per_favored", 0.0))
	if rng.randf() < chance and (def.get("rare_reward", {}) as Dictionary).size() > 0:
		report["rare"] = true
		report["rare_reward"] = (def["rare_reward"] as Dictionary).duplicate()
		Rewards.pay(gs, def["rare_reward"])
	active.erase(a)
	completed += 1
	gs.add_counter("expediciones")
	gs.save_game()
	return report


func claim_all() -> Array:
	var out: Array = []
	for slot in slots_total():
		if is_ready(slot):
			out.append(claim(slot))
	return out


func to_dict() -> Dictionary:
	return { "active": active.duplicate(true), "completed": completed, "rushed": rushed }


func from_dict(d: Dictionary) -> void:
	active = []
	completed = int(d.get("completed", 0))
	rushed = int(d.get("rushed", 0))
	var raw = d.get("active", [])
	if not (raw is Array):
		return
	var used_slots := {}
	var used_ids := {}
	for a in raw:
		if not (a is Dictionary) or not (a.get("members") is Array):
			continue
		var def := get_expedition(String(a.get("id", "")))
		var slot := int(a.get("slot", -1))
		if def.is_empty() or slot < 0 or slot >= slots_total() or used_slots.has(slot) or used_ids.has(String(a["id"])):
			continue
		used_slots[slot] = true
		used_ids[String(a["id"])] = true
		active.append({ "slot": slot, "id": String(a["id"]), "members": (a["members"] as Array).duplicate(),
			"start": int(a.get("start", 0)), "end": int(a.get("end", 0)), "seed": int(a.get("seed", 1)) })


func data_problems() -> Array:
	var out: Array = []
	var ids := {}
	for e in list():
		var id := String(e.get("id", "?"))
		if ids.has(id):
			out.append("expedicion %s repetida" % id)
		ids[id] = true
		if int(e.get("minutes", 0)) <= 0:
			out.append("expedicion %s: sin duracion" % id)
		if int(e.get("members_min", 0)) < 1 or int(e.get("members_max", 0)) < int(e.get("members_min", 0)):
			out.append("expedicion %s: miembros invalidos" % id)
		out.append_array(Rewards.problems(e.get("reward", {}), "expedicion %s" % id))
		out.append_array(Rewards.problems(e.get("rare_reward", {}), "expedicion %s hallazgo" % id))
	if list().is_empty():
		out.append("no hay expediciones")
	return out
