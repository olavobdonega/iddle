class_name WorldView
extends Control

# Bioma 1 em tela cheia. O explorador anda arrastando o dedo (joystick flutuante):
# a bolinha aparece onde o toque começa e o personagem segue a direção do arrasto.
# Inimigos vêm na direção do explorador, caem sucata ao morrer e a sucata é coletada ao passar por cima.

const WORLD_SIZE := Vector2(2400.0, 2400.0)
const SPAWN_POINT := Vector2(1200.0, 1200.0)
const PORTAL_POS := Vector2(2100.0, 2100.0)
const PLAYER_SIZE := 64.0
const PLAYER_SPEED := 200.0
const JOY_RADIUS := 90.0
const PICKUP_BASE := 34.0
const PORTAL_RANGE := 50.0
const CONTACT_RANGE := 40.0
const CHASE_RANGE := 700.0
const CHASE_SPEED := 120.0
const WANDER_SPEED := 60.0
const WANDER_RADIUS := 150.0
const SPAWN_MIN_DIST := 600.0
const EDGE_MARGIN := 80.0
const BASE_PILE_CAP := 10
const BASE_PILE_INTERVAL := 8.0
const BASE_PILE_VALUE := 5.0
const DROP_LIFE := 45.0
const CREATURES_START := 6
const CREATURES_END := 18
const SPAWN_INTERVAL_START := 8.0
const SPAWN_INTERVAL_END := 3.0

var _player_tex: Texture2D
var _scrap_tex: Texture2D
var _player_pos := SPAWN_POINT
var _facing := 1.0
var _drag_active := false
var _anchor := Vector2.ZERO
var _knob := Vector2.ZERO
var _camera := Vector2.ZERO
var _base_color := Color.BLACK
var _decor: Array[Dictionary] = []
var _piles: Array[Dictionary] = []      # {pos, value, life}; life < 0 = pilha base permanente
var _creatures: Array[Dictionary] = []  # {data, pos, home, target, timer, color, alive}
var _rng := RandomNumberGenerator.new()
var _spawn_timer := 0.0
var _pile_timer := 0.0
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


# ---------- Construção do bioma ----------

func _build_floor(index: int) -> void:
	_base_color = Color(Palette.ZONE_COLORS[index])

	# Decoração estável por bioma (mesma semente gera o mesmo terreno).
	_rng.seed = 1000 + index * 7919
	_decor.clear()
	for i in 160:
		_decor.append({
			"pos": Vector2(_rng.randf_range(0.0, WORLD_SIZE.x), _rng.randf_range(0.0, WORLD_SIZE.y)),
			"radius": _rng.randf_range(8.0, 56.0),
			"light": _rng.randf() < 0.5,
		})
	_rng.randomize()

	_player_pos = SPAWN_POINT
	_facing = 1.0
	_drag_active = false
	_piles.clear()
	for i in 6:
		_spawn_pile(_random_point(), BASE_PILE_VALUE, -1.0)

	_creatures.clear()
	for i in CREATURES_START:
		_spawn_creature()

	_spawn_timer = SPAWN_INTERVAL_START
	_pile_timer = BASE_PILE_INTERVAL


func _spawn_creature() -> void:
	var defs: Array = GameState.zone()["creatures"]
	var data: Dictionary = defs.pick_random()
	var pos := _far_point()
	_creatures.append({
		"data": data,
		"pos": pos,
		"home": pos,
		"target": pos,
		"timer": 0.0,
		"color": Color(Palette.CREATURE_COLORS[GameState.floor_index]),
		"alive": true,
	})


func _spawn_pile(pos: Vector2, value: float, life: float) -> void:
	_piles.append({"pos": pos, "value": value, "life": life})


func _random_point() -> Vector2:
	return Vector2(
		_rng.randf_range(EDGE_MARGIN, WORLD_SIZE.x - EDGE_MARGIN),
		_rng.randf_range(EDGE_MARGIN, WORLD_SIZE.y - EDGE_MARGIN),
	)


# Ponto longe do explorador, para os inimigos nascerem na borda e virem até ele.
func _far_point() -> Vector2:
	for i in 12:
		var p := _random_point()
		if p.distance_to(_player_pos) >= SPAWN_MIN_DIST:
			return p
	return _random_point()


func _wander_point(home: Vector2) -> Vector2:
	var offset := Vector2(_rng.randf_range(-WANDER_RADIUS, WANDER_RADIUS), _rng.randf_range(-WANDER_RADIUS, WANDER_RADIUS))
	return _clamp_world(home + offset)


func _clamp_world(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 0.0, WORLD_SIZE.x), clampf(p.y, 0.0, WORLD_SIZE.y))


# ---------- Entrada (joystick flutuante) ----------

func _gui_input(event: InputEvent) -> void:
	if not _can_play():
		return

	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_begin_drag(t.position)
		else:
			_drag_active = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _drag_active:
			_knob = d.position
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.button_index == MOUSE_BUTTON_LEFT:
			if m.pressed:
				_begin_drag(m.position)
			else:
				_drag_active = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_active:
			_knob = mm.position


func _begin_drag(p: Vector2) -> void:
	_drag_active = true
	_anchor = p
	_knob = p
	accept_event()


# ---------- Atualização ----------

