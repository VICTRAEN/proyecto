extends Control

const NAV := preload("res://scenes/nav.gd")
const VI := preload("res://ui/visual_identity.gd")
const Portrait := preload("res://ui/portrait.gd")
const TypeColors := preload("res://ui/type_colors.gd")
const WalletChip := preload("res://ui/wallet_chip.gd")
const Goals := preload("res://core/goals.gd")

## MENU PRINCIPAL. Es la pantalla de entrada del juego y la mas cinematografica.
##
## Composicion (de arriba abajo):
##   - cartera (monedas y gemas) en dos placas con icono, a los lados
##   - logotipo del juego
##   - ESCAPARATE: el lider del equipo, de cuerpo entero, con su luz de contorno y
##     un resplandor de escenario, sobre la ciudad al atardecer
##   - placa con el nombre del lider
##   - JUGAR, grande y dorado, que late despacio
##   - rejilla de 4 x 3 mosaicos con icono semi-3D para el resto de destinos,
##     agrupados por funcion (contenido / bucle principal / gestion)
##
## INVOCAR y MISIONES llevan a pantallas que existen y se pueden recorrer; lo que
## todavia no hay no se inventa aqui. El estado del jugador (equipo, monedas) sale
## de GameState, no de esta pantalla.

@onready var status_label: Label = $Margin/Main/Status
@onready var footer_label: Label = $Margin/Main/Footer
@onready var main: VBoxContainer = $Margin/Main
@onready var play_button: Button = $Margin/Main/Actions/PlayButton
@onready var team_button: Button = $Margin/Main/Actions/MiddleRow/TeamButton
@onready var collection_button: Button = $Margin/Main/Actions/MiddleRow/CollectionButton
@onready var summon_button: Button = $Margin/Main/Actions/LowerRow/SummonButton
@onready var missions_button: Button = $Margin/Main/Actions/LowerRow/MissionsButton
@onready var history_button: Button = $Margin/Main/Actions/HistoryRow/HistoryButton
@onready var events_button: Button = $Margin/Main/Actions/EventsRow/EventsButton
@onready var evolution_button: Button = $Margin/Main/Actions/ProgressRow/EvolutionButton
@onready var inventory_button: Button = $Margin/Main/Actions/ProgressRow/InventoryButton
@onready var shop_button: Button = $Margin/Main/Actions/ExtraRow/ShopButton
@onready var mutations_button: Button = $Margin/Main/Actions/ExtraRow/MutationsButton
@onready var settings_button: Button = $Margin/Main/Actions/ExtraRow/SettingsButton

var _entrance: Tween = null
var _hero: Control = null
var _hero_portrait: Portrait = null
var _hero_name: Label = null
var _hero_tag: Label = null
var _coins_chip: Control = null
var _gems_chip: Control = null
var tower_button: Button = null
## v15: acceso al PERFIL (nivel de cuenta) y fondo/ilustracion equipados.
var profile_button: Button = null
var equipment_button: Button = null
var modes_button: Button = null
var help_button: Button = null
var daily_tile: Button = null
var expeditions_tile: Button = null
var pacts_tile: Button = null
## v28: categorias del menu (id -> {button, sheet}).
var categories: Dictionary = {}


func _ready() -> void:
	play_button.pressed.connect(_play)
	team_button.pressed.connect(_goto.bind("team"))
	collection_button.pressed.connect(_goto.bind("collection"))
	summon_button.pressed.connect(_goto.bind("summon"))
	missions_button.pressed.connect(_goto.bind("missions"))
	history_button.pressed.connect(_goto.bind("history"))
	events_button.pressed.connect(_goto.bind("events"))
	# TORRE es contenido de desafio: nace en codigo y entra en la rejilla.
	tower_button = Button.new()
	tower_button.name = "TowerButton"
	tower_button.text = "TORRE"
	tower_button.pressed.connect(_goto.bind("tower"))
	evolution_button.pressed.connect(_goto.bind("evolution"))
	inventory_button.pressed.connect(_goto.bind("inventory"))
	shop_button.pressed.connect(_goto.bind("shop"))
	mutations_button.pressed.connect(_goto.bind("mutations"))
	settings_button.pressed.connect(_goto.bind("settings"))

	_rebuild_layout()
	_pulse_play()
	_entrance_animation()


