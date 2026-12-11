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
const REINFORCEMENT_CHANCE := 0.25
const PLAYER_SPEED := 200.0
const JOY_RADIUS := 90.0
const STEP_RATE := TAU / 96.0          # fase da passada por pixel andado: um ciclo de 7 quadros a cada 96 px
const STRIDE_BLEND := 10.0             # rapidez para entrar e sair da animação de caminhada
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
const ONDA_COOLDOWN := 3.0
const ONDA_PULSE_TIME := 0.5
const LANCA_COOLDOWN := 1.1
const LANCA_RANGE := 320.0
const PROJECTILE_SPEED := 460.0
const PROJECTILE_LIFE := 1.4
const PROJECTILE_HIT := 16.0
const ORBITAL_RADIUS := 74.0
const ORBITAL_SPEED := 2.6
const ORBITAL_BLADE := 10.0
const ORBITAL_HIT_COOLDOWN := 0.6
const RAIO_COOLDOWN := 2.0
const RAIO_RANGE := 300.0              # alcance do primeiro alvo
const RAIO_JUMP := 140.0               # distância máxima de cada salto entre criaturas
const RAIO_FLASH := 0.18               # tempo que o raio fica visível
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
var _stride := 0.0                      # 0 parado, 1 andando (suavizado)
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
var _power_timer := {}                  # id do poder -> segundos até o próximo disparo
var _projectiles: Array[Dictionary] = []  # lança de cristal: {pos, vel, dmg, life}
var _pulses: Array[Dictionary] = []     # anel da onda de choque: {pos, radius, t}
var _bolts: Array[Dictionary] = []      # raio em cadeia: {points, t}
var _orbit_angle := 0.0
var _ready_to_play := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	_stride = 0.0
	_facing_dir = Vector2.RIGHT
	_drag_active = false
	_swing_t = -1.0
	_reinforcement_spawned = false
	_show_attack_debug = false
	_hit_flash = 0.0
	_sword_timer = 0.0
	_power_timer.clear()
	_projectiles.clear()
	_pulses.clear()
	_bolts.clear()
	_orbit_angle = 0.0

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
		"color": Color("#8796ad") if data == reinforcement else Color(Palette.CREATURE_COLORS[GameState.floor_index]),
		"alive": true,
	})


func _spawn_item(kind: String, pos: Vector2, life: float) -> void:
	_items.append({"kind": kind, "pos": pos, "life": life})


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
	queue_redraw()


func _move_player(delta: float) -> void:
	var moving := 0.0
	var offset := _knob - _anchor
	var length := minf(offset.length(), JOY_RADIUS)
	if _drag_active and length >= 6.0:
		var dir := offset.normalized()
		var strength := length / JOY_RADIUS
		var speed := PLAYER_SPEED * (1.0 + GameState.speed_bonus)
		var next_pos := _clamp_world(_player_pos + dir * strength * speed * delta)
		var distance := _player_pos.distance_to(next_pos)
		_step_phase = fposmod(_step_phase + distance * STEP_RATE, TAU)
		_player_pos = next_pos
		_facing_dir = dir
		moving = 1.0 if distance > 0.0 else 0.0
	elif _stride < 0.05:
		_step_phase = 0.0
	# Ao parar, a passada termina suavemente em vez de congelar no meio.
	_stride = move_toward(_stride, moving, STRIDE_BLEND * delta)


# Direção em que o explorador está virado: a do golpe, se estiver atacando.
func _facing_angle() -> float:
	return _swing_angle if _swing_t >= 0.0 else _facing_dir.angle()


# Estado da animação do guerreiro (passada, caminhada, golpe e respiração).
func _anim() -> Dictionary:
	return _warrior.make_anim(_step_phase, _stride, _swing_t)


# Setor de acerto do golpe: a área do rastro desenhado na folha de ataque (medida por direção),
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
	_orbit_angle += ORBITAL_SPEED * delta
	var owned := GameState.owned_powers
	var atk := GameState.player_atk()

	if owned.has("onda"):
		var lvl := int(owned["onda"])
		_power_timer["onda"] = float(_power_timer.get("onda", 0.0)) - delta
		if _power_timer["onda"] <= 0.0:
			_power_timer["onda"] = ONDA_COOLDOWN
			_fire_onda(lvl, atk)

	if owned.has("lanca"):
		var lvl := int(owned["lanca"])
		_power_timer["lanca"] = float(_power_timer.get("lanca", 0.0)) - delta
		if _power_timer["lanca"] <= 0.0:
			_power_timer["lanca"] = LANCA_COOLDOWN if _fire_lanca(lvl, atk) else 0.1

	_update_projectiles(delta)

	if owned.has("orbital"):
		_hit_orbitals(int(owned["orbital"]), atk, delta)

	if owned.has("raio"):
		_power_timer["raio"] = float(_power_timer.get("raio", 0.0)) - delta
		if _power_timer["raio"] <= 0.0:
			_power_timer["raio"] = RAIO_COOLDOWN if _fire_raio(int(owned["raio"]), atk) else 0.2

	for i in range(_bolts.size() - 1, -1, -1):
		_bolts[i]["t"] = float(_bolts[i]["t"]) - delta
		if float(_bolts[i]["t"]) <= 0.0:
			_bolts.remove_at(i)

	for i in range(_pulses.size() - 1, -1, -1):
		_pulses[i]["t"] = float(_pulses[i]["t"]) + delta
		if float(_pulses[i]["t"]) >= ONDA_PULSE_TIME:
			_pulses.remove_at(i)


