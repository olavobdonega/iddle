extends Control

# Interface do roguelike: tela base com as melhorias permanentes (orbes), HUD do bioma (tempo, orbes, XP),
# escolha de poder ao subir de nível, loja de melhorias acessada durante a run, e resumo da run.

const GOLD := Color("#f2c14e")
const TEXT := Color("#eef0f5")
const PANEL := Color(0.06, 0.07, 0.10, 0.92)
const BUTTON := Color("#2b3142")
const BUTTON_HOVER := Color("#3a4259")
const BUTTON_DISABLED := Color("#1c2030")
const BUTTON_MIN_HEIGHT := 80.0
const BUTTON_PAD := Vector2(20, 12)     # espaço entre a borda do botão e o texto
const MODAL_MARGIN_X := 24.0            # margem lateral das janelas
const MODAL_MARGIN_Y := 80.0            # espaço mínimo acima e abaixo das janelas

const REASON_TEXT := {
	"vitoria": "Bioma concluído!",
	"morte": "Você caiu no bioma.",
	"tempo": "O tempo do bioma acabou.",
	"desistencia": "Você desistiu da run.",
}

var _base: Control
var _base_stats: Label
var _base_last: Label
var _base_meta: VBoxContainer

var _run_layer: Control
var _world: WorldView
var _hud: Label
var _hud_box: VBoxContainer
var _toast: Label
var _toast_tween: Tween

var _shop_status: Label
var _shop_list: VBoxContainer
var _upgrade: Dictionary = {}
var _workshop: Dictionary = {}
var _end: Dictionary = {}


func _ready() -> void:
	theme = _make_theme()
	_build_base()
	_build_run_layer()
	_upgrade = _make_overlay()
	_workshop = _make_overlay()
	_end = _make_overlay()

	GameState.changed.connect(_refresh)
	GameState.message.connect(_on_message)
	GameState.run_started.connect(_on_run_started)
	GameState.run_ended.connect(_on_run_ended)
	GameState.level_offer.connect(_show_upgrades)
	GameState.level_offer_closed.connect(_hide_upgrades)
	GameState.workshop_opened.connect(_show_workshop)
	GameState.workshop_closed.connect(_hide_workshop)

	_show_base()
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


# ---------- Tela base ----------

