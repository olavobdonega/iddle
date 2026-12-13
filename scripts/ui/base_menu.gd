extends Control

signal tests_requested
var _taps := 0
var _last_tap := 0

signal play_requested
signal continue_requested
signal upgrades_requested
signal settings_requested

const DISPLAY_FONT := preload("res://assets/fonts/Orbitron.ttf")
const CYAN := Color("#69e8ff")
const MUTED := Color("#8fafbd")
const WHITE := Color("#edfaff")
const GRID := Color(0.25, 0.48, 0.60, 0.18)
const EDGE := Color("#355e70")
const PANEL := Color(0.035, 0.085, 0.12, 0.94)

var _display := FontVariation.new()
var _telemetry: Array[Label] = []


func _ready() -> void:
	_display.base_font = DISPLAY_FONT
	_display.variation_opentype = {0x77676874: 780}
	resized.connect(queue_redraw)

	var scroll := ScrollContainer.new()
	scroll.scroll_deadzone = 12
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 24)

	var center := CenterContainer.new()
	center.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(center)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	center.add_child(stack)
	var fit := func() -> void:
		stack.custom_minimum_size.x = minf(560.0, maxf(0.0, scroll.size.x - 24.0))
	scroll.resized.connect(fit)
	fit.call()

	_space(stack, 48)
	var emblem := Control.new()
	emblem.mouse_filter = MOUSE_FILTER_IGNORE
	emblem.custom_minimum_size.y = 156
	stack.add_child(emblem)
	emblem.draw.connect(_draw_emblem.bind(emblem))
	emblem.resized.connect(emblem.queue_redraw)
	_space(stack, 10)

	var title := _label(stack, "ORIN KAPPA", 65, CYAN, true, HORIZONTAL_ALIGNMENT_CENTER)
	var trigger := Button.new()
	trigger.flat = true
	trigger.focus_mode = Control.FOCUS_NONE
	for style in ["normal", "hover", "pressed"]:
		trigger.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	title.add_child(trigger)
	trigger.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	trigger.pressed.connect(_title_tapped)
	title.add_theme_color_override("font_shadow_color", Color(0.17, 0.84, 1.0, 0.52))
	title.add_theme_constant_override("shadow_outline_size", 9)
	var fit_title := func() -> void:
		title.add_theme_font_size_override("font_size", clampi(roundi(stack.size.x * 0.116), 32, 65))
	stack.resized.connect(fit_title)
	fit_title.call()
	_label(stack, "SISTEMA DE TELEMETRIA", 23, MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
	_space(stack, 38)

	var telemetry := _panel(stack, 24)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 16)
	telemetry.add_child(grid)
	_metric(grid, "ORBES")
	_metric(grid, "MELHOR BIOMA")
	_metric(grid, "EXPEDIÇÕES")
	_metric(grid, "ÚLTIMO NÍVEL")

	_space(stack, 32)
	var buttons := _panel(stack, 30, true)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 19)
	buttons.add_child(actions)
	_action(actions, "JOGAR", "INICIAR SESSÃO", play_requested.emit, true)
	_action(actions, "PROGRESSO", "SESSÃO ATUAL", continue_requested.emit)
	_action(actions, "UPGRADES", "MELHORIAS DA SESSÃO", upgrades_requested.emit)
	_action(actions, "CONFIGURAÇÕES", "AJUSTES DE SISTEMA", settings_requested.emit)

	_space(stack, 34)
	_space(stack, 8)


func _title_tapped() -> void:
	var now := Time.get_ticks_msec()
	_taps = _taps + 1 if now - _last_tap < 1500 else 1
	_last_tap = now
	if _taps == 7:
		_taps = 0
		tests_requested.emit()


func set_telemetry(orbs: String, best_biome: int, runs: int, last_level: int) -> void:
	if _telemetry[0].text != orbs:
		# Orbitron não tem o símbolo de infinito.
		_telemetry[0].add_theme_font_override("font", ThemeDB.fallback_font if orbs == "∞" else _display)
		_telemetry[0].text = orbs
	_telemetry[1].text = str(best_biome) if best_biome > 0 else "—"
	_telemetry[2].text = str(runs)
	_telemetry[3].text = str(last_level) if last_level > 0 else "—"


