extends RefCounted

## RECOMPENSA DIARIA CON RACHA (v23).
##
## Se reclama una vez por dia (dia local, el mismo reloj que las misiones periodicas). Reclamar
## varios dias seguidos avanza por el ciclo de data/daily/login_rewards.json (7 dias); saltarse un
## dia reinicia la racha en el dia 1. Los premios usan core/rewards.gd: no hay monedas nuevas.
## No guarda por si mismo el archivo si `gs` es null (permite probarlo sin el autoload).

const Rewards := preload("res://core/rewards.gd")
const DATA_PATH := "res://data/daily/login_rewards.json"

var gs = null
var last_claim_day := -1000000   # dia local de la ultima reclamacion
var streak := 0                  # dias seguidos reclamados (sin limite; el ciclo usa el resto)
var total_claims := 0


func _init(owner = null) -> void:
	gs = owner


## Los dias del ciclo. Archivo roto o ausente = lista vacia (el sistema se apaga, no falla).
static func cycle() -> Array:
	if not FileAccess.file_exists(DATA_PATH):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	var out: Array = []
	if parsed is Dictionary:
		for entry in (parsed as Dictionary).get("days", []):
			if entry is Dictionary and (entry as Dictionary).get("reward", null) is Dictionary:
				out.append(entry)
	return out


func _today() -> int:
	if gs != null and gs.get("meta") != null:
		return int(gs.meta.call("_local_day"))
	return int(floor(float(Time.get_unix_time_from_system()) / 86400.0))


func can_claim() -> bool:
	return not cycle().is_empty() and last_claim_day != _today()


## Racha que tendria el jugador al reclamar hoy.
func streak_if_claimed() -> int:
	return streak + 1 if last_claim_day == _today() - 1 else 1


## Racha vigente: si ayer no se reclamo (y hoy tampoco), esta rota y vale 0.
func current_streak() -> int:
	var day := _today()
	if last_claim_day == day or last_claim_day == day - 1:
		return streak
	return 0


## Indice (0..n-1) del premio que toca hoy en el ciclo.
func next_index() -> int:
	var n := cycle().size()
	if n == 0:
		return 0
	return (streak_if_claimed() - 1) % n


func claim() -> Dictionary:
	if not can_claim():
		return { "ok": false, "reason": "already" }
	var days := cycle()
	var index := next_index()
	var reward: Dictionary = (days[index] as Dictionary)["reward"]
	var new_streak := streak_if_claimed()
	var paid := Rewards.pay(gs, reward) if gs != null else {}
	streak = new_streak
	last_claim_day = _today()
	total_claims += 1
	if gs != null:
		gs.save_game()
	return { "ok": true, "index": index, "streak": streak, "reward": reward, "paid": paid }


func to_dict() -> Dictionary:
	return { "last_claim_day": last_claim_day, "streak": streak, "total_claims": total_claims }


func from_dict(raw: Variant) -> void:
	last_claim_day = -1000000
	streak = 0
	total_claims = 0
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw
	last_claim_day = int(d.get("last_claim_day", -1000000))
	streak = maxi(0, int(d.get("streak", 0)))
	total_claims = maxi(0, int(d.get("total_claims", 0)))
