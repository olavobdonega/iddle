class_name WorldView
extends Control

# Bioma 1 em tela cheia. O joystick flutuante move o explorador e a espada ataca sozinha o que está
# à frente dele. Cristais (XP) e seivas (cura) ficam espalhados pelo mapa e precisam ser procurados.
# Criaturas derrotadas soltam cristais e, às vezes, orbes. Os inimigos cercam o explorador: golpes vindos de trás
# ou dos lados causam dano, golpes de frente são aparados pela espada.

const WORLD_SIZE := Vector2(2400.0, 2400.0)
const SPAWN_POINT := Vector2(1200.0, 1200.0)
const WARRIOR_SPRITE := preload("res://scripts/ui/warrior_sprite.gd")
const CRAWLER_SPRITE := preload("res://scripts/ui/crawler_sprite.gd")
const POWER_SYSTEM := preload("res://scripts/ui/power_system.gd")
const REINFORCEMENT_CHANCE := 0.25
const PLAYER_SPEED := 200.0
const JOY_RADIUS := 90.0
const STEP_RATE := TAU / 96.0          # um ciclo de caminhada a cada 96 px andados
const PICKUP_BASE := 34.0
const CONTACT_RANGE := 44.0
const ENEMY_ATTACK_COOLDOWN := 1.3    # segundos entre dois ataques do mesmo inimigo
const ENEMY_SWING_TIME := 0.5          # duração da animação de ataque; o golpe acerta no quadro de impacto
const ENEMY_SWING_REACH := 12.0        # folga de alcance para o golpe que já começou
const HURT_GRACE := 0.6               # segundos de invulnerabilidade depois de levar um golpe
const ENEMY_RECOIL := 260.0            # impulso (px/s) do recuo depois de atacar, aparado ou não
const ENEMY_KNOCKBACK := 180.0         # impulso (px/s) de quem leva um golpe de espada e sobrevive
const KNOCKBACK_DECAY := 9.0           # quão rápido o impulso some (por segundo)
const ENEMY_TURN_RATE := 12.0          # rapidez com que o rastejante vira para a nova direção
const FLANK_RANGE := 260.0             # abaixo dessa distância, cada rastejante abre pelo seu flanco
const FLANK_MAX := 0.7                 # força máxima do desvio lateral
const LUNGE := 8.0                     # avanço visual (px) do bote no ataque
const HIT_FLASH_TIME := 0.12
const DEATH_TIME := 0.3                # o corpo some aos poucos nesse tempo
const ENEMY_MIN_GAP := 26.0            # distância mínima entre um inimigo e o explorador
const ENEMY_SPACING := 32.0            # distância mínima entre dois inimigos (evita que se empilhem)
const ENEMY_SPEED := PLAYER_SPEED      # inimigos andam na velocidade do explorador sem melhorias
const GOLDEN_ANGLE := 2.39996          # cada inimigo nasce girado desse ângulo em relação ao anterior
const SPAWN_ANGLE_JITTER := 0.25       # variação aleatória do ângulo de nascimento, em radianos
const FRONT_DOT := 0.5                 # cos(60°): golpes dentro desse cone são aparados pela espada
const ENEMY_RADIUS := 18.0             # o golpe acerta se a lâmina tocar qualquer parte do corpo
const SWORD_IMPACT_PHASE := 0.5
const SWORD_SWING_MAX := 0.22          # duração visual máxima de um golpe, em segundos
const SPAWN_RING_MIN := 700.0          # inimigos nascem num anel logo fora da tela, ao redor do explorador
const SPAWN_RING_MAX := 950.0
const EDGE_MARGIN := 80.0
const CRYSTAL_BASE_COUNT := 6          # cristais no início do bioma
const CRYSTAL_CAP := 12               # máximo de cristais espalhados ao mesmo tempo
const CRYSTAL_INTERVAL := 10.0        # segundos entre cristais novos
const CRYSTAL_DROP_MIN := 2           # cristais soltos por criatura derrotada
const CRYSTAL_DROP_MAX := 3
const CRYSTAL_SCATTER := 18.0         # espalhamento dos cristais em volta do ponto da morte
const SAP_BASE_COUNT := 2
const SAP_CAP := 3
const SAP_INTERVAL := 30.0
const DROP_LIFE := 30.0                # itens soltos por inimigos somem se não forem coletados a tempo
const ORB_DROP_CHANCE := 0.05          # chance de um inimigo também soltar um orbe
const ENEMIES_START := 6               # inimigos vivos ao mesmo tempo no início do bioma
const ENEMIES_END := 120               # e no fim
const SPAWN_INTERVAL_START := 1.4
const SPAWN_INTERVAL_END := 0.5
const SPAWN_BATCH_START := 2           # inimigos que nascem juntos a cada intervalo
const SPAWN_BATCH_END := 6
const ENEMY_POWER_END := 2.2           # hp e ataque dos inimigos no fim do bioma, em relação ao início
const ENEMY_ATK_START := 0.6           # no começo os golpes doem menos: inimigos tão rápidos quanto o explorador alcançam sempre

