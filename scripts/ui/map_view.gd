class_name MapView
extends Control

# Mapa da zona: o explorador anda até a sucata clicada e coleta o recurso.

const SPEED := 220.0
const SCRAP_COUNT := 6
const RESPAWN_TIME := 12.0
const SCRAP_RADIUS := 28.0
const PLAYER_SIZE := 56.0

var _player_tex: Texture2D
var _scrap_tex: Texture2D
var _player_pos := Vector2.ZERO
var _target := Vector2.ZERO
var _moving := false
var _facing := 1.0
var _pending := -1
var _scraps: Array[Dictionary] = []
var _ready_to_play := false


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(0, 460)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_player_tex = load("res://assets/sprites/explorer.svg")
	_scrap_tex = load("res://assets/sprites/scrap.svg")
	# Espera o layout para conhecer o tamanho real do mapa.
	await get_tree().process_frame
	_player_pos = size / 2.0
	_target = _player_pos
	for i in SCRAP_COUNT:
		_scraps.append({"pos": _random_point(), "active": true, "respawn": 0.0})
	_ready_to_play = true


func _random_point() -> Vector2:
	return Vector2(randf_range(40.0, size.x - 40.0), randf_range(40.0, size.y - 40.0))


func _scrap_at(point: Vector2) -> int:
	for i in _scraps.size():
		var s := _scraps[i]
		if s["active"] and point.distance_to(s["pos"]) <= SCRAP_RADIUS:
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if not _ready_to_play:
		return

	var is_press := false
	var click := Vector2.ZERO
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		is_press = t.pressed
		click = t.position
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		is_press = m.pressed and m.button_index == MOUSE_BUTTON_LEFT
		click = m.position

	if not is_press:
		return

	var idx := _scrap_at(click)
	if idx >= 0:
		_pending = idx
		_target = _scraps[idx]["pos"]
	else:
		_pending = -1
		_target = click
	_moving = true
	accept_event()


func _process(delta: float) -> void:
	if not _ready_to_play:
		return

	if _moving:
		var to_target := _target - _player_pos
		var dist := to_target.length()
		if dist <= SPEED * delta:
			_player_pos = _target
			_moving = false
			_on_arrived()
		else:
			var step := to_target / dist * SPEED * delta
			if absf(step.x) > 0.01:
				_facing = signf(step.x)
			_player_pos += step

	for s in _scraps:
		if not s["active"]:
			s["respawn"] = float(s["respawn"]) - delta
			if s["respawn"] <= 0.0:
				s["active"] = true
				s["pos"] = _random_point()

	queue_redraw()


func _on_arrived() -> void:
	if _pending < 0 or _pending >= _scraps.size():
		return
	var s := _scraps[_pending]
	if s["active"]:
		GameState.mine()
		s["active"] = false
		s["respawn"] = RESPAWN_TIME
		GameState.message.emit("Sucata coletada!")
	_pending = -1


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.18))

	if _scrap_tex:
		for s in _scraps:
			if s["active"]:
				var p: Vector2 = s["pos"]
				draw_texture_rect(_scrap_tex, Rect2(p - Vector2(24, 24), Vector2(48, 48)), false)

	if _player_tex:
		draw_circle(_player_pos + Vector2(0, 4), 18.0, Color(0, 0, 0, 0.3))
		var x := _player_pos.x - PLAYER_SIZE / 2.0
		var y := _player_pos.y - PLAYER_SIZE + 8.0
		# Largura negativa espelha o sprite quando o explorador anda para a esquerda.
		var rect := Rect2(x + PLAYER_SIZE if _facing < 0.0 else x, y, PLAYER_SIZE * _facing, PLAYER_SIZE)
		draw_texture_rect(_player_tex, rect, false)