func _label(parent: Control, value: String, font_size: int, color: Color,
		display: bool = false, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if display:
		label.add_theme_font_override("font", _display)
	parent.add_child(label)
	return label


func _space(parent: Control, height: float) -> void:
	var space := Control.new()
	space.mouse_filter = MOUSE_FILTER_IGNORE
	space.custom_minimum_size.y = height
	parent.add_child(space)


func _metric(grid: GridContainer, caption: String) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 12)
	grid.add_child(row)
	var marker := Control.new()
	marker.mouse_filter = MOUSE_FILTER_IGNORE
	marker.custom_minimum_size.x = 44
	row.add_child(marker)
	marker.draw.connect(_draw_metric_icon.bind(marker, _telemetry.size()))
	marker.resized.connect(marker.queue_redraw)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	row.add_child(text)
	_label(text, caption, 16, MUTED).clip_text = true
	var value := _label(text, "—", 27, WHITE, true)
	value.clip_text = true
	value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_telemetry.append(value)


func _draw_metric_icon(marker: Control, metric: int) -> void:
	var center := marker.size / 2.0
	var ink := Color(CYAN, 0.78)
	match metric:
		0:
			for y in [-7, 0, 7]:
				var points := PackedVector2Array()
				for i in 25:
					var angle := TAU * float(i) / 24.0
					points.append(center + Vector2(0, y) + Vector2.from_angle(angle) * Vector2(15, 5))
				marker.draw_polyline(points, ink, 1.8, true)
		1:
			marker.draw_circle(center, 16.0, ink, false, 2.0, true)
			marker.draw_circle(center, 8.0, EDGE, false, 2.0, true)
			marker.draw_circle(center + Vector2(12, -11), 4.0, CYAN, true, -1.0, true)
		2:
			var path := PackedVector2Array([center + Vector2(-14, 11), center + Vector2(-7, -8),
				center + Vector2(5, 5), center + Vector2(14, -12)])
			marker.draw_polyline(path, ink, 2.0, true)
			for point in path:
				marker.draw_circle(point, 3.0, CYAN, true, -1.0, true)
		3:
			for y in [-8, 3]:
				var tip := center + Vector2(0, y)
				marker.draw_polyline(PackedVector2Array([tip + Vector2(-12, 10), tip,
					tip + Vector2(12, 10)]), ink, 2.5, true)


func _panel(parent: Control, pad: int, emphasis: bool = false) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxEmpty.new()
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, pad)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	panel.resized.connect(panel.queue_redraw)
	panel.draw.connect(func() -> void:
		var bounds := Rect2(Vector2(2, 2), panel.size - Vector2(4, 4))
		var points := _corners(bounds, 17.0)
		panel.draw_colored_polygon(points, PANEL)
		points.append(points[0])
		if emphasis:
			panel.draw_polyline(points, Color(CYAN, 0.075), 15.0, true)
		panel.draw_polyline(points, EDGE, 3.0 if emphasis else 2.0, true)
		var inset := _corners(bounds.grow(-9.0), 12.0)
		inset.append(inset[0])
		panel.draw_polyline(inset, Color(CYAN, 0.22), 1.0, true)
		for side in [bounds.position.x, bounds.end.x]:
			var middle := Vector2(side, bounds.get_center().y)
			panel.draw_line(middle - Vector2(0, 23), middle + Vector2(0, 23), Color(CYAN, 0.65), 3.0, true)
	)
	return panel


func _action(parent: Control, title: String, subtitle: String, callback: Callable, primary: bool = false) -> void:
	var button := Button.new()
	button.name = title
	button.tooltip_text = title.capitalize()
	button.text = title
	button.mouse_filter = MOUSE_FILTER_PASS
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.custom_minimum_size.y = 108
	button.pressed.connect(callback)
	button.add_theme_font_size_override("font_size", 1)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	parent.add_child(button)

	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	button.add_child(text)
	text.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	text.offset_left = 16
	text.offset_right = -16
	var heading := _label(text, title, 36, WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	heading.clip_text = true
	var caption := _label(text, "[ %s ]" % subtitle, 17, MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
	caption.clip_text = true
	var fit := func() -> void:
		heading.add_theme_font_size_override("font_size", clampi(roundi(button.size.x * 0.074), 17, 36))
	button.resized.connect(fit)
	fit.call()

	button.draw.connect(_draw_action.bind(button, primary))
	button.resized.connect(button.queue_redraw)
	button.mouse_entered.connect(button.queue_redraw)
	button.mouse_exited.connect(button.queue_redraw)
	button.focus_entered.connect(button.queue_redraw)
	button.focus_exited.connect(button.queue_redraw)
	button.button_down.connect(button.queue_redraw)
	button.button_up.connect(button.queue_redraw)


func _draw_action(button: Button, primary: bool) -> void:
	var bounds := Rect2(Vector2(2, 2), button.size - Vector2(4, 4))
	if bounds.size.x < 24.0:
		return
	var active := primary or button.has_focus() or button.is_hovered()
	var fill := Color("#133040") if active else Color("#101f2d")
	if button.button_pressed:
		fill = fill.lightened(0.15)
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = CYAN if active else EDGE
	style.set_border_width_all(2)
	style.set_corner_radius_all(13)
	style.shadow_color = Color(CYAN, 0.21 if active else 0.075)
	style.shadow_size = 12 if active else 5
	button.draw_style_box(style, bounds)
	button.draw_line(Vector2(8, 11), Vector2(8, bounds.size.y - 7), CYAN, 6)
	if primary and button.size.x > 310.0:
		var point := Vector2(33, button.size.y / 2)
		button.draw_polyline(PackedVector2Array([point + Vector2(-6, -9), point + Vector2(4, 0), point + Vector2(-6, 9)]), CYAN, 3.0, true)


func _corners(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y),
		Vector2(b.x, a.y + cut), b - Vector2(0, cut), b - Vector2(cut, 0),
		Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), a + Vector2(0, cut)])