var _warrior := WARRIOR_SPRITE.new()
var _crawler := CRAWLER_SPRITE.new()
var _step_phase := 0.0
var _moving := false
var _player_pos := SPAWN_POINT
var _facing_dir := Vector2.RIGHT
var _drag_active := false
var _anchor := Vector2.ZERO
var _knob := Vector2.ZERO
var _camera := Vector2.ZERO
var _base_color := Color.BLACK
var _decor: Array[Dictionary] = []
var _items: Array[Dictionary] = []      # {kind: "crystal"|"sap"|"orb", pos, life}; life < 0 = permanente
var _enemies: Array[Dictionary] = []    # {data, pos, hp, max_hp, speed, cd, color, alive, facing, step, swing, kb, flank, flash}
var _corpses: Array[Dictionary] = []    # rastejantes mortos sumindo: {pos, facing, step, scale, armored, t}
var _rng := RandomNumberGenerator.new()
var _spawn_timer := 0.0
var _next_spawn_angle := 0.0
var _crystal_timer := 0.0
var _sap_timer := 0.0
var _sword_timer := 0.0
var _swing_t := -1.0                    # progresso do golpe visual (-1 = sem golpe)
var _swing_duration := SWORD_SWING_MAX
var _swing_angle := 0.0
var _reinforcement_spawned := false
var _show_attack_debug := false
var _hit_flash := 0.0
var _hurt_grace := 0.0
var _powers := POWER_SYSTEM.new()       # poderes automáticos da run (scripts/ui/power_system.gd)
var _ready_to_play := false

# 0 = econômica, 1 = média, 2 = alta, 3 = ultra. Auto usa a carga real.
const QUALITY_NAMES := ["Baixa", "Média", "Alta", "Ultra"]
var graphics_mode := 0
var quality_level := 1
var _perf_time := 0.0
var _perf_frames := 0
var _fast_windows := 0
var measured_fps := 0
var _draw_rect_world := Rect2()
var _visible_enemies := 0

func configure_graphics(mode: int) -> void:
	graphics_mode = clampi(mode, 0, 4)
	_perf_time = 0.0
	_perf_frames = 0
	_fast_windows = 0
	_set_quality(1 if graphics_mode == 0 and OS.has_feature("web") else (2 if graphics_mode == 0 else graphics_mode - 1))

func _set_quality(level: int) -> void:
	quality_level = clampi(level, 0, 3)
	_warrior.set_quality(quality_level)

func _update_performance(delta: float) -> void:
	_perf_time += delta
	_perf_frames += 1
	if _perf_time < 2.0:
		return
	measured_fps = roundi(float(_perf_frames) / maxf(_perf_time, 0.001))
	_perf_time = 0.0
	_perf_frames = 0
	if graphics_mode != 0:
		return
	var threshold := 35 if quality_level <= 1 else 45
	if measured_fps < threshold:
		_set_quality(quality_level - 1)
		_fast_windows = 0
	elif measured_fps >= 56:
		_fast_windows += 1
		if _fast_windows >= 5:
			# Auto não sobe até Ultra: deixa margem para ondas mais densas.
			_set_quality(mini(2, quality_level + 1))
			_fast_windows = 0
	else:
		_fast_windows = 0

func visible_circle(pos: Vector2, radius: float = 32.0) -> bool:
	return _draw_rect_world.grow(radius).has_point(pos)

func perf_text() -> String:
	var fps := measured_fps if measured_fps > 0 else Engine.get_frames_per_second()
	return "%d FPS · %s%s · %d/%d inimigos" % [fps, "Auto/" if graphics_mode == 0 else "", QUALITY_NAMES[quality_level], _visible_enemies, _enemies.size()]


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_powers.setup(self)
	_warrior.setup(self)
	configure_graphics(graphics_mode)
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
	_step_phase = 0.0
	_moving = false
	_facing_dir = Vector2.RIGHT
	_drag_active = false
	_swing_t = -1.0
	_reinforcement_spawned = false
	_show_attack_debug = false
	_hit_flash = 0.0
	_sword_timer = 0.0
	_powers.reset()
	_perf_time = 0.0
	_perf_frames = 0
	_fast_windows = 0
	measured_fps = 0

	_items.clear()
	for i in CRYSTAL_BASE_COUNT:
		_spawn_item("crystal", _random_point(), -1.0)
	for i in SAP_BASE_COUNT:
		_spawn_item("sap", _random_point(), -1.0)

	_enemies.clear()
	_corpses.clear()
	_next_spawn_angle = _rng.randf() * TAU
	for i in ENEMIES_START:
		_spawn_enemy()

	_spawn_timer = SPAWN_INTERVAL_START
	_crystal_timer = CRYSTAL_INTERVAL
	_sap_timer = SAP_INTERVAL


