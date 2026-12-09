extends Control

# Tela principal: mundo em tela cheia, barra superior com sucata, botão de menu
# e painel com abas para Craftar, Evoluir (com pontos) e Zonas.

const GOLD := Color("#f2c14e")
const TEXT := Color("#eef0f5")
const PANEL := Color(0.06, 0.07, 0.10, 0.9)
const BUTTON := Color("#2b3142")
const BUTTON_HOVER := Color("#3a4259")
const BUTTON_DISABLED := Color("#1c2030")

var _world: WorldView
var _scrap_label: Label
var _toast: Label
var _toast_tween: Tween
var _menu: Control
var _tab_title: Label
var _tab_content: VBoxContainer
var _tab := "craft"


func _ready() -> void:
	theme = _make_theme()

	_world = WorldView.new()
	_world.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_world)

	_build_hud()
	_build_menu()

	GameState.changed.connect(_refresh_hud)
	GameState.message.connect(_on_message)
	_refresh_hud()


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
	t.set_font_size("font_size", "Label", 28)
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


# ---------- HUD ----------

func _build_hud() -> void:
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_stylebox_override("panel", _panel_style())
	add_child(top)

	_scrap_label = Label.new()
	_scrap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scrap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_scrap_label)

	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 170.0
	_toast.offset_bottom = 220.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	add_child(_toast)

	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.custom_minimum_size = Vector2(200, 90)
	menu_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	menu_btn.offset_left = -220.0
	menu_btn.offset_top = -110.0
	menu_btn.offset_right = -20.0
	menu_btn.offset_bottom = -20.0
	menu_btn.pressed.connect(_open_menu)
	add_child(menu_btn)


# ---------- Menu ----------

func _build_menu() -> void:
	_menu = Control.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.visible = false
	add_child(_menu)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 24.0
	panel.offset_top = 80.0
	panel.offset_right = -24.0
	panel.offset_bottom = -24.0
	panel.add_theme_stylebox_override("panel", _panel_style())
	_menu.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	col.add_child(tabs)
	for pair in [["craft", "Craftar"], ["evolve", "Evoluir"], ["zones", "Zonas"]]:
		var b := Button.new()
		b.text = pair[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_show_tab.bind(pair[0]))
		tabs.add_child(b)

	_tab_title = Label.new()
	_tab_title.add_theme_font_size_override("font_size", 34)
	_tab_title.add_theme_color_override("font_color", GOLD)
	col.add_child(_tab_title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)

	_tab_content = VBoxContainer.new()
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_tab_content)

	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(_close_menu)
	col.add_child(close)


func _open_menu() -> void:
	_menu.visible = true
	_show_tab("craft")


func _close_menu() -> void:
	_menu.visible = false


func _show_tab(tab: String) -> void:
	_tab = tab
	for child in _tab_content.get_children():
		_tab_content.remove_child(child)
		child.queue_free()

	match tab:
		"craft":
			_tab_title.text = "Craftar (sucata)"
			_fill_craft()
		"evolve":
			_tab_title.text = "Evoluir (pontos: %d)" % GameState.points
			_fill_evolve()
		"zones":
			_tab_title.text = "Zonas"
			_fill_zones()


func _fill_craft() -> void:
	for recipe in Recipes.RECIPES:
		var cost := GameState.craft_cost(recipe)
		var owned := int(GameState.crafted.get(recipe["id"], 0))
		var b := _item_button("%s  —  %d sucata  (x%d)" % [recipe["name"], cost, owned])
		b.disabled = float(GameState.resources["scrap"]) < cost
		b.pressed.connect(_on_craft.bind(recipe["id"]))


func _fill_evolve() -> void:
	for attr in GameState.ATTR_KEYS:
		var cost := GameState.evolve_cost(attr)
		var b := _item_button("%s nível %d  —  %d ponto(s)" % [Recipes.ATTR_NAMES[attr], GameState.attributes[attr], cost])
		b.disabled = GameState.points < cost
		b.pressed.connect(_on_evolve.bind(attr))


func _fill_zones() -> void:
	for i in Catalog.ZONES.size():
		var zd: Dictionary = Catalog.ZONES[i]
		var marker := "  (atual)" if i == GameState.current_zone else ""
		var b := _item_button("%s  —  CP %d%s" % [zd["name"], int(zd["required_cp"]), marker])
		b.disabled = i == GameState.current_zone or not GameState.can_enter(i)
		b.pressed.connect(_on_zone.bind(i))


func _item_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 80)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_child(b)
	return b


func _on_craft(recipe_id: String) -> void:
	GameState.craft(recipe_id)
	_show_tab("craft")


func _on_evolve(attr: String) -> void:
	GameState.evolve(attr)
	_show_tab("evolve")


func _on_zone(index: int) -> void:
	if GameState.enter_zone(index):
		_close_menu()


# ---------- Atualização ----------

func _refresh_hud() -> void:
	_scrap_label.text = "Sucata: %d    Pontos: %d    Poder: %d\n%s" % [
		int(GameState.resources["scrap"]),
		GameState.points,
		GameState.combat_power(),
		GameState.zone()["name"],
	]


func _on_message(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
