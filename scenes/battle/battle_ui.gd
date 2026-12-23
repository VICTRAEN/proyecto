extends Control

## Pantalla de combate. Escucha al BattleManager (que es puramente logico) y
## traduce sus senales a tarjetas, numeros flotantes, barra de orden y registro.
## No calcula dano ni decide turnos.
##
## Informacion que se pinta: lo justo para jugar. El HUD solo saca VIDA, SP, el
## personaje ACTIVO, los botones de accion, el ORDEN DE ATAQUE y los RIVALES.
## Todo lo detallado (estadisticas, pasiva, especial, buffs/debuffs y los
## contadores de batalla) vive en la ficha (res://ui/unit_info_panel.tscn), que se
## abre tocando una tarjeta. La clasificacion interna de diseno de la unidad NO
## se pinta nunca: no es un dato de combate.
##
## V0.9:
##   - HUD aligerado: fuera los contadores de batalla y el exceso de texto.
##   - El personaje activo manda en la barra inferior: marco, indicador de turno
##     y nombre.
##   - El orden de ataque se lee de un golpe (quien ahora, quien va despues).
##   - Las tarjetas de combate muestran rareza y nivel (ui/unit_card).
##   - El resultado es una pantalla de recompensa (ui/result_panel.gd).
##
## V0.3:
##   - Tocar una tarjeta abre el panel de informacion de esa unidad.
##   - La barra de ORDEN DE ATAQUE muestra el orden real del combate, separada
##     del registro.
##   - El registro se colorea por tipo de evento.
## ACTIVO (el que tiene el turno) e INSPECCIONADO (el que mira el jugador) son
## dos estados distintos y se pintan con colores distintos.
##
## V0.4:
##   - Modo "elige objetivo": si la habilidad apunta a un unico rival o aliado y
##     hay donde elegir, el jugador toca la tarjeta que quiere (las candidatas se
##     encienden en verde). Con un unico candidato el combate elige por el.
##   - Al usar una habilidad o saltar una pasiva aparece un aviso con su nombre.
##   - Un critico se anuncia como tal, no como un numero mas.
## El color y el texto de los numeros de efecto los formatea core/stat_block.gd:
## la pantalla no decide como se escribe un modificador.

const UNIT_CARD := preload("res://ui/unit_card.tscn")
const UnitCard := preload("res://ui/unit_card.gd")
const Portrait := preload("res://ui/portrait.gd")
const BattleManager := preload("res://core/battle_manager.gd")
const CombatUnit := preload("res://core/combat_unit.gd")
const StatBlock := preload("res://core/stat_block.gd")
const TypeColors := preload("res://ui/type_colors.gd")
const AttackFx := preload("res://ui/attack_fx.gd")
const OrderStrip := preload("res://ui/order_strip.gd")
const UnitInfoPanel := preload("res://ui/unit_info_panel.gd")
const ResultPanel := preload("res://ui/result_panel.gd")
## Identidad visual del proyecto: colores, tamanos y constructores de estilo. Es
## el unico sitio de donde salen los colores de esta pantalla.
const VisualIdentity := preload("res://ui/visual_identity.gd")
const NAV := preload("res://scenes/nav.gd")
const CombatFx := preload("res://ui/combat_fx.gd")
const BossFx := preload("res://ui/boss_fx.gd")

## Todo lo que ya existe en la identidad visual se toma de alli, para que el HUD
## no invente colores. Los dos avisos que no existen en ella (critico y
## desventaja de tipo) se quedan aqui con nombre propio porque solo los usa la
## notificacion flotante de un golpe.
const GOLD := VisualIdentity.GOLD
const BattleMath := preload("res://core/battle_math.gd")
const DAMAGE_COLOR := VisualIdentity.INK
const HEAL_COLOR := VisualIdentity.GREEN
const EFFECT_COLOR := VisualIdentity.INK_SOFT
## Aviso de ventaja/desventaja de tipo: verde cuando el golpe pega mas y naranja
## apagado cuando pega menos. Es informacion del motor (hit.type_mult), no un
## calculo de la interfaz: el multiplicador nunca se ensena.
const ADVANTAGE_COLOR := VisualIdentity.GREEN
const DISADVANTAGE_COLOR := Color(0.95, 0.7, 0.5, 1.0)
const CRIT_COLOR := Color(1.0, 0.55, 0.2, 1.0)

## Se puede inspeccionar tambien al rival. La spec pide "cualquier aliado";
## mirar al enemigo es util, y poner esto en false lo desactiva.
const INSPECT_ENEMIES := true

## Color de cada tipo de linea del registro (bbcode, sin '#').
const LOG_COLORS := {
	"system": "b9c0d8",
	"damage": "ffd98c",
	"crit": "ff9a3d",
	"dodge": "b3d9ff",
	"heal": "8cff9e",
	"buff": "8ce6ff",
	"debuff": "f2a3f2",
	"status": "f2a3f2",
	"passive": "ffc757",
	"sp": "8ce6ff",
	"result": "ffc757",
}
const LOG_DEFAULT_COLOR := "b9c0d8"

@onready var header_label: Label = $Margin/Main/TopBar/Header
@onready var round_label: Label = $Margin/Main/TopBar/RoundLabel
@onready var enemy_row: HBoxContainer = $Margin/Main/EnemyRow
@onready var order_panel: PanelContainer = $Margin/Main/OrderPanel
@onready var order_row: OrderStrip = $Margin/Main/OrderPanel/OrderBox/OrderRow
@onready var ally_grid: GridContainer = $Margin/Main/AllyGrid
@onready var log_panel: PanelContainer = $Margin/Main/LogPanel
@onready var log_view: RichTextLabel = $Margin/Main/LogPanel/Log
@onready var active_bar: PanelContainer = $Margin/Main/Bottom/ActiveBar
@onready var active_row: HBoxContainer = $Margin/Main/Bottom/ActiveBar/ActiveRow
@onready var active_portrait: Portrait = $Margin/Main/Bottom/ActiveBar/ActiveRow/ActivePortrait
@onready var active_name: Label = $Margin/Main/Bottom/ActiveBar/ActiveRow/ActiveInfo/ActiveName
@onready var active_hp: ProgressBar = $Margin/Main/Bottom/ActiveBar/ActiveRow/ActiveInfo/ActiveHpBar
@onready var active_sp: Label = $Margin/Main/Bottom/ActiveBar/ActiveRow/ActiveInfo/ActiveSp
@onready var action_hint: Label = $Margin/Main/Bottom/ActionHint
@onready var action_row: HBoxContainer = $Margin/Main/Bottom/ActionRow
@onready var attack_button: Button = $Margin/Main/Bottom/ActionRow/AttackButton
@onready var special_button: Button = $Margin/Main/Bottom/ActionRow/SpecialButton
@onready var cancel_button: Button = $Margin/Main/Bottom/ActionRow/CancelButton
## Salida del combate. En movil no hay tecla Esc, asi que este boton es la unica
## puerta de vuelta. El segundo vive en el resultado, porque el overlay que lo
## cubre no deja tocar el primero.
@onready var exit_button: Button = $ExitButton
@onready var result_exit_button: Button = $ResultOverlay/Center/ResultPanel/VBox/ButtonsRow/ExitButton
@onready var result_overlay: ColorRect = $ResultOverlay
@onready var result_panel: ResultPanel = $ResultOverlay/Center/ResultPanel
@onready var restart_button: Button = $ResultOverlay/Center/ResultPanel/VBox/ButtonsRow/RestartButton
@onready var info_panel: UnitInfoPanel = $UnitInfoPanel

var manager: BattleManager = null
## Token de esta batalla, que llega desde App al abrirla. Es lo que permite que
## las recompensas se cobren una sola vez aunque el resultado se abra dos veces.
var battle_token := 0
var cards: Dictionary = {}
var current_actor: CombatUnit = null
## Clave de la unidad que el jugador esta mirando ("" si ninguna). No es el
## personaje activo: se pueden ver los dos a la vez y no se pisan.
var inspected_key := ""

## Verdadero solo mientras la pantalla espera que el jugador pulse un boton.
## Evita que un doble toque en movil resuelva dos acciones.
var awaiting_input := false

## Habilidad ya elegida que esta esperando objetivo ("" si no se esta eligiendo).
var pending_kind := ""
## Unidades que el jugador puede tocar ahora mismo. Lo calcula el BattleManager.
var target_candidates: Array = []

## Confirmacion de salida, construida por codigo (ver _build_confirm_overlay).
var _confirm_overlay: ColorRect = null
var _confirm_cancel: Button = null
var _confirm_exit: Button = null
## Recompensas: se entregan UNA sola vez por batalla.
var _rewards_claimed := false
## Indicador "ATACANDO" de la barra inferior. Se construye por codigo para no
## depender del orden de los hijos de la escena.
var _active_badge: Label = null
## Marco dorado que acompana al retrato del personaje activo. Se construye por
## codigo dentro del propio retrato (es un hijo, no ocupa sitio en la fila).
var _active_frame: Panel = null


