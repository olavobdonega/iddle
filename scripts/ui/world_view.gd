class_name WorldView
extends Control

# Andar do roguelike em tela cheia. A câmera segue o explorador.
# Toque para andar; toque em sucata para coletar; criaturas perseguem e atacam ao encostar.
# O chefe guarda o portal: derrotado, o portal abre a oficina do fim do bioma.

const WORLD_SIZE := Vector2(2400.0, 2400.0)
const SPAWN_POINT := Vector2(300.0, 300.0)
const PORTAL_POS := Vector2(2100.0, 2100.0)
const BOSS_OFFSET := Vector2(-140.0, -140.0)
const PLAYER_SIZE := 64.0
const PLAYER_SPEED := 240.0
const WANDER_SPEED := 70.0
const CHASE_SPEED := 130.0
const CHASE_RANGE := 220.0
const BOSS_SPEED := 110.0
const BOSS_CHASE_RANGE := 320.0
const CONTACT_RANGE := 40.0
const SCRAP_RANGE := 34.0
const PORTAL_RANGE := 50.0
const SCRAP_COUNT := 14
const CREATURE_COUNT := 9
const SCRAP_RESPAWN := 10.0
const EDGE_MARGIN := 80.0

var _player_tex: Texture2D
var _scrap_tex: Texture2D
var _player_pos := SPAWN_POINT
var _target := SPAWN_POINT
var _moving := false
var _facing := 1.0
var _pending := -1
var _camera := Vector2.ZERO
var _base_color := Color.BLACK
var _decor: Array[Dictionary] = []
var _scraps: Array[Dictionary] = []
var _creatures: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _ready_to_play := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_player_tex = load("res://assets/sprites/explorer.svg")
	_scrap_tex = load("res://assets/sprites/scrap.svg")
	GameState.floor_changed.connect(_build_floor)
	_build_floor(0)
	_ready_to_play = true


func _can_play() -> bool:
	return _ready_to_play and GameState.run_active and not GameState.paused


# ---------- Construção do andar ----------

func _build_floor(index: int) -> void:
	_base_color = Color(Palette.ZONE_COLORS[index])

	# Decoração estável por andar (mesma semente gera o mesmo terreno).
	_rng.seed = 1000 + index * 7919
	_decor.clear()
	for i in 160:
		_decor.append({
			"pos": Vector2(_rng.randf_range(0.0, WORLD_SIZE.x), _rng.randf_range(0.0, WORLD_SIZE.y)),
			"radius": _rng.randf_range(8.0, 56.0),
			"light": _rng.randf() < 0.5,
		})

	_scraps.clear()
	for i in SCRAP_COUNT:
		_scraps.append({"pos": _random_point(), "active": true, "respawn": 0.0})

	_creatures.clear()
	var defs: Array = GameState.zone()["creatures"]
	var color := Color(Palette.CREATURE_COLORS[index])
	for i in CREATURE_COUNT:
		_creatures.append(_make_creature(defs.pick_random(), _random_point(), color, false))
	var boss_home := PORTAL_POS + BOSS_OFFSET
	_creatures.append(_make_creature(RunData.BOSSES[index], boss_home, Color(Palette.BOSS_COLOR), true))

	_rng.randomize()
	_player_pos = SPAWN_POINT
	_target = SPAWN_POINT
	_moving = false
	_pending = -1


func _make_creature(data: Dictionary, home: Vector2, color: Color, is_boss: bool) -> Dictionary:
	return {
		"data": data,
		"home": home,
		"pos": home,
		"target": home,
		"timer": 0.0,
		"alive": true,
		"boss": is_boss,
		"color": color,
	}


func _random_point() -> Vector2:
	return Vector2(
		_rng.randf_range(EDGE_MARGIN, WORLD_SIZE.x - EDGE_MARGIN),
		_rng.randf_range(EDGE_MARGIN, WORLD_SIZE.y - EDGE_MARGIN),
	)


func _wander_point(home: Vector2) -> Vector2:
	var offset := Vector2(_rng.randf_range(-140.0, 140.0), _rng.randf_range(-140.0, 140.0))
	return _clamp_world(home + offset)


func _clamp_world(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 0.0, WORLD_SIZE.x), clampf(p.y, 0.0, WORLD_SIZE.y))


func _scrap_at(point: Vector2) -> int:
	for i in _scraps.size():
		var s := _scraps[i]
		if s["active"] and point.distance_to(s["pos"]) <= SCRAP_RANGE:
			return i
	return -1


# ---------- Entrada ----------

func _gui_input(event: InputEvent) -> void:
	if not _can_play():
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

	var world_click := click + _camera
	var idx := _scrap_at(world_click)
	if idx >= 0:
		_pending = idx
		_target = _scraps[idx]["pos"]
	else:
		_pending = -1
		_target = _clamp_world(world_click)
	_moving = true
	accept_event()


# ---------- Atualização ----------

func _process(delta: float) -> void:
	if not _can_play():
		return

	if _moving:
		_move_player(delta)
	_update_scraps(delta)
	_update_creatures(delta)
	_check_portal()
	_update_camera()
	queue_redraw()


