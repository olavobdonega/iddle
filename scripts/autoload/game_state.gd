extends Node

# Estado do roguelike. Meta-progressão (fragmentos e melhorias permanentes) é salva;
# a run atual é volátil. O bioma é vencido sobrevivendo até o tempo acabar.
# Criaturas derrotadas soltam cristais (que dão XP da run) e, às vezes, orbes (moeda da loja).

signal changed
signal message(text: String)
signal floor_changed(index: int)
signal run_started
signal run_ended(summary: Dictionary)
signal level_offer(options: Array)
signal level_offer_closed
signal workshop_opened
signal workshop_closed

const SAVE_PATH := "user://save.json"
const SAVE_INTERVAL := 30.0
const REPAIR_COST := 25
const REPAIR_HP := 30.0
const SAP_HEAL := 15.0
const HP_PER_VIT := 10.0
# XP para subir de nível: XP_BASE + XP_SCALE * (nível - 1)^XP_GROWTH (6, 7, 9, 15, 25 ... 152 no 10, 950 no 20).
# Os primeiros níveis são baratos; depois, mais inimigos dão mais cristais, mas cada nível pede bem mais.
const XP_BASE := 6.0
const XP_SCALE := 0.6
const XP_GROWTH := 2.5
const LEVEL_OFFER_GAP := 12.0  # segundos mínimos entre duas telas de melhoria nos níveis altos; extras esperam na fila
const LEVEL_OFFER_GAP_STEP := 2.0  # o intervalo cresce 2 s por nível depois do 3º, até LEVEL_OFFER_GAP
const FRAGMENT_KILLS := 40  # criaturas derrotadas por fragmento ganho
const META_BASE_COST := 2
const START_ORBS_BONUS := 30
const ENGINE_BONUS := 0.25
const MAGNET_BONUS := 60.0
const SWORD_BASE_COOLDOWN := 0.9      # segundos entre golpes da espada, sem melhorias
const SWORD_SPEED_STEP := 0.25        # cada melhoria de espada aumenta a velocidade em 25%

# Meta-progressão (salva)
var fragments := 0
var best_floor := 0
var runs_played := 0
var meta: Dictionary = {"force": 0, "vitality": 0, "agility": 0, "points": 0}
var last_summary: Dictionary = {}
var unlocked_powers: Array[String] = []  # poderes comprados na loja: ficam com o jogador em todas as runs

# Run atual (não é salva)
var run_active := false
var playtest_run := false
var wave_reward_claimed := false
var paused := false
var floor_index := 0
var floors_cleared := 0
var kills := 0
var orbs := 0              # moeda para comprar habilidades e reparar na loja
var biome_duration: float = RunData.BIOME_TIME
var biome_time_left: float = RunData.BIOME_TIME
var level := 1
var xp := 0
var xp_need := 6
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
var arc_bonus := 0.0        # abertura extra do golpe, em radianos
var armor := 0.0            # defesa extra contra ataques
var regen := 0.0            # vida recuperada por segundo
var xp_per_crystal := 1     # XP por cristal coletado
var owned_abilities: Array[String] = []
var upgrade_counts: Dictionary = {}  # quantas vezes cada melhoria de nível foi escolhida nesta run
var owned_powers: Dictionary = {}    # id do poder -> nível atual nesta run (1 a POWER_MAX_LEVEL)

var _save_timer := 0.0
var _offer_cooldown := 0.0
var _emit_timer := 0.0


func _ready() -> void:
	load_game()
	save_game()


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
	wave_reward_claimed = false
	run_active = true
	paused = false
	floor_index = 0
	floors_cleared = 0
	kills = 0
	orbs = int(meta["points"]) * START_ORBS_BONUS
	biome_duration = RunData.PLAYTEST_TIME if playtest_run else RunData.BIOME_TIME
	biome_time_left = biome_duration
	level = 1
	xp = 0
	xp_need = xp_for_level(1)
	pending_levels = 0
	_offer_cooldown = 0.0
	harvest_bonus = 0
	lifesteal = 0.0
	pickup_bonus = 0.0
	speed_bonus = 0.0
	sword_level = 0
	reach_bonus = 0.0
	arc_bonus = 0.0
	armor = 0.0
	regen = 0.0
	xp_per_crystal = 1
	owned_abilities.clear()
	upgrade_counts.clear()
	# Poderes comprados em runs anteriores voltam no nível 1; os níveis sobem de novo durante a run.
	owned_powers.clear()
	for id in unlocked_powers:
		owned_powers[id] = 1
	run_force = 2 + int(meta["force"])
	run_vit = 3 + int(meta["vitality"])
	run_agi = 1 + int(meta["agility"])
	hp = max_hp()
	if not playtest_run:
		runs_played += 1
	run_started.emit()
	floor_changed.emit(floor_index)
	message.emit("Bioma 1: sobreviva até o tempo acabar. Cristais dão XP.")
	changed.emit()


