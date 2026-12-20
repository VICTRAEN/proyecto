extends RefCounted

## ANIMACIONES DE ATAQUE (v22). Cada ataque tiene un ESTILO propio que se dibuja por codigo, sin
## assets, y que se puede sustituir por tus sprites sin tocar codigo.
##
## Quien decide el estilo (de mayor a menor prioridad):
##   1) la habilidad, en su JSON:  "anim": { "style": "beam", "color": "#ff8800", "color2": "#ffffff",
##                                           "sprite": "res://ruta/tira.png", "scale": 1.2 }
##   2) el tipo del atacante (STYLE_BY_TYPE) y, si golpea a varios, una explosion.
## Estilos: slash, pierce, slam, projectile, beam, burst.
##
## TUS SPRITES (opcionales): una tira horizontal de fotogramas CUADRADOS (ancho = alto x N), PNG.
##   art/characters/<id>/fx/<id_de_la_habilidad>.png   (solo esa habilidad de ese personaje)
##   art/characters/<id>/fx/<basic|special>.png         (todas sus basicas / especiales)
##   art/fx/<estilo>.png                                (ese estilo para todos)
## Se reproduce sobre cada objetivo. Sin archivo se usa la animacion por codigo.
##
## Respeta AJUSTES igual que CombatFx: con "animaciones reducidas" no hay avance ni desplazamientos
## (solo un destello en el objetivo) y la velocidad de animacion acorta los tiempos. Ningun efecto
## bloquea el toque y todos se liberan solos.

const TypeColors := preload("res://ui/type_colors.gd")

const STYLES := ["slash", "pierce", "slam", "projectile", "beam", "burst"]
const STYLE_BY_TYPE := { "STR": "slam", "AGL": "slash", "INT": "projectile", "TEQ": "pierce", "PHY": "beam" }
const DEFAULT_STYLE := "slash"
## Los estilos de contacto hacen que el atacante se lance hacia el objetivo; los de distancia, no.
const MELEE := ["slash", "pierce", "slam"]
const FX_DIR := "res://art/characters"
const GENERIC_FX_DIR := "res://art/fx"


static func _speed() -> float:
	return maxf(0.1, GameSettings.anim_speed_scale()) if GameSettings != null else 1.0


static func _calm() -> bool:
	return GameSettings != null and GameSettings.reduce_motion()


## Estilo, colores y sprite de este ataque. Devuelve {style, color, color2, scale, sprite, frames}.
static func resolve(unit, skill: Dictionary, kind: String, target_count: int) -> Dictionary:
	var type_name: String = String(unit.type) if unit != null else ""
	var base_color: Color = TypeColors.color_for(type_name)
	var style: String = String(STYLE_BY_TYPE.get(type_name, DEFAULT_STYLE))
	if target_count > 1 and kind != "basic":
		style = "burst"
	var spec := {
		"style": style, "color": base_color, "color2": Color(1, 1, 1, 1), "scale": 1.0,
		"sprite": "", "frames": 0, "fps": 24.0,
	}
	var anim = skill.get("anim", {})
	if anim is Dictionary:
		var wanted := String((anim as Dictionary).get("style", ""))
		if STYLES.has(wanted):
			spec["style"] = wanted
		var c1 := String((anim as Dictionary).get("color", ""))
		if not c1.is_empty() and Color.html_is_valid(c1):
			spec["color"] = Color.html(c1)
		var c2 := String((anim as Dictionary).get("color2", ""))
		if not c2.is_empty() and Color.html_is_valid(c2):
			spec["color2"] = Color.html(c2)
		spec["scale"] = clampf(float((anim as Dictionary).get("scale", 1.0)), 0.3, 3.0)
		spec["fps"] = clampf(float((anim as Dictionary).get("fps", 24.0)), 4.0, 60.0)
		var forced := String((anim as Dictionary).get("sprite", ""))
		if not forced.is_empty():
			spec["sprite"] = forced
	if String(spec["sprite"]).is_empty():
		spec["sprite"] = find_sprite(unit.id if unit != null else "", String(skill.get("id", "")), kind, String(spec["style"]))
	if not String(spec["sprite"]).is_empty():
		spec["frames"] = sprite_frames(String(spec["sprite"]))
		if int(spec["frames"]) < 1:
			spec["sprite"] = ""
	return spec


