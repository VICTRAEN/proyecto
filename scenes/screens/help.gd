extends "res://scenes/screens/mode_base.gd"

## AYUDA / COMO SE JUEGA (v22). El texto vive en data/help/topics.json: para anadir o cambiar un
## tema no hace falta tocar codigo. Nodos estables: List, BackButton, Card_Help_<id>.

const TOPICS_PATH := "res://data/help/topics.json"
const COLORS := { "red": VI.RED, "gold": VI.GOLD, "blue": VI.BLUE, "violet": VI.VIOLET, "green": VI.GREEN, "cyan": VI.CYAN }


func _screen_title() -> String:
	return "COMO SE JUEGA"


## Los temas del archivo de datos. Un archivo roto o ausente da una lista vacia (nunca un error).
static func load_topics() -> Array:
	if not FileAccess.file_exists(TOPICS_PATH):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(TOPICS_PATH))
	var out: Array = []
	if parsed is Array:
		for entry in parsed:
			if entry is Dictionary and not String((entry as Dictionary).get("id", "")).is_empty():
				out.append(entry)
	return out


func refresh() -> void:
	if list == null:
		return
	clear_list()
	var topics := load_topics()
	if topics.is_empty():
		list.add_child(make_label("No hay temas de ayuda disponibles.", VI.FONT_SMALL, VI.INK_SOFT))
		return
	for topic in topics:
		var accent: Color = COLORS.get(String(topic.get("color", "")), VI.VIOLET)
		var card := make_card("Card_Help_%s" % String(topic["id"]), String(topic.get("title", "")), accent)
		for section in (topic.get("sections", []) as Array):
			if section is Dictionary:
				card.add_child(make_label(String((section as Dictionary).get("title", "")).to_upper(), VI.FONT_SMALL, accent))
				var body := make_label(String((section as Dictionary).get("text", "")), VI.FONT_SMALL, VI.INK_SOFT)
				body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				card.add_child(body)