func end_run(victory: bool, reason := "") -> void:
	if not run_active:
		return
	run_active = false
	paused = true
	var earned := floors_cleared * 2 + kills / FRAGMENT_KILLS
	if victory:
		earned += 5
	if playtest_run:
		earned = 0
	var summary := {
		"victory": victory,
		"reason": reason,
		"floors": floors_cleared,
		"kills": kills,
		"level": level,
		"earned": earned,
	}
	if not playtest_run:
		fragments += earned
		best_floor = maxi(best_floor, floors_cleared)
		last_summary = summary
		save_game()
	run_ended.emit(summary)
	changed.emit()


# Abre a loja de habilidades. Pausa o mundo enquanto ela estiver aberta.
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

func collect_crystal() -> void:
	_add_xp(xp_per_crystal)
	changed.emit()


func collect_sap() -> void:
	hp = minf(max_hp(), hp + SAP_HEAL)
	changed.emit()


# Orbe: moeda para comprar habilidades na loja.
func collect_orb() -> void:
	orbs += 1 + harvest_bonus
	changed.emit()


# Tempo entre golpes da espada. Cada melhoria de espada deixa a lâmina mais rápida.
func sword_cooldown() -> float:
	return SWORD_BASE_COOLDOWN / (1.0 + SWORD_SPEED_STEP * sword_level)


# Chamado pelo mundo quando um inimigo morre por golpes da espada.
func enemy_killed(enemy: Dictionary) -> void:
	kills += 1
	if lifesteal > 0.0:
		hp = minf(max_hp(), hp + lifesteal)
	message.emit("%s derrotado." % enemy["name"])
	changed.emit()


# Chamado pelo mundo quando um inimigo acerta o explorador por trás ou pelos lados.
func damage_player(amount: float) -> void:
	if not run_active or paused:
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
	# Melhorias que já atingiram o limite de escolhas saem do sorteio.
	var pool: Array = RunData.LEVEL_UPGRADES.filter(func(u: Dictionary) -> bool:
		return int(upgrade_counts.get(u["id"], 0)) < int(u.get("max", 999)))
	pool.append_array(_power_upgrade_options())
	pool.shuffle()
	level_offer.emit(pool.slice(0, 3))


func pick_upgrade(id: String) -> void:
	if id.begins_with("power:"):
		var power_id := id.trim_prefix("power:")
		owned_powers[power_id] = int(owned_powers.get(power_id, 0)) + 1
	else:
		upgrade_counts[id] = int(upgrade_counts.get(id, 0)) + 1
		_apply_upgrade(id)
	# Uma escolha por vez: se houver mais níveis na fila, a próxima tela espera um intervalo que cresce com o nível.
	pending_levels -= 1
	paused = false
	_offer_cooldown = clampf((level - 3) * LEVEL_OFFER_GAP_STEP, 0.0, LEVEL_OFFER_GAP)
	level_offer_closed.emit()
	changed.emit()


func _apply_upgrade(id: String) -> void:
	match id:
		"force":
			run_force += 1
		"vitality":
			run_vit += 1
			hp = minf(max_hp(), hp + HP_PER_VIT)
		"agility":
			run_agi += 1
		"harvest":
			harvest_bonus += 1
		"lifesteal":
			lifesteal += 5.0
		"sword":
			sword_level += 1
		"reach":
			reach_bonus += 18.0
		"arc":
			arc_bonus += deg_to_rad(15.0)
		"stride":
			speed_bonus += 0.15
		"armor":
			armor += 2.0
		"regen":
			regen += 0.5
		"wisdom":
			xp_per_crystal += 1


# Poderes já comprados aparecem nas escolhas de nível, até o nível máximo.
func _power_upgrade_options() -> Array:
	var options: Array = []
	for power in RunData.POWERS:
		var id: String = power["id"]
		if not owned_powers.has(id):
			continue
		var level := int(owned_powers[id])
		if level >= RunData.POWER_MAX_LEVEL:
			continue
		options.append({
			"id": "power:" + id,
			"name": "%s: nível %d" % [power["name"], level + 1],
			"desc": "Aumenta dano e alcance de %s" % String(power["name"]).to_lower(),
		})
	return options


