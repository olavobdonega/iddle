extends Control

# Interface do protótipo: fundo por zona, painéis, botões estilizados e rolagem para celular.

const ZONE_COLORS := ["#3b3a2f", "#1d3b2a", "#2f3e5c", "#2e3a2a", "#4a1f1a"]
const ATTR_NAMES := {"force": "Força", "vitality": "Vitalidade", "agility": "Agilidade"}

const GOLD := Color("#f2c14e")
const TEXT := Color("#eef0f5")
const PANEL := Color(0.06, 0.07, 0.10, 0.85)
const BUTTON := Color("#2b3142")
const BUTTON_HOVER := Color("#3a4259")
const BUTTON_DISABLED := Color("#1c2030")

var _bg: ColorRect
var _shown_zone := -1
var _zone_title: Label
var _status: Label
var _log: Label
var _zone_buttons: Array[Button] = []
var _drone_button: Button
var _attr_buttons := {}
var _messages: Array[String] = []


func _ready() -> void:
	theme = _make_theme()
	_build_ui()
	GameState.changed.connect(_refresh)
	GameState.message.connect(_on_message)
	_refresh()


# ---------- Tema ----------

func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox("normal", "Button", _box(BUTTON, 16))
	t.set_stylebox("hover", "Button", _box(BUTTON_HOVER, 16))
	t.set_stylebox("pressed", "Button", _box(BUTTON_HOVER.darkened(0.2), 16))
	t.set_stylebox("disabled", "Button", _box(BUTTON_DISABLED, 16))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font_size("font_size", "Button", 30)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(TEXT, 0.35))
	t.set_color("font_color", "Label", TEXT)
	t.set_font_size("font_size", "Label", 30)
	return t


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


func _panel_style() -> StyleBoxFlat:
	var sb := _box(PANEL, 20)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	return sb


# ---------- Construção ----------

func _build_ui() -> void:
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(ZONE_COLORS[0])
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	add_child(scroll)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 18)
	scroll.add_child(root)

	var title := Label.new()
	title.text = "ORIN KAPPA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", GOLD)
	root.add_child(title)

	_zone_title = Label.new()
	_zone_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_title.add_theme_font_size_override("font_size", 34)
	root.add_child(_zone_title)

	var status_panel := PanelContainer.new()
	status_panel.add_theme_stylebox_override("panel", _panel_style())
	_status = Label.new()
	status_panel.add_child(_status)
	root.add_child(status_panel)

	var mine_btn := Button.new()
	mine_btn.text = "Escavar"
	mine_btn.custom_minimum_size = Vector2(0, 140)
	mine_btn.add_theme_font_size_override("font_size", 44)
	mine_btn.add_theme_color_override("font_color", Color("#1a1205"))
	mine_btn.add_theme_color_override("font_hover_color", Color("#1a1205"))
	mine_btn.add_theme_color_override("font_pressed_color", Color("#1a1205"))
	mine_btn.add_theme_stylebox_override("normal", _box(Color("#e0a030"), 24))
	mine_btn.add_theme_stylebox_override("hover", _box(Color("#f0b540"), 24))
	mine_btn.add_theme_stylebox_override("pressed", _box(Color("#b57f20"), 24))
	mine_btn.pressed.connect(GameState.mine)
	root.add_child(mine_btn)

	root.add_child(_section("Zonas"))
	for i in Catalog.ZONES.size():
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 90)
		btn.add_theme_stylebox_override("normal", _box(Color(ZONE_COLORS[i]).lightened(0.2), 16))
		btn.pressed.connect(GameState.enter_zone.bind(i))
		root.add_child(btn)
		_zone_buttons.append(btn)

	root.add_child(_section("Drones"))
	_drone_button = Button.new()
	_drone_button.custom_minimum_size = Vector2(0, 90)
	_drone_button.pressed.connect(GameState.buy_drone)
	root.add_child(_drone_button)

	root.add_child(_section("Evolução"))
	for attr in ATTR_NAMES:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 90)
		btn.pressed.connect(GameState.upgrade_attribute.bind(attr))
		root.add_child(btn)
		_attr_buttons[attr] = btn

	root.add_child(_section("Registro"))
	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", _panel_style())
	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.add_theme_font_size_override("font_size", 26)
	log_panel.add_child(_log)
	root.add_child(log_panel)


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", GOLD)
	return label


# ---------- Atualização ----------

func _refresh() -> void:
	var z: Dictionary = GameState.zone()
	_zone_title.text = z["name"]

	if _shown_zone != GameState.current_zone:
		_shown_zone = GameState.current_zone
		create_tween().tween_property(_bg, "color", Color(ZONE_COLORS[_shown_zone]), 0.6)

	var lines: Array[String] = []
	lines.append("Poder de combate: %d" % GameState.combat_power())
	lines.append("Drones: %d" % GameState.drones)
	for zone_data in Catalog.ZONES:
		var key: String = zone_data["resource"]
		lines.append("%s: %d" % [zone_data["label"], int(GameState.resources.get(key, 0.0))])
	_status.text = "\n".join(lines)

	for i in Catalog.ZONES.size():
		var zd: Dictionary = Catalog.ZONES[i]
		var btn := _zone_buttons[i]
		var marker := "  (atual)" if i == GameState.current_zone else ""
		btn.text = "%s  [CP %d]%s" % [zd["name"], int(zd["required_cp"]), marker]
		btn.disabled = i == GameState.current_zone or not GameState.can_enter(i)

	_drone_button.text = "Construir drone (%d sucata)" % GameState.drone_cost()

	for attr in _attr_buttons:
		var btn: Button = _attr_buttons[attr]
		btn.text = "%s nível %d (%d sucata)" % [ATTR_NAMES[attr], GameState.attributes[attr], GameState.attribute_cost(attr)]


func _on_message(text: String) -> void:
	_messages.append(text)
	if _messages.size() > 3:
		_messages.pop_front()
	_log.text = "\n".join(_messages)