func _spawn_enemy() -> void:
	var defs: Array = GameState.zone()["creatures"]
	var data: Dictionary = defs.pick_random()
	var reinforcement: Dictionary = GameState.zone().get("reinforcement", {})
	if GameState.wave_reward_claimed and not reinforcement.is_empty():
		if not _reinforcement_spawned or _rng.randf() < REINFORCEMENT_CHANCE:
			data = reinforcement
			_reinforcement_spawned = true
	var power := lerpf(1.0, ENEMY_POWER_END, GameState.biome_progress())
	var hp := float(data["hp"]) * power
	_enemies.append({
		"data": data,
		"pos": _far_point(),
		"hp": hp,
		"max_hp": hp,
		"atk": float(data["atk"]) * lerpf(ENEMY_ATK_START, ENEMY_POWER_END, GameState.biome_progress()),
		"speed": ENEMY_SPEED,
		"cd": _rng.randf_range(0.0, ENEMY_ATTACK_COOLDOWN),
		"armored": data == reinforcement,
		"facing": 0.0,
		"step": _rng.randf() * 100.0,
		"swing": -1.0,
		"kb": Vector2.ZERO,
		"flank": _rng.randf_range(-FLANK_MAX, FLANK_MAX),
		"flash": 0.0,
		# Estados aplicados pelos poderes (scripts/ui/power_system.gd).
		"freeze": 0.0, "slow": 0.0, "slow_mul": 0.0, "stun": 0.0,
		"infect": 0.0, "inf_dps": 0.0, "inf_cd": 0.0,
		"zone_cd": 0.0, "laser_cd": 0.0, "orbit_cd": 0.0, "src": "",
		"color": Color("#8796ad") if data == reinforcement else Color(Palette.CREATURE_COLORS[GameState.floor_index]),
		"alive": true,
	})


func _spawn_item(kind: String, pos: Vector2, life: float) -> void:
	var value := 1
	if kind == "crystal":
		var roll := _rng.randf()
		if roll < 0.01:
			value = 10
		elif roll < 0.05:
			value = 5
	_items.append({"kind": kind, "pos": pos, "life": life, "value": value})


func _count_permanent(kind: String) -> int:
	var n := 0
	for it in _items:
		if it["kind"] == kind and float(it["life"]) < 0.0:
			n += 1
	return n


func _random_point() -> Vector2:
	return Vector2(
		_rng.randf_range(EDGE_MARGIN, WORLD_SIZE.x - EDGE_MARGIN),
		_rng.randf_range(EDGE_MARGIN, WORLD_SIZE.y - EDGE_MARGIN),
	)


# Ponto fora da tela, ao redor do explorador. O ângulo gira pelo ângulo de ouro a cada inimigo,
# então os nascimentos se espalham por todos os lados em vez de se concentrarem num só.
func _far_point() -> Vector2:
	var p := _random_point()
	var base := _next_spawn_angle
	_next_spawn_angle = fposmod(_next_spawn_angle + GOLDEN_ANGLE, TAU)
	for i in 12:
		var dist := _rng.randf_range(SPAWN_RING_MIN, SPAWN_RING_MAX)
		var angle := base + _rng.randf_range(-SPAWN_ANGLE_JITTER, SPAWN_ANGLE_JITTER) + PI * 0.25 * i
		p = _player_pos + Vector2.from_angle(angle) * dist
		if Rect2(Vector2.ZERO, WORLD_SIZE).grow(-EDGE_MARGIN).has_point(p):
			return p
	return _clamp_world(p)


func _clamp_world(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 0.0, WORLD_SIZE.x), clampf(p.y, 0.0, WORLD_SIZE.y))