## Mosaicos de la rejilla: [boton, icono, acento]. El ORDEN es el de lectura:
## primera fila = contenido, segunda = bucle principal, tercera = gestion.
func _tiles() -> Array:
	return [
		[history_button, "history", VI.VIOLET],
		[events_button, "events", VI.RED],
		[tower_button, "tower", VI.CYAN],
		[missions_button, "missions", VI.BLUE],
		[team_button, "team", VI.BLUE],
		[collection_button, "collection", VI.VIOLET],
		[summon_button, "summon", VI.MAGENTA],
		[shop_button, "shop", VI.GOLD],
		[evolution_button, "evolution", VI.GREEN],
		[mutations_button, "mutations", Color(0.25, 0.85, 0.70)],
		[inventory_button, "inventory", VI.INK_SOFT],
		[settings_button, "settings", VI.INK_SOFT],
	]


## Recompone el menu: la escena trae filas de botones pensadas para una pila
## vertical; aqui se sacan los botones de sus filas y se colocan en la rejilla, y
## el resto (cabecera, escaparate...) se construye con los componentes del estilo.
func _rebuild_layout() -> void:
	var margin: MarginContainer = $Margin
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 26)
	main.add_theme_constant_override("separation", 8)

	var subtitle: Label = main.get_node("Header/Subtitle")
	var title: Label = main.get_node("Header/Title")
	var spacer: Control = main.get_node("Spacer")
	var actions: Control = main.get_node("Actions")
	var buttons: Array = [play_button]
	for tile in _tiles():
		buttons.append(tile[0])
	for b in buttons:
		if b.get_parent() != null:
			b.get_parent().remove_child(b)
	status_label.get_parent().remove_child(status_label)
	footer_label.get_parent().remove_child(footer_label)
	subtitle.get_parent().remove_child(subtitle)
	title.get_parent().remove_child(title)
	for child in main.get_children():
		main.remove_child(child)
		child.queue_free()

	# --- Cartera: dos placas con icono, una a cada lado ---
	var wallet := HBoxContainer.new()
	wallet.name = "Wallet"
	wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coins_chip = WalletChip.make("coin", GameState.coins, VI.GOLD)
	_gems_chip = WalletChip.make("gem", GameState.gems, VI.CYAN)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet.add_child(_coins_chip)
	wallet.add_child(gap)
	wallet.add_child(_gems_chip)
	main.add_child(wallet)

	# --- Logotipo (si falta el PNG, el titulo de texto de siempre) ---
	var logo_tex := load("res://art/ui/logo.png") if ResourceLoader.exists("res://art/ui/logo.png") else null
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "Logo"
		logo.texture = logo_tex
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(0, 150)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		main.add_child(logo)
	else:
		VI.style_title(title, 72)
		main.add_child(title)
	VI.style_subtitle(subtitle)
	subtitle.add_theme_color_override("font_color", VI.GOLD_LIGHT)
	subtitle.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	main.add_child(subtitle)
	VI.style_note(status_label)
	status_label.add_theme_color_override("font_color", VI.INK_SOFT)
	status_label.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	main.add_child(status_label)
	profile_button = Button.new()
	profile_button.name = "ProfileButton"
	profile_button.custom_minimum_size = Vector2(0, 72)
	profile_button.add_theme_font_size_override("font_size", VI.FONT_BODY)
	VI.tint_button(profile_button, VI.GOLD)
	profile_button.pressed.connect(_goto.bind("profile"))
	main.add_child(profile_button)
	goal_button = Button.new()
	goal_button.name = "GoalButton"
	goal_button.custom_minimum_size = Vector2(0, 60)
	goal_button.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	VI.tint_button(goal_button, VI.GREEN)
	goal_button.pressed.connect(_on_goal_pressed)
	main.add_child(goal_button)
	equipment_button = Button.new()
	equipment_button.name = "EquipmentButton"
	equipment_button.text = "OBJETOS EQUIPABLES"
	equipment_button.custom_minimum_size = Vector2(0, 72)
	equipment_button.add_theme_font_size_override("font_size", VI.FONT_BODY)
	VI.tint_button(equipment_button, VI.VIOLET)
	equipment_button.pressed.connect(_goto.bind("equipment"))

	modes_button = Button.new()
	modes_button.name = "ModesButton"
	modes_button.text = "MODOS DE JUEGO"
	modes_button.custom_minimum_size = Vector2(0, 72)
	modes_button.add_theme_font_size_override("font_size", VI.FONT_BODY)
	VI.tint_button(modes_button, VI.RED)
	modes_button.pressed.connect(_goto.bind("modes"))

	help_button = Button.new()
	help_button.name = "HelpButton"
	help_button.text = "COMO SE JUEGA"
	help_button.custom_minimum_size = Vector2(0, 56)
	help_button.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	VI.tint_button(help_button, VI.CYAN)
	help_button.pressed.connect(_goto.bind("help"))

	# --- Escaparate del lider ---
	_hero = Control.new()
	_hero.name = "Hero"
	_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_child(_hero)
	_hero_portrait = Portrait.new()
	_hero_portrait.aura = 1.0
	_hero_portrait.rim_screen_px = 4.0
	_hero_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_portrait.transparent_frame = true
	_hero.add_child(_hero_portrait)
	_hero_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var plate := PanelContainer.new()
	plate.name = "LeaderPlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", VI.chip(VI.GOLD, 0.92))
	_hero.add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var plate_row := HBoxContainer.new()
	plate_row.add_theme_constant_override("separation", 14)
	plate_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(plate_row)
	_hero_tag = Label.new()
	_hero_tag.text = "LIDER"
	_hero_tag.add_theme_font_size_override("font_size", VI.FONT_TINY)
	_hero_tag.add_theme_color_override("font_color", VI.GOLD)
	plate_row.add_child(_hero_tag)
	_hero_name = Label.new()
	_hero_name.add_theme_font_size_override("font_size", VI.FONT_SECTION)
	_hero_name.add_theme_color_override("font_outline_color", Color(0.04, 0, 0.1, 0.9))
	_hero_name.add_theme_constant_override("outline_size", 6)
	var bold := VI.font("bold")
	if bold != null:
		_hero_name.add_theme_font_override("font", bold)
	plate_row.add_child(_hero_name)

	# --- JUGAR ---
	VI.tint_button(play_button, VI.GOLD)
	play_button.custom_minimum_size = Vector2(0, 142)
	play_button.add_theme_font_size_override("font_size", 56)
	var play_icon := VI.icon("play")
	if play_icon != null:
		play_button.icon = play_icon
		play_button.expand_icon = true
		play_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		play_button.add_theme_constant_override("icon_max_width", 96)
		play_button.add_theme_constant_override("h_separation", 22)
	main.add_child(play_button)

	# --- v28: categorias (los destinos viven en submenus) ---
	_build_categories()
	VI.style_note(footer_label)
	footer_label.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	main.add_child(footer_label)