func _ready() -> void:
	manager = BattleManager.new()
	manager.name = "BattleManager"
	add_child(manager)
	manager.battle_started.connect(_on_battle_started)
	manager.round_started.connect(_on_round_started)
	manager.order_changed.connect(_on_order_changed)
	manager.turn_started.connect(_on_turn_started)
	manager.action_requested.connect(_on_action_requested)
	manager.action_resolved.connect(_on_action_resolved)
	manager.log_added.connect(_on_log_added)
	manager.battle_finished.connect(_on_battle_finished)
	manager.ultimate_started.connect(_on_ultimate_started)
	manager.transformed.connect(_on_transformed)
	manager.domain_started.connect(_on_domain_started)
	manager.domain_ended.connect(_on_domain_ended)
	manager.boss_intro.connect(_on_boss_intro)
	manager.phase_changed.connect(_on_phase_changed)
	_build_ultimate_button()
	_build_transform_button()
	_build_domain_button()
	_build_speed_auto_buttons()

	attack_button.pressed.connect(_on_attack_pressed)
	special_button.pressed.connect(_on_special_pressed)
	cancel_button.pressed.connect(_cancel_targeting)
	restart_button.pressed.connect(_on_restart_pressed)
	# v25: BARRIDO tras una victoria con 3 estrellas (historia/stage): repite la recompensa sin combatir.
	sweep_button = Button.new()
	sweep_button.name = "SweepButton"
	sweep_button.text = "BARRER x%d" % GameState.SWEEP_MAX
	sweep_button.visible = false
	sweep_button.custom_minimum_size = restart_button.custom_minimum_size
	sweep_button.size_flags_horizontal = restart_button.size_flags_horizontal
	sweep_button.add_theme_font_size_override("font_size", restart_button.get_theme_font_size("font_size"))
	VisualIdentity.tint_button(sweep_button, VisualIdentity.CYAN)
	sweep_button.pressed.connect(_on_sweep_pressed)
	restart_button.get_parent().add_child(sweep_button)
	restart_button.get_parent().move_child(sweep_button, restart_button.get_index() + 1)
	exit_button.pressed.connect(_on_exit_pressed)
	result_exit_button.pressed.connect(_on_result_continue)
	info_panel.closed.connect(_on_info_closed)
	_build_confirm_overlay()
	_apply_visual_identity()
	_build_active_badge()
	_build_active_frame()
	_polish_buttons()

	log_view.bbcode_enabled = true
	# INTERFAZ DESPEJADA: orden de ataque, registro y barra grande del activo quedan
	# ocultos; el boton INFO los muestra cuando el jugador quiere consultarlos.
	order_panel.visible = false
	log_panel.visible = false
	active_bar.visible = false
	ally_grid.columns = 4
	action_row.visible = false
	cancel_button.visible = false
	result_overlay.visible = false
	_set_active_unit(null)
	action_hint.text = ""

	_apply_stage_background()
	_show_stage_title()
	# El combate pelea con la PLANTILLA de la batalla (GameState.battle_party_data):
	# equipo normal, o UNA sola unidad cuando el stage es un 1 VS 1. La escena no
	# decide esto: lo fija GameState al preparar la batalla.
	manager.setup(GameState.battle_party_data(), GameState.enemy_data(), GameState.battle_reserve_data())
	manager.reserve_entered.connect(_on_reserve_entered)
	manager.survive_rounds = int(GameState.current_stage().get("survive_rounds", 0))
	if manager.allies.is_empty() or manager.enemies.is_empty():
		_on_log_added("No se han podido cargar los datos de personajes o enemigos.", "system")
		return

	_build_cards()
	manager.start_battle()


## Escenario del combate. Si el stage trae "background" en su JSON, se usa ese
## nombre de fondo; si no, se queda el de por defecto ("battle"). Meter el PNG en
## res://art/backgrounds/ es todo lo necesario: aqui no se escribe ninguna ruta.
func _apply_stage_background() -> void:
	var bg = get_node_or_null("Background")
	if bg == null or not bg.has_method("show_slot"):
		return
	var stage: Dictionary = GameState.current_stage()
	var wanted := String(stage.get("background", ""))
	if not wanted.is_empty():
		bg.call("show_slot", wanted)


## Nombre de la batalla, en una linea discreta arriba. Antes ponia "ANIME BATTLE",
## que no dice nada en mitad de un combate: lo util es saber contra quien se juega.
func _show_stage_title() -> void:
	var stage: Dictionary = GameState.current_stage()
	var stage_name := String(stage.get("name", ""))
	header_label.text = stage_name.to_upper() if not stage_name.is_empty() else ""
	VisualIdentity.style_note(header_label)


func _build_cards() -> void:
	for unit in manager.allies:
		var card: UnitCard = UNIT_CARD.instantiate()
		ally_grid.add_child(card)
		card.minimal = true
		card.bind(unit, false)
		card.card_pressed.connect(_on_card_pressed)
		cards[unit.source_key] = card
	# Con un solo rival manda el banner grande; con varios, las tarjetas se
	# reparten la fila en modo compacto. Quien decide cuantos rivales hay es el
	# BattleManager: la pantalla solo pregunta.
	var several := manager.enemies.size() > 1
	for unit in manager.enemies:
		var card: UnitCard = UNIT_CARD.instantiate()
		enemy_row.add_child(card)
		card.minimal = true
		card.bind(unit, true, several)
		card.card_pressed.connect(_on_card_pressed)
		# En modo compacto la fila se estrecha: el nombre largo no debe desbordar.
		if several:
			card.name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			card.name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.type_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.rarity_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.level_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cards[unit.source_key] = card


## Una reserva entra en el puesto de un caido: su tarjeta ocupa el mismo hueco de
## la rejilla y la del caido desaparece.
func _on_reserve_entered(out_unit, in_unit, slot_index: int) -> void:
	var old_card = cards.get(out_unit.source_key, null)
	var card: UnitCard = UNIT_CARD.instantiate()
	ally_grid.add_child(card)
	card.minimal = true
	card.bind(in_unit, false)
	card.card_pressed.connect(_on_card_pressed)
	cards[in_unit.source_key] = card
	if old_card != null:
		ally_grid.move_child(card, old_card.get_index())
		cards.erase(out_unit.source_key)
		old_card.queue_free()
	_spawn_banner("%s ENTRA" % in_unit.display_name, GOLD)
	_refresh_all()


## Quien estaba vivo en el ultimo repintado (para detectar un KO y animarlo una sola vez).
var sweep_button: Button = null
var _alive_seen: Dictionary = {}
## v23: combo de golpes aliados seguidos y dano total por aliado (para el MVP).
var _combo := 0
var _combo_best := 0
var _damage_by_ally: Dictionary = {}


## Aliado que mas dano ha hecho en este combate, o "" si nadie hirio a nadie.
func mvp_name() -> String:
	var best := ""
	var best_value := 0.0
	for key in _damage_by_ally.keys():
		if float(_damage_by_ally[key]) > best_value:
			best_value = float(_damage_by_ally[key])
			best = String(key)
	return best


func _refresh_all() -> void:
	for key in cards.keys():
		var unit := manager.find_unit(String(key))
		if unit == null:
			continue
		var card: UnitCard = cards[key]
		card.refresh()
		# v22: KO animado una vez y aviso de vida baja (late en rojo por debajo del 25 %).
		var was_alive := bool(_alive_seen.get(key, true))
		if was_alive and not unit.alive:
			AttackFx.knockout(card)
			GameAudio.play("ko")
			_vibrate(60)
		_alive_seen[key] = unit.alive
		AttackFx.low_hp_pulse(card, unit.alive and unit.hp_ratio() < 0.25)
		var is_active := current_actor != null and current_actor.source_key == unit.source_key
		card.set_active(is_active)
		card.set_inspected(unit.source_key == inspected_key)
		card.set_selectable(_is_candidate(unit))


func _alive_allies() -> int:
	var count := 0
	for unit in manager.allies:
		if unit.alive:
			count += 1
	return count


## Celebracion de victoria: el panel de recompensa se enciende un instante. Es lo
## unico que se anima del resultado, para que el ojo vaya al premio y no a un
## espectaculo.
func _celebrate_victory() -> void:
	if result_panel == null:
		return
	# Arranca cuando el panel ya ha terminado de entrar, para no pelearse con la
	# animacion de aparicion.
	var tween := create_tween()
	tween.tween_property(result_panel, "modulate", Color(GOLD.r, GOLD.g, GOLD.b, 1.0), 0.14).set_delay(0.34)
	tween.tween_property(result_panel, "modulate", Color(1, 1, 1, 1), 0.34)


func _on_battle_started() -> void:
	exit_button.visible = true
	_refresh_all()
	# Aviso BREVE de sinergias: los links activos ya estan aplicados a las
	# estadisticas de los aliados en este punto, asi que esto solo los anuncia.
	_show_link_notice()


