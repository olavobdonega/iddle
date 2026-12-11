extends Control

# Interface do roguelike: tela base com meta-progressão, HUD do bioma (tempo, orbes, XP),
# escolha de melhoria ao subir de nível, loja de habilidades acessada durante a run, e resumo da run.

const GOLD := Color("#f2c14e")
const TEXT := Color("#eef0f5")
const PANEL := Color(0.06, 0.07, 0.10, 0.92)
const BUTTON := Color("#2b3142")
const BUTTON_HOVER := Color("#3a4259")
const BUTTON_DISABLED := Color("#1c2030")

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
var _toast: Label
var _toast_tween: Tween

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

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#1a1d26")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.add_child(bg)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	_base.add_child(scroll)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 18)
	scroll.add_child(col)

	_add_label(col, "ORIN KAPPA", 52, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_base_stats = _add_label(col, "", 28, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_base_last = _add_label(col, "", 26, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_base_last.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var start := Button.new()
	start.text = "Iniciar run"
	start.custom_minimum_size = Vector2(0, 140)
	start.add_theme_font_size_override("font_size", 44)
	start.add_theme_color_override("font_color", Color("#1a1205"))
	start.add_theme_color_override("font_hover_color", Color("#1a1205"))
	start.add_theme_stylebox_override("normal", _box(Color("#e0a030"), 24))
	start.add_theme_stylebox_override("hover", _box(Color("#f0b540"), 24))
	start.pressed.connect(GameState.start_run)
	col.add_child(start)

	var playtest := _add_button(col, "Playtest de 4 min (sem fragmentos)")
	playtest.pressed.connect(GameState.start_run.bind(true))

	_add_label(col, "Melhorias permanentes", 30, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_base_meta = VBoxContainer.new()
	_base_meta.add_theme_constant_override("separation", 12)
	col.add_child(_base_meta)


func _show_base() -> void:
	_base.visible = true
	_run_layer.visible = false
	_hide_upgrades()
	_hide_workshop()
	_end["overlay"].visible = false
	_rebuild_meta()


func _rebuild_meta() -> void:
	_clear(_base_meta)
	for upgrade in RunData.META_UPGRADES:
		var id: String = upgrade["id"]
		var owned := int(GameState.meta[id])
		var b := _add_button(_base_meta, "%s (%d/%d): %s\n%d fragmento(s)" % [
			upgrade["name"], owned, RunData.META_MAX, upgrade["desc"], GameState.meta_cost(id),
		])
		b.disabled = owned >= RunData.META_MAX or GameState.fragments < GameState.meta_cost(id)
		b.pressed.connect(_on_buy_meta.bind(id))


func _on_buy_meta(id: String) -> void:
	GameState.buy_meta(id)
	_rebuild_meta()


# ---------- Run ----------

func _build_run_layer() -> void:
	_run_layer = Control.new()
	_run_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_run_layer.visible = false
	add_child(_run_layer)

	_world = WorldView.new()
	_world.set_anchors_preset(Control.PRESET_FULL_RECT)
	_run_layer.add_child(_world)

	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_stylebox_override("panel", _panel_style())
	_run_layer.add_child(top)

	_hud = Label.new()
	_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_hud)

	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 210.0
	_toast.offset_bottom = 260.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_run_layer.add_child(_toast)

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

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 24.0
	panel.offset_top = 120.0
	panel.offset_right = -24.0
	panel.offset_bottom = -120.0
	panel.add_theme_stylebox_override("panel", _panel_style())
	overlay.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)
	return {"overlay": overlay, "col": col}


# Escolha de 3 cartas ao subir de nível.
func _show_upgrades(options: Array) -> void:
	var col: VBoxContainer = _upgrade["col"]
	_clear(col)
	_add_label(col, "Nível %d: escolha uma melhoria" % GameState.level, 34, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	for opt in options:
		var b := _add_button(col, "%s\n%s" % [opt["name"], opt["desc"]])
		b.custom_minimum_size = Vector2(0, 130)
		b.pressed.connect(_on_pick_upgrade.bind(opt["id"]))
	_upgrade["overlay"].visible = true


func _on_pick_upgrade(id: String) -> void:
	GameState.pick_upgrade(id)


func _hide_upgrades() -> void:
	_upgrade["overlay"].visible = false


# Loja de habilidades, aberta pelo botão Loja durante a run.
func _show_workshop() -> void:
	var col: VBoxContainer = _workshop["col"]
	_clear(col)
	_add_label(col, "Loja", 40, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(col, "Orbes: %d    Vida: %d/%d" % [GameState.orbs, int(GameState.hp), int(GameState.max_hp())],
		28, TEXT, HORIZONTAL_ALIGNMENT_LEFT)

	_add_label(col, "Habilidades", 30, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	for ability in RunData.ABILITIES:
		var id: String = ability["id"]
		var owned := GameState.owned_abilities.has(id)
		var text := "%s — %s\n%d orbes%s" % [
			ability["name"], ability["desc"], int(ability["cost"]), "  (adquirida)" if owned else ""]
		var b := _add_button(col, text)
		b.disabled = owned or GameState.orbs < int(ability["cost"])
		b.pressed.connect(_on_buy_ability.bind(id))

	_add_label(col, "Poderes", 30, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	for power in RunData.POWERS:
		var id: String = power["id"]
		var level := int(GameState.owned_powers.get(id, 0))
		var text := "%s — %s\n%s" % [power["name"], power["desc"],
			"adquirido, nível %d de %d" % [level, RunData.POWER_MAX_LEVEL] if level > 0 else "%d orbes" % int(power["cost"])]
		var pb := _add_button(col, text)
		pb.disabled = level > 0 or GameState.orbs < int(power["cost"])
		pb.pressed.connect(_on_buy_power.bind(id))

	_add_label(col, "Suprimentos", 30, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	var repair := _add_button(col, "Reparar +%d de vida  —  %d orbes" % [int(GameState.REPAIR_HP), GameState.REPAIR_COST])
	repair.disabled = GameState.orbs < GameState.REPAIR_COST
	repair.pressed.connect(_on_repair)

	var back_to_run := _add_button(col, "Voltar à batalha")
	back_to_run.pressed.connect(GameState.close_workshop)

	_workshop["overlay"].visible = true


func _on_buy_ability(id: String) -> void:
	GameState.buy_ability(id)
	_show_workshop()


func _on_buy_power(id: String) -> void:
	GameState.buy_power(id)
	_show_workshop()


func _on_repair() -> void:
	GameState.repair()
	_show_workshop()


func _hide_workshop() -> void:
	_workshop["overlay"].visible = false


func _on_run_ended(summary: Dictionary) -> void:
	var col: VBoxContainer = _end["col"]
	_clear(col)
	var title := "Vitória!" if summary["victory"] else "Run encerrada"
	_add_label(col, title, 44, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	var reason: String = REASON_TEXT.get(summary["reason"], "")
	_add_label(col, reason, 30, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_add_label(col, "Biomas concluídos: %d\nCriaturas derrotadas: %d\nNível alcançado: %d\n\nFragmentos ganhos: %d" % [
		summary["floors"], summary["kills"], summary["level"], summary["earned"],
	], 30, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var back := _add_button(col, "Voltar à base")
	back.pressed.connect(_show_base)
	_end["overlay"].visible = true


# ---------- Atualização ----------

func _refresh() -> void:
	_hud.text = "Bioma %d: %s    Tempo %s\nOrbes %d    Nível %d (XP %d/%d)\nVida %d/%d    Força %d    Agilidade %d    Espada %d" % [
		GameState.floor_index + 1,
		GameState.zone()["name"],
		GameState.time_text(),
		GameState.orbs,
		GameState.level,
		GameState.xp,
		GameState.xp_need,
		int(GameState.hp),
		int(GameState.max_hp()),
		GameState.run_force,
		GameState.run_agi,
		GameState.sword_level + 1,
	]

	_base_stats.text = "Fragmentos: %d    Melhor bioma: %d    Runs: %d" % [
		GameState.fragments,
		GameState.best_floor,
		GameState.runs_played,
	]
	if not GameState.unlocked_powers.is_empty():
		var names: Array[String] = []
		for power in RunData.POWERS:
			if GameState.unlocked_powers.has(power["id"]):
				names.append(power["name"])
		_base_stats.text += "\nPoderes: " + ", ".join(names)

	if GameState.last_summary.is_empty():
		_base_last.text = "Nenhuma run concluída ainda."
	else:
		var s: Dictionary = GameState.last_summary
		_base_last.text = "Última run: %s. Criaturas %d, +%d fragmentos." % [
			"vitória" if s["victory"] else "derrota",
			int(s["kills"]),
			int(s["earned"]),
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
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _add_button(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 80)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b