## --- v28: MENU POR CATEGORIAS -------------------------------------------------------
## Cuatro categorias con sus destinos dentro de un submenu emergente (hoja). Los botones de
## destino son los de siempre (mismos nombres), solo cambian de sitio.

func _category_defs() -> Array:
	return [
		{ "id": "adventure", "text": "AVENTURA", "icon": "history", "color": VI.VIOLET,
			"tiles": [[history_button, "history", VI.VIOLET, "HISTORIA"], [events_button, "events", VI.RED, "EVENTOS"],
				[tower_button, "tower", VI.CYAN, "TORRE"], [modes_button, "tower", VI.RED, "MODOS DE JUEGO"],
				[expeditions_tile, "expeditions", VI.CYAN, "EXPEDICIONES"], [pacts_tile, "pacts", VI.MAGENTA, "PACTOS"]] },
		{ "id": "heroes", "text": "PERSONAJES", "icon": "team", "color": VI.BLUE,
			"tiles": [[team_button, "team", VI.BLUE, "EQUIPO"], [collection_button, "collection", VI.VIOLET, "COLECCION"],
				[equipment_button, "inventory", VI.VIOLET, "OBJETOS EQUIPABLES"], [evolution_button, "evolution", VI.GREEN, "EVOLUCION"],
				[mutations_button, "mutations", Color(0.25, 0.85, 0.70), "MUTACIONES"], [inventory_button, "inventory", VI.INK_SOFT, "INVENTARIO"]] },
		{ "id": "summon", "text": "INVOCAR", "icon": "summon", "color": VI.MAGENTA,
			"tiles": [[summon_button, "summon", VI.MAGENTA, "INVOCAR"], [shop_button, "shop", VI.GOLD, "TIENDA"]] },
		{ "id": "account", "text": "CUENTA", "icon": "missions", "color": VI.GOLD,
			"tiles": [[missions_button, "missions", VI.BLUE, "MISIONES"], [daily_tile, "shop", VI.GOLD, "RECOMPENSA DIARIA"],
				[settings_button, "settings", VI.INK_SOFT, "AJUSTES"], [help_button, "collection", VI.CYAN, "COMO SE JUEGA"]] },
	]