## Resumen de una linea, en la banda alta de la pantalla, que se desvanece solo.
## Los nombres salen los links que el combate ha aplicado de verdad
## (manager.active_team_link_ids): la pantalla no calcula sinergias por su cuenta.
## No bloquea el toque (mouse_filter IGNORE) y los botones viven abajo, asi que no
## tapa nada.
func _show_link_notice() -> void:
	if manager == null:
		return
	var active: Array = manager.active_team_link_ids()
	if active.is_empty():
		return
	var names: Array = manager.active_team_link_names()
	var label := Label.new()
	label.text = "LINKS ACTIVOS  %s" % ", ".join(PackedStringArray(names))
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", GOLD)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 7)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 17
	label.size = Vector2(size.x, 34)
	label.position = Vector2(0, size.y * 0.115)
	add_child(label)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(1.5)
	tween.finished.connect(label.queue_free)


## Presentacion de jefe (v14): se salta tocando. Mientras dura, el combate espera.
func _on_boss_intro(unit: CombatUnit, info: Dictionary) -> void:
	GameAudio.play("special")
	# v15: la musica baja mientras dura la presentacion del jefe y vuelve al cerrarla.
	GameAudio.duck(-10.0)
	var art := unit.art_for("front")
	var layer: Control = BossFx.intro(self, unit.id, art, info, _close_boss_intro)
	if layer == null:
		_close_boss_intro()
	boss_intro_count += 1
	BossFx.ambient(self, BossFx.color_of(info, GOLD))


func _close_boss_intro() -> void:
	GameAudio.unduck()
	manager.close_intro()


## Cambio de fase de un jefe: aviso grande y onda desde su tarjeta.
func _on_phase_changed(unit: CombatUnit, _index: int, phase: Dictionary) -> void:
	var card: Control = cards.get(unit.source_key, null)
	var banner := String(phase.get("banner", phase.get("name", "")))
	BossFx.phase(self, card, banner, BossFx.color_of(phase, GOLD))
	GameAudio.play("special")
	phase_fx_count += 1
	if card != null:
		_refresh_all()


var boss_intro_count := 0
var phase_fx_count := 0


func _on_round_started(round_number: int, _order_names: Array) -> void:
	round_label.text = "RONDA %d" % round_number
	# v23: aviso grande de ronda (la primera tambien: marca el inicio del combate).
	_spawn_banner("RONDA %d" % round_number, Color(0.85, 0.92, 1.0, 1.0))
	# v29: el desafio diario recuerda su modificador al empezar.
	if round_number == 1 and GameState.pacts_apply_here() and GameState.pacts.is_any_active():
		var pact_text := "PACTOS: " + ", ".join(GameState.pacts.names())
		get_tree().create_timer(1.0).timeout.connect(func(): _spawn_banner(pact_text.to_upper(), Color(0.9, 0.3, 0.9, 1.0)))
	if round_number == 1 and GameState.battle_source == GameState.BATTLE_MODE and GameState.modes.active_mode() == "challenge":
		var mod_name := String(GameState.modes.ctx.get("name", "")).get_slice("(", 1).trim_suffix(")")
		get_tree().create_timer(1.0).timeout.connect(func(): _spawn_banner(mod_name, Color(1.0, 0.55, 0.2, 1.0)))
	# El orden ya tiene su propia zona en pantalla: el registro no lo repite.
	_on_log_added("Ronda %d." % round_number, "system")


## El orden real de la ronda, tal como lo calcula el combate.
func _on_order_changed(units: Array, cursor: int) -> void:
	order_row.show_order(units, cursor)


func _on_turn_started(unit: CombatUnit) -> void:
	current_actor = unit
	action_row.visible = false
	awaiting_input = false
	_clear_targeting()
	_refresh_all()
	_set_active_unit(unit)
	_pulse_active_portrait()
	if cards.has(unit.source_key):
		var card: UnitCard = cards[unit.source_key]
		card.bump()
	if unit.is_ally:
		action_hint.text = "Turno de %s   -   SP %d / %d" % [unit.display_name, unit.sp, CombatUnit.SP_MAX]
	else:
		action_hint.text = "Turno del enemigo..."


func _on_action_requested(unit: CombatUnit) -> void:
	GameAudio.play("turn")
	current_actor = unit
	awaiting_input = true
	_clear_targeting()
	_refresh_all()
	_set_active_unit(unit)
	action_row.visible = true
	attack_button.visible = true
	special_button.visible = true
	action_hint.text = "%s   -   SP %d / %d" % [unit.display_name, unit.sp, CombatUnit.SP_MAX]
	attack_button.text = "ATAQUE BASICO"
	attack_button.disabled = not manager.can_use(unit, "basic")
	var special := unit.skill_by_kind("special")
	if special.is_empty():
		special_button.text = "SIN HABILIDAD"
		special_button.disabled = true
	else:
		var cost := int(special.get("cost", 0))
		special_button.text = "%s\nSP %d" % [String(special.get("name", "ESPECIAL")).to_upper(), cost]
		special_button.disabled = not manager.can_use(unit, "special")
	_refresh_ultimate_button(unit)
	_refresh_transform_button(unit)
	_refresh_domain_button(unit)
	_pulse(action_row)


func _on_action_resolved(payload: Dictionary) -> void:
	awaiting_input = false
	_clear_targeting()
	action_row.visible = false
	_refresh_all()
	_sync_active_bar()
	# Los contadores y los efectos cambian con cada accion: si el panel esta
	# abierto, se repinta con el estado nuevo (buffs, curaciones, criticos...).
	if info_panel.is_open():
		info_panel.refresh()
	_play_feedback(payload)


func _on_log_added(text: String, kind: String = "system") -> void:
	var color := String(LOG_COLORS.get(kind, LOG_DEFAULT_COLOR))
	log_view.append_text("[color=#%s]%s[/color]\n" % [color, text])


## Tocar una tarjeta hace una de dos cosas, nunca las dos:
##   - si se esta eligiendo objetivo, apunta a esa unidad;
##   - si no, abre su panel de informacion.
## Abrir el panel NO cambia el turno: el personaje inspeccionado y el activo son
## cosas distintas.
func _on_card_pressed(target: CombatUnit) -> void:
	if target == null:
		return
	if not pending_kind.is_empty():
		if _is_candidate(target):
			_confirm_target(target)
		return
	if not target.is_ally and not INSPECT_ENEMIES:
		return
	inspected_key = target.source_key
	_refresh_all()
	info_panel.open_for(target)


func _on_info_closed() -> void:
	inspected_key = ""
	_refresh_all()


func _on_battle_finished(victory: bool, rounds: int) -> void:
	# Si la ultimate que ha cerrado el combate aun se esta presentando, se espera a que
	# termine (maximo 4 s) para que el resultado no la pise.
	var waited := 0.0
	while _ult_fx_active and waited < 4.0 and is_inside_tree():
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	awaiting_input = false
	_clear_targeting()
	action_row.visible = false
	# El resultado manda: el panel de informacion se aparta.
	if info_panel.is_open():
		info_panel.close_panel()
	_sync_active_bar()
	_refresh_all()
	# El boton SALIR flotante vive por encima del resultado: se aparta para no
	# tapar la pantalla de recompensa, que trae su propio CONTINUAR.
	exit_button.visible = false
	if _tools_row != null:
		_tools_row.visible = false
	action_hint.text = ""
	result_overlay.visible = true
	# La pantalla de resultado tiene su propio fondo, distinto del escenario del
	# combate. Es solo cambiar el nombre del slot: el archivo manda.
	var bg = get_node_or_null("Background")
	if bg != null and bg.has_method("show_slot"):
		bg.call("show_slot", "results")
	# El panel de resultado solo PINTA: el informe que recibe ya viene cobrado de
	# GameState, con XP, monedas, niveles y batallas nuevas.
	result_panel.present(
		victory,
		rounds,
		_alive_allies(),
		manager.allies.size(),
		_grant_rewards(victory)
	)
	# La musica de combate se corta, suena el jingle y despues entra la musica de
	# RESULTADOS (si el panel sigue en pantalla). Un solo reproductor de musica:
	# no hay forma de que dos pistas suenen a la vez.
	# La musica de RESULTADOS recupera la prioridad: el tema especial del combate se
	# suelta antes de cortar la musica.
	GameAudio.override_clear("battle")
	GameAudio.unduck(0.01)
	GameAudio.fade_out_music(0.30)
	GameAudio.play("victory" if victory else "defeat")
	if victory:
		_celebrate_victory()
		var mvp := mvp_name()
		if not mvp.is_empty():
			_spawn_banner("MVP  %s" % mvp.to_upper(), GOLD)
	await get_tree().create_timer(1.9).timeout
	if is_inside_tree() and result_overlay.visible:
		GameAudio.play_music("results")


func _on_attack_pressed() -> void:
	_submit("basic")


func _on_special_pressed() -> void:
	_submit("special")


