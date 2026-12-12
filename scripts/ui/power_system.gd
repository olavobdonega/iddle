extends RefCounted

# Poderes automáticos da run. O mundo (WorldView) chama update() a cada quadro e os métodos draw_*().
# Os números de cada nível ficam em RunData.POWER_STATS; aqui ficam só as constantes de comportamento.
# Estados nas criaturas (campos do dicionário do inimigo): freeze, slow/slow_mul, stun, infect/inf_dps/inf_cd,
# zone_cd, laser_cd, orbit_cd e src (origem do último dano, para as transformações do nível 8).

const ENEMY_RADIUS := 18.0
const MAX_PARTICLES := 360
const ZONE_TICK := 0.5                 # intervalo do dano contínuo de zonas e infecção
const QUAKE_GAP := 0.35                # entre as ondas do Terremoto
const LANCA_SPEED := 460.0
const LANCA_LIFE := 1.4
const LANCA_HIT := 16.0
const LANCA_FAN := 0.17                # abertura entre lanças disparadas juntas, em radianos
const RAIO_RANGE := 300.0              # alcance do primeiro alvo do raio
const RAIO_FLASH := 0.18
const ORBIT_HIT_COOLDOWN := 0.6        # tempo até a mesma criatura ser cortada de novo pelas lâminas
const SHATTER_RADIUS := 100.0          # explosão de gelo do Zero absoluto
const METEOR_DELAY := 0.9              # aviso no chão antes do impacto
const METEOR_REACH := 520.0            # distância máxima do explorador para escolher alvos
const FIRE_TIME := 4.0                 # duração das chamas do Armagedom
const HOLE_BLAST_DELAY := 0.6          # segunda explosão da Singularidade
const TRAIL_STEP := 26.0               # distância entre segmentos do rastro tóxico
const PUDDLE_TIME := 4.0
const PUDDLE_RADIUS := 46.0
const DRONE_RING := 56.0
const DRONE_SPEED := 6.0
const SHIELD_RADIUS := 42.0
const SHIELD_BLAST_RADIUS := 170.0
const SHIELD_BLAST_PUSH := 420.0
const MINE_TRIGGER := 46.0
const MINE_ARM := 0.5
const MINE_CAP := 16
const MINE_SECONDARY_LIFE := 6.0
const ERUPT_DELAY := 0.35
const ERUPT_LIFE := 0.5
const ERUPT_STUN := 1.0
const ERUPT_REACH := 420.0
const ERUPT_LINE_STEP := 70.0
const ERUPT_LINE_LEN := 9
const LASER_WIDTH := 16.0
const LASER_HIT_COOLDOWN := 0.25
const INFECT_REACH := 320.0
const CLONE_CAP := 3
const CLONE_SPEED := 230.0
const CLONE_REACH := 74.0
const CLONE_SWING := 0.22
const BOOMERANG_SPEED := 520.0
const TIME_FIELD_REACH := 420.0
const CANNON_REACH := 520.0
const CANNON_DELAY := 0.9
const CANNON_GAP := 0.5                # entre impactos consecutivos
const CANNON_SPLASH := 0.5             # dano em área em relação ao do alvo
const TORNADO_CAP := 4
const TORNADO_SPEED := 90.0
const TORNADO_TICK := 0.4
const TORNADO_BOLT_GAP := 0.8
const BOSS_PULL_RESIST := 0.25         # chefes sofrem só uma fração da atração do buraco negro
const BOSS_SLOW_RESIST := 0.5          # e da lentidão
const SLOW_CAP := 0.7

var w                                   # WorldView
var _rng := RandomNumberGenerator.new()
var _fx_rng := RandomNumberGenerator.new()
const SEARCH_CELL := 160.0
var _search_grid: Dictionary = {}
var _search_dirty := true

var _time := 0.0
var _timers := {}                       # id -> segundos até a próxima ativação
var _events: Array[Dictionary] = []     # mortes a tratar no quadro seguinte (evita cadeias no mesmo quadro)
var _rings: Array[Dictionary] = []      # {pos, r0, r1, t, dur, color, width}
var _sparks: Array[Dictionary] = []     # {pos, vel, t, dur, color, size}
var _beams: Array[Dictionary] = []      # colunas de luz do ataque orbital: {pos, t, dur, radius}
var _quakes: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []      # raios em cadeia e descargas: {points, t}
var _ring_angle := [0.0, 0.0]
var _meteors: Array[Dictionary] = []
var _zones: Array[Dictionary] = []      # veneno, chamas e poças: {pos, r, t, dur, dps, kind}
var _holes: Array[Dictionary] = []
var _blasts: Array[Dictionary] = []     # explosões agendadas: {pos, t, radius, dmg, color}
var _trail_last := Vector2.INF
var _drones: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []    # tiros dos drones: {a, b, t}
var _shield_charges := 0
var _shield_max := 0
var _shield_timer := 0.0
var _shield_flash := 0.0
var _mines: Array[Dictionary] = []
var _eruptions: Array[Dictionary] = []
var _laser := {}
var _clones: Array[Dictionary] = []
var _boomerangs: Array[Dictionary] = []
var _fields: Array[Dictionary] = []     # campos de distorção temporal
var _cannon_queue: Array[Dictionary] = []
var _strikes: Array[Dictionary] = []    # impactos do ataque orbital: {pos, t, area, dmg}
var _tornados: Array[Dictionary] = []


func setup(world) -> void:
	w = world
	_rng.randomize()
	_fx_rng.randomize()


func reset() -> void:
	_time = 0.0
	_search_grid.clear()
	_search_dirty = true
	_timers.clear()
	for list in [_events, _rings, _sparks, _beams, _quakes, _projectiles, _bolts, _meteors, _zones, _holes, _blasts,
			_drones, _tracers, _mines, _eruptions, _clones, _boomerangs, _fields, _cannon_queue, _strikes, _tornados]:
		list.clear()
	_ring_angle = [0.0, 0.0]
	_trail_last = Vector2.INF
	_shield_charges = 0
	_shield_max = 0
	_shield_timer = 0.0
	_shield_flash = 0.0
	_laser = {}


# ---------- Ajudantes ----------

func _owned(id: String) -> bool:
	return GameState.owned_powers.has(id)


func _lvl(id: String) -> int:
	return int(GameState.owned_powers.get(id, 0))


func _st(id: String, key: String) -> float:
	return RunData.power_stat(id, key, _lvl(id))


func _atk() -> float:
	return GameState.player_atk()


func _hurt(e: Dictionary, mult: float, src := "", raw := false) -> void:
	w._power_damage(e, _atk() * mult, raw, src)


# Ativa quando a recarga acaba. Quem chama deve chamar _rearm() ou tentar de novo depois.
func _ready_to_fire(id: String, delta: float) -> bool:
	_timers[id] = float(_timers.get(id, 0.0)) - delta
	return float(_timers[id]) <= 0.0


func _rearm(id: String, seconds: float) -> void:
	_timers[id] = seconds


# Índice compartilhado pelos poderes. Mantém a ordem original e filtra pela
# distância exata. Recria apenas se algum poder deslocar uma criatura.
func _search_candidates(pos: Vector2, r: float) -> Array:
	if w._enemies.size() < 24 or r >= 640.0:
		return w._enemies
	if _search_dirty:
		_search_grid.clear()
		for i in w._enemies.size():
			var e: Dictionary = w._enemies[i]
			var cell := Vector2i((e["pos"] as Vector2) / SEARCH_CELL)
			if not _search_grid.has(cell):
				_search_grid[cell] = []
			_search_grid[cell].append(i)
		_search_dirty = false
	var lo := Vector2i((pos - Vector2.ONE * r) / SEARCH_CELL)
	var hi := Vector2i((pos + Vector2.ONE * r) / SEARCH_CELL)
	var indexes: Array[int] = []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for idx in _search_grid.get(Vector2i(x, y), []):
				indexes.append(int(idx))
	indexes.sort()
	var candidates: Array = []
	for idx in indexes:
		candidates.append(w._enemies[idx])
	return candidates


func _in_range(pos: Vector2, r: float) -> Array:
	var out: Array = []
	var lim := r + ENEMY_RADIUS
	for e in _search_candidates(pos, lim):
		if e["alive"] and (e["pos"] as Vector2).distance_squared_to(pos) <= lim * lim:
			out.append(e)
	return out