func _draw() -> void:
	if size.x < 68.0 or size.y < 120.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#070f19"))
	var haze := Vector2(size.x * 0.78, size.y * 0.27)
	for i in range(20, 0, -1):
		draw_circle(haze, minf(size.x, size.y) * (0.15 + 0.025 * i), Color(0.06, 0.20, 0.31, 0.047))
	for x in range(int(size.x / 2.0) % 72, ceili(size.x), 72):
		draw_line(Vector2(x, 0), Vector2(x, size.y), GRID)
	for y in range(65, ceili(size.y), 67):
		draw_line(Vector2(0, y), Vector2(size.x, y), GRID)
	var rng := RandomNumberGenerator.new()
	rng.seed = 841
	for i in 120:
		var at := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		var radius := rng.randf_range(0.55, 1.75)
		draw_circle(at, radius, Color(CYAN, rng.randf_range(0.09, 0.34)))
	var border := Rect2(Vector2(18, 20), size - Vector2(36, 40))
	var outline := _corners(border, 22.0)
	outline.append(outline[0])
	draw_polyline(outline, Color(EDGE, 0.82), 2.0, true)
	for x in [border.position.x, border.end.x]:
		for y in [border.position.y + 28.0, border.end.y - 28.0]:
			var direction := 1.0 if x < size.x * 0.5 else -1.0
			var vertical := 1.0 if y < size.y * 0.5 else -1.0
			var corner := Vector2(x, y)
			draw_polyline(PackedVector2Array([corner, corner - Vector2(0, 28 * vertical),
				corner + Vector2(30 * direction, -28 * vertical)]), Color(CYAN, 0.45), 4, true)


func _draw_emblem(emblem: Control) -> void:
	var at := emblem.size / 2.0
	for i in range(8, 0, -1):
		emblem.draw_circle(at, 47.0 + 8.0 * i, Color(0.10, 0.48, 0.71, 0.028))
	for orbit in 3:
		var tilt := orbit * PI / 3.0
		var points := PackedVector2Array()
		for step in 65:
			var angle := TAU * float(step) / 64.0
			points.append(at + (Vector2.from_angle(angle) * Vector2(54, 21)).rotated(tilt))
		emblem.draw_polyline(points, Color(CYAN, 0.80), 2.5, true)
		var electron := (Vector2.from_angle(0.56 + orbit * 1.7) * Vector2(54, 21)).rotated(tilt)
		emblem.draw_circle(at + electron, 4.0, CYAN, true, -1.0, true)
	emblem.draw_circle(at, 8.0, CYAN, true, -1.0, true)
	for direction in [-1.0, 1.0]:
		var bracket := PackedVector2Array()
		for v in [Vector2(44, -60), Vector2(57, -60), Vector2(69, -48), Vector2(69, -23),
				Vector2(80, -12), Vector2(80, 12), Vector2(69, 23), Vector2(69, 48),
				Vector2(57, 60), Vector2(44, 60)]:
			bracket.append(at + v * Vector2(direction, 1.0))
		emblem.draw_polyline(bracket, Color(CYAN, 0.10), 11, true)
		emblem.draw_polyline(bracket, Color(CYAN, 0.63), 3, true)
		emblem.draw_line(at + Vector2(direction * 87, 0), at + Vector2(direction * 105, 0), Color(CYAN, 0.6), 2, true)