func _on_ultimate_pressed() -> void:
	_submit("ultimate")


## --- AUTO y VELOCIDAD en combate ------------------------------------------------
## Dos botones bajo el numero de ronda: AUTO (el combate elige las acciones de tus
## personajes; se puede apagar en cualquier momento) y x1/x2 (misma velocidad que
## el ajuste COMBATE > Velocidad, que se guarda). No cambian ninguna regla.
var _tools_row: HBoxContainer = null
var auto_button: Button = null
var speed_button: Button = null
var info_button: Button = null


func _build_speed_auto_buttons() -> void:
	_tools_row = HBoxContainer.new()
	_tools_row.name = "BattleTools"
	_tools_row.add_theme_constant_override("separation", 8)
	_tools_row.anchor_left = 1.0
	_tools_row.anchor_right = 1.0
	_tools_row.offset_left = -420.0
	_tools_row.offset_right = -16.0
	_tools_row.offset_top = 64.0
	_tools_row.offset_bottom = 116.0
	add_child(_tools_row)
	auto_button = Button.new()
	auto_button.name = "AutoButton"
	speed_button = Button.new()
	speed_button.name = "SpeedButton"
	for b in [auto_button, speed_button]:
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		_tools_row.add_child(b)
		b.button_down.connect(_nudge.bind(b))
	auto_button.pressed.connect(_on_auto_pressed)
	speed_button.pressed.connect(_on_speed_pressed)
	info_button = Button.new()
	info_button.name = "InfoButton"
	info_button.focus_mode = Control.FOCUS_NONE
	info_button.custom_minimum_size = Vector2(0, 52)
	info_button.add_theme_font_size_override("font_size", 20)
	info_button.text = "INFO"
	_tools_row.add_child(info_button)
	info_button.button_down.connect(_nudge.bind(info_button))
	info_button.pressed.connect(_on_info_pressed)
	_refresh_tool_buttons()


## INFO: muestra u oculta el orden de ataque y el registro del combate.
func _on_info_pressed() -> void:
	var show := not order_panel.visible
	order_panel.visible = show
	log_panel.visible = show
	_refresh_tool_buttons()


func _on_auto_pressed() -> void:
	manager.set_auto(not manager.auto_mode)
	if manager.auto_mode:
		# El turno que esperaba al jugador ya lo ha resuelto el combate.
		awaiting_input = false
		_clear_targeting()
	_refresh_tool_buttons()


func _on_speed_pressed() -> void:
	# x1 -> x2 -> x3 -> x1
	var order := ["normal", "fast", "turbo"]
	var next: String = order[(order.find(GameSettings.choice("battle_speed")) + 1) % order.size()]
	GameSettings.set_value("battle_speed", next)
	GameSettings.set_value("anim_speed", next)
	_refresh_tool_buttons()


func _refresh_tool_buttons() -> void:
	if auto_button == null:
		return
	var on: bool = manager != null and manager.auto_mode
	auto_button.text = "AUTO SI" if on else "AUTO NO"
	VisualIdentity.tint_button(auto_button, VisualIdentity.GOLD if on else VisualIdentity.BLUE)
	var speed_name := GameSettings.choice("battle_speed")
	var fast := speed_name != "normal"
	if info_button != null:
		VisualIdentity.tint_button(info_button, VisualIdentity.GOLD if order_panel.visible else VisualIdentity.BLUE)
	speed_button.text = {"normal": "x1", "fast": "x2", "turbo": "x3"}.get(speed_name, "x1")
	VisualIdentity.tint_button(speed_button, VisualIdentity.GOLD if fast else VisualIdentity.BLUE)


## Boton de la ULTIMATE de forma (LR). Se construye por codigo junto al ESPECIAL y
## solo es visible para una unidad que la tiene en su forma actual.
var ultimate_button: Button = null
var transform_button: Control = null
var domain_button: Control = null
var _pre_domain_slot := ""
var _pre_domain_title := ""
## Presentacion de la ultimate en curso (bloquea el cierre del resultado hasta que acaba).
var _ult_fx_active := false
## Cuantas ultimates de forma se han presentado en esta batalla (lo usan las pruebas).
var ultimate_fx_count := 0


func _build_ultimate_button() -> void:
	ultimate_button = Button.new()
	ultimate_button.name = "UltimateButton"
	ultimate_button.focus_mode = Control.FOCUS_NONE
	ultimate_button.visible = false
	ultimate_button.custom_minimum_size = special_button.custom_minimum_size
	ultimate_button.add_theme_font_size_override("font_size", special_button.get_theme_font_size("font_size"))
	ultimate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	VisualIdentity.tint_button(ultimate_button, VisualIdentity.rarity_color("LR"))
	action_row.add_child(ultimate_button)
	action_row.move_child(ultimate_button, special_button.get_index() + 1)
	ultimate_button.pressed.connect(_on_ultimate_pressed)


## Textos de la ultimate sobre el boton: nombre, coste y si ya se uso.
func _refresh_ultimate_button(unit: CombatUnit) -> void:
	if ultimate_button == null:
		return
	if unit == null or not unit.is_ally or not unit.has_ultimate():
		ultimate_button.visible = false
		return
	var ult := unit.ultimate
	ultimate_button.visible = true
	if unit.ultimate_used:
		ultimate_button.text = "%s\nUSADA" % String(ult.get("name", "ULTIMATE")).to_upper()
		ultimate_button.disabled = true
	else:
		ultimate_button.text = "%s\nSP %d  -  1 VEZ" % [String(ult.get("name", "ULTIMATE")).to_upper(), int(ult.get("cost", 0))]
		ultimate_button.disabled = not manager.can_use(unit, "ultimate")


## La ultimate EMPIEZA: el tema del duo sustituye a la musica de combate (si existe el
## archivo) y se queda hasta el final del combate. override_start no reinicia la
## cancion si ya suena, asi que ni los efectos ni otra ultimate la reinician.
func _on_ultimate_started(_unit) -> void:
	GameAudio.override_start("david_lucy_theme", "battle")


## --- Transformacion (X.5) ---------------------------------------------------
## Boton circular junto a las acciones. Solo aparece cuando el aliado que actua PUEDE
## transformarse (tiene definicion, no esta transformado y su equipo no ha usado ya la
## transformacion de este combate). No pide objetivo: el ataque especial es de area.
func _build_transform_button() -> void:
	var script: Script = load("res://ui/transform_button.gd")
	transform_button = Control.new()
	transform_button.set_script(script)
	transform_button.name = "TransformButton"
	transform_button.visible = false
	transform_button.custom_minimum_size = Vector2(130, 130)
	action_row.add_child(transform_button)
	transform_button.pressed.connect(_on_transform_pressed)


func _refresh_transform_button(unit: CombatUnit) -> void:
	if transform_button == null:
		return
	if unit == null or not unit.is_ally or not manager.can_transform(unit):
		transform_button.visible = false
		return
	var d: Dictionary = unit.transformation
	var col_a := Color.html(String(d.get("color", "#ffcc55")))
	var col_b := Color.html(String(d.get("color2", "#ff4dbd")))
	var tex: Texture2D = null
	var icon_path := String(d.get("icon", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		tex = load(icon_path) as Texture2D
	transform_button.configure(col_a, col_b, tex, "TRANSFORMAR")
	transform_button.disabled = false
	transform_button.visible = true


func _on_transform_pressed() -> void:
	if current_actor == null or not manager.can_transform(current_actor):
		return
	transform_button.visible = false
	_finish_submit("transform", "")


func _on_transformed(unit: CombatUnit, definition: Dictionary) -> void:
	GameAudio.play("transform")
	_vibrate(90)
	if transform_button != null:
		transform_button.visible = false
	var col := Color.html(String(definition.get("color", "#ffcc55")))
	# Destello a pantalla completa y nombre de la forma.
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0.9)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.z_index = 17
	add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.7)
	tw.finished.connect(flash.queue_free)
	_spawn_banner(String(definition.get("name", unit.display_name)).to_upper(), col)
	# Sprite, nombre y tipo nuevos en la casilla y en la barra inferior.
	for card in cards.values():
		if is_instance_valid(card) and card.unit == unit and card.has_method("refresh_art"):
			card.refresh_art()
	if current_actor == unit:
		_set_active_unit(unit)


## --- Dominio (X.6) -----------------------------------------------------------------
## Segundo boton circular, junto al de transformar. Aparece solo si el aliado que actua tiene dominio,
## le llega el SP y su equipo no ha abierto ya uno. No pide objetivo.
func _build_domain_button() -> void:
	var script: Script = load("res://ui/transform_button.gd")
	domain_button = Control.new()
	domain_button.set_script(script)
	domain_button.name = "DomainButton"
	domain_button.visible = false
	domain_button.custom_minimum_size = Vector2(130, 130)
	action_row.add_child(domain_button)
	domain_button.pressed.connect(_on_domain_pressed)