func _nearest(pos: Vector2, r: float, exclude: Array = []) -> Dictionary:
	var best: Dictionary = {}
	var best_d := r * r
	for e in _search_candidates(pos, r):
		if not e["alive"] or exclude.has(e):
			continue
		var d := (e["pos"] as Vector2).distance_squared_to(pos)
		if d <= best_d:
			best_d = d
			best = e
	return best


# Centro de uma concentração de criaturas perto do explorador, longe dos pontos em "avoid".
# Devolve Vector2.INF se não há ninguém por perto.
func _densest(reach: float, r: float, avoid: Array) -> Vector2:
	var cands := _in_range(w._player_pos, reach)
	if cands.is_empty():
		return Vector2.INF
	cands.shuffle()
	var best := Vector2.INF
	var best_n := 0
	for i in mini(cands.size(), 30):
		var p: Vector2 = cands[i]["pos"]
		var skip := false
		for a in avoid:
			if (a as Vector2).distance_to(p) < r:
				skip = true
		if skip:
			continue
		var n := _in_range(p, r).size()
		if n > best_n:
			best_n = n
			best = p
	return best


func _is_boss(e: Dictionary) -> bool:
	return bool(e["data"].get("boss", false))


func _freeze(e: Dictionary, seconds: float) -> void:
	if _is_boss(e):
		_slow(e, 0.5, seconds)  # chefes só ficam lentos
	else:
		e["freeze"] = maxf(float(e["freeze"]), seconds)


func _slow(e: Dictionary, amount: float, seconds: float) -> void:
	var a := minf(amount * (BOSS_SLOW_RESIST if _is_boss(e) else 1.0), SLOW_CAP)
	e["slow_mul"] = a if float(e["slow"]) <= 0.0 else maxf(float(e["slow_mul"]), a)
	e["slow"] = maxf(float(e["slow"]), seconds)


func _push(e: Dictionary, dir: Vector2, speed: float) -> void:
	if not _is_boss(e):
		e["kb"] = dir * speed


func _ring(pos: Vector2, r0: float, r1: float, dur: float, color: Color, width := 4.0) -> void:
	_rings.append({"pos": pos, "r0": r0, "r1": r1, "t": 0.0, "dur": dur, "color": color, "width": width})


func _particle_cap() -> int:
	return [90, 180, 270, MAX_PARTICLES][w.quality_level]


func _burst(pos: Vector2, color: Color, n: int, speed: float, life := 0.5, size := 3.0) -> void:
	var factors := [0.25, 0.5, 0.75, 1.0]
	var count := maxi(1, roundi(n * float(factors[w.quality_level]))) if n > 0 else 0
	for i in count:
		if _sparks.size() >= _particle_cap():
			return
		var v := Vector2.from_angle(_fx_rng.randf() * TAU) * _fx_rng.randf_range(speed * 0.3, speed)
		_sparks.append({"pos": pos, "vel": v, "t": 0.0, "dur": life * _fx_rng.randf_range(0.6, 1.0), "color": color, "size": size})


# ---------- Atualização ----------

func update(delta: float) -> void:
	_search_dirty = true
	_time += delta
	_process_events()
	if _owned("onda"):
		_update_onda(delta)
	if _owned("lanca"):
		_update_lanca(delta)
	if _owned("orbital"):
		_update_orbital(delta)
	if _owned("raio"):
		_update_raio(delta)
	if _owned("gelo"):
		_update_gelo(delta)
	if _owned("meteoro"):
		_update_meteoro(delta)
	if _owned("buraco"):
		_update_buraco(delta)
	if _owned("veneno"):
		_update_veneno(delta)
	if _owned("drone"):
		_update_drone(delta)
	if _owned("escudo"):
		_update_escudo(delta)
	if _owned("minas"):
		_update_minas(delta)
	if _owned("erupcao"):
		_update_erupcao(delta)
	if _owned("laser"):
		_update_laser(delta)
	if _owned("infeccao"):
		_update_infeccao(delta)
	if _owned("clone"):
		_update_clone(delta)
	if _owned("bumerangue"):
		_update_bumerangue(delta)
	if _owned("tempo"):
		_update_tempo(delta)
	if _owned("canhao"):
		_update_canhao(delta)
	if _owned("tornado"):
		_update_tornado(delta)
	_update_projectiles(delta)
	_update_blasts(delta)
	_update_zones(delta)
	_update_infection_ticks(delta)
	_update_fx(delta)
	if _sparks.size() > _particle_cap():
		_sparks.resize(_particle_cap())


func _update_fx(delta: float) -> void:
	for i in range(_rings.size() - 1, -1, -1):
		_rings[i]["t"] = float(_rings[i]["t"]) + delta
		if float(_rings[i]["t"]) >= float(_rings[i]["dur"]):
			_rings.remove_at(i)
	for i in range(_sparks.size() - 1, -1, -1):
		var sp := _sparks[i]
		sp["t"] = float(sp["t"]) + delta
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
		sp["vel"] = (sp["vel"] as Vector2) * exp(-3.0 * delta)
		if float(sp["t"]) >= float(sp["dur"]):
			_sparks.remove_at(i)
	for list in [_bolts, _tracers, _beams]:
		for i in range(list.size() - 1, -1, -1):
			list[i]["t"] = float(list[i]["t"]) - delta
			if float(list[i]["t"]) <= 0.0:
				list.remove_at(i)


# Chamado pelo mundo quando uma criatura morre: guarda o que as transformações do nível 8 precisam.
func on_kill(e: Dictionary) -> void:
	var pos: Vector2 = e["pos"]
	if _owned("gelo") and _lvl("gelo") >= RunData.POWER_MAX_LEVEL and float(e["freeze"]) > 0.0:
		_events.append({"k": "gelo", "pos": pos})
	if _owned("veneno") and _lvl("veneno") >= RunData.POWER_MAX_LEVEL and String(e["src"]) == "veneno":
		_events.append({"k": "poca", "pos": pos})
	if _owned("infeccao") and float(e["infect"]) > 0.0:
		_events.append({"k": "infeccao", "pos": pos})


func _process_events() -> void:
	var batch := _events.duplicate()
	_events.clear()
	for ev in batch:
		var pos: Vector2 = ev["pos"]
		match String(ev["k"]):
			"gelo":
				_ring(pos, 10.0, SHATTER_RADIUS, 0.35, Color(0.7, 0.95, 1.0))
				_burst(pos, Color(0.8, 0.97, 1.0), 14, 220.0, 0.6)
				for e in _in_range(pos, SHATTER_RADIUS):
					_hurt(e, _st("gelo", "shatter"), "gelo")
			"poca":
				_zones.append({"pos": pos, "r": PUDDLE_RADIUS, "t": PUDDLE_TIME, "dur": PUDDLE_TIME,
					"dps": _st("veneno", "dps"), "kind": "veneno"})
			"infeccao":
				_spread_infection(pos)


# Passa a infecção para as criaturas sadias mais próximas (uma passada só, ordenada por distância).
func _spread_infection(pos: Vector2) -> void:
	var lim := _st("infeccao", "spread") + ENEMY_RADIUS
	var cands: Array = []
	for e in w._enemies:
		if e["alive"] and float(e["infect"]) <= 0.0:
			var d := (e["pos"] as Vector2).distance_to(pos)
			if d <= lim:
				cands.append([d, e])
	cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for i in mini(int(_st("infeccao", "chain")), cands.size()):
		_infect(cands[i][1])


# ---------- Onda de choque / Terremoto ----------

func _update_onda(delta: float) -> void:
	if _ready_to_fire("onda", delta):
		if _in_range(w._player_pos, _st("onda", "radius")).is_empty():
			_rearm("onda", 0.25)
		else:
			_rearm("onda", _st("onda", "cooldown"))
			for i in int(_st("onda", "waves")):
				_quakes.append({"t": i * QUAKE_GAP})
	for i in range(_quakes.size() - 1, -1, -1):
		_quakes[i]["t"] = float(_quakes[i]["t"]) - delta
		if float(_quakes[i]["t"]) <= 0.0:
			_quakes.remove_at(i)
			_fire_wave()


