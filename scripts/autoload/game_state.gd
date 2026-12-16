extends Node

# Estado do roguelike. O progresso fica apenas na memória enquanto o jogo estiver aberto.
# O bioma é vencido sobrevivendo até o tempo acabar.
# Criaturas derrotadas soltam cristais (XP da run: cada nível escolhe ou melhora um poder, só nesta run)
# e, às vezes, orbes (guardados entre as runs: compram melhorias da sessão).

signal changed
signal message(text: String)
signal floor_changed(index: int)
signal run_started
signal run_ended(summary: Dictionary)
signal level_offer(options: Array)
signal level_offer_closed
signal workshop_opened
signal workshop_closed

const SAP_HEAL := 15.0
const HP_PER_VIT := 10.0
# XP para subir de nível: XP_BASE + XP_SCALE * (nível - 1)^XP_GROWTH.
# A base controla o ritmo inicial; o termo de crescimento pesa mais nos níveis altos.
const XP_BASE := 12.0
const XP_SCALE := 0.7
const XP_GROWTH := 2.5
const LEVEL_OFFER_GAP := 12.0  # segundos mínimos entre duas telas de melhoria nos níveis altos; extras esperam na fila
const LEVEL_OFFER_GAP_STEP := 2.0  # o intervalo cresce 2 s por nível depois do 3º, até LEVEL_OFFER_GAP
const MAGNET_BONUS := 60.0
const REACH_STEP := 18.0
const ARC_STEP := 45.0     # graus de giro a mais por nível (180° base; 4 níveis = volta completa)
const STRIDE_STEP := 0.15
const ARMOR_STEP := 2.0
const REGEN_STEP := 0.5
const LIFESTEAL_STEP := 0.5
const SWORD_BASE_COOLDOWN := 0.9      # segundos entre golpes da espada, sem melhorias
const SWORD_SPEED_STEP := 0.25        # cada melhoria de espada aumenta a velocidade em 25%

# Progresso da sessão
var dev_enabled := false
var free_shop := false
var invincible := false
var fast_xp := false
var _before_tests: Dictionary = {}

var orbs := 0                       # moeda guardada entre as runs
var best_floor := 0
var runs_played := 0
var upgrades: Dictionary = {}       # id da melhoria da sessão -> nível comprado
var last_summary: Dictionary = {}

# Run atual (não é salva)
var run_active := false
var playtest_run := false
var enemy_tier := 0   # maior nível de inimigo já liberado nesta run
var paused := false
var floor_index := 0
var floors_cleared := 0
var kills := 0
var run_orbs := 0          # orbes coletados nesta run (para o resumo)
var biome_duration: float = RunData.BIOME_TIME
var biome_time_left: float = RunData.BIOME_TIME
var level := 1
var xp := 0
var xp_need := xp_for_level(1)
var pending_levels := 0
var run_force := 2
var run_vit := 3
var run_agi := 1
var hp := 30.0
var harvest_bonus := 0      # orbes extras por orbe coletado
var lifesteal := 0.0
var pickup_bonus := 0.0
var speed_bonus := 0.0
var sword_level := 0
var reach_bonus := 0.0      # alcance extra da espada, em pixels
var arc_bonus := 0.0        # abertura extra do giro da espada, em radianos
var armor := 0.0            # defesa extra contra ataques
var _regen_interval := 0.0
var _regen_elapsed := 0.0
var xp_per_crystal := 1     # XP por cristal coletado
var owned_powers: Dictionary = {}    # id do poder -> nível atual nesta run (1 a POWER_MAX_LEVEL)
var _playtest_backup: Dictionary = {}  # o playtest não muda o progresso: orbes e melhorias voltam no fim

var _offer_cooldown := 0.0
var _emit_timer := 0.0
var _dirty := false             # há mudança a mostrar no HUD (agrupada, para não reconstruir o HUD a cada morte)
var _kill_msg_at := 0           # instante (ms) do último aviso de criatura derrotada