## Ruta del sprite propio de este ataque, o "" si no existe ninguno.
static func find_sprite(char_id: String, skill_id: String, kind: String, style: String) -> String:
	var candidates: Array = []
	if not char_id.is_empty():
		if not skill_id.is_empty():
			candidates.append("%s/%s/fx/%s.png" % [FX_DIR, char_id, skill_id])
		candidates.append("%s/%s/fx/%s.png" % [FX_DIR, char_id, kind])
	candidates.append("%s/%s.png" % [GENERIC_FX_DIR, style])
	for path in candidates:
		if ResourceLoader.exists(String(path)):
			return String(path)
	return ""


## Numero de fotogramas de una tira horizontal cuadrada (ancho / alto), 0 si no es valida.
static func sprite_frames(path: String) -> int:
	var tex = load(path)
	if not (tex is Texture2D):
		return 0
	var h := int((tex as Texture2D).get_height())
	var w := int((tex as Texture2D).get_width())
	if h <= 0 or w < h:
		return 0
	return maxi(1, int(round(float(w) / float(h))))


## Lanza la animacion completa de un ataque. `actor_card` y `target_cards` son controles de la escena
## (tarjetas). `on_impact` se llama cuando el golpe llega (aqui se reacciona: temblor, chispas...).
## Devuelve la duracion aproximada en segundos (ya dividida por la velocidad).
static func play(host: Control, actor_card: Control, target_cards: Array, spec: Dictionary, critical: bool, on_impact: Callable = Callable()) -> float:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		if on_impact.is_valid():
			on_impact.call()
		return 0.0
	var speed := _speed()
	var calm := _calm()
	var style := String(spec.get("style", DEFAULT_STYLE))
	var duration := _duration_of(style) / speed
	var origin := _center_of(host, actor_card) if actor_card != null and is_instance_valid(actor_card) else Vector2(host.size.x * 0.5, host.size.y * 0.8)
	var points: Array = []
	for raw in target_cards:
		if raw != null and is_instance_valid(raw):
			points.append(_center_of(host, raw))
	if points.is_empty():
		if on_impact.is_valid():
			on_impact.call()
		return 0.0
	# 1) El atacante se lanza (contacto) o retrocede un poco (distancia).
	if not calm and actor_card != null and is_instance_valid(actor_card):
		_lunge(actor_card, origin, points, MELEE.has(style), speed, critical)
	# 2) La capa de efecto: se pinta sola a lo largo de `duration`.
	var layer := FxLayer.new()
	layer.name = "AttackFxLayer"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 24
	layer.spec = spec
	layer.origin = origin
	layer.points = points
	layer.critical = critical
	layer.calm = calm
	layer.duration = duration
	host.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var impact_at := duration * _impact_fraction(style)
	var tween := layer.create_tween()
	tween.tween_property(layer, "t", 1.0, duration)
	tween.parallel().tween_callback(func():
		if on_impact.is_valid():
			on_impact.call()).set_delay(0.0 if calm else impact_at)
	tween.tween_callback(layer.queue_free)
	return duration


static func _duration_of(style: String) -> float:
	match style:
		"slash": return 0.42
		"pierce": return 0.36
		"slam": return 0.55
		"projectile": return 0.62
		"beam": return 0.7
		"burst": return 0.6
	return 0.5


## En que parte de la animacion llega el golpe (0..1).
static func _impact_fraction(style: String) -> float:
	match style:
		"slash": return 0.32
		"pierce": return 0.3
		"slam": return 0.4
		"projectile": return 0.55
		"beam": return 0.25
		"burst": return 0.3
	return 0.4


static func _center_of(host: Control, node: Control) -> Vector2:
	return node.global_position + node.size * 0.5 - host.global_position