func _fire_wave() -> void:
	var pos: Vector2 = w._player_pos
	var radius := _st("onda", "radius")
	var push := _st("onda", "push")
	var earthquake := _lvl("onda") >= RunData.POWER_MAX_LEVEL
	_ring(pos, 20.0, radius, 0.5, Color(0.6, 0.9, 1.0) if not earthquake else Color(0.85, 0.7, 0.45), 5.0 if earthquake else 4.0)
	_burst(pos, Color(0.8, 0.95, 1.0) if not earthquake else Color(0.75, 0.6, 0.4), 10, radius * 1.2, 0.5)
	for e in _in_range(pos, radius):
		_hurt(e, _st("onda", "dmg"))
		if push > 0.0:
			_push(e, ((e["pos"] as Vector2) - pos).normalized(), push)


# ---------- Lança de cristal / Barragem de cristais ----------

func _update_lanca(delta: float) -> void:
	if not _ready_to_fire("lanca", delta):
		return
	var target := _nearest(w._player_pos, _st("lanca", "range"))
	if target.is_empty():
		_rearm("lanca", 0.1)
		return
	_rearm("lanca", _st("lanca", "cooldown"))
	var base: float = ((target["pos"] as Vector2) - w._player_pos).angle()
	var n := int(_st("lanca", "count"))
	for i in n:
		var a: float = base + (float(i) - (n - 1) * 0.5) * LANCA_FAN
		_projectiles.append({"pos": w._player_pos, "vel": Vector2.from_angle(a) * LANCA_SPEED, "dmg": _st("lanca", "dmg"),
			"life": _st("lanca", "range") / LANCA_SPEED + 0.3, "pierce": int(_st("lanca", "pierce")), "hit": []})