func _build_categories() -> void:
	expeditions_tile = Button.new()
	expeditions_tile.name = "ExpeditionsTile"
	expeditions_tile.text = "EXPEDICIONES"
	expeditions_tile.pressed.connect(_goto.bind("expeditions"))
	pacts_tile = Button.new()
	pacts_tile.name = "PactsTile"
	pacts_tile.text = "PACTOS"
	pacts_tile.pressed.connect(_goto.bind("pacts"))
	daily_tile = Button.new()
	daily_tile.name = "DailyTile"
	daily_tile.text = "RECOMPENSA DIARIA"
	daily_tile.pressed.connect(show_daily_popup)
	var row := HBoxContainer.new()
	row.name = "Categories"
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_child(row)
	categories = {}
	for def in _category_defs():
		var cat_id := String(def["id"])
		var button := Button.new()
		button.name = "Cat_%s" % cat_id
		button.text = String(def["text"])
		button.custom_minimum_size = Vector2(0, 150)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 22)
		VI.icon_button(button, String(def["icon"]), def["color"], 80)
		button.pressed.connect(open_category.bind(cat_id))
		row.add_child(button)
		var sheet := _build_sheet(def)
		categories[cat_id] = { "button": button, "sheet": sheet }


func _build_sheet(def: Dictionary) -> Control:
	var overlay := ColorRect.new()
	overlay.name = "Sheet_%s" % String(def["id"])
	overlay.color = Color(0, 0, 0, 0.74)
	overlay.visible = false
	overlay.z_index = 40
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VI.chip(def["color"], 0.97))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(880, 0)
	panel.add_child(box)
	var title := Label.new()
	title.text = String(def["text"])
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", VI.FONT_SECTION)
	title.add_theme_color_override("font_color", def["color"])
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	for tile in def["tiles"]:
		var button: Button = tile[0]
		if button.get_parent() != null:
			button.get_parent().remove_child(button)
		button.text = String(tile[3])
		button.custom_minimum_size = Vector2(0, 150)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 25)
		VI.icon_button(button, String(tile[1]), tile[2], 84)
		grid.add_child(button)
		# tocar un destino cierra la hoja (al volver, el menu esta limpio)
		button.pressed.connect(close_categories)
	var close := Button.new()
	close.name = "Close_%s" % String(def["id"])
	close.text = "CERRAR"
	close.custom_minimum_size = Vector2(0, 64)
	close.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	VI.tint_button(close, VI.INK_DIM)
	close.pressed.connect(close_categories)
	box.add_child(close)
	return overlay