# ---------- Entrada (joystick flutuante) ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if GameState.playtest_run and _can_play() and event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_F3:
			_show_attack_debug = not _show_attack_debug
			queue_redraw()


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

	_update_performance(delta)
	_move_player(delta)
	_update_sword(delta)
	_update_powers(delta)
	_update_items(delta)
	_update_spawns(delta)
	_update_enemies(delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_hurt_grace = maxf(0.0, _hurt_grace - delta)
	for i in range(_corpses.size() - 1, -1, -1):
		_corpses[i]["t"] = float(_corpses[i]["t"]) - delta
		if float(_corpses[i]["t"]) <= 0.0:
			_corpses.remove_at(i)
	_update_camera()
	_warrior.update_visual(delta, _facing_angle(), _anim())
	queue_redraw()


# WASD físico (funciona também em teclados com layout diferente de QWERTY).
# O teclado tem prioridade enquanto uma tecla direcional estiver pressionada.
func _keyboard_direction() -> Vector2:
	var horizontal := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var vertical := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	return Vector2(horizontal, vertical).limit_length(1.0)


func _move_player(delta: float) -> void:
	_moving = false
	var dir := _keyboard_direction()
	var strength := dir.length()
	if is_zero_approx(strength):
		var offset := _knob - _anchor
		var length := minf(offset.length(), JOY_RADIUS)
		if _drag_active and length >= 6.0:
			dir = offset.normalized()
			strength = length / JOY_RADIUS
	if strength > 0.0:
		var speed := PLAYER_SPEED * (1.0 + GameState.speed_bonus)
		var next_pos := _clamp_world(_player_pos + dir.normalized() * strength * speed * delta)
		var distance := _player_pos.distance_to(next_pos)
		_player_pos = next_pos
		_facing_dir = dir.normalized()
		_moving = not is_zero_approx(distance)
		if _moving:
			_step_phase = fposmod(_step_phase + distance * STEP_RATE, TAU)
	if not _moving:
		_step_phase = 0.0


# Direção em que o explorador está virado: a do golpe, se estiver atacando.
func _facing_angle() -> float:
	return _swing_angle if _swing_t >= 0.0 else _facing_dir.angle()


# Estado da animação do explorador.
func _anim() -> Dictionary:
	return _warrior.make_anim(_step_phase, _moving, _swing_t)


# Setor de acerto do golpe: a área do rastro do ataque em cada direção,
# mais as melhorias de alcance (raio) e abertura (para os dois lados).
func _sword_sector() -> Dictionary:
	var art: Dictionary = _warrior.swing_sector(_facing_angle())
	var from := float(art["from"]) - GameState.arc_bonus
	var to := minf(float(art["to"]) + GameState.arc_bonus, from + TAU)
	return {
		"center": _player_pos + (art["center"] as Vector2),
		"radius": float(art["radius"]) + GameState.reach_bonus,
		"from": from,
		"to": to,
	}


func _angle_in_range(angle: float, from: float, to: float) -> bool:
	if to - from >= TAU:
		return true
	return fposmod(angle - from, TAU) <= to - from


# A espada golpeia automaticamente na direção em que o explorador está virado.
func _update_sword(delta: float) -> void:
	if _swing_t >= 0.0:
		var previous_phase := _swing_t
		_swing_t += delta / _swing_duration
		if previous_phase < SWORD_IMPACT_PHASE and _swing_t >= SWORD_IMPACT_PHASE:
			_strike()
		if _swing_t >= 1.0:
			_swing_t = -1.0

	_sword_timer -= delta
	if _sword_timer <= 0.0:
		_sword_timer = GameState.sword_cooldown()
		_swing_duration = minf(SWORD_SWING_MAX, _sword_timer * 0.5)
		_swing_angle = _facing_dir.angle()
		_swing_t = 0.0


func _strike() -> void:
	for e in _enemies:
		if e["alive"] and _in_sword_area(e["pos"]):
			var dmg := maxf(1.0, GameState.player_atk() - float(e["data"]["def"]))
			e["hp"] = float(e["hp"]) - dmg
			e["flash"] = HIT_FLASH_TIME
			e["src"] = ""
			e["kb"] = ((e["pos"] as Vector2) - _player_pos).normalized() * ENEMY_KNOCKBACK
			if float(e["hp"]) <= 0.0:
				_kill(e)


# Área de acerto: o setor do rastro, considerando o corpo do inimigo. Quem está encostado na frente
# do explorador também é cortado.
func _in_sword_area(pos: Vector2) -> bool:
	var rel := pos - _player_pos
	if rel.length() <= CONTACT_RANGE and Vector2.from_angle(_swing_angle).dot(rel.normalized()) >= FRONT_DOT:
		return true
	var sector := _sword_sector()
	var to_enemy := pos - (sector["center"] as Vector2)
	var dist := to_enemy.length()
	if dist > float(sector["radius"]) + ENEMY_RADIUS:
		return false
	var margin := asin(minf(1.0, ENEMY_RADIUS / maxf(dist, ENEMY_RADIUS)))
	return _angle_in_range(to_enemy.angle(), float(sector["from"]) - margin, float(sector["to"]) + margin)


func _update_powers(delta: float) -> void:
	_powers.update(delta)


# Dano de poder: desconta a defesa e causa no mínimo 1, exceto o dano contínuo ("raw"), que vai direto.
# "src" guarda a origem do último dano para as transformações do nível 8 (veneno, gelo...).
func _power_damage(e: Dictionary, dmg: float, raw := false, src := "") -> void:
	if not e["alive"]:
		return
	e["hp"] = float(e["hp"]) - (dmg if raw else maxf(1.0, dmg - float(e["data"]["def"])))
	e["src"] = src
	if not raw:
		e["flash"] = HIT_FLASH_TIME
	if float(e["hp"]) <= 0.0:
		_kill(e)


# A criatura morta sempre solta um cristal e, às vezes, um orbe, no lugar onde caiu.
func _kill(e: Dictionary) -> void:
	e["alive"] = false
	_powers.on_kill(e)
	_corpses.append({"pos": e["pos"], "facing": e["facing"], "step": e["step"],
		"scale": float(e["data"].get("scale", 1.0)), "armored": e["armored"], "t": DEATH_TIME})
	GameState.enemy_killed(e["data"])
	var pos: Vector2 = e["pos"]
	for i in _rng.randi_range(CRYSTAL_DROP_MIN, CRYSTAL_DROP_MAX):
		var scatter := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, CRYSTAL_SCATTER)
		_spawn_item("crystal", pos + scatter, DROP_LIFE)
	if _rng.randf() < ORB_DROP_CHANCE:
		_spawn_item("orb", pos + Vector2(14.0, 0.0), DROP_LIFE)