func _update_projectiles(delta: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var p := _projectiles[i]
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		p["life"] = float(p["life"]) - delta
		var done := float(p["life"]) <= 0.0
		for e in w._enemies:
			if not e["alive"] or (p["hit"] as Array).has(e):
				continue
			if (e["pos"] as Vector2).distance_to(p["pos"]) <= LANCA_HIT + ENEMY_RADIUS:
				_hurt(e, float(p["dmg"]))
				(p["hit"] as Array).append(e)
				if int(p["pierce"]) <= 0:
					done = true
					break
				p["pierce"] = int(p["pierce"]) - 1
		if done:
			_projectiles.remove_at(i)


# ---------- Lâminas orbitais / Saturno ----------

func _blade_positions() -> Array:
	var out: Array = []
	var rings := int(_st("orbital", "rings"))
	var n := int(_st("orbital", "blades"))
	for r in rings:
		var radius := _st("orbital", "radius") * (1.0 if r == 0 else 1.6)
		for i in n:
			var a := float(_ring_angle[r]) + TAU * float(i) / float(n)
			out.append(w._player_pos + Vector2.from_angle(a) * radius)
	return out


func _update_orbital(delta: float) -> void:
	_ring_angle[0] = float(_ring_angle[0]) + _st("orbital", "speed") * delta
	_ring_angle[1] = float(_ring_angle[1]) - _st("orbital", "speed") * delta * 0.8
	for e in w._enemies:
		e["orbit_cd"] = maxf(0.0, float(e["orbit_cd"]) - delta)
	var size := _st("orbital", "size")
	for blade in _blade_positions():
		for e in w._enemies:
			if e["alive"] and float(e["orbit_cd"]) <= 0.0 and (e["pos"] as Vector2).distance_to(blade) <= size + ENEMY_RADIUS:
				e["orbit_cd"] = ORBIT_HIT_COOLDOWN
				_hurt(e, _st("orbital", "dmg"))


# ---------- Raio em cadeia / Tempestade elétrica ----------

func _update_raio(delta: float) -> void:
	if not _ready_to_fire("raio", delta):
		return
	var hit: Array = []
	var fired := false
	for c in int(_st("raio", "chains")):
		fired = _fire_chain(hit, w._player_pos, RAIO_RANGE, int(_st("raio", "jumps")), _st("raio", "jump"), _st("raio", "dmg")) or fired
	_rearm("raio", _st("raio", "cooldown") if fired else 0.2)


# Cadeia elétrica: acerta o mais próximo e salta. "hit" é compartilhada para cadeias não repetirem alvos.
func _fire_chain(hit: Array, origin: Vector2, reach: float, jumps: int, jump_range: float, dmg: float) -> bool:
	var points := PackedVector2Array([origin])
	var from := origin
	var targets: Array = []
	var r := reach
	for j in jumps:
		var t := _nearest(from, r, hit)
		if t.is_empty():
			break
		hit.append(t)
		targets.append(t)
		from = t["pos"]
		points.append(from)
		r = jump_range
	if targets.is_empty():
		return false
	for e in targets:
		_hurt(e, dmg)
	_bolts.append({"points": points, "t": RAIO_FLASH})
	return true


# ---------- Pulso congelante / Zero absoluto ----------

func _update_gelo(delta: float) -> void:
	if not _ready_to_fire("gelo", delta):
		return
	var pos: Vector2 = w._player_pos
	var radius := _st("gelo", "radius")
	var hit := _in_range(pos, radius)
	if hit.is_empty():
		_rearm("gelo", 0.3)
		return
	_rearm("gelo", _st("gelo", "cooldown"))
	_ring(pos, 20.0, radius, 0.55, Color(0.65, 0.92, 1.0), 6.0)
	_burst(pos, Color(0.85, 0.97, 1.0), 18, radius * 1.1, 0.7, 3.5)
	for e in hit:
		_hurt(e, _st("gelo", "dmg"), "gelo")
		if e["alive"]:
			_freeze(e, _st("gelo", "freeze"))


# ---------- Chuva de meteoros / Armagedom ----------

func _update_meteoro(delta: float) -> void:
	if _ready_to_fire("meteoro", delta):
		var area := _st("meteoro", "area")
		var picked: Array = []
		for i in int(_st("meteoro", "count")):
			var p := _densest(METEOR_REACH, area * 1.2, picked)
			if not p.is_finite():
				break
			picked.append(p)
			_meteors.append({"pos": p, "t": METEOR_DELAY + i * 0.18, "area": area, "dmg": _st("meteoro", "dmg"),
				"burn": _st("meteoro", "burn")})
		_rearm("meteoro", _st("meteoro", "cooldown") if not picked.is_empty() else 0.3)
	for i in range(_meteors.size() - 1, -1, -1):
		var m := _meteors[i]
		m["t"] = float(m["t"]) - delta
		if float(m["t"]) > 0.0:
			continue
		var pos: Vector2 = m["pos"]
		var area := float(m["area"])
		_meteors.remove_at(i)
		_ring(pos, 10.0, area * 1.25, 0.4, Color(1.0, 0.6, 0.2), 6.0)
		_burst(pos, Color(1.0, 0.55, 0.15), 22, area * 3.0, 0.7, 4.0)
		_burst(pos, Color(1.0, 0.9, 0.4), 10, area * 2.0, 0.4, 3.0)
		for e in _in_range(pos, area):
			_hurt(e, float(m["dmg"]), "meteoro")
		if float(m["burn"]) > 0.0:
			_zones.append({"pos": pos, "r": area * 0.9, "t": FIRE_TIME, "dur": FIRE_TIME, "dps": float(m["burn"]), "kind": "fogo"})


# ---------- Buraco negro / Singularidade ----------

func _update_buraco(delta: float) -> void:
	if _ready_to_fire("buraco", delta):
		var radius := _st("buraco", "radius")
		var p := _densest(450.0, radius * 0.6, [])
		if p.is_finite():
			_rearm("buraco", _st("buraco", "cooldown"))
			_holes.append({"pos": p, "t": _st("buraco", "duration"), "dur": _st("buraco", "duration"), "radius": radius,
				"pull": _st("buraco", "pull"), "dmg": _st("buraco", "dmg"), "second": _st("buraco", "second")})
			_ring(p, radius, 12.0, 0.4, Color(0.6, 0.3, 1.0), 3.0)
		else:
			_rearm("buraco", 0.4)
	for i in range(_holes.size() - 1, -1, -1):
		var h := _holes[i]
		var pos: Vector2 = h["pos"]
		var radius := float(h["radius"])
		h["t"] = float(h["t"]) - delta
		for e in _in_range(pos, radius):
			var to_center: Vector2 = pos - (e["pos"] as Vector2)
			var d := to_center.length()
			if d < 6.0:
				continue
			var speed := float(h["pull"]) * (0.4 + 0.6 * (1.0 - minf(d / radius, 1.0)))
			if _is_boss(e):
				speed *= BOSS_PULL_RESIST
			e["pos"] = w._clamp_world((e["pos"] as Vector2) + to_center / d * minf(speed * delta, d))
			_search_dirty = true
		if _fx_rng.randf() < 0.6 and _sparks.size() < _particle_cap():
			var a := _fx_rng.randf() * TAU
			_sparks.append({"pos": pos + Vector2.from_angle(a) * radius * 0.9, "vel": Vector2.from_angle(a + PI) * radius * 1.4,
				"t": 0.0, "dur": 0.6, "color": Color(0.7, 0.4, 1.0), "size": 3.0})
		if float(h["t"]) <= 0.0:
			_holes.remove_at(i)
			_explode(pos, radius * 0.8, float(h["dmg"]), Color(0.65, 0.35, 1.0), "buraco")
			if float(h["second"]) > 0.0:
				_blasts.append({"pos": pos, "t": HOLE_BLAST_DELAY, "radius": radius * 1.15, "dmg": float(h["dmg"]) * float(h["second"]),
					"color": Color(0.8, 0.5, 1.0), "src": "buraco"})


func _explode(pos: Vector2, radius: float, mult: float, color: Color, src := "") -> void:
	_ring(pos, 10.0, radius, 0.4, color, 6.0)
	_burst(pos, color, 20, radius * 2.2, 0.6, 3.5)
	for e in _in_range(pos, radius):
		_hurt(e, mult, src)


func _update_blasts(delta: float) -> void:
	for i in range(_blasts.size() - 1, -1, -1):
		_blasts[i]["t"] = float(_blasts[i]["t"]) - delta
		if float(_blasts[i]["t"]) <= 0.0:
			var b := _blasts[i]
			_blasts.remove_at(i)
			_explode(b["pos"], float(b["radius"]), float(b["dmg"]), b["color"], String(b.get("src", "")))


# ---------- Rastro tóxico / Contaminação alienígena ----------

func _update_veneno(_delta: float) -> void:
	var pos: Vector2 = w._player_pos
	if not _trail_last.is_finite():
		_trail_last = pos
	if pos.distance_to(_trail_last) >= TRAIL_STEP:
		_trail_last = pos
		_zones.append({"pos": pos, "r": _st("veneno", "width") * 0.5, "t": _st("veneno", "duration"),
			"dur": _st("veneno", "duration"), "dps": _st("veneno", "dps"), "kind": "veneno"})


# Zonas de dano contínuo (veneno, chamas, poças). Cada criatura toma no máximo um tique por intervalo,
# mesmo dentro de várias zonas sobrepostas: vale a zona mais forte.
func _update_zones(delta: float) -> void:
	for i in range(_zones.size() - 1, -1, -1):
		var z := _zones[i]
		z["t"] = float(z["t"]) - delta
		if float(z["t"]) <= 0.0:
			_zones.remove_at(i)
		elif _rng.randf() < 1.2 * delta:
			var spot: Vector2 = (z["pos"] as Vector2) + Vector2.from_angle(_rng.randf() * TAU) * float(z["r"]) * _rng.randf()
			var fire := String(z["kind"]) == "fogo"
			_sparks.append({"pos": spot, "vel": Vector2(0, -26), "t": 0.0, "dur": 0.7,
				"color": Color(1, 0.6, 0.2) if fire else Color(0.5, 1.0, 0.4), "size": 3.0})
	if _zones.is_empty():
		return
	for e in w._enemies:
		if not e["alive"]:
			continue
		e["zone_cd"] = maxf(0.0, float(e["zone_cd"]) - delta)
		if float(e["zone_cd"]) > 0.0:
			continue
		var best := 0.0
		var kind := ""
		for z in _zones:
			if float(z["dps"]) > best and (e["pos"] as Vector2).distance_to(z["pos"]) <= float(z["r"]) + ENEMY_RADIUS:
				best = float(z["dps"])
				kind = String(z["kind"])
		if best > 0.0:
			e["zone_cd"] = ZONE_TICK
			_hurt(e, best * ZONE_TICK, kind, true)


# ---------- Drone de combate / Esquadrão aéreo ----------

func _update_drone(delta: float) -> void:
	var n := mini(int(_st("drone", "count")), 4)
	while _drones.size() < n:
		_drones.append({"pos": w._player_pos, "cd": _rng.randf_range(0.2, 1.0)})
	for i in _drones.size():
		var d := _drones[i]
		var a := _time * 0.9 + TAU * float(i) / float(maxi(n, 1))
		var slot: Vector2 = w._player_pos + Vector2.from_angle(a) * DRONE_RING
		d["pos"] = (d["pos"] as Vector2).lerp(slot, 1.0 - exp(-DRONE_SPEED * delta))
		d["cd"] = float(d["cd"]) - delta
		if float(d["cd"]) > 0.0:
			continue
		var skip: Array = []
		var fired := false
		for s in int(_st("drone", "shots")):
			var t := _nearest(d["pos"], _st("drone", "range"), skip)
			if t.is_empty():
				t = _nearest(d["pos"], _st("drone", "range"))
			if t.is_empty():
				break
			skip.append(t)
			fired = true
			_hurt(t, _st("drone", "dmg"))
			_tracers.append({"a": (d["pos"] as Vector2) + Vector2(0, -26), "b": t["pos"], "t": 0.12})
		d["cd"] = _st("drone", "interval") if fired else 0.2


# ---------- Escudo energético / Barreira de plasma ----------

func _update_escudo(delta: float) -> void:
	var cap := int(_st("escudo", "charges"))
	if _shield_max == 0:
		_shield_charges = cap
	elif cap > _shield_max and _shield_charges > 0:
		_shield_charges += cap - _shield_max
	_shield_max = cap
	_shield_flash = maxf(0.0, _shield_flash - delta)
	if _shield_charges <= 0:
		_shield_timer -= delta
		if _shield_timer <= 0.0:
			_shield_charges = cap
			_ring(w._player_pos, SHIELD_RADIUS * 1.6, SHIELD_RADIUS, 0.3, Color(0.5, 0.85, 1.0))


# Chamado quando um ataque inimigo vai acertar o explorador. Devolve true se o escudo absorveu.
func absorb_hit() -> bool:
	if not _owned("escudo") or _shield_charges <= 0:
		return false
	_shield_charges -= 1
	_shield_flash = 0.25
	_ring(w._player_pos, SHIELD_RADIUS, SHIELD_RADIUS * 1.8, 0.3, Color(0.6, 0.9, 1.0))
	if _shield_charges <= 0:
		_shield_timer = _st("escudo", "recharge")
		if _st("escudo", "blast") > 0.0:
			var pos: Vector2 = w._player_pos
			_explode(pos, SHIELD_BLAST_RADIUS, _st("escudo", "blast"), Color(0.5, 0.9, 1.0), "escudo")
			for e in _in_range(pos, SHIELD_BLAST_RADIUS):
				_push(e, ((e["pos"] as Vector2) - pos).normalized(), SHIELD_BLAST_PUSH)
	return true


# ---------- Minas de proximidade / Campo minado ----------

func _update_minas(delta: float) -> void:
	if _ready_to_fire("minas", delta):
		_rearm("minas", _st("minas", "interval"))
		for i in int(_st("minas", "count")):
			if _mines.size() >= MINE_CAP:
				break
			var pos: Vector2 = w._player_pos + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(50.0, 150.0)
			_mines.append(_make_mine(pos, _st("minas", "life"), false))
	for i in range(_mines.size() - 1, -1, -1):
		var m := _mines[i]
		m["t"] = float(m["t"]) - delta
		m["arm"] = float(m["arm"]) - delta
		if float(m["t"]) <= 0.0:
			_mines.remove_at(i)
			continue
		if float(m["arm"]) > 0.0:
			continue
		if _nearest(m["pos"], MINE_TRIGGER).is_empty():
			continue
		_mines.remove_at(i)
		_explode(m["pos"], _st("minas", "radius"), _st("minas", "dmg"), Color(1.0, 0.7, 0.3), "minas")
		if not bool(m["secondary"]):
			for k in int(_st("minas", "secondary")):
				var a := _rng.randf() * TAU
				_mines.append(_make_mine((m["pos"] as Vector2) + Vector2.from_angle(a) * 70.0, MINE_SECONDARY_LIFE, true))


func _make_mine(pos: Vector2, life: float, secondary: bool) -> Dictionary:
	return {"pos": pos, "t": life, "arm": MINE_ARM, "secondary": secondary}


# ---------- Erupção de cristais / Cataclismo cristalino ----------

func _update_erupcao(delta: float) -> void:
	if _ready_to_fire("erupcao", delta):
		var cands := _in_range(w._player_pos, ERUPT_REACH)
		if cands.is_empty():
			_rearm("erupcao", 0.3)
		else:
			_rearm("erupcao", _st("erupcao", "cooldown"))
			cands.shuffle()
			for i in mini(int(_st("erupcao", "count")), cands.size()):
				_add_eruption(cands[i]["pos"], ERUPT_DELAY + i * 0.07)
			if _st("erupcao", "sequence") > 0.0:
				var a: float = ((cands[0]["pos"] as Vector2) - w._player_pos).angle()
				for side in 2:
					for k in range(1, ERUPT_LINE_LEN + 1):
						_add_eruption(w._player_pos + Vector2.from_angle(a + PI * side) * ERUPT_LINE_STEP * k, ERUPT_DELAY + k * 0.08)
	for i in range(_eruptions.size() - 1, -1, -1):
		var er := _eruptions[i]
		if float(er["delay"]) > 0.0:
			er["delay"] = float(er["delay"]) - delta
			if float(er["delay"]) <= 0.0:
				_erupt(er)
			continue
		er["age"] = float(er["age"]) + delta
		if float(er["age"]) >= ERUPT_LIFE:
			_eruptions.remove_at(i)


func _add_eruption(pos: Vector2, delay: float) -> void:
	var area := _st("erupcao", "area")
	var spikes: Array = []
	for i in 6:
		spikes.append({"a": _rng.randf() * TAU, "d": _rng.randf_range(0.0, 0.7) * area, "h": _rng.randf_range(34.0, 62.0)})
	_eruptions.append({"pos": w._clamp_world(pos), "delay": delay, "age": 0.0, "area": area, "dmg": _st("erupcao", "dmg"), "spikes": spikes})


func _erupt(er: Dictionary) -> void:
	var pos: Vector2 = er["pos"]
	_burst(pos, Color(0.65, 0.92, 1.0), 12, 200.0, 0.5, 3.0)
	for e in _in_range(pos, float(er["area"])):
		_hurt(e, float(er["dmg"]), "erupcao")
		if e["alive"]:
			e["stun"] = maxf(float(e["stun"]), ERUPT_STUN)  # interrompe o ataque em andamento
			e["swing"] = -1.0


# ---------- Laser rotativo / Aniquilador ----------

func _update_laser(delta: float) -> void:
	if _laser.is_empty():
		if _ready_to_fire("laser", delta):
			if _in_range(w._player_pos, _st("laser", "range") * 1.4).is_empty():
				_rearm("laser", 0.3)
			else:
				_rearm("laser", _st("laser", "cooldown") + _st("laser", "duration"))
				_laser = {"t": 0.0, "dur": _st("laser", "duration"), "a0": _rng.randf() * TAU}
		return
	_laser["t"] = float(_laser["t"]) + delta
	if float(_laser["t"]) >= float(_laser["dur"]):
		_laser = {}
		return
	for e in w._enemies:
		e["laser_cd"] = maxf(0.0, float(e["laser_cd"]) - delta)
	var range_ := _st("laser", "range")
	for dir in _laser_dirs():
		for e in w._enemies:
			if not e["alive"] or float(e["laser_cd"]) > 0.0:
				continue
			var rel: Vector2 = (e["pos"] as Vector2) - w._player_pos
			var along := rel.dot(dir)
			if along < 0.0 or along > range_ + ENEMY_RADIUS:
				continue
			if absf(rel.cross(dir)) <= LASER_WIDTH * 0.5 + ENEMY_RADIUS:
				e["laser_cd"] = LASER_HIT_COOLDOWN
				_hurt(e, _st("laser", "dmg"))


# Direções dos feixes: giram uma volta completa na duração; vários feixes ficam igualmente espaçados.
func _laser_dirs() -> Array:
	var out: Array = []
	if _laser.is_empty():
		return out
	var n := int(_st("laser", "beams"))
	var base := float(_laser["a0"]) + TAU * float(_laser["t"]) / float(_laser["dur"])
	for i in n:
		out.append(Vector2.from_angle(base + TAU * float(i) / float(n)))
	return out


# ---------- Infecção alienígena / Epidemia ----------

func _infect(e: Dictionary) -> void:
	e["infect"] = _st("infeccao", "duration")
	e["inf_dps"] = _st("infeccao", "dps")
	e["inf_cd"] = ZONE_TICK


func _update_infeccao(delta: float) -> void:
	if not _ready_to_fire("infeccao", delta):
		return
	var skip: Array = []
	var done := 0
	for i in int(_st("infeccao", "targets")):
		var t := _nearest(w._player_pos, INFECT_REACH, skip)
		if t.is_empty():
			break
		skip.append(t)
		if float(t["infect"]) <= 0.0:  # nunca acumula duas infecções na mesma criatura
			_infect(t)
			done += 1
	_rearm("infeccao", _st("infeccao", "cooldown") if done > 0 else 0.3)


func _update_infection_ticks(delta: float) -> void:
	if not _owned("infeccao"):
		return
	for e in w._enemies:
		if not e["alive"] or float(e["infect"]) <= 0.0:
			continue
		e["infect"] = float(e["infect"]) - delta
		e["inf_cd"] = float(e["inf_cd"]) - delta
		if float(e["inf_cd"]) <= 0.0:
			e["inf_cd"] = ZONE_TICK
			_hurt(e, float(e["inf_dps"]) * ZONE_TICK, "infeccao", true)
			if _rng.randf() < 0.5:
				_burst(e["pos"], Color(0.6, 1.0, 0.4), 1, 40.0, 0.5, 2.5)


# ---------- Clone espectral / Exército espectral ----------

func _update_clone(delta: float) -> void:
	if _ready_to_fire("clone", delta):
		if _clones.size() >= CLONE_CAP:
			_rearm("clone", 0.5)
		else:
			_rearm("clone", _st("clone", "cooldown"))
			for i in mini(int(_st("clone", "count")), CLONE_CAP - _clones.size()):
				var pos: Vector2 = w._player_pos + Vector2.from_angle(_rng.randf() * TAU) * 50.0
				_clones.append({"pos": pos, "t": _st("clone", "duration"), "facing": w._facing_dir.angle(), "swing": -1.0,
					"cd": 0.3, "step": 0.0, "moving": false})
				_burst(pos, Color(0.6, 0.8, 1.0), 14, 160.0, 0.6)
				_ring(pos, 10.0, 50.0, 0.4, Color(0.6, 0.8, 1.0))
	for i in range(_clones.size() - 1, -1, -1):
		var c := _clones[i]
		c["t"] = float(c["t"]) - delta
		if float(c["t"]) <= 0.0:
			_burst(c["pos"], Color(0.6, 0.8, 1.0), 14, 160.0, 0.6)
			_clones.remove_at(i)
			continue
		_step_clone(c, delta)


func _step_clone(c: Dictionary, delta: float) -> void:
	var pos: Vector2 = c["pos"]
	var target := _nearest(pos, 420.0)
	var goal: Vector2 = pos
	var moving := false
	if not target.is_empty():
		goal = target["pos"]
		var to := goal - pos
		if to.length() > CLONE_REACH * 0.7:
			pos += to.normalized() * CLONE_SPEED * delta
			moving = true
		c["facing"] = lerp_angle(float(c["facing"]), to.angle(), 1.0 - exp(-14.0 * delta))
	elif pos.distance_to(w._player_pos) > 90.0:
		var back: Vector2 = w._player_pos - pos
		pos += back.normalized() * CLONE_SPEED * delta
		c["facing"] = back.angle()
		moving = true
	if moving:
		c["step"] = fposmod(float(c["step"]) + CLONE_SPEED * delta * w.STEP_RATE, TAU)
	else:
		c["step"] = 0.0
	c["moving"] = moving
	c["pos"] = pos
	# Golpe de espada: o dano sai no quadro de impacto, como o do explorador.
	var swing := float(c["swing"])
	if swing >= 0.0:
		var next := swing + delta / CLONE_SWING
		if swing < w.SWORD_IMPACT_PHASE and next >= w.SWORD_IMPACT_PHASE:
			_clone_strike(c)
		c["swing"] = next if next < 1.0 else -1.0
	else:
		c["cd"] = float(c["cd"]) - delta
		if float(c["cd"]) <= 0.0 and not target.is_empty() and pos.distance_to(goal) <= CLONE_REACH:
			c["swing"] = 0.0
			c["cd"] = _st("clone", "interval")


func _clone_strike(c: Dictionary) -> void:
	var pos: Vector2 = c["pos"]
	var dir := Vector2.from_angle(float(c["facing"]))
	for e in _in_range(pos, CLONE_REACH):
		var rel: Vector2 = (e["pos"] as Vector2) - pos
		if rel.length() < 1.0 or dir.dot(rel.normalized()) >= -0.1:
			_hurt(e, _st("clone", "dmg"), "clone")
			_push(e, rel.normalized(), 160.0)


# ---------- Bumerangue de plasma / Foice dimensional ----------

func _update_bumerangue(delta: float) -> void:
	if _ready_to_fire("bumerangue", delta):
		var target := _nearest(w._player_pos, _st("bumerangue", "range") * 1.2)
		if target.is_empty():
			_rearm("bumerangue", 0.2)
		else:
			_rearm("bumerangue", _st("bumerangue", "cooldown"))
			var base: float = ((target["pos"] as Vector2) - w._player_pos).angle()
			var n := int(_st("bumerangue", "count"))
			for i in n:
				var a: float = base + (float(i) - (n - 1) * 0.5) * 0.5
				_boomerangs.append({"pos": w._player_pos, "dir": Vector2.from_angle(a), "phase": 0, "dist": 0.0, "hit": [],
					"range": _st("bumerangue", "range"), "size": _st("bumerangue", "size"), "dmg": _st("bumerangue", "dmg"), "spin": 0.0})
	for i in range(_boomerangs.size() - 1, -1, -1):
		var b := _boomerangs[i]
		b["spin"] = float(b["spin"]) + 18.0 * delta
		if int(b["phase"]) == 0:
			b["pos"] = (b["pos"] as Vector2) + (b["dir"] as Vector2) * BOOMERANG_SPEED * delta
			b["dist"] = float(b["dist"]) + BOOMERANG_SPEED * delta
			if float(b["dist"]) >= float(b["range"]):
				b["phase"] = 1
				(b["hit"] as Array).clear()  # cada criatura pode ser ferida de novo na volta
		else:
			var back: Vector2 = w._player_pos - (b["pos"] as Vector2)
			if back.length() <= 24.0:
				_boomerangs.remove_at(i)
				continue
			b["pos"] = (b["pos"] as Vector2) + back.normalized() * BOOMERANG_SPEED * 1.1 * delta
		for e in w._enemies:
			if e["alive"] and not (b["hit"] as Array).has(e) \
					and (e["pos"] as Vector2).distance_to(b["pos"]) <= float(b["size"]) + ENEMY_RADIUS:
				(b["hit"] as Array).append(e)
				_hurt(e, float(b["dmg"]))


# ---------- Distorção temporal / Ruptura temporal ----------

func _update_tempo(delta: float) -> void:
	if _ready_to_fire("tempo", delta):
		var radius := _st("tempo", "radius")
		if _in_range(w._player_pos, radius + 120.0).is_empty():
			_rearm("tempo", 0.3)
		else:
			_rearm("tempo", _st("tempo", "cooldown"))
			var spots: Array = [w._player_pos]
			for i in int(_st("tempo", "fields")) - 1:
				var p := _densest(TIME_FIELD_REACH, radius, spots)
				spots.append(p if p.is_finite() else w._clamp_world(w._player_pos + Vector2.from_angle(_rng.randf() * TAU) * 200.0))
			for p in spots:
				_fields.append({"pos": p, "t": _st("tempo", "duration"), "dur": _st("tempo", "duration"), "radius": radius,
					"slow": _st("tempo", "slow")})
				_ring(p, radius, radius * 0.4, 0.5, Color(0.75, 0.6, 1.0))
	for i in range(_fields.size() - 1, -1, -1):
		var f := _fields[i]
		f["t"] = float(f["t"]) - delta
		if float(f["t"]) <= 0.0:
			_fields.remove_at(i)
			continue
		for e in _in_range(f["pos"], float(f["radius"])):
			_slow(e, float(f["slow"]), 0.25)


# ---------- Ataque orbital / Canhão planetário ----------

func _update_canhao(delta: float) -> void:
	if _ready_to_fire("canhao", delta):
		var cands := _in_range(w._player_pos, CANNON_REACH)
		if cands.is_empty():
			_rearm("canhao", 0.3)
		else:
			_rearm("canhao", _st("canhao", "cooldown"))
			for i in int(_st("canhao", "shots")):
				_cannon_queue.append({"t": i * CANNON_GAP})
	for i in range(_cannon_queue.size() - 1, -1, -1):
		_cannon_queue[i]["t"] = float(_cannon_queue[i]["t"]) - delta
		if float(_cannon_queue[i]["t"]) > 0.0:
			continue
		_cannon_queue.remove_at(i)
		var target: Dictionary = {}
		for e in _in_range(w._player_pos, CANNON_REACH):  # a criatura com mais vida
			if target.is_empty() or float(e["hp"]) > float(target["hp"]):
				target = e
		if not target.is_empty():
			_strikes.append({"pos": target["pos"], "t": CANNON_DELAY, "area": _st("canhao", "area"), "dmg": _st("canhao", "dmg")})
	for i in range(_strikes.size() - 1, -1, -1):
		var s := _strikes[i]
		s["t"] = float(s["t"]) - delta
		if float(s["t"]) > 0.0:
			continue
		_strikes.remove_at(i)
		var pos: Vector2 = s["pos"]
		var area := float(s["area"])
		_beams.append({"pos": pos, "t": 0.3, "dur": 0.3, "radius": area})
		_ring(pos, 10.0, area * 1.2, 0.4, Color(1.0, 0.5, 0.5), 6.0)
		_burst(pos, Color(1.0, 0.7, 0.6), 22, area * 3.0, 0.6, 3.5)
		for e in _in_range(pos, area):
			var core := (e["pos"] as Vector2).distance_to(pos) <= area * 0.4
			_hurt(e, float(s["dmg"]) * (1.0 if core else CANNON_SPLASH), "canhao")


# ---------- Tornado elemental / Supercélula ----------

func _update_tornado(delta: float) -> void:
	if _ready_to_fire("tornado", delta):
		if _tornados.size() >= TORNADO_CAP:
			_rearm("tornado", 0.5)
		else:
			_rearm("tornado", _st("tornado", "cooldown"))
			for i in mini(int(_st("tornado", "count")), TORNADO_CAP - _tornados.size()):
				var pos: Vector2 = w._clamp_world(w._player_pos + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(120.0, 260.0))
				_tornados.append({"pos": pos, "a": _rng.randf() * TAU, "t": _st("tornado", "duration"), "tick": 0.0, "bolt": 0.0,
					"size": _st("tornado", "size"), "dps": _st("tornado", "dps"), "push": _st("tornado", "push"), "spin": 0.0})
	var super_cell := _lvl("tornado") >= RunData.POWER_MAX_LEVEL
	for i in range(_tornados.size() - 1, -1, -1):
		var t := _tornados[i]
		t["t"] = float(t["t"]) - delta
		if float(t["t"]) <= 0.0:
			_tornados.remove_at(i)
			continue
		t["spin"] = float(t["spin"]) + 9.0 * delta
		t["a"] = float(t["a"]) + _rng.randf_range(-1.6, 1.6) * delta
		var next: Vector2 = (t["pos"] as Vector2) + Vector2.from_angle(float(t["a"])) * TORNADO_SPEED * delta
		if next.x < 100.0 or next.y < 100.0 or next.x > w.WORLD_SIZE.x - 100.0 or next.y > w.WORLD_SIZE.y - 100.0:
			t["a"] = (w.WORLD_SIZE * 0.5 - (t["pos"] as Vector2)).angle()
		else:
			t["pos"] = next
		var size := float(t["size"])
		for e in _in_range(t["pos"], size):
			var rel: Vector2 = (e["pos"] as Vector2) - (t["pos"] as Vector2)
			# Empurra de leve, girando em volta do tornado.
			var swirl := (rel.normalized().rotated(1.2) if rel.length() > 1.0 else Vector2.RIGHT) * float(t["push"]) * delta
			if not _is_boss(e):
				e["pos"] = w._clamp_world((e["pos"] as Vector2) + swirl)
				_search_dirty = true
		t["tick"] = float(t["tick"]) - delta
		if float(t["tick"]) <= 0.0:
			t["tick"] = TORNADO_TICK
			for e in _in_range(t["pos"], size):
				_hurt(e, float(t["dps"]) * TORNADO_TICK, "tornado")
		if super_cell:
			t["bolt"] = float(t["bolt"]) - delta
			if float(t["bolt"]) <= 0.0:
				t["bolt"] = TORNADO_BOLT_GAP
				var target := _nearest(t["pos"], 280.0)
				if not target.is_empty():
					_hurt(target, 1.0, "tornado")
					_bolts.append({"points": PackedVector2Array([(t["pos"] as Vector2) + Vector2(0, -size), target["pos"]]), "t": RAIO_FLASH})


# ---------- Desenho ----------

# Por baixo das criaturas: zonas, minas, marcações no chão, campos e buracos.
func draw_ground(c: CanvasItem) -> void:
	for z in _zones:
		if not w.visible_circle(z["pos"], float(z["r"]) + 8.0):
			continue
		var life := float(z["t"]) / float(z["dur"])
		var fire := String(z["kind"]) == "fogo"
		var col := Color(1.0, 0.45, 0.1) if fire else Color(0.35, 0.8, 0.25)
		c.draw_circle(z["pos"], float(z["r"]), Color(col, 0.4 * minf(1.0, life * 3.0)))
		c.draw_arc(z["pos"], float(z["r"]), 0.0, TAU, 24, Color(col, 0.7 * minf(1.0, life * 3.0)), 2.0)
	for f in _fields:
		if not w.visible_circle(f["pos"], float(f["radius"]) + 8.0):
			continue
		var life := float(f["t"]) / float(f["dur"])
		var r := float(f["radius"])
		c.draw_circle(f["pos"], r, Color(0.6, 0.45, 1.0, 0.12 * minf(1.0, life * 4.0)))
		c.draw_arc(f["pos"], r, _time * 0.8, _time * 0.8 + TAU * 0.8, 40, Color(0.75, 0.6, 1.0, 0.6), 3.0)
		c.draw_arc(f["pos"], r * 0.6, -_time * 1.2, -_time * 1.2 + TAU * 0.6, 30, Color(0.75, 0.6, 1.0, 0.4), 2.0)
	for m in _mines:
		if not w.visible_circle(m["pos"], 24.0):
			continue
		var armed := float(m["arm"]) <= 0.0
		var fade := minf(1.0, float(m["t"]) / 1.5)
		c.draw_circle(m["pos"], 11.0, Color(0.15, 0.15, 0.18, fade))
		c.draw_arc(m["pos"], 11.0, 0.0, TAU, 16, Color(0.6, 0.6, 0.65, fade), 2.0)
		var blink := armed and fposmod(_time * 3.0, 1.0) < 0.5
		c.draw_circle(m["pos"], 4.0, Color(1.0, 0.25, 0.2, fade) if blink else Color(0.4, 0.1, 0.1, fade))
	for mt in _meteors:
		var p: float = 1.0 - clampf(float(mt["t"]) / METEOR_DELAY, 0.0, 1.0)
		var area := float(mt["area"])
		c.draw_circle(mt["pos"], area, Color(1.0, 0.3, 0.1, 0.12 + 0.12 * p))
		c.draw_arc(mt["pos"], area, 0.0, TAU, 32, Color(1.0, 0.45, 0.15, 0.8), 2.5)
		c.draw_arc(mt["pos"], area * (1.0 - p), 0.0, TAU, 32, Color(1.0, 0.8, 0.4, 0.8), 2.0)
	for s in _strikes:
		if not w.visible_circle(s["pos"], float(s["area"]) + 8.0):
			continue
		var p: float = 1.0 - clampf(float(s["t"]) / CANNON_DELAY, 0.0, 1.0)
		var area := float(s["area"])
		c.draw_circle(s["pos"], area, Color(1.0, 0.2, 0.2, 0.1 + 0.15 * p))
		c.draw_arc(s["pos"], area, 0.0, TAU, 32, Color(1.0, 0.35, 0.3, 0.9), 3.0)
		c.draw_arc(s["pos"], area * (1.0 - p * 0.7), 0.0, TAU, 32, Color(1.0, 0.85, 0.8, 0.9), 2.0)
		c.draw_line((s["pos"] as Vector2) + Vector2(-area * 0.5, 0), (s["pos"] as Vector2) + Vector2(area * 0.5, 0), Color(1, 0.4, 0.4, 0.7), 2.0)
		c.draw_line((s["pos"] as Vector2) + Vector2(0, -area * 0.5), (s["pos"] as Vector2) + Vector2(0, area * 0.5), Color(1, 0.4, 0.4, 0.7), 2.0)
	for er in _eruptions:
		_draw_eruption(c, er)
	for h in _holes:
		if not w.visible_circle(h["pos"], float(h["radius"]) + 8.0):
			continue
		var pos: Vector2 = h["pos"]
		var r := float(h["radius"])
		c.draw_circle(pos, r, Color(0.35, 0.15, 0.6, 0.1))
		c.draw_arc(pos, r, _time * 2.0, _time * 2.0 + TAU * 0.7, 40, Color(0.6, 0.35, 1.0, 0.55), 3.0)
		c.draw_arc(pos, r * 0.6, -_time * 3.0, -_time * 3.0 + TAU * 0.6, 30, Color(0.7, 0.45, 1.0, 0.5), 2.0)
		c.draw_circle(pos, 24.0, Color(0.02, 0.0, 0.06))
		c.draw_arc(pos, 24.0, 0.0, TAU, 24, Color(0.75, 0.5, 1.0), 3.0)


func _draw_eruption(c: CanvasItem, er: Dictionary) -> void:
	var pos: Vector2 = er["pos"]
	var area := float(er["area"])
	if not w.visible_circle(pos, area + 90.0):
		return
	if float(er["delay"]) > 0.0:  # aviso antes de brotar
		var p: float = 1.0 - clampf(float(er["delay"]) / ERUPT_DELAY, 0.0, 1.0)
		c.draw_arc(pos, area, 0.0, TAU, 24, Color(0.6, 0.9, 1.0, 0.25 + 0.5 * p), 2.0)
		return
	var age := float(er["age"])
	var grow := clampf(age / 0.1, 0.0, 1.0)                     # surge
	var fade := clampf((ERUPT_LIFE - age) / 0.18, 0.0, 1.0)     # recolhe
	var k := grow * fade
	c.draw_circle(pos, area * grow, Color(0.5, 0.85, 1.0, 0.18 * fade))
	for sp in er["spikes"]:
		var base: Vector2 = pos + Vector2.from_angle(float(sp["a"])) * float(sp["d"])
		var h := float(sp["h"]) * k
		var tri := PackedVector2Array([base + Vector2(-9, 0), base + Vector2(9, 0), base + Vector2(0, -h)])
		c.draw_colored_polygon(tri, Color(0.62, 0.9, 0.98, fade))
		c.draw_polyline(PackedVector2Array([tri[0], tri[2], tri[1]]), Color(0.2, 0.55, 0.7, fade), 2.0)


# Acima das criaturas: projéteis, raios, tornados, lâminas, laser, clones e partículas.
func draw_air(c: CanvasItem) -> void:
	for tor in _tornados:
		_draw_tornado(c, tor)
	for b in _boomerangs:
		_draw_boomerang(c, b)
	for p in _projectiles:
		var pos: Vector2 = p["pos"]
		var dir: Vector2 = (p["vel"] as Vector2).normalized()
		c.draw_circle(pos, LANCA_HIT * 0.6, Color(0.6, 0.9, 1.0, 0.3))
		c.draw_polygon(PackedVector2Array([pos + dir * 14.0, pos + dir.orthogonal() * 4.5 - dir * 8.0, pos - dir.orthogonal() * 4.5 - dir * 8.0]),
			PackedColorArray([Color("#eaffff")]))
	if _owned("orbital"):
		var size := _st("orbital", "size")
		for blade in _blade_positions():
			c.draw_circle(blade, size, Color("#9be7f5"))
			c.draw_circle(blade, size * 0.4, Color("#eaffff"))
	for dir in _laser_dirs():
		var a := minf(1.0, minf(float(_laser["t"]) / 0.15, (float(_laser["dur"]) - float(_laser["t"])) / 0.25))
		var from: Vector2 = w._player_pos + Vector2(0, -40)
		var to: Vector2 = from + dir * _st("laser", "range")
		c.draw_line(from, to, Color(1.0, 0.25, 0.3, 0.3 * a), LASER_WIDTH + 8.0)
		c.draw_line(from, to, Color(1.0, 0.45, 0.45, 0.8 * a), LASER_WIDTH * 0.6)
		c.draw_line(from, to, Color(1, 1, 1, a), 3.0)
		c.draw_circle(to, 6.0 * a, Color(1.0, 0.6, 0.6, a))
	for bolt in _bolts:
		var pts: PackedVector2Array = bolt["points"]
		var alpha := float(bolt["t"]) / RAIO_FLASH
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var normal := (b - a).orthogonal().normalized()
			var zig := PackedVector2Array([a])
			var segments := 2 if w.quality_level <= 1 else 4
			for k in range(1, segments):
				zig.append(a.lerp(b, float(k) / segments) + normal * _fx_rng.randf_range(-10.0, 10.0))
			zig.append(b)
			c.draw_polyline(zig, Color(0.75, 0.85, 1.0, alpha * 0.5), 7.0)
			c.draw_polyline(zig, Color(1, 1, 1, alpha), 2.5)
	for mt in _meteors:
		var p: float = 1.0 - clampf(float(mt["t"]) / METEOR_DELAY, 0.0, 1.0)
		if p > 0.3:
			var q := (p - 0.3) / 0.7
			var from: Vector2 = (mt["pos"] as Vector2) + Vector2(-200, -520)
			var cur := from.lerp(mt["pos"], q * q)
			c.draw_line(cur, cur + Vector2(-60, -150) * (1.0 - q * 0.5), Color(1.0, 0.5, 0.15, 0.55), 10.0)
			c.draw_circle(cur, 15.0, Color(1.0, 0.5, 0.1))
			c.draw_circle(cur, 8.0, Color(1.0, 0.95, 0.6))
	for bm in _beams:
		var a := float(bm["t"]) / float(bm["dur"])
		var r := float(bm["radius"])
		c.draw_rect(Rect2((bm["pos"] as Vector2) + Vector2(-r * 0.5 * a, -900), Vector2(r * a, 900)), Color(1.0, 0.8, 0.75, 0.75 * a))
		c.draw_circle(bm["pos"], r * 0.6, Color(1.0, 0.9, 0.85, 0.6 * a))
	for tr in _tracers:
		var a := float(tr["t"]) / 0.12
		c.draw_line(tr["a"], tr["b"], Color(1.0, 0.95, 0.5, a), 2.5)
	for cl in _clones:
		_draw_clone(c, cl)
	for ring in _rings:
		var t := float(ring["t"]) / float(ring["dur"])
		var radius := lerpf(float(ring["r0"]), float(ring["r1"]), 1.0 - (1.0 - t) * (1.0 - t))
		if not w.visible_circle(ring["pos"], radius + float(ring["width"])):
			continue
		var col: Color = ring["color"]
		c.draw_arc(ring["pos"], radius, 0.0, TAU, 24 if w.quality_level <= 1 else 48, Color(col, 1.0 - t), float(ring["width"]))
	for sp in _sparks:
		if not w.visible_circle(sp["pos"], 12.0):
			continue
		var t := float(sp["t"]) / float(sp["dur"])
		var col: Color = sp["color"]
		c.draw_circle(sp["pos"], float(sp["size"]) * (1.0 - 0.6 * t), Color(col, 1.0 - t))


func _draw_tornado(c: CanvasItem, t: Dictionary) -> void:
	var pos: Vector2 = t["pos"]
	var size := float(t["size"])
	if not w.visible_circle(pos, size * 3.0):
		return
	var fade := minf(1.0, float(t["t"]) / 0.6)
	var super_cell := _lvl("tornado") >= RunData.POWER_MAX_LEVEL
	var col := Color(0.55, 0.5, 0.75) if super_cell else Color(0.78, 0.74, 0.66)
	c.draw_circle(pos + Vector2(0, 6), size * 0.55, Color(0, 0, 0, 0.2 * fade))
	for i in range(0, 7, 2 if w.quality_level <= 1 else 1):
		var y := -float(i) * size * 0.3
		var r := size * (0.3 + 0.1 * i)
		var x := sin(float(t["spin"]) + i * 0.9) * size * 0.14
		var p := pos + Vector2(x, y)
		c.draw_circle(p, r, Color(col, 0.16 * fade))
		c.draw_arc(p, r, float(t["spin"]) * 2.0 + i, float(t["spin"]) * 2.0 + i + TAU * 0.6, 20, Color(col.lightened(0.3), 0.7 * fade), 3.0)


func _draw_boomerang(c: CanvasItem, b: Dictionary) -> void:
	var pos: Vector2 = b["pos"]
	var size := float(b["size"])
	if not w.visible_circle(pos, size * 1.5):
		return
	var huge := _lvl("bumerangue") >= RunData.POWER_MAX_LEVEL
	var col := Color(0.75, 0.45, 1.0) if huge else Color(0.45, 0.95, 0.9)
	var a := float(b["spin"])
	c.draw_circle(pos, size * 1.1, Color(col, 0.18))
	c.draw_arc(pos, size, a, a + PI * 1.2, 16, Color(col, 0.35), size * 0.9)
	c.draw_arc(pos, size, a, a + PI * 1.2, 16, col, size * 0.45)
	c.draw_arc(pos, size, a, a + PI * 1.2, 16, Color(1, 1, 1, 0.9), 2.0)


func _draw_clone(c: CanvasItem, cl: Dictionary) -> void:
	var pos: Vector2 = cl["pos"]
	if not w.visible_circle(pos, 128.0):
		return
	var fade := minf(1.0, float(cl["t"]) / 0.6)
	c.draw_circle(pos, 18.0, Color(0.4, 0.6, 1.0, 0.18 * fade))
	var anim: Dictionary = w._warrior.make_anim(float(cl["step"]), bool(cl["moving"]), float(cl["swing"]))
	w._warrior.draw(c, pos - w._camera, float(cl["facing"]), anim, Color(0.5, 0.75, 1.5, 0.55 * fade))
	c.draw_set_transform(-w._camera)


# Por cima do explorador: escudo e drones.
func draw_over(c: CanvasItem) -> void:
	if _owned("escudo") and _shield_charges > 0:
		var pos: Vector2 = (w._player_pos as Vector2) + Vector2(0, -34)
		var flash := _shield_flash / 0.25
		var plasma := _lvl("escudo") >= RunData.POWER_MAX_LEVEL
		var col := Color(0.8, 0.5, 1.0) if plasma else Color(0.45, 0.85, 1.0)
		c.draw_circle(pos, SHIELD_RADIUS + 14.0, Color(col, 0.10 + 0.25 * flash))
		c.draw_arc(pos, SHIELD_RADIUS + 14.0, 0.0, TAU, 40, Color(col, 0.8), 3.0)
		for i in _shield_charges:
			var a := _time * 1.5 + TAU * float(i) / float(_shield_charges)
			c.draw_circle(pos + Vector2.from_angle(a) * (SHIELD_RADIUS + 14.0), 4.0, Color(1, 1, 1, 0.9))
	for i in _drones.size():
		var d := _drones[i]
		var p: Vector2 = (d["pos"] as Vector2) + Vector2(0, -28.0 + sin(_time * 4.0 + i) * 3.0)
		c.draw_circle((d["pos"] as Vector2) + Vector2(0, 4), 7.0, Color(0, 0, 0, 0.25))
		c.draw_circle(p, 8.0, Color(0.25, 0.28, 0.35))
		c.draw_arc(p, 8.0, 0.0, TAU, 16, Color(0.7, 0.9, 1.0), 2.0)
		c.draw_circle(p, 3.0, Color(1.0, 0.4, 0.3))
		var rot := _time * 20.0 + i
		c.draw_line(p + Vector2.from_angle(rot) * 12.0, p - Vector2.from_angle(rot) * 12.0, Color(0.8, 0.9, 1.0, 0.7), 2.0)