func open_category(cat_id: String) -> void:
	close_categories()
	if categories.has(cat_id):
		(categories[cat_id]["sheet"] as Control).visible = true
		_refresh_badges()


func close_categories() -> void:
	for cat_id in categories:
		(categories[cat_id]["sheet"] as Control).visible = false


func open_category_id() -> String:
	for cat_id in categories:
		if (categories[cat_id]["sheet"] as Control).visible:
			return String(cat_id)
	return ""


## Consejo del dia, de data/guide/tips.json (cambia cada dia y cada vez que se abre el menu).
func _tip_text() -> String:
	var path := "res://data/guide/tips.json"
	if not FileAccess.file_exists(path):
		return ""
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and (parsed as Dictionary).get("tips", null) is Array and not ((parsed as Dictionary)["tips"] as Array).is_empty():
		var tips: Array = (parsed as Dictionary)["tips"]
		return "CONSEJO: " + String(tips[randi() % tips.size()])
	return ""


## Entrada suave: el menu aparece en vez de dar un salto seco al abrir el juego.
func _entrance_animation() -> void:
	# Solo opacidad: mover la posicion de un hijo de contenedor le quitaria el sitio
	# que el contenedor le reparte (el menu quedaria pegado al borde).
	main.modulate = Color(1, 1, 1, 0)
	if _entrance != null and _entrance.is_valid():
		_entrance.kill()
	_entrance = create_tween()
	_entrance.tween_property(main, "modulate:a", 1.0, 0.40)


## Latido lento y continuo del boton principal.
func _pulse_play() -> void:
	# El pivote se recalcula cuando el contenedor ya ha repartido el tamano: si no,
	# el latido se escala desde la esquina en lugar del centro.
	play_button.resized.connect(_update_play_pivot)
	_update_play_pivot()
	var tween := create_tween().set_loops()
	tween.tween_property(play_button, "scale", Vector2(1.015, 1.015), 1.1).set_trans(Tween.TRANS_SINE)
	tween.tween_property(play_button, "scale", Vector2.ONE, 1.1).set_trans(Tween.TRANS_SINE)


func _update_play_pivot() -> void:
	play_button.pivot_offset = play_button.size * 0.5


## ESCAPARATE: el lider del equipo (posicion 1) ocupa el hueco central del menu, de
## cuerpo entero. Cambia solo con el equipo. Sin lider, el primero del roster. Sin
## arte, la silueta del tipo.
func _refresh_hero() -> void:
	if _hero_portrait == null:
		return
	var id := GameState.party_leader_id()
	var is_leader := not id.is_empty()
	# v15: una ILUSTRACION de perfil equipada sustituye al lider en el escaparate.
	var showcase := String(GameState.account.illustration_character())
	if not showcase.is_empty() and DB.characters.has(showcase):
		id = showcase
		is_leader = false
	if id.is_empty() and not GameState.roster.is_empty():
		id = String(GameState.roster[0])
	var data := GameState.character_data(id)
	if data.is_empty():
		_hero_name.text = ""
		return
	var tint: Color = TypeColors.color_for(String(data.get("type", "STR")))
	_hero_portrait.setup(id, tint, String(data.get("portrait_style", "short")), Portrait.art_path_from(data, "front"), "front", "")
	_hero_name.text = String(data.get("name", id)).to_upper()
	_hero_name.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.55))
	_hero_tag.text = "LIDER" if is_leader else "DESTACADO"