static func _lunge(card: Control, origin: Vector2, points: Array, melee: bool, speed: float, critical: bool) -> void:
	var centroid := Vector2.ZERO
	for p in points:
		centroid += p
	centroid /= float(points.size())
	var dir := (centroid - origin).normalized() if centroid.distance_to(origin) > 1.0 else Vector2(0, -1)
	var home := card.position
	var reach := (62.0 if critical else 46.0) if melee else -14.0
	var tween := card.create_tween()
	# Anticipacion (se echa atras), golpe (se lanza) y vuelta.
	tween.tween_property(card, "position", home - dir * 12.0, 0.07 / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "position", home + dir * reach, 0.09 / speed).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_interval(0.05 / speed)
	tween.tween_property(card, "position", home, 0.16 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## KO: la unidad cae con un destello rojo, un giro corto y un encogimiento. No la libera.
static func knockout(card: Control) -> void:
	if card == null or not is_instance_valid(card):
		return
	var speed := _speed()
	if _calm():
		return
	card.pivot_offset = card.size * 0.5
	var tween := card.create_tween()
	tween.tween_property(card, "modulate", Color(1.6, 0.4, 0.4, 1.0), 0.08 / speed)
	tween.parallel().tween_property(card, "scale", Vector2(1.12, 1.12), 0.08 / speed)
	tween.tween_property(card, "rotation", deg_to_rad(-5.0), 0.1 / speed)
	tween.parallel().tween_property(card, "scale", Vector2(0.9, 0.9), 0.18 / speed).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(card, "rotation", 0.0, 0.14 / speed)
	tween.parallel().tween_property(card, "scale", Vector2.ONE, 0.14 / speed)
	tween.parallel().tween_property(card, "modulate", Color(1, 1, 1, 0.45), 0.3 / speed)


## Aviso de vida baja: la tarjeta late en rojo mientras la vida este por debajo del 25 %.
static func low_hp_pulse(card: Control, on: bool) -> void:
	if card == null or not is_instance_valid(card):
		return
	var existing = card.get_meta("low_hp_tween", null)
	if existing is Tween and (existing as Tween).is_valid():
		(existing as Tween).kill()
	card.set_meta("low_hp_tween", null)
	if not on or _calm():
		card.self_modulate = Color(1, 1, 1, 1)
		return
	var tween := card.create_tween().set_loops()
	tween.tween_property(card, "self_modulate", Color(1.0, 0.55, 0.55, 1.0), 0.55)
	tween.tween_property(card, "self_modulate", Color(1, 1, 1, 1), 0.55)
	card.set_meta("low_hp_tween", tween)


## ---------------------------------------------------------------------------------------
## Capa que dibuja el efecto. `t` va de 0 a 1 (lo anima un Tween).
class FxLayer extends Control:
	var spec: Dictionary = {}
	var origin := Vector2.ZERO
	var points: Array = []
	var critical := false
	var calm := false
	var duration := 0.5
	var t := 0.0:
		set(value):
			t = value
			queue_redraw()
	var _texture: Texture2D = null

	func _ready() -> void:
		var path := String(spec.get("sprite", ""))
		if not path.is_empty():
			_texture = load(path) as Texture2D

	func _draw() -> void:
		var style := String(spec.get("style", "slash"))
		var col: Color = spec.get("color", Color(1, 0.8, 0.4))
		var col2: Color = spec.get("color2", Color(1, 1, 1))
		var sc := float(spec.get("scale", 1.0)) * (1.25 if critical else 1.0)
		if calm:
			# Animaciones reducidas: un destello breve sobre cada objetivo y nada mas.
			for p in points:
				draw_circle(p, 70.0 * sc, Color(col.r, col.g, col.b, 0.35 * (1.0 - t)))
			return
		if _texture != null:
			_draw_sprite(sc)
			return
		match style:
			"slash": _draw_slash(col, col2, sc)
			"pierce": _draw_pierce(col, col2, sc)
			"slam": _draw_slam(col, col2, sc)
			"projectile": _draw_projectile(col, col2, sc)
			"beam": _draw_beam(col, col2, sc)
			"burst": _draw_burst(col, col2, sc)

	# --- Sprite propio: tira horizontal de fotogramas cuadrados, sobre cada objetivo.
	func _draw_sprite(sc: float) -> void:
		var frames := maxi(1, int(spec.get("frames", 1)))
		var index := mini(frames - 1, int(t * float(frames)))
		var side := float(_texture.get_height())
		var target_side := 260.0 * sc
		for p in points:
			var rect := Rect2(p - Vector2(target_side, target_side) * 0.5, Vector2(target_side, target_side))
			draw_texture_rect_region(_texture, rect, Rect2(float(index) * side, 0.0, side, side), Color(1, 1, 1, 1.0 - maxf(0.0, (t - 0.85) / 0.15)))

	func _ease(x: float) -> float:
		return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)

	# --- SLASH: dos tajos diagonales que cruzan al objetivo.
	func _draw_slash(col: Color, col2: Color, sc: float) -> void:
		var appear := clampf((t - 0.18) / 0.5, 0.0, 1.0)
		var fade := 1.0 - clampf((t - 0.65) / 0.35, 0.0, 1.0)
		if appear <= 0.0:
			return
		for p in points:
			for i in (3 if critical else 2):
				var offset := Vector2((float(i) - 0.5) * 34.0, (float(i) - 0.5) * -10.0)
				var a: Vector2 = p + offset + Vector2(-95.0, -85.0) * sc
				var b: Vector2 = p + offset + Vector2(95.0, 85.0) * sc
				var head := a.lerp(b, _ease(appear))
				var tail := a.lerp(b, maxf(0.0, _ease(appear) - 0.55))
				draw_line(tail, head, Color(col.r, col.g, col.b, 0.55 * fade), 16.0 * sc, true)
				draw_line(tail, head, Color(col2.r, col2.g, col2.b, 0.95 * fade), 6.0 * sc, true)
			draw_circle(p, 36.0 * sc * appear, Color(col.r, col.g, col.b, 0.25 * fade))

	# --- PIERCE: una estocada recta del atacante al objetivo y una estrella de impacto.
	func _draw_pierce(col: Color, col2: Color, sc: float) -> void:
		var travel := _ease(clampf(t / 0.34, 0.0, 1.0))
		var fade := 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)
		for p in points:
			var tip := origin.lerp(p, travel)
			var back := origin.lerp(p, maxf(0.0, travel - 0.35))
			draw_line(back, tip, Color(col.r, col.g, col.b, 0.5 * fade), 18.0 * sc, true)
			draw_line(back, tip, Color(col2.r, col2.g, col2.b, 0.95 * fade), 6.0 * sc, true)
			if t > 0.3:
				var k := clampf((t - 0.3) / 0.4, 0.0, 1.0)
				for r in 8:
					var ang := TAU * float(r) / 8.0
					var d := Vector2(cos(ang), sin(ang))
					draw_line(p + d * 14.0 * sc, p + d * (14.0 + 60.0 * k) * sc, Color(col2.r, col2.g, col2.b, 0.9 * fade * (1.0 - k)), 4.0 * sc, true)

	# --- SLAM: onda expansiva en el suelo del objetivo con anillos y esquirlas.
	func _draw_slam(col: Color, col2: Color, sc: float) -> void:
		var k := clampf((t - 0.3) / 0.7, 0.0, 1.0)
		var drop := clampf(t / 0.3, 0.0, 1.0)
		for p in points:
			if drop < 1.0:
				var top: Vector2 = p + Vector2(0.0, -150.0 * (1.0 - _ease(drop)) * sc)
				draw_circle(top, 26.0 * sc, Color(col.r, col.g, col.b, 0.85))
				draw_circle(top, 14.0 * sc, Color(col2.r, col2.g, col2.b, 0.95))
			if k > 0.0:
				for ring in 3:
					var rk := clampf(k - float(ring) * 0.12, 0.0, 1.0)
					draw_arc(p, (24.0 + 130.0 * rk) * sc, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.8 * (1.0 - rk)), 8.0 * sc * (1.0 - rk) + 1.0, true)
				for s in 10:
					var ang := TAU * float(s) / 10.0 + 0.3
					var d := Vector2(cos(ang), sin(ang) * 0.6)
					draw_circle(p + d * (20.0 + 110.0 * k) * sc + Vector2(0.0, 40.0 * k * k), 5.0 * sc * (1.0 - k), Color(col2.r, col2.g, col2.b, 0.9 * (1.0 - k)))

	# --- PROJECTILE: una esfera con estela viaja del atacante al objetivo y estalla.
	func _draw_projectile(col: Color, col2: Color, sc: float) -> void:
		var travel := _ease(clampf(t / 0.55, 0.0, 1.0))
		var burst := clampf((t - 0.55) / 0.45, 0.0, 1.0)
		for p in points:
			if travel < 1.0 or t < 0.58:
				var pos := origin.lerp(p, travel)
				for i in 6:
					var trail := origin.lerp(p, maxf(0.0, travel - float(i) * 0.05))
					draw_circle(trail, (22.0 - float(i) * 3.0) * sc, Color(col.r, col.g, col.b, 0.5 - float(i) * 0.07))
				draw_circle(pos, 24.0 * sc, Color(col.r, col.g, col.b, 0.9))
				draw_circle(pos, 12.0 * sc, Color(col2.r, col2.g, col2.b, 1.0))
			if burst > 0.0:
				draw_circle(p, (30.0 + 80.0 * burst) * sc, Color(col.r, col.g, col.b, 0.5 * (1.0 - burst)))
				draw_arc(p, (20.0 + 100.0 * burst) * sc, 0.0, TAU, 40, Color(col2.r, col2.g, col2.b, 0.9 * (1.0 - burst)), 5.0 * sc, true)

	# --- BEAM: un rayo ancho que parpadea del atacante a los objetivos.
	func _draw_beam(col: Color, col2: Color, sc: float) -> void:
		var grow := clampf(t / 0.2, 0.0, 1.0)
		var fade := 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)
		var flick := 0.8 + 0.2 * sin(t * 60.0)
		for p in points:
			var tip := origin.lerp(p, grow)
			draw_line(origin, tip, Color(col.r, col.g, col.b, 0.35 * fade), 54.0 * sc * flick, true)
			draw_line(origin, tip, Color(col.r, col.g, col.b, 0.75 * fade), 28.0 * sc * flick, true)
			draw_line(origin, tip, Color(col2.r, col2.g, col2.b, 0.95 * fade), 10.0 * sc, true)
			if grow >= 1.0:
				draw_circle(p, 42.0 * sc * flick, Color(col2.r, col2.g, col2.b, 0.6 * fade))
				draw_circle(p, 66.0 * sc * flick, Color(col.r, col.g, col.b, 0.25 * fade))

	# --- BURST: explosion radial sobre cada objetivo (golpes de area).
	func _draw_burst(col: Color, col2: Color, sc: float) -> void:
		var k := clampf((t - 0.15) / 0.85, 0.0, 1.0)
		if k <= 0.0:
			return
		for p in points:
			draw_circle(p, (40.0 + 100.0 * k) * sc, Color(col.r, col.g, col.b, 0.45 * (1.0 - k)))
			for r in 12:
				var ang := TAU * float(r) / 12.0 + k * 0.4
				var d := Vector2(cos(ang), sin(ang))
				draw_line(p + d * (20.0 + 30.0 * k) * sc, p + d * (30.0 + 120.0 * k) * sc, Color(col2.r, col2.g, col2.b, 0.9 * (1.0 - k)), 5.0 * sc * (1.0 - 0.5 * k), true)
			draw_arc(p, (30.0 + 120.0 * k) * sc, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.9 * (1.0 - k)), 7.0 * sc, true)