func _update_items(delta: float) -> void:
	var pickup := PICKUP_BASE + GameState.pickup_bonus
	for i in range(_items.size() - 1, -1, -1):
		var it := _items[i]
		if float(it["life"]) >= 0.0:
			it["life"] = float(it["life"]) - delta
			if float(it["life"]) <= 0.0:
				_items.remove_at(i)
				continue
		var pos: Vector2 = it["pos"]
		if pos.distance_squared_to(_player_pos) <= pickup * pickup:
			_items.remove_at(i)
			_collect(String(it["kind"]), int(it.get("value", 1)))
			if not _can_play():
				break


func _collect(kind: String, value: int = 1) -> void:
	match kind:
		"crystal":
			GameState.collect_crystal(value)
		"sap":
			GameState.collect_sap()
		"orb":
			GameState.collect_orb()


func _update_spawns(delta: float) -> void:
	var progress := GameState.biome_progress()

	_spawn_timer -= delta
	var cap := int(lerpf(ENEMIES_START, ENEMIES_END, progress))
	if _spawn_timer <= 0.0 and _enemies.size() < cap:
		var batch := roundi(lerpf(SPAWN_BATCH_START, SPAWN_BATCH_END, progress))
		for i in mini(batch, cap - _enemies.size()):
			_spawn_enemy()
		_spawn_timer = lerpf(SPAWN_INTERVAL_START, SPAWN_INTERVAL_END, progress)

	_crystal_timer -= delta
	if _crystal_timer <= 0.0:
		_crystal_timer = CRYSTAL_INTERVAL
		if _count_permanent("crystal") < CRYSTAL_CAP:
			_spawn_item("crystal", _random_point(), -1.0)

	_sap_timer -= delta
	if _sap_timer <= 0.0:
		_sap_timer = SAP_INTERVAL
		if _count_permanent("sap") < SAP_CAP:
			_spawn_item("sap", _random_point(), -1.0)


# Todos os inimigos perseguem. O ataque só acerta se não vier da frente do explorador.
func _update_enemies(delta: float) -> void:
	for e in _enemies:
		if not _can_play():
			break
		if not e["alive"]:
			continue

		var pos: Vector2 = e["pos"]
		var to_player := _player_pos - pos
		var dist := to_player.length()
		e["flash"] = maxf(0.0, float(e["flash"]) - delta)

		# Congelado: não anda nem ataca.
		if float(e["freeze"]) > 0.0:
			e["freeze"] = maxf(0.0, float(e["freeze"]) - delta)
			continue
		# Lentidão (distorção temporal) reduz movimento, ataque e recarga na mesma proporção.
		var slow_f := 1.0
		if float(e["slow"]) > 0.0:
			e["slow"] = float(e["slow"]) - delta
			slow_f = 1.0 - clampf(float(e["slow_mul"]), 0.0, 0.7)
		var dt := delta * slow_f
		# Atordoada (erupção de cristais): ataque interrompido, mas continua andando.
		var stunned := float(e["stun"]) > 0.0
		if stunned:
			e["stun"] = maxf(0.0, float(e["stun"]) - delta)
			e["swing"] = -1.0
		e["cd"] = maxf(0.0, float(e["cd"]) - dt)

		# Direção da caminhada: reto para o explorador de longe; de perto, cada rastejante abre pelo
		# seu flanco e chega pelos lados. A velocidade é sempre a mesma, só a direção muda.
		var heading := to_player / dist if dist > 0.01 else Vector2.RIGHT
		if dist < FLANK_RANGE:
			var side := Vector2(-heading.y, heading.x) * float(e["flank"]) * (1.0 - dist / FLANK_RANGE)
			heading = (heading + side).normalized()

		# Impulso de recuo ou de golpe recebido: empurra e some aos poucos, sem teletransporte.
		var kb: Vector2 = e["kb"]
		kb *= exp(-KNOCKBACK_DECAY * delta)
		e["kb"] = kb if kb.length() > 4.0 else Vector2.ZERO

		var move := 0.0
		if dist > ENEMY_MIN_GAP:
			move = minf(float(e["speed"]) * dt, dist - ENEMY_MIN_GAP)
		pos += heading * move + kb * delta
		var gap := pos - _player_pos
		if gap.length() < ENEMY_MIN_GAP:
			# O explorador empurra quem encosta nele, para nenhum inimigo ficar por cima do corpo.
			var away := gap.normalized() if gap.length() > 0.01 else Vector2.from_angle(_rng.randf() * TAU)
			pos = _player_pos + away * ENEMY_MIN_GAP
		e["pos"] = _clamp_world(pos)
		e["step"] = float(e["step"]) + move

		# Vira suavemente: para onde anda, ou para o explorador quando está parado ou atacando.
		var look := heading.angle() if move > 0.5 and float(e["swing"]) < 0.0 else to_player.angle()
		e["facing"] = lerp_angle(float(e["facing"]), look, 1.0 - exp(-ENEMY_TURN_RATE * delta))

		# O ataque começa ao encostar e só acerta no quadro de impacto da animação.
		var swing := float(e["swing"])
		if swing >= 0.0:
			var next := swing + dt / ENEMY_SWING_TIME
			var impact := _crawler.impact_phase()
			if swing < impact and next >= impact and dist <= CONTACT_RANGE + ENEMY_SWING_REACH:
				_enemy_attack(e)
			e["swing"] = next if next < 1.0 else -1.0
		elif not stunned and dist <= CONTACT_RANGE and float(e["cd"]) <= 0.0:
			e["swing"] = 0.0
			e["cd"] = ENEMY_ATTACK_COOLDOWN

	for i in range(_enemies.size() - 1, -1, -1):
		if not _enemies[i]["alive"]:
			_enemies.remove_at(i)
	_separate_enemies()