func refresh() -> void:
	_refresh_hero()
	# v15: fondo del menu elegido en el perfil (el de siempre si no hay ninguno).
	var bg := get_node_or_null("Background")
	if bg != null and bg.has_method("show_slot"):
		bg.call("show_slot", GameState.account.menu_background_slot())
		# v16: decoracion y tema de color elegidos en PERSONALIZAR MENU.
		var deco: Dictionary = GameState.profile.equipped_data("decoration")
		if bg.has_method("set_ambient_override"):
			bg.call("set_ambient_override", [] if deco.is_empty() else [String(deco.get("mode", "motes")), int(deco.get("count", 24)), Color(String(deco.get("color", "#ffffff"))), Color(String(deco.get("color2", "#ffffff")))])
		var tint := get_node_or_null("ThemeTint") as ColorRect
		if tint == null:
			tint = ColorRect.new()
			tint.name = "ThemeTint"
			tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(tint)
			move_child(tint, bg.get_index() + 1)
			tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var theme_data: Dictionary = GameState.profile.equipped_data("theme")
		tint.visible = not theme_data.is_empty()
		if not theme_data.is_empty():
			var c := Color(String(theme_data.get("tint", "#7a3dff")))
			tint.color = Color(c.r, c.g, c.b, 0.22)
	if profile_button != null:
		var pr: Dictionary = GameState.account.progress()
		var pending: int = GameState.account.pending_levels().size() + GameState.collections.unclaimed_count()
		profile_button.text = "PERFIL  -  NIVEL %d%s" % [int(pr["level"]), ("   (%d para reclamar)" % pending) if pending > 0 else ""]
	if _coins_chip != null:
		_coins_chip.call("set_value", GameState.coins)
		_gems_chip.call("set_value", GameState.gems)
	status_label.text = "Equipo %d / %d      Personajes %d / %d" % [
		GameState.party.size(),
		GameState.PARTY_SIZE,
		GameState.owned_count(),
		GameState.total_count(),
	]
	var done := GameState.completed_stages.size()
	footer_label.text = "Batallas superadas: %d de %d   |   Estrellas: %d   |   v%s\n%s" % [done, DB.all_stages().size(), GameState.total_stars(), str(ProjectSettings.get_setting("application/config/version", "1")), _tip_text()]
	_refresh_badges()
	_maybe_show_daily()


## --- v23: insignias "!" y recompensa diaria -------------------------------------------

var _daily_shown := false


## Punto rojo con el numero de cosas listas para cobrar, en la esquina del boton.
func set_badge(button: Control, count: int) -> void:
	if button == null:
		return
	var badge := button.get_node_or_null("Badge") as Label
	if count <= 0:
		if badge != null:
			badge.visible = false
		return
	if badge == null:
		badge = Label.new()
		badge.name = "Badge"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_font_size_override("font_size", 22)
		badge.add_theme_color_override("font_color", Color.WHITE)
		badge.add_theme_color_override("font_outline_color", Color(0.3, 0, 0, 1))
		badge.add_theme_constant_override("outline_size", 4)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.9, 0.15, 0.2, 1.0)
		style.set_corner_radius_all(20)
		style.content_margin_left = 9
		style.content_margin_right = 9
		badge.add_theme_stylebox_override("normal", style)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		button.add_child(badge)
	badge.text = str(mini(count, 99))
	badge.visible = true


var goal_button: Button = null
var _goal_screen := "missions"


func _on_goal_pressed() -> void:
	if _goal_screen == "main_menu":
		show_daily_popup()
		return
	_goto(_goal_screen)


func _refresh_goal() -> void:
	if goal_button == null:
		return
	var goal: Dictionary = Goals.next_goal(GameState)
	var pr: Array = Goals.progress(GameState)
	if goal.is_empty():
		goal_button.visible = false
		return
	goal_button.visible = true
	_goal_screen = String(goal.get("screen", "missions"))
	goal_button.text = "OBJETIVO (%d/%d):  %s" % [int(pr[0]) + 1, int(pr[1]), String(goal.get("text", ""))]