func _refresh_domain_button(unit: CombatUnit) -> void:
	if domain_button == null:
		return
	if unit == null or not unit.is_ally or not manager.can_domain(unit):
		domain_button.visible = false
		return
	var d: Dictionary = unit.domain
	var tex: Texture2D = null
	var icon_path := String(d.get("icon", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		tex = load(icon_path) as Texture2D
	domain_button.configure(Color.html(String(d.get("color", "#b0103c"))), Color.html(String(d.get("color2", "#6a1bff"))), tex, "DOMINIO", "dome")
	domain_button.disabled = false
	domain_button.visible = true


func _on_domain_pressed() -> void:
	if current_actor == null or not manager.can_domain(current_actor):
		return
	domain_button.visible = false
	_finish_submit("domain", "")


func _on_domain_started(unit: CombatUnit, definition: Dictionary) -> void:
	GameAudio.play("domain")
	_vibrate(120)
	if domain_button != null:
		domain_button.visible = false
	var col := Color.html(String(definition.get("color", "#b0103c")))
	var flash := ColorRect.new()
	flash.color = Color(col.r, col.g, col.b, 0.85)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.z_index = 17
	add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.9)
	tw.finished.connect(flash.queue_free)
	_spawn_banner("EXPANSION DE DOMINIO", col)
	var bg = get_node_or_null("Background")
	if bg != null and bg.has_method("show_slot"):
		if _pre_domain_slot.is_empty():
			_pre_domain_slot = String(bg.get("slot"))
		var wanted := String(definition.get("background", ""))
		if wanted.is_empty():
			wanted = "domain_%s" % String(definition.get("id", ""))
		bg.call("show_slot", wanted)
	if _pre_domain_title.is_empty():
		_pre_domain_title = header_label.text
	header_label.text = "DOMINIO: %s" % String(definition.get("name", "")).to_upper()
	_refresh_all()


func _on_domain_ended(_unit, _definition: Dictionary, reason: String) -> void:
	if reason == "battle_end":
		return
	var bg = get_node_or_null("Background")
	if bg != null and bg.has_method("show_slot") and not _pre_domain_slot.is_empty():
		bg.call("show_slot", _pre_domain_slot)
	_pre_domain_slot = ""
	if not _pre_domain_title.is_empty():
		header_label.text = _pre_domain_title
	_pre_domain_title = ""
	_refresh_all()


func _on_sweep_pressed() -> void:
	var result: Dictionary = GameState.sweep(GameState.SWEEP_MAX)
	if bool(result.get("ok", false)):
		GameAudio.play("victory")
		_spawn_banner("BARRIDO x%d  +%d monedas  +%d XP" % [int(result["runs"]), int(result["coins"]), int(result["xp"])], GOLD)
	sweep_button.visible = false


func _on_restart_pressed() -> void:
	# Otra batalla con las mismas reglas, sin salir del combate. Si la escena se
	# juega suelta (sin el App alrededor), se recarga la escena.
	var app := NAV.app_of(self)
	if app != null and app.has_method("restart_battle"):
		app.call("restart_battle")
		return
	get_tree().reload_current_scene()


## --- Abandonar el combate --------------------------------------------------
## SALIR no cierra nada a la primera: pregunta, porque abandonar tira la batalla
## entera. En movil no hay tecla Esc, asi que este boton es la unica puerta de
## vuelta y conviene que no se dispare de un toque accidental.

func _on_exit_pressed() -> void:
	if _confirm_overlay == null:
		return
	_confirm_overlay.visible = true
	# Aparicion del dialogo: entra con un golpe suave de escala para que se note
	# que es una pregunta y no un cambio de pantalla.
	var panel := _confirm_overlay.get_node_or_null("Center/ConfirmPanel")
	if panel != null:
		_pulse(panel)
	show_hint("Pulsa SALIR para abandonar el combate")


func _cancel_abandon() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	show_hint("Combate en curso")


func _confirm_abandon() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	# Abandonar NO es victoria ni derrota: se marca la batalla como resuelta para
	# que no se entreguen recompensas y se cierra.
	_rewards_claimed = true
	_close_battle()


## CONTINUAR del resultado: la batalla ya esta resuelta, se cierra y se vuelve a
## la pantalla desde la que se entro, tal como estaba.
func _on_result_continue() -> void:
	_close_battle()


## Unico sitio que cierra la batalla. El App suelta el nodo entero, asi que no
## quedan turnos, timers ni senales vivas y la batalla siguiente se construye de
## cero: no hay dos combates ni dos UIs a la vez.
func _close_battle() -> void:
	awaiting_input = false
	_clear_targeting()
	var app := NAV.app_of(self)
	if app != null and app.has_method("close_battle"):
		app.call("close_battle")
		return
	# La escena jugada suelta (sin el App alrededor) se recarga.
	get_tree().reload_current_scene()


## Aviso corto en la linea de estado del combate. Lo usa el App para pedir
## confirmacion antes de abandonar una batalla en curso.
func show_hint(text: String) -> void:
	if action_hint == null:
		return
	action_hint.text = text


## Token de la batalla. Lo asigna App justo despues de crear el combate, antes
## de que pueda terminar ninguna batalla, asi que el resultado siempre tiene un
## token valido con el que pedir las recompensas.
func set_battle_token(token: int) -> void:
	battle_token = token


## --- Confirmacion de salida y recompensas ----------------------------------

## Dialogo de abandonar, construido por codigo y anadido AL FINAL del arbol de la
## batalla: al ser el ultimo hijo queda por encima de todo lo demas y sus botones
## reciben el toque (el contenedor Margin, que cubre la pantalla, ya no intercepta
## el clic porque su mouse_filter es IGNORE en la escena).
func _build_confirm_overlay() -> void:
	_confirm_overlay = ColorRect.new()
	_confirm_overlay.name = "ConfirmOverlay"
	_confirm_overlay.color = Color(0, 0, 0, 0.74)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.visible = false
	add_child(_confirm_overlay)
	_confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "ConfirmPanel"
	panel.custom_minimum_size = Vector2(640, 0)
	panel.add_theme_stylebox_override("panel", VisualIdentity.panel(0.98))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "ABANDONAR COMBATE?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	VisualIdentity.style_title(title, VisualIdentity.FONT_SECTION + 8)
	vbox.add_child(title)

	var body := Label.new()
	body.text = "Todo el progreso de esta batalla se perdera."
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD
	body.add_theme_font_size_override("font_size", VisualIdentity.FONT_BODY)
	body.add_theme_color_override("font_color", VisualIdentity.INK_SOFT)
	vbox.add_child(body)

	# Botones grandes: en movil se pulsa con el dedo, no con un cursor.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	vbox.add_child(row)

	_confirm_cancel = _make_dialog_button("CANCELAR")
	_confirm_cancel.pressed.connect(_cancel_abandon)
	row.add_child(_confirm_cancel)

	_confirm_exit = _make_dialog_button("SALIR")
	VisualIdentity.tint_button(_confirm_exit, VisualIdentity.RED)
	_confirm_exit.pressed.connect(_confirm_abandon)
	row.add_child(_confirm_exit)


func _make_dialog_button(label_text: String) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0, VisualIdentity.TOUCH + 12.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", VisualIdentity.FONT_SECTION)
	button.button_down.connect(_nudge.bind(button))
	return button


## Pide las recompensas de la batalla UNA sola vez y devuelve el informe que la
## pantalla de resultado pinta. El guardia _rewards_claimed impide una segunda
## entrega si esta funcion se volviera a disparar, y el token hace lo mismo en
## GameState: una batalla no paga dos veces. Quien paga es siempre
## GameState.grant_battle_rewards, nunca la interfaz.
func _grant_rewards(victory: bool) -> Dictionary:
	# v14: lo que el combate sabe y el estado del jugador no (rondas y aliados caidos)
	# viaja a GameState para los logros de reto; se consume al cobrar.
	if manager != null:
		var alive_now := 0
		for ally in manager.allies:
			if ally.alive:
				alive_now += 1
		var fallen := manager.participant_ids().size() - alive_now
		GameState.last_battle_info = { "rounds": manager.round_number, "fallen": fallen }
	if GameState.battle_source == GameState.BATTLE_MODE and manager != null and not _rewards_claimed:
		GameState.modes.summarize(manager)
	if _rewards_claimed:
		return { "xp": 0, "coins": 0, "characters": [], "granted": false, "unlocked": [] }
	_rewards_claimed = true
	var ids: Array = manager.participant_ids()
	var report := GameState.grant_battle_rewards(battle_token, ids, victory)
	if sweep_button != null:
		sweep_button.visible = victory and GameState.can_sweep()
	return report


## --- Identidad visual del HUD ------------------------------------------------
## El HUD lee de ui/visual_identity.gd como cualquier otra pantalla: paneles,
## separaciones, tamanos de texto y acentos. Aqui no se inventa ningun color.

func _apply_visual_identity() -> void:
	VisualIdentity.style_title(header_label, VisualIdentity.FONT_SECTION)
	VisualIdentity.style_title(round_label, VisualIdentity.FONT_BIG)
	var order_style := VisualIdentity.panel(0.86, true, VisualIdentity.RADIUS_PANEL)
	order_style.content_margin_top = 8.0
	order_style.content_margin_bottom = 8.0
	order_panel.add_theme_stylebox_override("panel", order_style)
	var log_style := VisualIdentity.panel(0.80)
	log_style.content_margin_top = 8.0
	log_style.content_margin_bottom = 8.0
	log_panel.add_theme_stylebox_override("panel", log_style)
	active_bar.add_theme_stylebox_override("panel", VisualIdentity.panel(0.94))
	VisualIdentity.style_note(action_hint)


## Botones del turno: dorado el ataque basico y azul la habilidad, para que se
## distingan de un vistazo. El CANCELAR de la eleccion de objetivo se queda con el
## estilo del tema, porque es una salida, no una accion.
func _polish_buttons() -> void:
	VisualIdentity.tint_button(attack_button, VisualIdentity.GOLD)
	VisualIdentity.tint_button(special_button, VisualIdentity.BLUE)
	for button in [attack_button, special_button, cancel_button]:
		button.custom_minimum_size = Vector2(0, VisualIdentity.TOUCH)
		# Microanimacion: el boton responde al pulsarlo aunque la accion tarde.
		button.button_down.connect(_nudge.bind(button))


## Empujon corto de escala: confirmacion tactil inmediata. Se usa en los botones
## de accion y en el aviso de turno.
func _nudge(node: Control) -> void:
	if node == null:
		return
	node.pivot_offset = node.size * 0.5
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector2(0.97, 0.97), 0.06)
	tween.tween_property(node, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## --- Elegir objetivo -------------------------------------------------------
## Solo se pide elegir cuando hay algo que decidir: si la habilidad apunta a un
## unico candidato vivo, el combate lo coge solo y el turno no se alarga con un
## toque de mas. Quien puede ser objetivo lo decide el BattleManager
## (candidates()), no la pantalla.

func _submit(kind: String) -> void:
	if not awaiting_input or current_actor == null:
		return
	var candidates := manager.candidates(current_actor, kind)
	if manager.needs_target(current_actor, kind) and candidates.size() > 1:
		_begin_targeting(kind, candidates)
		return
	_finish_submit(kind, "")


func _begin_targeting(kind: String, candidates: Array) -> void:
	pending_kind = kind
	target_candidates = candidates
	attack_button.visible = false
	special_button.visible = false
	if ultimate_button != null:
		ultimate_button.visible = false
	cancel_button.visible = true
	action_row.visible = true
	action_hint.text = "Elige objetivo"
	_show_type_hints(candidates)
	_refresh_all()


## v26: al elegir objetivo, cada rival muestra si tu tipo le gana (verde) o pierde (rojo).
## Solo informa: no cambia ningun calculo (BattleMath.type_multiplier ya decide el dano).
func _show_type_hints(candidates: Array) -> void:
	_clear_type_hints()
	if current_actor == null:
		return
	for unit in candidates:
		var key := String(unit.source_key)
		if not cards.has(key):
			continue
		var mult := BattleMath.type_multiplier(String(current_actor.type), String(unit.type))
		var skill: Dictionary = current_actor.skill_by_kind(pending_kind)
		var power := float(skill.get("power", 0.0))
		var estimate := BattleMath.estimate_damage(current_actor, unit, power, float(skill.get("pierce", 0.0))) * maxi(1, int(skill.get("hits", 1))) if power > 0.0 else 0
		var tag := ""
		if mult > 1.0:
			tag = "VENTAJA x%.2f" % mult
		elif mult < 1.0:
			tag = "RESISTE x%.2f" % mult
		if estimate > 0:
			tag += ("\n" if not tag.is_empty() else "") + "~%d" % estimate
		if tag.is_empty():
			continue
		var hint := Label.new()
		hint.name = "TypeHint"
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint.text = tag
		hint.add_theme_font_size_override("font_size", 18)
		hint.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55) if mult > 1.0 else (Color(1.0, 0.5, 0.45) if mult < 1.0 else Color(1, 1, 1)))
		hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		hint.add_theme_constant_override("outline_size", 5)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		(cards[key] as Control).add_child(hint)
		hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)