# Afasta inimigos sobrepostos, para que cerquem o explorador em vez de virarem uma pilha só.
# Usa uma grade com células do tamanho do espaçamento: cada inimigo só é comparado com os vizinhos.
func _separate_enemies() -> void:
	var grid := {}
	for i in _enemies.size():
		var cell := Vector2i((_enemies[i]["pos"] as Vector2) / ENEMY_SPACING)
		if grid.has(cell):
			grid[cell].append(i)
		else:
			grid[cell] = [i]
	for i in _enemies.size():
		var a: Dictionary = _enemies[i]
		var cell := Vector2i((a["pos"] as Vector2) / ENEMY_SPACING)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for j in grid.get(cell + Vector2i(dx, dy), []):
					if j <= i:
						continue
					var b: Dictionary = _enemies[j]
					var delta_pos: Vector2 = b["pos"] - a["pos"]
					var d2 := delta_pos.length_squared()
					if d2 >= ENEMY_SPACING * ENEMY_SPACING:
						continue
					var d := sqrt(d2)
					var push := (delta_pos / d if d > 0.01 else Vector2.RIGHT) * (ENEMY_SPACING - d) * 0.5
					a["pos"] = a["pos"] - push
					b["pos"] = b["pos"] + push


# Depois de atacar, o inimigo recua. Com a mesma velocidade do explorador, quem continua andando
# mantém os perseguidores afastados; quem para é alcançado de novo.
func _enemy_attack(e: Dictionary) -> void:
	e["cd"] = ENEMY_ATTACK_COOLDOWN
	var to_enemy: Vector2 = (e["pos"] - _player_pos).normalized()
	e["kb"] = to_enemy * ENEMY_RECOIL
	if _facing_dir.dot(to_enemy) >= FRONT_DOT:
		return  # aparado pela espada
	if _hurt_grace > 0.0:
		return  # ainda se recuperando do último golpe
	if _powers.absorb_hit():
		_hurt_grace = HURT_GRACE * 0.5  # o escudo gasta uma carga por golpe, não por criatura ao mesmo tempo
		return
	_hurt_grace = HURT_GRACE
	var dmg := maxf(1.0, float(e["atk"]) - GameState.player_def())
	_hit_flash = 0.2
	GameState.damage_player(dmg)


func _update_camera() -> void:
	var max_x := maxf(0.0, WORLD_SIZE.x - size.x)
	var max_y := maxf(0.0, WORLD_SIZE.y - size.y)
	_camera.x = clampf(_player_pos.x - size.x / 2.0, 0.0, max_x)
	_camera.y = clampf(_player_pos.y - size.y / 2.0, 0.0, max_y)


# ---------- Desenho ----------