func _refresh_badges() -> void:
	_refresh_goal()
	var ready := GameState.missions_ready_count() + (1 if GameState.daily.can_claim() else 0)
	if categories.has("adventure"):
		var pending := 0
		var today: Dictionary = GameState.modes.challenge_today()
		if not today.is_empty():
			for t in today["tiers"]:
				if not GameState.modes.challenge_cleared(String(t["id"])):
					pending += 1
		set_badge(categories["adventure"]["button"], (1 if pending > 0 else 0) + GameState.expeditions.ready_count())
	if categories.has("account"):
		set_badge(categories["account"]["button"], ready)
	set_badge(missions_button, GameState.missions_ready_count())
	set_badge(profile_button, GameState.account.pending_levels().size() + GameState.collections.unclaimed_count())


func _maybe_show_daily() -> void:
	if GameState.tutorial_replay:
		GameState.tutorial_replay = false
		_tutorial_is_replay = true
		show_tutorial()
		return
	if not GameState.tutorial_seen:
		_tutorial_is_replay = false
		show_tutorial()
		return
	if _daily_shown or not GameState.daily.can_claim():
		return
	_daily_shown = true
	show_daily_popup()


func _reward_text(reward: Dictionary) -> String:
	var parts: Array = []
	if int(reward.get("coins", 0)) > 0:
		parts.append("%d monedas" % int(reward["coins"]))
	if int(reward.get("gems", 0)) > 0:
		parts.append("%d gemas" % int(reward["gems"]))
	if int(reward.get("materials", 0)) > 0:
		parts.append("%d materiales" % int(reward["materials"]))
	return ", ".join(parts)


## Ventana de RECOMPENSA DIARIA: el ciclo de 7 dias, el de hoy resaltado y RECLAMAR.
func show_daily_popup() -> void:
	var old := get_node_or_null("DailyOverlay")
	if old != null:
		remove_child(old)
		old.queue_free()
	var overlay := ColorRect.new()
	overlay.name = "DailyOverlay"
	overlay.color = Color(0, 0, 0, 0.72)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 60
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VI.chip(VI.GOLD, 0.97))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(900, 0)
	panel.add_child(box)
	var title := Label.new()
	title.text = "RECOMPENSA DIARIA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", VI.FONT_SECTION)
	title.add_theme_color_override("font_color", VI.GOLD_LIGHT)
	box.add_child(title)
	var daily = GameState.daily
	var days: Array = daily.cycle()
	var today_index: int = daily.next_index()
	var streak_label := Label.new()
	streak_label.name = "StreakLabel"
	streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	streak_label.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	streak_label.text = "Racha: %d dia(s) seguidos" % (daily.current_streak() if not daily.can_claim() else daily.streak_if_claimed() - 1)
	box.add_child(streak_label)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for i in days.size():
		var cell := PanelContainer.new()
		cell.name = "Day_%d" % (i + 1)
		var is_today: bool = i == today_index
		var is_past: bool = (daily.can_claim() and i < today_index) or (not daily.can_claim() and i <= (daily.streak - 1) % maxi(1, days.size()))
		cell.add_theme_stylebox_override("panel", VI.chip(VI.GOLD if is_today else (VI.GREEN if is_past else VI.INK_DIM), 0.9))
		cell.custom_minimum_size = Vector2(205, 120)
		var cl := Label.new()
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.add_theme_font_size_override("font_size", VI.FONT_TINY)
		cl.text = "DIA %d%s\n%s" % [i + 1, " (HOY)" if is_today and daily.can_claim() else "", _reward_text((days[i] as Dictionary)["reward"])]
		cell.add_child(cl)
		grid.add_child(cell)
	var claim_button := Button.new()
	claim_button.name = "ClaimDailyButton"
	claim_button.custom_minimum_size = Vector2(0, 80)
	claim_button.add_theme_font_size_override("font_size", VI.FONT_BODY)
	claim_button.text = "RECLAMAR" if daily.can_claim() else "YA RECLAMADO HOY"
	claim_button.disabled = not daily.can_claim()
	VI.tint_button(claim_button, VI.GOLD)
	claim_button.pressed.connect(_on_daily_claim.bind(overlay))
	box.add_child(claim_button)
	var close_button := Button.new()
	close_button.name = "CloseDailyButton"
	close_button.text = "CERRAR"
	close_button.custom_minimum_size = Vector2(0, 60)
	close_button.add_theme_font_size_override("font_size", VI.FONT_SMALL)
	VI.tint_button(close_button, VI.INK_DIM)
	close_button.pressed.connect(overlay.queue_free)
	box.add_child(close_button)


