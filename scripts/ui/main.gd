extends Control

# Interface simples construída por código: status, escavação, zonas, drones e atributos.

var _status: Label
var _log: Label
var _zone_buttons: Array[Button] = []
var _drone_button: Button
var _attr_buttons := {}
var _messages: Array[String] = []


func _ready() -> void:
	_build_ui()
	GameState.changed.connect(_refresh)
	GameState.message.connect(_on_message)
	_refresh()


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	_status = Label.new()
	root.add_child(_status)

	var mine_btn := Button.new()
	mine_btn.text = "Escavar"
	mine_btn.custom_minimum_size = Vector2(0, 120)
	mine_btn.pressed.connect(GameState.mine)
	root.add_child(mine_btn)

	root.add_child(_section("Zonas"))
	for i in Catalog.ZONES.size():
		var btn := Button.new()
		btn.pressed.connect(GameState.enter_zone.bind(i))
		root.add_child(btn)
		_zone_buttons.append(btn)

	root.add_child(_section("Drones"))
	_drone_button = Button.new()
	_drone_button.pressed.connect(GameState.buy_drone)
	root.add_child(_drone_button)

	root.add_child(_section("Evolução"))
	for attr in ["force", "vitality", "agility"]:
		var btn := Button.new()
		btn.pressed.connect(GameState.upgrade_attribute.bind(attr))
		root.add_child(btn)
		_attr_buttons[attr] = btn

	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_log)


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 28)
	return label


func _refresh() -> void:
	var z: Dictionary = GameState.zone()
	var lines: Array[String] = []
	lines.append("Zona: %s" % z["name"])
	lines.append("Poder de combate: %d" % GameState.combat_power())
	lines.append("Drones: %d" % GameState.drones)
	for zone_data in Catalog.ZONES:
		var key: String = zone_data["resource"]
		lines.append("%s: %d" % [zone_data["label"], int(GameState.resources.get(key, 0.0))])
	_status.text = "\n".join(lines)

	for i in Catalog.ZONES.size():
		var zd: Dictionary = Catalog.ZONES[i]
		var btn := _zone_buttons[i]
		var marker := " (atual)" if i == GameState.current_zone else ""
		btn.text = "%s  [CP %d]%s" % [zd["name"], int(zd["required_cp"]), marker]
		btn.disabled = i == GameState.current_zone or not GameState.can_enter(i)

	_drone_button.text = "Construir drone (%d sucata)" % GameState.drone_cost()

	for attr in _attr_buttons:
		var btn: Button = _attr_buttons[attr]
		btn.text = "%s nível %d (%d sucata)" % [attr.capitalize(), GameState.attributes[attr], GameState.attribute_cost(attr)]


func _on_message(text: String) -> void:
	_messages.append(text)
	if _messages.size() > 3:
		_messages.pop_front()
	_log.text = "\n".join(_messages)