func _draw() -> void:
	draw_set_transform(-_camera)
	_draw_rect_world = Rect2(_camera, size)
	_visible_enemies = 0

	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), _base_color)
	for d in _decor:
		if not visible_circle(d["pos"], float(d["radius"]) + 2.0):
			continue
		var shade := _base_color.lightened(0.12) if d["light"] else _base_color.darkened(0.2)
		draw_circle(d["pos"], d["radius"], shade)

	for it in _items:
		_draw_item(it)

	for c in _corpses:
		if not visible_circle(c["pos"], 128.0):
			continue
		var fade := float(c["t"]) / DEATH_TIME
		var tint := Color(0.8, 0.88, 1.0, fade) if c["armored"] else Color(1, 1, 1, fade)
		_crawler.draw(self, c["pos"], float(c["facing"]), float(c["step"]), -1.0, tint,
			float(c["scale"]) * lerpf(0.7, 1.0, fade))
	_powers.draw_ground(self)
	for e in _enemies:
		if not visible_circle(e["pos"], maxf(96.0, 80.0 * float(e["data"].get("scale", 1.0)))):
			continue
		_visible_enemies += 1
		_draw_enemy(e)

	_powers.draw_air(self)
	_draw_player()
	_powers.draw_over(self)
	if _show_attack_debug:
		_draw_attack_debug()

	draw_set_transform(Vector2.ZERO)

	# Bolinha do joystick, em coordenadas de tela.
	if _drag_active:
		var offset := _knob - _anchor
		var knob := _anchor + offset.limit_length(JOY_RADIUS)
		draw_circle(_anchor, JOY_RADIUS, Color(1, 1, 1, 0.08))
		draw_arc(_anchor, JOY_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
		draw_circle(knob, 34.0, Color(1, 1, 1, 0.35))


# Coletáveis animados, desenhados em coordenadas do mundo.
func _draw_item(it: Dictionary) -> void:
	var ground: Vector2 = it["pos"]
	if not visible_circle(ground, 48.0):
		return
	var t := Time.get_ticks_msec() * 0.001 + ground.x * 0.017 + ground.y * 0.013
	var pos := ground + Vector2(0, sin(t * 2.4) * 2.5)
	draw_circle(ground + Vector2(0, 12), 8.0, Color(0, 0, 0, 0.18))
	match String(it["kind"]):
		"crystal":
			var value := int(it.get("value", 1))
			var base := Color("#49d7ff") if value == 1 else (Color("#b17aff") if value == 5 else Color("#ffc64c"))
			var scale_factor := 1.0 if value == 1 else (1.15 if value == 5 else 1.3)
			var width_factor := 0.8 + 0.2 * cos(t * 1.8)
			_item_glow(pos, base, 18.0 * scale_factor)
			var top := pos + Vector2(0, -15) * scale_factor
			var bottom := pos + Vector2(0, 15) * scale_factor
			var left := pos + Vector2(-9 * width_factor, -4) * scale_factor
			var right := pos + Vector2(9 * width_factor, -4) * scale_factor
			var low_left := pos + Vector2(-7 * width_factor, 9) * scale_factor
			var low_right := pos + Vector2(7 * width_factor, 9) * scale_factor
			var inner_left := pos + Vector2(-4 * width_factor, -4) * scale_factor
			var inner_right := pos + Vector2(4 * width_factor, -4) * scale_factor
			var inner_bottom := pos + Vector2(0, 8) * scale_factor
			draw_colored_polygon(PackedVector2Array([top, left, low_left, bottom, low_right, right]), base.darkened(0.3))
			if quality_level <= 0:
				draw_colored_polygon(PackedVector2Array([top, left, bottom, inner_bottom]), base.lightened(0.35))
				draw_colored_polygon(PackedVector2Array([top, inner_bottom, bottom, right]), base)
				draw_line(top, inner_bottom, base.lightened(0.7), 1.0)
				return
			draw_colored_polygon(PackedVector2Array([top, left, inner_left]), base.lightened(0.5))
			draw_colored_polygon(PackedVector2Array([top, inner_left, inner_right]), base.lightened(0.8))
			draw_colored_polygon(PackedVector2Array([top, inner_right, right]), base)
			draw_colored_polygon(PackedVector2Array([left, inner_left, inner_bottom, low_left]), base.lightened(0.2))
			draw_colored_polygon(PackedVector2Array([inner_left, inner_right, inner_bottom]), base.lightened(0.4))
			draw_colored_polygon(PackedVector2Array([inner_right, right, low_right, inner_bottom]), base.darkened(0.42))
			draw_colored_polygon(PackedVector2Array([low_left, inner_bottom, bottom]), base)
			draw_colored_polygon(PackedVector2Array([inner_bottom, low_right, bottom]), base.darkened(0.55))
			draw_line(top, inner_left, base.lightened(0.85), 1.0, true)
			_item_spark(pos, t, base, 16.0 * scale_factor)
		"sap":
			var pulse := 1.0 + 0.08 * pow(maxf(0.0, sin(t * 4.0)), 4.0)
			_item_glow(pos, Color("#ff354f"), 21.0)
			var heart := PackedVector2Array()
			var segments := 24 if quality_level <= 1 else 48
			for i in segments:
				var a := TAU * float(i) / float(segments)
				var x := 16.0 * pow(sin(a), 3.0)
				var y := -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))
				heart.append(pos + Vector2(x, y) * 0.85 * pulse)
			draw_colored_polygon(heart, Color("#a90d30"))
			var highlight := PackedVector2Array()
			for p in heart:
				highlight.append(pos + (p - pos) * 0.86 + Vector2(-0.6, -1.1))
			draw_colored_polygon(highlight, Color("#ef354c"))
			draw_arc(pos + Vector2(-6, -4) * pulse, 4.0 * pulse, PI, PI * 1.55, 12, Color("#ffd6dc"), 2.0, true)
		"orb":
			var blue := Color("#438dff")
			_item_glow(pos, blue, 23.0)
			draw_circle(pos, 11.0, Color("#153b91"), true, -1.0, true)
			draw_circle(pos + Vector2(-1, -1), 9.0, Color("#337bdc"), true, -1.0, true)
			draw_circle(pos + Vector2(-2, -2), 6.5, Color("#80d5ff"), true, -1.0, true)
			draw_circle(pos + Vector2(-3, -3), 3.5, Color("#e8faff"), true, -1.0, true)
			var ring := PackedVector2Array()
			var segments := 16 if quality_level <= 1 else 32
			for i in range(segments + 1):
				var a := TAU * float(i) / float(segments)
				ring.append(pos + Vector2(cos(a) * 16.0, sin(a) * 4.5).rotated(-0.6))
			draw_polyline(ring, Color("#94cfff"), 1.0, true)
			_item_spark(pos, t, blue.lightened(0.5), 17.0)
			_item_spark(pos, t + PI, blue.lightened(0.5), 17.0)