func _on_daily_claim(overlay: Control) -> void:
	var result: Dictionary = GameState.daily.claim()
	if bool(result.get("ok", false)):
		GameAudio.play("victory")
		_coins_chip.call("set_value", GameState.coins)
		_gems_chip.call("set_value", GameState.gems)
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_free()


func _goto(screen: String) -> void:
	var app := NAV.app_of(self)
	if app != null and app.has_method("open_screen"):
		app.call("open_screen", screen)


## JUGAR no salta directo al combate: pasa por la seleccion de batalla, que es
## donde se ve el enemigo, la dificultad, las recompensas y el equipo que llevas.
func _play() -> void:
	_goto("stage_select")


## --- v26: bienvenida para jugadores nuevos --------------------------------------------

var _tutorial_page := 0
var _tutorial_is_replay := false


func tutorial_pages() -> Array:
	if not FileAccess.file_exists("res://data/guide/tutorial.json"):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/guide/tutorial.json"))
	if parsed is Dictionary and (parsed as Dictionary).get("pages", null) is Array:
		return (parsed as Dictionary)["pages"]
	return []


## Ventana paginada (SIGUIENTE / EMPEZAR). Al terminar paga el regalo una sola vez.
func show_tutorial() -> void:
	var pages := tutorial_pages()
	if pages.is_empty():
		GameState.complete_tutorial()
		return
	_tutorial_page = 0
	var old := get_node_or_null("TutorialOverlay")
	if old != null:
		remove_child(old)
		old.queue_free()
	var overlay := ColorRect.new()
	overlay.name = "TutorialOverlay"
	overlay.color = Color(0, 0, 0, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 70
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VI.chip(VI.CYAN, 0.97))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size = Vector2(840, 0)
	panel.add_child(box)
	var title := Label.new()
	title.name = "TutorialTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", VI.FONT_SECTION)
	title.add_theme_color_override("font_color", VI.CYAN)
	box.add_child(title)
	var body := Label.new()
	body.name = "TutorialBody"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(0, 260)
	body.add_theme_font_size_override("font_size", VI.FONT_BODY)
	box.add_child(body)
	var next := Button.new()
	next.name = "TutorialNext"
	next.custom_minimum_size = Vector2(0, 80)
	next.add_theme_font_size_override("font_size", VI.FONT_BODY)
	VI.tint_button(next, VI.CYAN)
	box.add_child(next)
	next.pressed.connect(_on_tutorial_next.bind(overlay, title, body, next))
	_fill_tutorial(title, body, next)


func _fill_tutorial(title: Label, body: Label, next: Button) -> void:
	var pages := tutorial_pages()
	var page: Dictionary = pages[_tutorial_page]
	title.text = "%s  (%d/%d)" % [String(page.get("title", "")), _tutorial_page + 1, pages.size()]
	body.text = String(page.get("text", ""))
	next.text = ("EMPEZAR" if _tutorial_is_replay else "EMPEZAR (+REGALO)") if _tutorial_page >= pages.size() - 1 else "SIGUIENTE"


func _on_tutorial_next(overlay: Control, title: Label, body: Label, next: Button) -> void:
	_tutorial_page += 1
	if _tutorial_page < tutorial_pages().size():
		_fill_tutorial(title, body, next)
		return
	var paid := {} if _tutorial_is_replay else GameState.complete_tutorial()
	if not paid.is_empty():
		GameAudio.play("victory")
	_coins_chip.call("set_value", GameState.coins)
	_gems_chip.call("set_value", GameState.gems)
	if is_instance_valid(overlay):
		overlay.queue_free()
	_maybe_show_daily()