func _move_player(delta: float) -> void:
	var to_target := _target - _player_pos
	var dist := to_target.length()
	if dist <= PLAYER_SPEED * delta:
		_player_pos = _target
		_moving = false
		_on_arrived()
	else:
		var step := to_target / dist * PLAYER_SPEED * delta
		if absf(step.x) > 0.01:
			_facing = signf(step.x)
		_player_pos += step


func _on_arrived() -> void:
	if _pending < 0 or _pending >= _scraps.size():
		return
	var s := _scraps[_pending]
	if s["active"]:
		GameState.collect_scrap()
		s["active"] = false
		s["respawn"] = SCRAP_RESPAWN
	_pending = -1


func _update_scraps(delta: float) -> void:
	for s in _scraps:
		if not s["active"]:
			s["respawn"] = float(s["respawn"]) - delta
			if s["respawn"] <= 0.0:
				s["active"] = true
				s["pos"] = _random_point()


func _update_creatures(delta: float) -> void:
	for c in _creatures:
		if not c["alive"]:
			continue

		var pos: Vector2 = c["pos"]
		var dist := pos.distance_to(_player_pos)
		if dist <= CONTACT_RANGE:
			_fight(c)
			continue

		var is_boss: bool = c["boss"]
		var chase_range := BOSS_CHASE_RANGE if is_boss else CHASE_RANGE
		var speed := BOSS_SPEED if is_boss else WANDER_SPEED
		var move_target: Vector2
		if dist <= chase_range:
			move_target = _player_pos
			speed = BOSS_SPEED if is_boss else CHASE_SPEED
		else:
			c["timer"] = float(c["timer"]) - delta
			if c["timer"] <= 0.0:
				c["target"] = _wander_point(c["home"])
				c["timer"] = _rng.randf_range(2.0, 4.0)
			move_target = c["target"]

		var to_target := move_target - pos
		var d := to_target.length()
		if d > 0.5:
			c["pos"] = pos + to_target / d * minf(speed * delta, d)


func _fight(c: Dictionary) -> void:
	var won := GameState.resolve_fight(c["data"], c["boss"])
	if won:
		c["alive"] = false


func _check_portal() -> void:
	if GameState.boss_defeated and _player_pos.distance_to(PORTAL_POS) <= PORTAL_RANGE:
		_moving = false
		GameState.open_workshop()


func _update_camera() -> void:
	var max_x := maxf(0.0, WORLD_SIZE.x - size.x)
	var max_y := maxf(0.0, WORLD_SIZE.y - size.y)
	_camera.x = clampf(_player_pos.x - size.x / 2.0, 0.0, max_x)
	_camera.y = clampf(_player_pos.y - size.y / 2.0, 0.0, max_y)


# ---------- Desenho ----------

func _draw() -> void:
	draw_set_transform(-_camera)

	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), _base_color)
	for d in _decor:
		var shade := _base_color.lightened(0.12) if d["light"] else _base_color.darkened(0.2)
		draw_circle(d["pos"], d["radius"], shade)

	_draw_portal()

	if _scrap_tex:
		for s in _scraps:
			if s["active"]:
				var p: Vector2 = s["pos"]
				draw_texture_rect(_scrap_tex, Rect2(p - Vector2(24, 24), Vector2(48, 48)), false)

	for c in _creatures:
		if c["alive"]:
			var cp: Vector2 = c["pos"]
			var r := 26.0 if c["boss"] else 18.0
			draw_circle(cp + Vector2(0, 8), r * 0.9, Color(0, 0, 0, 0.3))
			draw_circle(cp, r, c["color"])
			draw_circle(cp + Vector2(-r / 3.0, -r / 4.0), r / 6.0, Color.BLACK)
			draw_circle(cp + Vector2(r / 3.0, -r / 4.0), r / 6.0, Color.BLACK)

	if _moving:
		draw_circle(_target, 6.0, Color(1, 1, 1, 0.5))

	if _player_tex:
		draw_circle(_player_pos + Vector2(0, 26), 18.0, Color(0, 0, 0, 0.3))
		var x := _player_pos.x - PLAYER_SIZE / 2.0
		var y := _player_pos.y - PLAYER_SIZE + 8.0
		# Largura negativa espelha o sprite quando o explorador anda para a esquerda.
		var rect := Rect2(x + PLAYER_SIZE if _facing < 0.0 else x, y, PLAYER_SIZE * _facing, PLAYER_SIZE)
		draw_texture_rect(_player_tex, rect, false)

	draw_set_transform(Vector2.ZERO)


func _draw_portal() -> void:
	var ring := Color("#f2c14e") if GameState.boss_defeated else Color(0.3, 0.3, 0.35)
	draw_circle(PORTAL_POS, 46.0, Color(0, 0, 0, 0.35))
	draw_circle(PORTAL_POS, 40.0, ring)
	draw_circle(PORTAL_POS, 22.0, _base_color.darkened(0.4))