func _process(delta: float) -> void:
	if not _can_play():
		return

	_move_player(delta)
	_update_piles(delta)
	_update_spawns(delta)
	_update_creatures(delta)
	_check_portal()
	_update_camera()
	queue_redraw()


func _move_player(delta: float) -> void:
	if not _drag_active:
		return
	var offset := _knob - _anchor
	var length := minf(offset.length(), JOY_RADIUS)
	if length < 6.0:
		return
	var dir := offset.normalized()
	var strength := length / JOY_RADIUS
	var speed := PLAYER_SPEED * (1.0 + GameState.speed_bonus)
	_player_pos = _clamp_world(_player_pos + dir * strength * speed * delta)
	if absf(dir.x) > 0.2:
		_facing = signf(dir.x)


func _update_piles(delta: float) -> void:
	var pickup := PICKUP_BASE + GameState.pickup_bonus
	for i in range(_piles.size() - 1, -1, -1):
		var p := _piles[i]
		if p["life"] >= 0.0:
			p["life"] = float(p["life"]) - delta
			if float(p["life"]) <= 0.0:
				_piles.remove_at(i)
				continue
		var pos: Vector2 = p["pos"]
		if pos.distance_to(_player_pos) <= pickup:
			GameState.add_scrap(float(p["value"]))
			_piles.remove_at(i)


func _update_spawns(delta: float) -> void:
	var progress := clampf(1.0 - GameState.biome_time_left / RunData.BIOME_TIME, 0.0, 1.0)

	_spawn_timer -= delta
	var cap := int(lerpf(CREATURES_START, CREATURES_END, progress))
	if _spawn_timer <= 0.0 and _creatures.size() < cap:
		_spawn_creature()
		_spawn_timer = lerpf(SPAWN_INTERVAL_START, SPAWN_INTERVAL_END, progress)

	_pile_timer -= delta
	if _pile_timer <= 0.0:
		_pile_timer = BASE_PILE_INTERVAL
		var base_count := 0
		for p in _piles:
			if float(p["life"]) < 0.0:
				base_count += 1
		if base_count < BASE_PILE_CAP:
			_spawn_pile(_random_point(), BASE_PILE_VALUE, -1.0)


func _update_creatures(delta: float) -> void:
	for c in _creatures:
		if not _can_play():
			break
		var pos: Vector2 = c["pos"]
		var dist := pos.distance_to(_player_pos)
		if dist <= CONTACT_RANGE:
			_fight(c)
			continue

		var move_target: Vector2
		var speed := WANDER_SPEED
		if dist <= CHASE_RANGE:
			move_target = _player_pos
			speed = CHASE_SPEED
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

	for i in range(_creatures.size() - 1, -1, -1):
		if not _creatures[i]["alive"]:
			_creatures.remove_at(i)


func _fight(c: Dictionary) -> void:
	var data: Dictionary = c["data"]
	var won := GameState.resolve_fight(data)
	if won:
		_spawn_pile(c["pos"], GameState.drop_value(data), DROP_LIFE)
		c["alive"] = false


func _check_portal() -> void:
	if GameState.portal_open() and _player_pos.distance_to(PORTAL_POS) <= PORTAL_RANGE:
		_drag_active = false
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
		for p in _piles:
			var pos: Vector2 = p["pos"]
			draw_texture_rect(_scrap_tex, Rect2(pos - Vector2(24, 24), Vector2(48, 48)), false)

	for c in _creatures:
		var cp: Vector2 = c["pos"]
		draw_circle(cp + Vector2(0, 8), 14.0, Color(0, 0, 0, 0.3))
		draw_circle(cp, 18.0, c["color"])
		draw_circle(cp + Vector2(-6, -4), 3.0, Color.BLACK)
		draw_circle(cp + Vector2(6, -4), 3.0, Color.BLACK)

	if _player_tex:
		draw_circle(_player_pos + Vector2(0, 26), 18.0, Color(0, 0, 0, 0.3))
		var x := _player_pos.x - PLAYER_SIZE / 2.0
		var y := _player_pos.y - PLAYER_SIZE + 8.0
		# Largura negativa espelha o sprite quando o explorador anda para a esquerda.
		var rect := Rect2(x + PLAYER_SIZE if _facing < 0.0 else x, y, PLAYER_SIZE * _facing, PLAYER_SIZE)
		draw_texture_rect(_player_tex, rect, false)

	draw_set_transform(Vector2.ZERO)

	# Bolinha do joystick, em coordenadas de tela.
	if _drag_active:
		var offset := _knob - _anchor
		var knob := _anchor + offset.limit_length(JOY_RADIUS)
		draw_circle(_anchor, JOY_RADIUS, Color(1, 1, 1, 0.08))
		draw_arc(_anchor, JOY_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
		draw_circle(knob, 34.0, Color(1, 1, 1, 0.35))


func _draw_portal() -> void:
	var open := GameState.portal_open()
	var ring := Color("#f2c14e") if open else Color(0.3, 0.3, 0.35)
	draw_circle(PORTAL_POS, 46.0, Color(0, 0, 0, 0.35))
	draw_circle(PORTAL_POS, 40.0, ring)
	draw_circle(PORTAL_POS, 22.0, _base_color.darkened(0.4))