# Dano de poder: mesma regra de defesa da espada, mas sem a espada.
func _power_damage(e: Dictionary, dmg: float) -> void:
	if not e["alive"]:
		return
	e["hp"] = float(e["hp"]) - maxf(1.0, dmg - float(e["data"]["def"]))
	e["flash"] = HIT_FLASH_TIME
	if float(e["hp"]) <= 0.0:
		_kill(e)


func _fire_onda(lvl: int, atk: float) -> void:
	var radius := 110.0 + 20.0 * lvl
	var dmg := atk * (0.8 + 0.2 * lvl)
	_pulses.append({"pos": _player_pos, "radius": radius, "t": 0.0})
	for e in _enemies:
		if e["alive"] and (e["pos"] as Vector2).distance_to(_player_pos) <= radius + ENEMY_RADIUS:
			_power_damage(e, dmg)


# Dispara contra a criatura mais próxima. Devolve false se não há ninguém ao alcance.
func _fire_lanca(lvl: int, atk: float) -> bool:
	var target: Dictionary = {}
	var best := LANCA_RANGE
	for e in _enemies:
		if not e["alive"]:
			continue
		var d := (e["pos"] as Vector2).distance_to(_player_pos)
		if d <= best:
			best = d
			target = e
	if target.is_empty():
		return false
	var dir := ((target["pos"] as Vector2) - _player_pos).normalized()
	_projectiles.append({
		"pos": _player_pos,
		"vel": dir * PROJECTILE_SPEED,
		"dmg": atk * (1.0 + 0.25 * lvl),
		"life": PROJECTILE_LIFE,
	})
	return true