func _clear_type_hints() -> void:
	for key in cards.keys():
		var card := cards[key] as Control
		if card == null:
			continue
		var h := card.get_node_or_null("TypeHint")
		if h != null:
			card.remove_child(h)
			h.queue_free()


func _is_candidate(target: CombatUnit) -> bool:
	if pending_kind.is_empty() or target == null:
		return false
	for unit in target_candidates:
		if String(unit.source_key) == String(target.source_key):
			return true
	return false


func _confirm_target(target: CombatUnit) -> void:
	_finish_submit(pending_kind, target.source_key)


## Cancelar devuelve el turno al jugador: sigue siendo su turno y puede elegir
## otra accion.
func _cancel_targeting() -> void:
	if pending_kind.is_empty():
		return
	_clear_targeting()
	awaiting_input = true
	action_hint.text = "Elige accion"
	action_row.visible = true
	attack_button.visible = true
	special_button.visible = true
	_refresh_ultimate_button(current_actor)
	_refresh_transform_button(current_actor)
	_refresh_domain_button(current_actor)


func _clear_targeting() -> void:
	_clear_type_hints()
	pending_kind = ""
	target_candidates = []
	if cancel_button != null:
		cancel_button.visible = false


func _finish_submit(kind: String, target_key: String) -> void:
	if not awaiting_input or current_actor == null:
		return
	awaiting_input = false
	_clear_targeting()
	action_row.visible = false
	manager.submit_action({ "kind": kind, "target_key": target_key })


## Indicador de turno de la barra inferior. Es lo que deja claro, sin leer el
## registro, quien esta actuando ahora mismo. Se apaga solo cuando el turno
## termina (la barra pasa a estado normal).
func _build_active_badge() -> void:
	var info := active_row.get_node_or_null("ActiveInfo")
	if info == null:
		return
	_active_badge = Label.new()
	_active_badge.name = "ActiveBadge"
	_active_badge.text = "TURNO ACTUAL"
	_active_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_active_badge.add_theme_font_size_override("font_size", 24)
	_active_badge.add_theme_color_override("font_color", GOLD)
	_active_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_active_badge.add_theme_constant_override("outline_size", 5)
	_active_badge.visible = false
	info.add_child(_active_badge)
	# Arriba del todo: el aviso se lee antes que el nombre.
	info.move_child(_active_badge, 0)


## Marco del personaje activo: un aro dorado DENTRO del retrato (es un hijo, no
## ocupa sitio en la fila) que se enciende cuando hay turno. Da al activo la
## presencia que antes solo tenia el texto.
func _build_active_frame() -> void:
	if active_portrait == null:
		return
	_active_frame = Panel.new()
	_active_frame.name = "ActiveFrame"
	_active_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_active_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := VisualIdentity.Frame.build({
		"fill_top": Color(GOLD.r, GOLD.g, GOLD.b, 0.10),
		"fill_bottom": Color(GOLD.r, GOLD.g, GOLD.b, 0.04),
		"metal_light": VisualIdentity.METAL_GOLD_LIGHT,
		"metal_dark": VisualIdentity.METAL_GOLD_DARK,
		"edge_width": 4.0, "cut": 12.0, "studs": true,
		"stud_color": VisualIdentity.GOLD_LIGHT,
		"glow": Color(GOLD.r, GOLD.g, GOLD.b, 0.55), "glow_size": 18.0,
		"shadow": 0.0,
		"margin_x": 0.0, "margin_y": 0.0,
	})
	_active_frame.add_theme_stylebox_override("panel", style)
	active_portrait.add_child(_active_frame)
	_active_frame.visible = false