# ---------- Atributos da run ----------

func max_hp() -> float:
	return run_vit * HP_PER_VIT


func player_atk() -> float:
	return run_force * 3.0


func player_def() -> float:
	return run_agi * 1.0 + armor


func zone() -> Dictionary:
	return Catalog.ZONES[floor_index]


func time_text() -> String:
	var t := int(maxf(0.0, biome_time_left))
	return "%02d:%02d" % [t / 60, t % 60]


# ---------- Ciclo da run ----------

func biome_progress() -> float:
	return clampf(1.0 - biome_time_left / biome_duration, 0.0, 1.0)


func start_run(playtest := false) -> void:
	playtest_run = playtest
	enemy_tier = 0
	run_active = true
	paused = false
	floor_index = 0
	floors_cleared = 0
	kills = 0
	run_orbs = 0
	_regen_elapsed = 0.0
	_playtest_backup = {"orbs": orbs, "upgrades": upgrades.duplicate()} if playtest_run else {}
	biome_duration = RunData.PLAYTEST_TIME if playtest_run else RunData.BIOME_TIME
	biome_time_left = biome_duration
	level = 1
	xp = 0
	xp_need = xp_for_level(1)
	pending_levels = 0
	_offer_cooldown = 0.0
	owned_powers.clear()
	_apply_upgrades()
	hp = max_hp()
	if not playtest_run:
		runs_played += 1
	run_started.emit()
	floor_changed.emit(floor_index)
	message.emit("Bioma 1: sobreviva até o tempo acabar. Cristais dão níveis e poderes.")
	changed.emit()


func end_run(victory: bool, reason := "") -> void:
	if not run_active:
		return
	run_active = false
	paused = true
	var summary := {
		"victory": victory,
		"reason": reason,
		"floors": floors_cleared,
		"kills": kills,
		"level": level,
		"orbs": run_orbs,
	}
	if playtest_run:
		orbs = int(_playtest_backup["orbs"])
		upgrades = _playtest_backup["upgrades"]
		_apply_upgrades()
	else:
		best_floor = maxi(best_floor, floors_cleared)
		last_summary = summary
	run_ended.emit(summary)
	changed.emit()


# Abre a loja de melhorias da sessão. Pausa o mundo enquanto ela estiver aberta.
func open_workshop() -> void:
	if paused or not run_active:
		return
	paused = true
	workshop_opened.emit()


# Fecha a loja e volta para a batalha.
func close_workshop() -> void:
	if not run_active or not paused:
		return
	paused = false
	workshop_closed.emit()
	changed.emit()


# ---------- Coleta no mapa ----------

func collect_crystal(value: int = 1) -> void:
	_add_xp((xp_per_crystal + maxi(1, value) - 1) * (10 if fast_xp else 1))
	_dirty = true


func collect_sap() -> void:
	hp = minf(max_hp(), hp + SAP_HEAL)
	changed.emit()


# Orbe: moeda guardada entre as runs, compra melhorias da sessão.
func collect_orb() -> void:
	orbs += 1 + harvest_bonus
	run_orbs += 1 + harvest_bonus
	_dirty = true


# Tempo entre golpes da espada. Cada melhoria de espada deixa a lâmina mais rápida.
func sword_cooldown() -> float:
	return SWORD_BASE_COOLDOWN / (1.0 + SWORD_SPEED_STEP * sword_level)


# Chamado pelo mundo quando um inimigo morre por golpes da espada.
func enemy_killed(enemy: Dictionary) -> void:
	kills += 1
	if lifesteal > 0.0:
		hp = minf(max_hp(), hp + lifesteal)
	# Com poderes as mortes vêm aos montes: o aviso sai no máximo a cada 1,2 s e o HUD é atualizado em grupo.
	var now := Time.get_ticks_msec()
	if now - _kill_msg_at >= 1200:
		_kill_msg_at = now
		message.emit("%s derrotado." % enemy["name"])
	_dirty = true