# ---------- Loja de habilidades ----------

func buy_ability(id: String) -> bool:
	var data := _find_ability(id)
	if data.is_empty() or owned_abilities.has(id):
		return false
	var cost := int(data["cost"])
	if orbs < cost:
		message.emit("Orbes insuficientes para %s." % data["name"])
		return false
	orbs -= cost
	owned_abilities.append(id)
	match id:
		"magnet":
			pickup_bonus += MAGNET_BONUS
		"plating":
			run_agi += 2
		"blade":
			run_force += 2
		"engine":
			speed_bonus += ENGINE_BONUS
	message.emit("%s adquirido!" % data["name"])
	changed.emit()
	return true


# Compra um poder novo com orbes. Poderes já comprados sobem de nível nas escolhas de melhoria.
func buy_power(id: String) -> bool:
	var data := _find_power(id)
	if data.is_empty() or unlocked_powers.has(id):
		return false
	var cost := int(data["cost"])
	if orbs < cost:
		message.emit("Orbes insuficientes para %s." % data["name"])
		return false
	orbs -= cost
	owned_powers[id] = 1
	unlocked_powers.append(id)
	save_game()
	message.emit("%s adquirido! Fica com você nas próximas runs." % data["name"])
	changed.emit()
	return true


func _find_power(id: String) -> Dictionary:
	for power in RunData.POWERS:
		if power["id"] == id:
			return power
	return {}


func _find_ability(id: String) -> Dictionary:
	for ability in RunData.ABILITIES:
		if ability["id"] == id:
			return ability
	return {}


func repair() -> bool:
	if orbs < REPAIR_COST:
		message.emit("Orbes insuficientes para reparar.")
		return false
	orbs -= REPAIR_COST
	hp = minf(max_hp(), hp + REPAIR_HP)
	changed.emit()
	return true


# ---------- Meta-progressão ----------

func meta_cost(id: String) -> int:
	return META_BASE_COST + int(meta[id])


func buy_meta(id: String) -> bool:
	if int(meta[id]) >= RunData.META_MAX:
		return false
	var cost := meta_cost(id)
	if fragments < cost:
		message.emit("Fragmentos insuficientes (precisa de %d)." % cost)
		return false
	fragments -= cost
	meta[id] = int(meta[id]) + 1
	save_game()
	changed.emit()
	return true


# ---------- Loop ----------

func _process(delta: float) -> void:
	if run_active and not paused:
		biome_time_left -= delta
		hp = minf(max_hp(), hp + regen * delta)
		if biome_time_left <= 0.0:
			biome_time_left = 0.0
			floors_cleared += 1
			end_run(true, "vitoria")
			return
		if not wave_reward_claimed and biome_progress() >= RunData.REINFORCEMENT_PROGRESS:
			wave_reward_claimed = true
			orbs += RunData.WAVE_REWARD_ORBS
			message.emit("Primeira onda sobrevivida! +%d orbes. Reforços a caminho." % RunData.WAVE_REWARD_ORBS)
			changed.emit()
		_offer_cooldown -= delta
		if pending_levels > 0 and _offer_cooldown <= 0.0:
			_offer_upgrades()

	_emit_timer += delta
	if _emit_timer >= 0.25:
		_emit_timer = 0.0
		changed.emit()

	_save_timer += delta
	if _save_timer >= SAVE_INTERVAL:
		_save_timer = 0.0
		save_game()


# ---------- Salvamento (só meta-progressão) ----------

func save_game() -> void:
	var data := {
		"fragments": fragments,
		"best_floor": best_floor,
		"runs_played": runs_played,
		"meta": meta,
		"last_summary": last_summary,
		"powers": unlocked_powers,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	fragments = int(parsed.get("fragments", 0))
	best_floor = int(parsed.get("best_floor", 0))
	runs_played = int(parsed.get("runs_played", 0))

	# Mantém só as chaves atuais da meta-progressão; chaves antigas de saves anteriores são ignoradas.
	var saved_meta: Dictionary = parsed.get("meta", {})
	for key in meta.keys():
		meta[key] = int(saved_meta.get(key, meta[key]))

	var saved_last: Dictionary = parsed.get("last_summary", {})
	last_summary = saved_last

	unlocked_powers.clear()
	for id in parsed.get("powers", []):
		if not _find_power(String(id)).is_empty() and not unlocked_powers.has(String(id)):
			unlocked_powers.append(String(id))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
