extends Control

# Interface do roguelike: tela base com as melhorias da sessão (orbes), HUD do bioma (tempo, orbes, XP),
# escolha de poder ao subir de nível, loja de melhorias acessada durante a run, e resumo da run.

const BASE_MENU := preload("res://scripts/ui/base_menu.gd")
const SETTINGS_PATH := "user://interface.cfg"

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

var _base := BASE_MENU.new()
var _base_dialog: Dictionary = {}
var _base_meta: VBoxContainer
var _base_balance: Label
var _show_hud_powers := true
var _graphics_mode := 0
var _character_mode := 0
var _show_fps := true
var _fps_label: Label
var _fps_timer := 0.0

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
	_base_dialog = _make_overlay()
	var settings := ConfigFile.new()
	if settings.load(SETTINGS_PATH) == OK:
		_show_hud_powers = bool(settings.get_value("interface", "show_hud_powers", true))
		_graphics_mode = clampi(int(settings.get_value("graphics", "mode", 0)), 0, 4)
		_character_mode = clampi(int(settings.get_value("graphics", "character_mode", 0)), 0, 2)
		_show_fps = bool(settings.get_value("graphics", "show_fps", true))
	_world.configure_graphics(_graphics_mode)
	_world.configure_character(_character_mode)
	_fps_label.visible = _show_fps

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
	add_child(_base)
	_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_base.tests_requested.connect(_show_tests)
	_base.play_requested.connect(GameState.start_run)
	_base.continue_requested.connect(_show_session_progress)
	_base.upgrades_requested.connect(_show_session_upgrades)
	_base.settings_requested.connect(_show_settings)


func _show_base() -> void:
	_base.visible = true
	_run_layer.visible = false
	_hide_upgrades()
	_hide_workshop()
	_end["overlay"].visible = false
	_base_dialog["overlay"].visible = false


func _base_dialog_content(title: String) -> VBoxContainer:
	var col: VBoxContainer = _base_dialog["col"]
	_clear(col)
	_base_dialog["scroll"].scroll_vertical = 0
	_add_label(col, title, 36, Color("#69e8ff"), HORIZONTAL_ALIGNMENT_LEFT)
	var back := _add_button(col, "Voltar à loja" if GameState.run_active else "Voltar ao menu")
	var previous_focus := get_viewport().gui_get_focus_owner()
	back.pressed.connect(func() -> void:
		_base_dialog["overlay"].hide()
		if is_instance_valid(previous_focus):
			previous_focus.grab_focus()
	)
	return col


func _open_base_dialog() -> void:
	_open_overlay(_base_dialog)
	var back: Button = _base_dialog["col"].get_child(1)
	back.grab_focus()