# Chamado pelo mundo quando um inimigo acerta o explorador por trás ou pelos lados.
func damage_player(amount: float) -> void:
	if invincible or not run_active or paused:
		return
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		end_run(false, "morte")
	changed.emit()


# ---------- Níveis e melhorias da run ----------

func xp_for_level(lvl: int) -> int:
	return maxi(1, roundi(XP_BASE + XP_SCALE * pow(float(lvl - 1), XP_GROWTH)))


func _add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_need:
		xp -= xp_need
		level += 1
		xp_need = xp_for_level(level)
		pending_levels += 1
		message.emit("Nível %d!" % level)
	if pending_levels > 0 and not paused and _offer_cooldown <= 0.0:
		_offer_upgrades()


func _offer_upgrades() -> void:
	paused = true
	var pool := _power_options()
	pool.shuffle()
	if pool.is_empty():
		pool = [RunData.HEAL_OPTION]
	level_offer.emit(pool.slice(0, 3))


func pick_upgrade(id: String) -> void:
	if id.begins_with("power:"):
		var power_id := id.trim_prefix("power:")
		owned_powers[power_id] = int(owned_powers.get(power_id, 0)) + 1
	elif id == RunData.HEAL_OPTION["id"]:
		hp = minf(max_hp(), hp + max_hp() * RunData.HEAL_FRACTION)
	# Uma escolha por vez: se houver mais níveis na fila, a próxima tela espera um intervalo que cresce com o nível.
	pending_levels -= 1
	paused = false
	_offer_cooldown = clampf((level - 3) * LEVEL_OFFER_GAP_STEP, 0.0, LEVEL_OFFER_GAP)
	level_offer_closed.emit()
	changed.emit()


# Escolhas de nível: poderes novos (enquanto houver vaga entre os MAX_POWERS) e o próximo nível dos
# que o jogador já tem. Poderes no nível máximo não aparecem.
func _power_options() -> Array:
	var options: Array = []
	var slots_full := owned_powers.size() >= RunData.MAX_POWERS
	for power in RunData.POWERS:
		var id: String = power["id"]
		var lvl := int(owned_powers.get(id, 0))
		if lvl >= RunData.POWER_MAX_LEVEL or (lvl == 0 and slots_full):
			continue
		var next := lvl + 1
		var title: String
		if lvl == 0:
			title = "%s (novo)" % power["name"]
		elif next >= RunData.POWER_MAX_LEVEL:
			title = "%s → %s (nível %d)" % [power["name"], power["evolved"], next]
		else:
			title = "%s: nível %d" % [power["name"], next]
		options.append({"id": "power:" + id, "name": title, "desc": RunData.power_level_text(id, next)})
	return options


# ---------- Melhorias da sessão ----------

func orb_balance() -> String:
	return "∞" if free_shop else str(orbs)


# O PIN oculta o painel de testes local. Não há autenticação de servidor.
func unlock_tests(pin: String) -> bool:
	if pin != "7391" or run_active or dev_enabled:
		return false
	_before_tests = {"orbs": orbs, "upgrades": upgrades.duplicate()}
	dev_enabled = true
	free_shop = true
	changed.emit()
	return true


func exit_tests() -> void:
	if not dev_enabled or run_active:
		return
	dev_enabled = false
	free_shop = false
	invincible = false
	fast_xp = false
	orbs = _before_tests["orbs"]
	upgrades = _before_tests["upgrades"]
	_before_tests.clear()
	_apply_upgrades()
	hp = max_hp()
	changed.emit()


func test_upgrades(maximize: bool) -> void:
	if not dev_enabled:
		return
	var previous_max := max_hp()
	upgrades.clear()
	if maximize:
		for item in RunData.UPGRADES:
			upgrades[item["id"]] = item["max"]
	_apply_upgrades()
	hp = minf(max_hp(), hp + maxf(0.0, max_hp() - previous_max))
	changed.emit()