func _update_projectiles(delta: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var p := _projectiles[i]
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		p["life"] = float(p["life"]) - delta
		var hit := false
		for e in _enemies:
			if e["alive"] and (e["pos"] as Vector2).distance_to(p["pos"]) <= PROJECTILE_HIT + ENEMY_RADIUS:
				_power_damage(e, float(p["dmg"]))
				hit = true
				break
		if hit or float(p["life"]) <= 0.0:
			_projectiles.remove_at(i)


# Raio em cadeia: acerta a criatura mais próxima e salta para as vizinhas (mais saltos a cada nível).
# Devolve false se não há ninguém ao alcance.
func _fire_raio(lvl: int, atk: float) -> bool:
	var dmg := atk * (0.7 + 0.15 * lvl)
	var points := PackedVector2Array([_player_pos])
	var hit: Array[Dictionary] = []
	var from := _player_pos
	var reach := RAIO_RANGE
	for jump in 2 + lvl:
		var target: Dictionary = {}
		var best := reach
		for e in _enemies:
			if not e["alive"] or hit.has(e):
				continue
			var d := (e["pos"] as Vector2).distance_to(from)
			if d <= best:
				best = d
				target = e
		if target.is_empty():
			break
		hit.append(target)
		from = target["pos"]
		points.append(from)
		reach = RAIO_JUMP
	if hit.is_empty():
		return false
	for e in hit:
		_power_damage(e, dmg)
	_bolts.append({"points": points, "t": RAIO_FLASH})
	return true


# Lâminas orbitais: quantidade e dano crescem com o nível. Cada criatura é cortada de novo só depois de um tempo.
func _hit_orbitals(lvl: int, atk: float, delta: float) -> void:
	var blades := 1 + lvl
	var dmg := atk * (0.5 + 0.15 * lvl)
	for e in _enemies:
		e["orbit_cd"] = maxf(0.0, float(e.get("orbit_cd", 0.0)) - delta)
	for i in blades:
		var angle := _orbit_angle + TAU * float(i) / float(blades)
		var blade := _player_pos + Vector2.from_angle(angle) * ORBITAL_RADIUS
		for e in _enemies:
			if not e["alive"] or float(e.get("orbit_cd", 0.0)) > 0.0:
				continue
			if (e["pos"] as Vector2).distance_to(blade) <= ORBITAL_BLADE + ENEMY_RADIUS:
				e["orbit_cd"] = ORBITAL_HIT_COOLDOWN
				_power_damage(e, dmg)


func _draw_powers() -> void:
	for pulse in _pulses:
		var t := float(pulse["t"]) / ONDA_PULSE_TIME
		var radius := float(pulse["radius"]) * (0.4 + 0.6 * t)
		draw_arc(pulse["pos"], radius, 0.0, TAU, 48, Color(0.6, 0.9, 1.0, 1.0 - t), 4.0)
	for p in _projectiles:
		var pos: Vector2 = p["pos"]
		draw_circle(pos, PROJECTILE_HIT * 0.6, Color(0.6, 0.9, 1.0, 0.35))
		draw_circle(pos, 6.0, Color("#eaffff"))
	for bolt in _bolts:
		var pts: PackedVector2Array = bolt["points"]
		var alpha := float(bolt["t"]) / RAIO_FLASH
		for i in pts.size() - 1:
			# Segmento em zigue-zague entre dois alvos.
			var a := pts[i]
			var b := pts[i + 1]
			var normal := (b - a).orthogonal().normalized()
			var zig := PackedVector2Array([a])
			for k in range(1, 4):
				zig.append(a.lerp(b, k / 4.0) + normal * _rng.randf_range(-10.0, 10.0))
			zig.append(b)
			draw_polyline(zig, Color(0.75, 0.85, 1.0, alpha * 0.5), 7.0)
			draw_polyline(zig, Color(1, 1, 1, alpha), 2.5)
	var owned := GameState.owned_powers
	if owned.has("orbital"):
		var blades := 1 + int(owned["orbital"])
		for i in blades:
			var angle := _orbit_angle + TAU * float(i) / float(blades)
			var blade := _player_pos + Vector2.from_angle(angle) * ORBITAL_RADIUS
			draw_circle(blade, ORBITAL_BLADE, Color("#9be7f5"))
			draw_circle(blade, ORBITAL_BLADE * 0.4, Color("#eaffff"))


# A criatura morta sempre solta um cristal e, às vezes, um orbe, no lugar onde caiu.
func _kill(e: Dictionary) -> void:
	e["alive"] = false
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
		if pos.distance_to(_player_pos) <= pickup:
			_items.remove_at(i)
			_collect(String(it["kind"]))
			if not _can_play():
				break


func _collect(kind: String) -> void:
	match kind:
		"crystal":
			GameState.collect_crystal()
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
		e["cd"] = maxf(0.0, float(e["cd"]) - delta)

		e["flash"] = maxf(0.0, float(e["flash"]) - delta)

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
			move = minf(float(e["speed"]) * delta, dist - ENEMY_MIN_GAP)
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
			var next := swing + delta / ENEMY_SWING_TIME
			var impact := _crawler.impact_phase()
			if swing < impact and next >= impact and dist <= CONTACT_RANGE + ENEMY_SWING_REACH:
				_enemy_attack(e)
			e["swing"] = next if next < 1.0 else -1.0
		elif dist <= CONTACT_RANGE and float(e["cd"]) <= 0.0:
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
					var d := delta_pos.length()
					if d >= ENEMY_SPACING:
						continue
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

	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), _base_color)
	for d in _decor:
		var shade := _base_color.lightened(0.12) if d["light"] else _base_color.darkened(0.2)
		draw_circle(d["pos"], d["radius"], shade)

	for it in _items:
		_draw_item(it)

	for c in _corpses:
		var fade := float(c["t"]) / DEATH_TIME
		var tint := Color(0.8, 0.88, 1.0, fade) if c["armored"] else Color(1, 1, 1, fade)
		_crawler.draw(self, c["pos"], float(c["facing"]), float(c["step"]), -1.0, tint,
			float(c["scale"]) * lerpf(0.7, 1.0, fade))
	for e in _enemies:
		_draw_enemy(e)

	_draw_powers()
	_draw_player()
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


func _draw_item(it: Dictionary) -> void:
	var pos: Vector2 = it["pos"]
	match String(it["kind"]):
		"crystal":
			var shard := PackedVector2Array([
				pos + Vector2(0, -15), pos + Vector2(9, -4), pos + Vector2(7, 10),
				pos + Vector2(0, 15), pos + Vector2(-7, 10), pos + Vector2(-9, -4),
			])
			draw_colored_polygon(shard, Color("#9be7f5"))
			draw_line(pos + Vector2(0, -15), pos + Vector2(0, 15), Color("#3c8fa3"), 2.0)
		"sap":
			draw_circle(pos + Vector2(0, 4), 14.0, Color(0, 0, 0, 0.3))
			draw_circle(pos, 14.0, Color("#6bbf59"))
			draw_circle(pos + Vector2(-4, -4), 4.0, Color(1, 1, 1, 0.6))
		"orb":
			var diamond := PackedVector2Array([
				pos + Vector2(0, -12), pos + Vector2(10, 0), pos + Vector2(0, 12), pos + Vector2(-10, 0),
			])
			draw_colored_polygon(diamond, Color("#7fb3e0"))


func _draw_enemy(e: Dictionary) -> void:
	var cp: Vector2 = e["pos"]
	if e["data"].get("sprite", "") == "crawler":
		var scale := float(e["data"].get("scale", 1.0))
		var tint := Color(0.8, 0.88, 1.0) if e["armored"] else Color.WHITE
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


# Com melhorias de alcance ou abertura, a área de acerto passa do rastro desenhado na folha:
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