func _item_glow(pos: Vector2, tint: Color, radius: float) -> void:
	for i in (1 if quality_level == 0 else (2 if quality_level == 1 else 3)):
		var r := radius * (1.0 - float(i) * 0.22)
		draw_circle(pos, r, Color(tint.r, tint.g, tint.b, 0.055 + float(i) * 0.025))


func _item_spark(pos: Vector2, t: float, tint: Color, radius: float) -> void:
	if quality_level == 0:
		return
	var p := pos + Vector2(cos(t), sin(t)) * radius
	var alpha := 0.45 + 0.45 * sin(t * 3.0)
	draw_circle(p, 1.3, Color(tint.r, tint.g, tint.b, alpha), true, -1.0, true)


func _draw_enemy(e: Dictionary) -> void:
	var cp: Vector2 = e["pos"]
	if e["data"].get("sprite", "") == "crawler":
		var scale := float(e["data"].get("scale", 1.0))
		var tint := Color(0.8, 0.88, 1.0) if e["armored"] else Color.WHITE
		if float(e["freeze"]) > 0.0:
			tint = Color(0.5, 0.85, 1.5)   # congelada
		elif float(e["infect"]) > 0.0:
			tint = Color(0.65, 1.3, 0.55)  # infectada
		elif float(e["slow"]) > 0.0:
			tint = Color(0.85, 0.7, 1.3)   # em câmera lenta
		if float(e["flash"]) > 0.0:
			tint = Color(2.2, 1.4, 1.4)  # pisca claro ao levar dano
		var swing := float(e["swing"])
		var lunge := Vector2.ZERO
		if swing >= 0.0:
			lunge = Vector2.from_angle(float(e["facing"])) * sin(swing * PI) * LUNGE
		_crawler.draw(self, cp + lunge, float(e["facing"]), float(e["step"]), swing, tint, scale)
		_draw_enemy_hp(e, cp + Vector2(0, -38.0 * scale))
		return
	draw_circle(cp + Vector2(0, 8), 14.0, Color(0, 0, 0, 0.3))
	draw_circle(cp, 18.0, e["color"])
	draw_circle(cp + Vector2(-6, -4), 3.0, Color.BLACK)
	draw_circle(cp + Vector2(6, -4), 3.0, Color.BLACK)
	_draw_enemy_hp(e, cp + Vector2(0, -30))


func _draw_enemy_hp(e: Dictionary, top: Vector2) -> void:
	var ratio := clampf(float(e["hp"]) / float(e["max_hp"]), 0.0, 1.0)
	# Vida cheia é redundante em qualidade econômica/média; chefes continuam visíveis.
	if quality_level <= 1 and ratio >= 0.999 and float(e["data"].get("scale", 1.0)) <= 1.2:
		return
	draw_rect(Rect2(top + Vector2(-18, 0), Vector2(36, 5)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(top + Vector2(-18, 0), Vector2(36 * ratio, 5)), Color("#e0572f"))


func _draw_player() -> void:
	draw_circle(_player_pos, 18.0, Color(0, 0, 0, 0.3))
	var tint := Color(1, 0.45, 0.45, 1) if _hit_flash > 0.0 else Color.WHITE
	var feet := _player_pos - _camera
	if _warrior.is_impact_frame(_swing_t) and (GameState.reach_bonus > 0.0 or GameState.arc_bonus > 0.0):
		_draw_sector(_sword_sector(), Color(1, 1, 1, 0.16))
	_warrior.draw(self, feet, _facing_angle(), _anim(), tint)
	draw_set_transform(-_camera)


# Com melhorias de alcance ou abertura, a área de acerto passa do rastro base:
# esse setor claro mostra a área real no quadro de impacto.
func _draw_sector(sector: Dictionary, color: Color) -> void:
	var center: Vector2 = sector["center"]
	var points := PackedVector2Array([center])
	const STEPS := 32
	for i in STEPS + 1:
		var angle := lerpf(float(sector["from"]), float(sector["to"]), float(i) / STEPS)
		points.append(center + Vector2.from_angle(angle) * float(sector["radius"]))
	draw_colored_polygon(points, color)


func _draw_attack_debug() -> void:
	var sector := _sword_sector()
	var center: Vector2 = sector["center"]
	var radius := float(sector["radius"])
	var color := Color("#6ee7ff")
	draw_circle(center, 3.0, color)
	draw_arc(center, radius, float(sector["from"]), float(sector["to"]), 40, color, 2.0)
	draw_line(center, center + Vector2.from_angle(float(sector["from"])) * radius, color)
	draw_line(center, center + Vector2.from_angle(float(sector["to"])) * radius, color)