func test_level() -> void:
	if dev_enabled and run_active:
		_add_xp(xp_need - xp)
		changed.emit()


func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


func upgrade_cost(id: String) -> int:
	var data := _find_upgrade(id)
	return int(data["cost"]) * (upgrade_level(id) + 1)


func upgrade_maxed(id: String) -> bool:
	return upgrade_level(id) >= int(_find_upgrade(id)["max"])


# Compra o próximo nível de uma melhoria da sessão com orbes. Vale na hora, inclusive no meio da run.
func buy_upgrade(id: String) -> bool:
	var data := _find_upgrade(id)
	if data.is_empty() or upgrade_maxed(id):
		return false
	var cost := upgrade_cost(id)
	if not free_shop and orbs < cost:
		message.emit("Orbes insuficientes para %s." % data["name"])
		return false
	if not free_shop:
		orbs -= cost
	upgrades[id] = upgrade_level(id) + 1
	var old_max := max_hp()
	_apply_upgrades()
	if run_active:
		hp = minf(max_hp(), hp + maxf(0.0, max_hp() - old_max))
	message.emit("%s nível %d!" % [data["name"], upgrade_level(id)])
	changed.emit()
	return true


# Atributos que vêm das melhorias da sessão.
func _apply_upgrades() -> void:
	run_force = 2 + upgrade_level("force")
	run_vit = 3 + upgrade_level("vitality")
	run_agi = 1 + upgrade_level("agility")
	armor = ARMOR_STEP * upgrade_level("armor")
	var regen_level := upgrade_level("regen")
	var interval: float = RunData.REGEN_INTERVALS[regen_level - 1] if regen_level > 0 else 0.0
	if interval != _regen_interval:
		_regen_interval = interval
		_regen_elapsed = 0.0
	lifesteal = LIFESTEAL_STEP * upgrade_level("lifesteal")
	sword_level = upgrade_level("sword")
	reach_bonus = REACH_STEP * upgrade_level("reach")
	arc_bonus = deg_to_rad(ARC_STEP) * upgrade_level("arc")
	speed_bonus = STRIDE_STEP * upgrade_level("stride")
	pickup_bonus = MAGNET_BONUS * upgrade_level("magnet")
	harvest_bonus = upgrade_level("harvest")
	xp_per_crystal = 1 + upgrade_level("wisdom")


func _find_upgrade(id: String) -> Dictionary:
	for upgrade in RunData.UPGRADES:
		if upgrade["id"] == id:
			return upgrade
	return {}


# ---------- Loop ----------

func _process(delta: float) -> void:
	if run_active and not paused:
		biome_time_left -= delta
		if _regen_interval > 0.0:
			_regen_elapsed += delta
			while _regen_elapsed >= _regen_interval:
				_regen_elapsed -= _regen_interval
				hp = minf(max_hp(), hp + REGEN_STEP)
		if biome_time_left <= 0.0:
			biome_time_left = 0.0
			floors_cleared += 1
			end_run(true, "vitoria")
			return
		var tier := mini(RunData.TIER_COUNT - 1, int(biome_progress() * RunData.TIER_COUNT))
		if tier > enemy_tier:
			enemy_tier = tier
			var news := ""
			for c in zone()["creatures"]:
				if int(c.get("tier", 0)) == tier:
					news = str(c["name"])
			orbs += RunData.WAVE_REWARD_ORBS
			run_orbs += RunData.WAVE_REWARD_ORBS
			message.emit("Novo inimigo: %s! +%d orbes." % [news, RunData.WAVE_REWARD_ORBS])
			changed.emit()
		_offer_cooldown -= delta
		if pending_levels > 0 and _offer_cooldown <= 0.0:
			_offer_upgrades()

	_emit_timer += delta
	if _emit_timer >= 0.25 or (_dirty and _emit_timer >= 0.1):
		_emit_timer = 0.0
		_dirty = false
		changed.emit()