## Barra inferior: quien actua y como esta. Es la lectura principal durante el
## combate, asi que el retrato manda y el texto acompania: marco, indicador de
## turno, nombre, vida y SP. Nada mas.
func _set_active_unit(unit: CombatUnit) -> void:
	if _active_badge != null:
		_active_badge.visible = unit != null
	if _active_frame != null:
		_active_frame.visible = unit != null
	if unit == null:
		active_name.text = "Preparando el combate..."
		active_hp.max_value = 100.0
		active_hp.value = 0.0
		active_sp.text = ""
		active_portrait.setup("", VisualIdentity.INK_DIM, "short", "", "icon")
		active_bar.modulate = Color(1, 1, 1, 0.55)
		return

	active_bar.modulate = Color(1, 1, 1, 1)
	var tint: Color = TypeColors.color_for(unit.type)
	if _active_frame != null:
		# El aro dorado marca el turno; el color del TIPO lo pone el propio
		# retrato (ui/portrait.gd), asi que cambiar de personaje se ve sin leer
		# ningun texto.
		_active_frame.modulate = Color(1, 1, 1, 1)
	# El personaje del turno ocupa el hueco grande de la barra inferior. Si es del
	# jugador se ve de espaldas (es el que ataca al rival que tiene delante) y si
	# es el rival, de frente.
	var art_slot := "back" if unit.is_ally else "front"
	# La forma (SSR/UR/LR) viaja hasta el retrato: un personaje evolucionado
	# ensena el arte de su forma nueva, y si esa forma no tiene PNG se cae al
	# arte base sin romperse.
	var portrait_form := unit.visual_form() if unit.transformed else GameState.form_of(unit.id)
	active_portrait.setup(unit.id, tint, unit.portrait_style, unit.art_for(art_slot), art_slot, portrait_form)
	active_name.text = unit.display_name

	var max_value := maxf(1.0, unit.max_hp())
	if is_equal_approx(active_hp.max_value, max_value):
		active_hp.value = unit.hp
	else:
		active_hp.max_value = max_value
		var tween := create_tween()
		tween.tween_property(active_hp, "value", unit.hp, 0.28).set_trans(Tween.TRANS_CUBIC)

	var sp_text := "SP %d / %d" % [unit.sp, CombatUnit.SP_MAX]
	if unit.statuses.size() > 0:
		sp_text += "    %s" % unit.status_text().to_upper()
	active_sp.text = sp_text


func _sync_active_bar() -> void:
	if current_actor == null:
		return
	active_hp.max_value = maxf(1.0, current_actor.max_hp())
	active_hp.value = current_actor.hp
	active_sp.text = "SP %d / %d" % [current_actor.sp, CombatUnit.SP_MAX]