func _build_base() -> void:
	_base = Control.new()
	_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_base)

	var bg := Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.add_child(bg)
	bg.draw.connect(func() -> void: _draw_menu_space(bg))
	bg.resized.connect(bg.queue_redraw)

	var scroll := ScrollContainer.new()
	scroll.scroll_deadzone = 12
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_base.add_child(scroll)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 16)
	scroll.add_child(col)

	var title := _add_label(col, "IDDLE", 78, Color("#c9f6ff"), HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color("#2268aa"))
	title.add_theme_constant_override("outline_size", 8)
	_add_label(col, "O R I N   K A P P A", 24, Color("#9cbcff"), HORIZONTAL_ALIGNMENT_CENTER)

	var hero := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = preload("res://assets/sprites/warrior_walk.png")
	atlas.region = Rect2(0, 0, 248, 288)
	hero.texture = atlas
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(hero)
	var fit_hero := func() -> void:
		hero.custom_minimum_size.y = clampf(_base.size.y * 0.29, 160.0, 420.0)
	_base.resized.connect(fit_hero)
	fit_hero.call()

	_base_stats = _add_label(col, "", 24, Color("#bceeff"), HORIZONTAL_ALIGNMENT_CENTER)
	var start := _menu_button(col, "▶  JOGAR", true)
	start.pressed.connect(GameState.start_run)

	var upgrades := _menu_button(col, "◆  Melhorias permanentes")
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 12)
	details.visible = false
	col.add_child(details)
	_base_meta = VBoxContainer.new()
	_base_meta.add_theme_constant_override("separation", 12)
	details.add_child(_base_meta)
	upgrades.pressed.connect(func() -> void:
		details.visible = not details.visible
		if details.visible:
			_rebuild_meta()
	)

	var history := _menu_button(col, "★  Progresso da exploração")
	_base_last = _add_label(col, "", 24, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_base_last.visible = false
	history.pressed.connect(func() -> void: _base_last.visible = not _base_last.visible)

	var playtest := _menu_button(col, "▷  Playtest • 4 min")
	playtest.pressed.connect(GameState.start_run.bind(true))
	_add_label(col, "Playtest sem salvar orbes ou compras", 20, Color("#a7b5d7"), HORIZONTAL_ALIGNMENT_CENTER)


func _menu_button(parent: Control, caption: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.text = caption
	button.custom_minimum_size = Vector2(0, 112 if primary else 82)
	button.add_theme_font_size_override("font_size", 42 if primary else 29)
	button.add_theme_color_override("font_color", Color("#e5faff"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var art := Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.show_behind_parent = true
	art.draw.connect(func() -> void: _draw_menu_button(art, button, primary))
	art.resized.connect(art.queue_redraw)
	button.mouse_entered.connect(art.queue_redraw)
	button.mouse_exited.connect(art.queue_redraw)
	button.button_down.connect(art.queue_redraw)
	button.button_up.connect(art.queue_redraw)
	button.focus_entered.connect(art.queue_redraw)
	button.focus_exited.connect(art.queue_redraw)
	parent.add_child(button)
	return button


func _menu_hex(w: float, h: float, inset: float) -> PackedVector2Array:
	var cut := minf(h * 0.42, w * 0.12)
	return PackedVector2Array([
		Vector2(cut + inset, inset), Vector2(w - cut - inset, inset),
		Vector2(w - inset, h * 0.5), Vector2(w - cut - inset, h - inset),
		Vector2(cut + inset, h - inset), Vector2(inset, h * 0.5)
	])


func _draw_menu_button(canvas: Control, button: Button, primary: bool) -> void:
	var w := canvas.size.x
	var h := canvas.size.y
	if w < 30.0 or h < 30.0:
		return
	var cyan := Color("#38edff") if primary else Color("#29cfff")
	var violet := Color("#38edff") if primary else Color("#d47cff")
	var fill := Color("#073a50") if primary else Color("#10182f")
	if button.is_hovered() or button.has_focus():
		fill = fill.lightened(0.12)
	if button.button_pressed:
		fill = fill.lightened(0.22)
	var outline := _menu_hex(w, h, 6.0)
	canvas.draw_colored_polygon(outline, fill)
	var closed := outline.duplicate()
	closed.append(outline[0])
	canvas.draw_polyline(closed, Color(cyan, 0.10), 12.0, true)
	canvas.draw_polyline(closed, Color(cyan, 0.22), 7.0, true)
	var inner := _menu_hex(w, h, 12.0)
	inner.append(inner[0])
	canvas.draw_polyline(inner, Color(cyan, 0.35), 1.0, true)
	for i in range(6):
		var p := outline[i]
		var q := outline[(i + 1) % 6]
		for j in range(12):
			var f := float(j) / 12.0
			var next := float(j + 1) / 12.0
			var c := cyan.lerp(violet, clampf(p.lerp(q, f).x / w, 0.0, 1.0))
			canvas.draw_line(p.lerp(q, f), p.lerp(q, next), c, 3.0, true)
	# Reflexos e detalhes tecnológicos nas bordas.
	var cut := minf(h * 0.42, w * 0.12)
	canvas.draw_line(Vector2(cut + 16, 10), Vector2(w * 0.36, 10), Color(cyan, 0.85), 2.0, true)
	canvas.draw_line(Vector2(w * 0.64, h - 10), Vector2(w - cut - 16, h - 10), Color(violet, 0.85), 2.0, true)


func _draw_menu_space(canvas: Control) -> void:
	var w := canvas.size.x
	var h := canvas.size.y
	if w <= 0.0 or h <= 0.0:
		return
	for i in range(64):
		var f := float(i) / 63.0
		var shade := Color("#071026").lerp(Color("#302052"), sin(f * PI))
		canvas.draw_rect(Rect2(0, h * float(i) / 64.0, w, h / 64.0 + 1.0), shade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	for i in range(95):
		var p := Vector2(rng.randf() * w, rng.randf() * h * 0.65)
		canvas.draw_circle(p, rng.randf_range(0.7, 2.2), Color(0.65, 0.83, 1.0, rng.randf_range(0.25, 0.85)))
	var planet := Vector2(w * 0.84, h * 0.25)
	var radius := w * 0.31
	for i in range(6):
		canvas.draw_circle(planet, radius + float(6 - i) * 5.0, Color(0.19, 0.45, 0.95, 0.035))
	canvas.draw_circle(planet, radius, Color("#346ab4"))
	canvas.draw_circle(planet + Vector2(radius * 0.13, radius * 0.10), radius * 0.88, Color("#172c66"))
	canvas.draw_arc(planet, radius, 2.8, 5.2, 64, Color("#83dfff"), 3.0, true)
	for layer in range(3):
		var points := PackedVector2Array([Vector2(0, h)])
		for i in range(13):
			var x := w * float(i) / 12.0
			var y := h * (0.42 + float(layer) * 0.10) - rng.randf_range(0.0, h * 0.10)
			points.append(Vector2(x, y))
		points.append(Vector2(w, h))
		canvas.draw_colored_polygon(points, Color("#302950").darkened(float(layer) * 0.23))
	for i in range(12):
		var x := rng.randf_range(0.0, w)
		var y := rng.randf_range(h * 0.57, h * 0.95)
		var k := rng.randf_range(12.0, 35.0)
		var p := Vector2(x, y)
		canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -k), p + Vector2(k * 0.32, -k * 0.25), p + Vector2(k * 0.15, k * 0.4), p + Vector2(-k * 0.25, 0)]), Color("#8051c9"))
		canvas.draw_line(p + Vector2(0, -k), p + Vector2(k * 0.15, k * 0.4), Color("#d5a4ff"), 1.5, true)


func _show_base() -> void:
	_base.visible = true
	_run_layer.visible = false
	_hide_upgrades()
	_hide_workshop()
	_end["overlay"].visible = false
	_rebuild_meta()


func _rebuild_meta() -> void:
	_fill_upgrades(_base_meta, _rebuild_meta)


# Botões das melhorias permanentes, usados na base e na loja da run. "after_buy" redesenha a tela.
func _fill_upgrades(parent: Control, after_buy: Callable) -> void:
	_clear(parent)
	for upgrade in RunData.UPGRADES:
		var id: String = upgrade["id"]
		var lvl := GameState.upgrade_level(id)
		var maxed := GameState.upgrade_maxed(id)
		var price := "nível máximo" if maxed else "%d orbes" % GameState.upgrade_cost(id)
		var b := _add_button(parent, "%s (%d/%d): %s\n%s" % [upgrade["name"], lvl, int(upgrade["max"]), upgrade["desc"], price])
		b.disabled = maxed or GameState.orbs < GameState.upgrade_cost(id)
		b.pressed.connect(func() -> void:
			GameState.buy_upgrade(id)
			after_buy.call())


# ---------- Run ----------

func _build_run_layer() -> void:
	_run_layer = Control.new()
	_run_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_run_layer.visible = false
	add_child(_run_layer)

	_world = WorldView.new()
	_world.set_anchors_preset(Control.PRESET_FULL_RECT)
	_run_layer.add_child(_world)

	# HUD no topo e, logo abaixo dele, os avisos: os dois quebram linha em telas estreitas.
	_hud_box = VBoxContainer.new()
	_hud_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hud_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_box.add_theme_constant_override("separation", 12)
	_run_layer.add_child(_hud_box)

	var top := PanelContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_stylebox_override("panel", _panel_style())
	_hud_box.add_child(top)

	_hud = _add_label(top, "", 24, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var toast_margin := MarginContainer.new()
	toast_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_margin.add_theme_constant_override("margin_left", 24)
	toast_margin.add_theme_constant_override("margin_right", 24)
	_hud_box.add_child(toast_margin)

	_toast = _add_label(toast_margin, "", 26, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.modulate.a = 0.0

	var quit := Button.new()
	quit.text = "Desistir"
	quit.custom_minimum_size = Vector2(200, 90)
	quit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	quit.offset_left = 20.0
	quit.offset_top = -110.0
	quit.offset_right = 220.0
	quit.offset_bottom = -20.0
	quit.pressed.connect(_on_quit)
	_run_layer.add_child(quit)

	var shop := Button.new()
	shop.text = "Loja"
	shop.custom_minimum_size = Vector2(200, 90)
	shop.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	shop.offset_left = -220.0
	shop.offset_top = -110.0
	shop.offset_right = -20.0
	shop.offset_bottom = -20.0
	shop.pressed.connect(GameState.open_workshop)
	_run_layer.add_child(shop)


func _on_quit() -> void:
	GameState.end_run(false, "desistencia")


func _on_run_started() -> void:
	_base.visible = false
	_run_layer.visible = true
	_end["overlay"].visible = false
	_hide_upgrades()
	_hide_workshop()


# ---------- Modais ----------

func _make_overlay() -> Dictionary:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	# A janela ocupa a largura da tela (menos a margem), fica centrada na vertical e tem a altura
	# do conteúdo. Só rola se o conteúdo não couber na tela.
	var frame := VBoxContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = MODAL_MARGIN_X
	frame.offset_right = -MODAL_MARGIN_X
	frame.offset_top = MODAL_MARGIN_Y
	frame.offset_bottom = -MODAL_MARGIN_Y
	frame.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(frame)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style())
	frame.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.scroll_deadzone = 12
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)
	return {"overlay": overlay, "frame": frame, "scroll": scroll, "col": col}


# Mostra a janela e ajusta a altura da rolagem ao conteúdo, limitada ao espaço da tela.
func _open_overlay(ov: Dictionary) -> void:
	ov["overlay"].visible = true
	var scroll: ScrollContainer = ov["scroll"]
	scroll.custom_minimum_size.y = 0.0
	var frame: Control = ov["frame"]
	frame.modulate.a = 0.0  # invisível enquanto mede, para não piscar no tamanho errado
	var panel_style := _panel_style()
	# Textos que quebram linha só sabem a própria altura depois que a largura assenta: mede duas vezes.
	for i in 2:
		await get_tree().process_frame
		var room: float = frame.size.y - panel_style.content_margin_top - panel_style.content_margin_bottom
		scroll.custom_minimum_size.y = minf((ov["col"] as Control).get_combined_minimum_size().y, room)
	frame.modulate.a = 1.0


# Escolha de poder (novo ou próximo nível) ao subir de nível.
func _show_upgrades(options: Array) -> void:
	var col: VBoxContainer = _upgrade["col"]
	_clear(col)
	_add_label(col, "Nível %d: escolha um poder" % GameState.level, 34, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(col, _powers_text(true), 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	for opt in options:
		var b := _add_button(col, "%s\n%s" % [opt["name"], opt["desc"]])
		b.pressed.connect(_on_pick_upgrade.bind(opt["id"]))
	_open_overlay(_upgrade)


# Poderes da run com o nível de cada um (nome completo ou curto) e quantas vagas já foram usadas.
func _powers_text(full: bool) -> String:
	var names: Array[String] = []
	for power in RunData.POWERS:
		var lvl := int(GameState.owned_powers.get(power["id"], 0))
		if lvl > 0:
			names.append("%s %d" % [RunData.power_name(power["id"], lvl) if full else power["short"], lvl])
	if names.is_empty():
		return "Nenhum poder ainda (vagas: 0/%d)" % RunData.MAX_POWERS
	return "Poderes %d/%d: %s" % [names.size(), RunData.MAX_POWERS, " · ".join(names)]


func _on_pick_upgrade(id: String) -> void:
	GameState.pick_upgrade(id)


func _hide_upgrades() -> void:
	_upgrade["overlay"].visible = false


# Loja de habilidades, aberta pelo botão Loja durante a run.
func _show_workshop() -> void:
	var col: VBoxContainer = _workshop["col"]
	_clear(col)
	_add_label(col, "Loja", 40, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(col, "Orbes ficam guardados entre as runs. Os poderes vêm dos níveis (cristais).",
		24, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_shop_status = _add_label(col, "", 28, TEXT, HORIZONTAL_ALIGNMENT_LEFT)

	var back_to_run := _add_button(col, "Voltar à batalha")
	back_to_run.pressed.connect(GameState.close_workshop)

	_add_label(col, "Melhorias permanentes", 30, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_shop_list = VBoxContainer.new()
	_shop_list.add_theme_constant_override("separation", 12)
	col.add_child(_shop_list)
	_refresh_shop()

	_open_overlay(_workshop)


# Comprar atualiza só a lista e o saldo, sem fechar a janela nem voltar a rolagem ao topo.
func _refresh_shop() -> void:
	_shop_status.text = "Orbes: %d    Vida: %d/%d" % [GameState.orbs, int(GameState.hp), int(GameState.max_hp())]
	_fill_upgrades(_shop_list, _refresh_shop)


func _hide_workshop() -> void:
	_workshop["overlay"].visible = false


func _on_run_ended(summary: Dictionary) -> void:
	var col: VBoxContainer = _end["col"]
	_clear(col)
	var title := "Vitória!" if summary["victory"] else "Run encerrada"
	_add_label(col, title, 44, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	var reason: String = REASON_TEXT.get(summary["reason"], "")
	_add_label(col, reason, 30, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_add_label(col, "Biomas concluídos: %d\nCriaturas derrotadas: %d\nNível alcançado: %d\n\nOrbes coletados: %d%s" % [
		summary["floors"], summary["kills"], summary["level"], summary["orbs"],
		" (playtest: não guardados)" if GameState.playtest_run else "",
	], 30, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var back := _add_button(col, "Voltar à base")
	back.pressed.connect(_show_base)
	_open_overlay(_end)


# ---------- Atualização ----------

func _refresh() -> void:
	_hud.text = "Bioma %d: %s  ·  %s\nNível %d (XP %d/%d)   Orbes %d\nVida %d/%d   Força %d   Agilidade %d   Espada %d\n%s" % [
		GameState.floor_index + 1,
		GameState.zone()["name"],
		GameState.time_text(),
		GameState.level,
		GameState.xp,
		GameState.xp_need,
		GameState.orbs,
		int(GameState.hp),
		int(GameState.max_hp()),
		GameState.run_force,
		GameState.run_agi,
		GameState.sword_level + 1,
		_powers_text(false),
	]

	_base_stats.text = "Orbes: %d    Melhor bioma: %d    Runs: %d" % [
		GameState.orbs,
		GameState.best_floor,
		GameState.runs_played,
	]

	if GameState.last_summary.is_empty():
		_base_last.text = "Nenhuma run concluída ainda."
	else:
		var s: Dictionary = GameState.last_summary
		_base_last.text = "Última run: %s. Criaturas %d, +%d orbes." % [
			"vitória" if s["victory"] else "derrota",
			int(s["kills"]),
			int(s.get("orbs", 0)),
		]


func _on_message(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)


# ---------- Helpers de UI ----------

func _clear(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _add_label(parent: Control, text: String, font_size: int, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


# Botão com o texto num Label interno que quebra linha: a altura do botão acompanha o texto,
# então nada fica cortado nem força rolagem lateral em telas estreitas.
func _add_button(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.custom_minimum_size = Vector2(0, BUTTON_MIN_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)

	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 28)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = BUTTON_PAD.x
	label.offset_right = -BUTTON_PAD.x
	label.offset_top = BUTTON_PAD.y
	label.offset_bottom = -BUTTON_PAD.y
	b.add_child(label)

	var fit := func() -> void:
		var need := label.get_combined_minimum_size().y + BUTTON_PAD.y * 2.0
		b.custom_minimum_size.y = maxf(BUTTON_MIN_HEIGHT, need)
	label.resized.connect(fit)
	label.minimum_size_changed.connect(fit)
	b.draw.connect(func() -> void: label.modulate.a = 0.35 if b.disabled else 1.0)
	return b