func _show_tests() -> void:
	var col := _base_dialog_content("Painel de testes" if GameState.dev_enabled else "Acesso de desenvolvedor")
	if not GameState.dev_enabled:
		var pin := LineEdit.new()
		pin.placeholder_text = "PIN de 4 dígitos"
		pin.secret = true
		pin.max_length = 4
		pin.virtual_keyboard_enabled = false
		pin.custom_minimum_size.y = 80
		pin.add_theme_font_size_override("font_size", 32)
		col.add_child(pin)
		var pad := GridContainer.new()
		pad.columns = 3
		col.add_child(pad)
		for digit in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Limpar", "0"]:
			var key := Button.new()
			key.text = digit
			key.custom_minimum_size.y = 84
			key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			key.add_theme_font_size_override("font_size", 28)
			pad.add_child(key)
			key.pressed.connect(func() -> void:
				if digit == "Limpar":
					pin.clear()
				elif pin.text.length() < 4:
					pin.text += digit
				pin.grab_focus()
				pin.caret_column = pin.text.length())
		var enter := _add_button(pad, "Entrar")
		var error := _add_label(col, "", 24, Color("#ff9988"), HORIZONTAL_ALIGNMENT_CENTER)
		var submit := func() -> void:
			if GameState.unlock_tests(pin.text):
				_show_tests.call_deferred()
			else:
				pin.clear()
				error.text = "PIN incorreto"
				pin.grab_focus()
		enter.pressed.connect(submit)
		pin.text_submitted.connect(func(_value: String) -> void: submit.call())
		_open_base_dialog()
		pin.grab_focus()
		return

	_add_label(col, "As compras e o saldo anteriores voltam ao sair do modo de testes pelo menu.", 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	for entry in [["Orbes infinitos", "free_shop"], ["Invencibilidade", "invincible"], ["XP ×10", "fast_xp"]]:
		var toggle := CheckButton.new()
		toggle.text = entry[0]
		toggle.custom_minimum_size.y = 74
		toggle.add_theme_font_size_override("font_size", 28)
		var key: String = entry[1]
		toggle.button_pressed = GameState.get(key)
		toggle.toggled.connect(func(on: bool) -> void:
			GameState.set(key, on)
			_update_tests())
		col.add_child(toggle)
	var status := _add_label(col, "", 22, Color("#69e8ff"), HORIZONTAL_ALIGNMENT_LEFT)
	for maximize in [true, false]:
		var action := _add_button(col, "Maximizar melhorias" if maximize else "Zerar melhorias")
		action.pressed.connect(func() -> void:
			GameState.test_upgrades(maximize)
			status.text = "Melhorias no máximo" if maximize else "Melhorias zeradas"
			_update_tests())
	if GameState.run_active:
		var level := _add_button(col, "Subir um nível")
		level.pressed.connect(func() -> void:
			GameState.test_level()
			status.text = "Nível %d · Volte à partida para escolher poderes." % GameState.level)
	else:
		_add_label(col, "Para subir de nível, abra o painel de testes na loja durante a partida.", 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		_add_button(col, "Sair do modo de testes").pressed.connect(func() -> void:
			GameState.exit_tests()
			_base_dialog["overlay"].hide())
	_open_base_dialog()


func _update_tests() -> void:
	_refresh()
	if GameState.run_active:
		_refresh_shop()


func _show_session_progress() -> void:
	var col := _base_dialog_content("Progresso da sessão")
	_add_label(col, "Orbes guardados: %s\nExpedições iniciadas: %d\nMelhor bioma: %d" % [
		GameState.orb_balance(), GameState.runs_played, GameState.best_floor
	], 26, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var saved := GameState.last_summary
	var history := "Nenhuma expedição concluída."
	if not saved.is_empty():
		history = "Última expedição (%s)\nNível %d · %d criaturas derrotadas · +%d orbes" % [
			"vitória" if saved.get("victory", false) else "encerrada",
			int(saved.get("level", 1)), int(saved.get("kills", 0)), int(saved.get("orbs", 0))
		]
	_add_label(col, history, 24, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(col, "Orbes e compras valem entre expedições. Fechar ou recarregar a página zera o progresso.", 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var start := _add_button(col, "Iniciar nova expedição")
	start.pressed.connect(GameState.start_run)
	_open_base_dialog()


func _show_session_upgrades() -> void:
	var col := _base_dialog_content("Melhorias da sessão")
	_base_balance = _add_label(col, "", 26, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_base_meta = VBoxContainer.new()
	_base_meta.add_theme_constant_override("separation", 12)
	col.add_child(_base_meta)
	_refresh_base_upgrades()
	_open_base_dialog()


func _refresh_base_upgrades() -> void:
	_base_balance.text = "Orbes disponíveis: %s" % GameState.orb_balance()
	_fill_upgrades(_base_meta, _refresh_base_upgrades)


func _show_settings() -> void:
	var col := _base_dialog_content("Configurações")
	var fullscreen := CheckButton.new()
	fullscreen.text = "Tela cheia"
	fullscreen.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fullscreen.toggled.connect(func(enabled: bool) -> void:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)
	)
	col.add_child(fullscreen)

	var powers := CheckButton.new()
	powers.text = "Mostrar poderes no HUD"
	powers.button_pressed = _show_hud_powers
	powers.toggled.connect(_set_hud_powers)
	col.add_child(powers)

	_add_label(col, "Desempenho gráfico", 28, Color("#69e8ff"), HORIZONTAL_ALIGNMENT_LEFT)
	var quality := OptionButton.new()
	quality.custom_minimum_size.y = 72
	quality.add_theme_font_size_override("font_size", 27)
	for title in ["Automática (recomendado)", "Baixa · economia", "Média · equilibrada", "Alta", "Ultra · máximo detalhe"]:
		quality.add_item(title)
	quality.select(_graphics_mode)
	quality.item_selected.connect(_set_graphics_mode)
	col.add_child(quality)
	_add_label(col, "Personagem", 28, Color("#69e8ff"), HORIZONTAL_ALIGNMENT_LEFT)
	var character := OptionButton.new()
	character.custom_minimum_size.y = 72
	character.add_theme_font_size_override("font_size", 25)
	for title in ["Adaptativo · 3D ou 2D", "Manter cavaleiro 3D V8", "Sprite 2D · teste leve"]:
		character.add_item(title)
	character.select(_character_mode)
	character.item_selected.connect(_set_character_mode)
	col.add_child(character)
	_add_label(col, "Adaptativo troca para o sprite antigo se o FPS ficar abaixo de 22 no modo Baixa. XP, inimigos e dano permanecem iguais.", 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var fps := CheckButton.new()
	fps.text = "Mostrar FPS e inimigos"
	fps.button_pressed = _show_fps
	fps.toggled.connect(_set_show_fps)
	col.add_child(fps)

	_add_label(col, "Playtest · 4 min", 28, Color("#69e8ff"), HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(col, "Teste o combate sem salvar orbes ou compras.", 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var playtest := _add_button(col, "Iniciar playtest")
	playtest.pressed.connect(GameState.start_run.bind(true))
	_open_base_dialog()


func _set_hud_powers(enabled: bool) -> void:
	_show_hud_powers = enabled
	_save_interface_settings()
	_refresh()


func _set_graphics_mode(mode: int) -> void:
	_graphics_mode = mode
	_world.configure_graphics(mode)
	_save_interface_settings()


func _set_character_mode(mode: int) -> void:
	_character_mode = mode
	_world.configure_character(mode)
	_save_interface_settings()


func _set_show_fps(enabled: bool) -> void:
	_show_fps = enabled
	_fps_label.visible = enabled
	_save_interface_settings()


func _save_interface_settings() -> void:
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	settings.set_value("interface", "show_hud_powers", _show_hud_powers)
	settings.set_value("graphics", "mode", _graphics_mode)
	settings.set_value("graphics", "character_mode", _character_mode)
	settings.set_value("graphics", "show_fps", _show_fps)
	settings.save(SETTINGS_PATH)


func _process(delta: float) -> void:
	if not _show_fps or not GameState.run_active or not _run_layer.visible:
		return
	_fps_timer += delta
	if _fps_timer >= 0.5:
		_fps_timer = 0.0
		_fps_label.text = _world.perf_text()


# Botões das melhorias da sessão, usados na base e na loja da run. "after_buy" redesenha a tela.
func _fill_upgrades(parent: Control, after_buy: Callable) -> void:
	_clear(parent)
	for upgrade in RunData.UPGRADES:
		var id: String = upgrade["id"]
		var lvl := GameState.upgrade_level(id)
		var maxed := GameState.upgrade_maxed(id)
		var price := "nível máximo" if maxed else "%d orbes" % GameState.upgrade_cost(id)
		if GameState.free_shop and not maxed:
			price = "Teste grátis"
		var b := _add_button(parent, "%s (%d/%d): %s\n%s" % [upgrade["name"], lvl, int(upgrade["max"]), upgrade["desc"], price])
		b.disabled = maxed or (not GameState.free_shop and GameState.orbs < GameState.upgrade_cost(id))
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
	_fps_label = _add_label(_hud_box, "FPS · Auto", 19, Color("#69e8ff"), HORIZONTAL_ALIGNMENT_CENTER)
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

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
	_world.configure_character(_character_mode)
	_base_dialog["overlay"].hide()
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
	_add_label(col, "Orbes e compras duram até fechar ou recarregar a página. Cristais dão níveis e poderes.",
		24, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_shop_status = _add_label(col, "", 28, TEXT, HORIZONTAL_ALIGNMENT_LEFT)

	var back_to_run := _add_button(col, "Voltar à batalha")
	back_to_run.pressed.connect(GameState.close_workshop)
	if GameState.dev_enabled:
		_add_button(col, "Painel de testes").pressed.connect(_show_tests)

	_add_label(col, "Melhorias da sessão", 30, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_shop_list = VBoxContainer.new()
	_shop_list.add_theme_constant_override("separation", 12)
	col.add_child(_shop_list)
	_refresh_shop()

	_open_overlay(_workshop)


# Comprar atualiza só a lista e o saldo, sem fechar a janela nem voltar a rolagem ao topo.
func _refresh_shop() -> void:
	_shop_status.text = "Orbes: %s    Vida: %d/%d" % [GameState.orb_balance(), int(GameState.hp), int(GameState.max_hp())]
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
	_hud.text = "Bioma %d: %s  ·  %s\nNível %d (XP %d/%d)   Orbes %s\nVida %d/%d   Força %d   Agilidade %d   Espada %d" % [
		GameState.floor_index + 1,
		GameState.zone()["name"],
		GameState.time_text(),
		GameState.level,
		GameState.xp,
		GameState.xp_need,
		GameState.orb_balance(),
		int(GameState.hp),
		int(GameState.max_hp()),
		GameState.run_force,
		GameState.run_agi,
		GameState.sword_level + 1,
	]
	if _show_hud_powers:
		_hud.text += "\n" + _powers_text(false)

	if _base.visible:
		_base.set_telemetry(GameState.orb_balance(), GameState.best_floor, GameState.runs_played, int(GameState.last_summary.get("level", 0)))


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