## El personaje del turno da un golpe de escala y su marco se enciende: es lo que
## deja claro quien esta actuando ahora mismo sin leer ningun texto, y vuelve solo
## a su tamano normal. No mueve el retrato de sitio, asi que no descuadra la fila.
func _pulse_active_portrait() -> void:
	if active_portrait == null:
		return
	active_portrait.pivot_offset = active_portrait.size * 0.5
	var tween := create_tween()
	tween.tween_property(active_portrait, "scale", Vector2(1.06, 1.06), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(active_portrait, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_CUBIC)
	if _active_badge != null:
		_active_badge.pivot_offset = _active_badge.size * 0.5
		_active_badge.scale = Vector2(0.9, 0.9)
		var badge_tween := create_tween()
		badge_tween.tween_property(_active_badge, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _active_frame != null:
		# Latido del aro: entra encendido desde casi transparente. modulate solo
		# puede atenuar, asi que el destello se hace subiendo desde abajo.
		_active_frame.modulate = Color(1, 1, 1, 0.35)
		var frame_tween := create_tween()
		frame_tween.tween_property(_active_frame, "modulate", Color(1, 1, 1, 1), 0.40).set_trans(Tween.TRANS_CUBIC)


## Empujon corto de escala. Se usa en los paneles que aparecen (dialogo de salida)
## para que la aparicion se note sin mover nada de sitio.
func _pulse(node: Control) -> void:
	if node == null:
		return
	node.pivot_offset = node.size * 0.5
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector2(1.03, 1.03), 0.10)
	tween.tween_property(node, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_CUBIC)


## Retroalimentacion visual: aviso de lo que se ha usado, destello en quien
## recibe, destello suave en quien actua, y numeros flotantes con el resultado.
func _play_feedback(payload: Dictionary) -> void:
	var hits: Array = payload.get("hits", [])
	var actor_key := String(payload.get("actor_key", ""))
	var kind := String(payload.get("kind", "basic"))
	var skill_name := String(payload.get("skill_name", ""))
	var actor_unit: CombatUnit = manager.find_unit(actor_key) if manager != null else null
	var actor_type := actor_unit.type if actor_unit != null else ""

	# Que se ha usado, antes que cuanto ha hecho: una Super o una pasiva se
	# anuncian con su nombre.
	if not skill_name.is_empty():
		if kind == "special":
			_spawn_banner(skill_name.to_upper(), GOLD)
		elif kind == "ultimate":
			pass
		elif kind == "passive":
			_spawn_banner("PASIVA  %s" % skill_name, Color(1.0, 0.86, 0.5, 1.0))
		elif kind == "rule" and cards.has(actor_key):
			# Reglas con disparador (al recibir un golpe, al caer un aliado...): aviso
			# pequeno sobre quien las activa, para no tapar el escenario.
			var rule_card: UnitCard = cards[actor_key]
			_spawn_popup(rule_card.global_position + Vector2(rule_card.size.x * 0.5, -10.0), skill_name, Color(1.0, 0.86, 0.5, 1.0), 26)

	if cards.has(actor_key):
		var actor_card: UnitCard = cards[actor_key]
		actor_card.flash(Color(0.7, 0.85, 1.0), 0.5)

	# v22: el golpe se ve cuando la animacion del ataque LLEGA al objetivo (numeros, chispas, temblor).
	var show_hits := func(): _show_hits(hits, kind, actor_type, actor_unit)
	var has_damage := false
	for hit in hits:
		if String(hit.get("kind", "")) == "damage" and cards.has(String(hit.get("target_key", ""))):
			has_damage = true
	if has_damage and (kind == "basic" or kind == "special"):
		_play_action_fx(actor_key, kind, skill_name, hits, show_hits)
	else:
		_play_action_fx(actor_key, kind, skill_name, hits, Callable())
		show_hits.call()


## Numeros, avisos, chispas y reaccion de cada golpe de una accion.
func _show_hits(hits: Array, kind: String, actor_type: String, actor: CombatUnit = null) -> void:
	if not is_inside_tree():
		return
	var stack := 0
	# v23: combo y MVP. Un golpe aliado que hiere a un rival suma combo (una vez por accion);
	# cualquier dano a un aliado lo corta. El dano de cada aliado se suma para el MVP.
	var enemy_hurt := false
	for hit in hits:
		if String(hit.get("kind", "")) != "damage" or bool(hit.get("dodged", false)):
			continue
		var tk := String(hit.get("target_key", ""))
		if not cards.has(tk):
			continue
		var target_unit: CombatUnit = (cards[tk] as UnitCard).unit
		if target_unit == null:
			continue
		if target_unit.is_ally:
			_combo = 0
		elif actor != null and actor.is_ally:
			enemy_hurt = true
			_damage_by_ally[actor.display_name] = float(_damage_by_ally.get(actor.display_name, 0.0)) + float(hit.get("value", 0.0))
	if enemy_hurt:
		_combo += 1
		_combo_best = maxi(_combo_best, _combo)
		if _combo >= 3:
			_spawn_banner("COMBO  x%d" % _combo, Color(1.0, 0.62, 0.2, 1.0))
	for hit in hits:
		var key := String(hit.get("target_key", ""))
		if not cards.has(key):
			continue
		var card: UnitCard = cards[key]
		var middle := card.global_position + card.size * 0.5 + Vector2(0, -34.0 * float(stack))
		match String(hit.get("kind", "")):
			"damage":
				if bool(hit.get("dodged", false)):
					GameAudio.play("dodge")
					_spawn_popup(middle, "ESQUIVA", EFFECT_COLOR)
					card.flash(EFFECT_COLOR, 0.6)
				else:
					var amount := int(round(float(hit.get("value", 0.0))))
					if bool(hit.get("crit", false)):
						# Un critico se anuncia: numero grande y etiqueta.
						_spawn_popup(middle, str(amount), CRIT_COLOR, 58)
						stack += 1
						_spawn_popup(
							card.global_position + card.size * 0.5 + Vector2(0, -34.0 * float(stack)),
							"CRITICO!",
							CRIT_COLOR,
							40
						)
					else:
						_spawn_popup(middle, str(amount), DAMAGE_COLOR)
					# Ventaja o desventaja de tipo: el multiplicador sale del
					# motor de dano (hit.type_mult) y aqui solo se avisa. El
					# jugador nunca ve el numero, solo el aviso.
					var type_mult := float(hit.get("type_mult", 1.0))
					if not is_equal_approx(type_mult, 1.0):
						stack += 1
						var advantage := type_mult > 1.0
						_spawn_popup(
							card.global_position + card.size * 0.5 + Vector2(0, -34.0 * float(stack)),
							"VENTAJA DE TIPO!" if advantage else "DESVENTAJA DE TIPO",
							ADVANTAGE_COLOR if advantage else DISADVANTAGE_COLOR,
							34
						)
					card.flash(Color(1.0, 0.35, 0.35), 0.9)
					# v14: chispas en el punto de impacto; el enemigo reacciona con
					# un golpe (hit_shake). Critico y especial pegan mas fuerte.
					var strong := bool(hit.get("crit", false)) or kind in ["special", "ultimate"]
					GameAudio.play("hit_heavy" if strong else "hit")
					BossFx.impact(self, card.global_position + card.size * 0.5, TypeColors.color_for(actor_type) if actor_type != "" else DAMAGE_COLOR, strong)
					if not card.unit.is_ally:
						CombatFx.hit_shake(card, 22.0 if strong else 12.0)
					# v15: un critico sobre un rival sacude tambien la escena entera, suave
					# (se desactiva con animaciones reducidas dentro de CombatFx).
					if bool(hit.get("crit", false)) and not card.unit.is_ally:
						CombatFx.screen_shake(self, 8.0)
			"heal":
				var healed := int(round(float(hit.get("value", 0.0))))
				if healed > 0:
					_spawn_popup(middle, "+%d HP" % healed, HEAL_COLOR)
					card.flash(HEAL_COLOR, 0.7)
			"stat_mod":
				var stat_name := String(hit.get("stat", ""))
				# Mismo formateo que el panel y el registro: lo decide StatBlock.
				_spawn_popup(
					middle,
					"%s %s" % [
						StatBlock.label(stat_name),
						StatBlock.mod_value_text(
							stat_name,
							String(hit.get("mod_kind", "mult")),
							float(hit.get("value", 0.0))
						),
					],
					EFFECT_COLOR
				)
			"status":
				_spawn_popup(middle, String(hit.get("value", "")).to_upper(), Color(0.95, 0.6, 0.95, 1.0))
			"sp_gain":
				pass
			"shield":
				_spawn_popup(middle, "ESCUDO %d" % int(round(float(hit.get("value", 0.0)))), Color(0.55, 0.85, 1.0, 1.0))
			"periodic":
				var periodic_names := { "bleed": "SANGRADO", "burn": "QUEMADURA", "poison": "VENENO", "regen": "REGENERACION" }
				_spawn_popup(middle, String(periodic_names.get(String(hit.get("status", "")), "EFECTO")), Color(0.95, 0.6, 0.95, 1.0) if String(hit.get("status", "")) != "regen" else HEAL_COLOR)
			"dot":
				_spawn_popup(middle, "-%d" % int(round(float(hit.get("value", 0.0)))), Color(0.95, 0.55, 0.35, 1.0))
			"cleanse":
				_spawn_popup(middle, "PURIFICADO", HEAL_COLOR)
			"dispel":
				_spawn_popup(middle, "DISIPADO", EFFECT_COLOR)
			"sp_drain":
				_spawn_popup(middle, "-%d SP" % int(hit.get("value", 0)), Color(0.95, 0.6, 0.95, 1.0))
			"undying":
				_spawn_popup(middle, "ULTIMO ALIENTO", GOLD)
			"recoil":
				_spawn_popup(middle, "RETROCESO -%d" % int(round(float(hit.get("value", 0.0)))), DAMAGE_COLOR)
		stack += 1


## Efectos y sonido de la accion. Ataque normal = paso adelante + golpe en los
## objetivos; ESPECIAL = secuencia de ulti (oscurecer, lineas, zoom, flash, temblor).
## Los sonidos salen del catalogo de audio (sin archivo = silencio, sin error).
func _play_action_fx(actor_key: String, kind: String, skill_name: String, hits: Array, on_impact: Callable = Callable()) -> void:
	var target_cards: Array = []
	var any_crit := false
	var any_heal := false
	for hit in hits:
		var key := String(hit.get("target_key", ""))
		if cards.has(key) and not target_cards.has(cards[key]):
			var is_damage := String(hit.get("kind", "")) == "damage"
			if is_damage:
				target_cards.append(cards[key])
		if bool(hit.get("crit", false)):
			any_crit = true
		if String(hit.get("kind", "")) == "heal":
			any_heal = true
	var actor: CombatUnit = manager.find_unit(actor_key) if manager != null else null
	var tint: Color = TypeColors.color_for(actor.type) if actor != null else GOLD
	var actor_node: Control = active_portrait if actor != null and current_actor != null and current_actor.source_key == actor_key else null
	if kind == "ultimate":
		_play_form_ultimate(actor, skill_name, target_cards, hits)
	elif kind == "special":
		GameAudio.play("special")
		_vibrate(40)
		CombatFx.ultimate(self, actor_node, skill_name, tint, target_cards)
		if on_impact.is_valid():
			# La animacion propia del ataque entra cuando la secuencia ya ha oscurecido la escena.
			var skill := _skill_for(actor, kind, skill_name)
			var spec := AttackFx.resolve(actor, skill, kind, target_cards.size())
			var actor_card = cards.get(actor_key, null)
			var wait := 0.34 / maxf(0.1, GameSettings.anim_speed_scale())
			get_tree().create_timer(wait).timeout.connect(func():
				if is_inside_tree():
					AttackFx.play(self, actor_card, target_cards, spec, true, on_impact))
	elif kind == "basic":
		GameAudio.play("critical" if any_crit else "attack")
		if any_crit:
			_vibrate(25)
		if on_impact.is_valid():
			var skill_b := _skill_for(actor, kind, skill_name)
			var spec_b := AttackFx.resolve(actor, skill_b, kind, target_cards.size())
			CombatFx.attack(actor_node, [], any_crit)
			AttackFx.play(self, cards.get(actor_key, null), target_cards, spec_b, any_crit, on_impact)
		else:
			CombatFx.attack(actor_node, target_cards, any_crit)
	if any_heal:
		GameAudio.play("heal")
	fx_played += 1


## Presentacion cinematografica de la ultimate de forma: colores, protagonistas y
## avisos salen de los DATOS del personaje (summon_cinematic / art_fallback_ids y los
## efectos de la ultimate), no de este script.
func _play_form_ultimate(actor: CombatUnit, skill_name: String, target_cards: Array, hits: Array) -> void:
	GameAudio.play("special")
	GameAudio.play("evolution")
	var cfg = DB.get_character(actor.id).get("summon_cinematic", {}) if actor != null else {}
	var accent := Color.html(String((cfg as Dictionary).get("accent", "#f5e642"))) if cfg is Dictionary and not (cfg as Dictionary).is_empty() else GOLD
	var accent2 := Color.html(String((cfg as Dictionary).get("accent2", "#27e6d6"))) if cfg is Dictionary and not (cfg as Dictionary).is_empty() else Color(0.4, 0.9, 1.0)
	var heroes: Array = DB.get_character(actor.id).get("art_fallback_ids", []) if actor != null else []
	if heroes.size() < 2 and actor != null:
		heroes = [actor.id, actor.id]
	var notes: Array = []
	if actor != null:
		for effect in actor.ultimate.get("effects", []):
			if not (effect is Dictionary) or String(effect.get("type", "")) != "stat_mod":
				continue
			var value := float(effect.get("value", 0.0))
			var who := "EQUIPO" if String(effect.get("target", "")).begins_with("ally") else "RIVALES"
			notes.append({
				"text": "%s  %s %s  (%d turnos)" % [who, StatBlock.label(String(effect.get("stat", ""))), StatBlock.mod_value_text(String(effect.get("stat", "")), String(effect.get("kind", "mult")), value), int(effect.get("turns", 0))],
				"color": HEAL_COLOR if value >= 0.0 else Color(1.0, 0.45, 0.5),
			})
	_ult_fx_active = true
	ultimate_fx_count += 1
	CombatFx.edgerunners(self, skill_name, accent, accent2, heroes, target_cards, notes, func(): _ult_fx_active = false)


## La habilidad que se ha usado, por su tipo y nombre (basica, especial, ataque de transformacion o de dominio).
func _skill_for(unit, kind: String, skill_name: String) -> Dictionary:
	if unit == null:
		return {}
	for skill in unit.skills:
		if skill is Dictionary and String((skill as Dictionary).get("name", "")) == skill_name:
			return skill
	var by_kind: Dictionary = unit.skill_by_kind(kind)
	if not by_kind.is_empty():
		return by_kind
	return {}


## Vibracion corta en movil (ajuste VIBRACION). En escritorio no hace nada.
func _vibrate(milliseconds: int) -> void:
	if GameSettings != null and GameSettings.flag("vibration") and OS.has_feature("mobile"):
		Input.vibrate_handheld(milliseconds)


## Cuantos efectos de accion se han lanzado (lo usan las pruebas).
var fx_played := 0


func _spawn_popup(origin: Vector2, text: String, color: Color, font_size: int = 44) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 7)
	label.horizontal_alignment = 1
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 20
	label.position = origin - Vector2(90, 34)
	label.custom_minimum_size = Vector2(180, 0)
	add_child(label)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 120.0, 0.85)
	tween.tween_property(label, "modulate:a", 0.0, 0.85).set_delay(0.15)
	tween.finished.connect(label.queue_free)


## Aviso grande y breve con el nombre de la habilidad o de la pasiva. No bloquea
## el toque (la interfaz sigue siendo jugable mientras se desvanece).
func _spawn_banner(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 52)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	label.add_theme_constant_override("outline_size", 9)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 18
	label.size = Vector2(size.x, 80)
	label.position = Vector2(0, size.y * 0.30)
	label.pivot_offset = Vector2(size.x * 0.5, 40)
	add_child(label)
	label.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.45).set_delay(0.75)
	tween.finished.connect(label.queue_free)
