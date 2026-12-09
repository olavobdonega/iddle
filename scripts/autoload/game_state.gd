extends Node

# Estado do roguelike. Meta-progressão (fragmentos e melhorias permanentes) é salva;
# a run atual é volátil. Cristais espalhados pelo mapa dão pontos, que são gastos na loja do portal.
# O portal libera quando o bioma acumula pontos suficientes coletados. Criaturas derrotadas
# soltam orbes de XP; cada orbe coletado dá 1 de XP, e ao completar o XP o jogador escolhe uma melhoria.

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
const XP_FIRST := 3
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

# Run atual (não é salva)
var run_active := false
var paused := false
var floor_index := 0
var floors_cleared := 0
var kills := 0
var orbs := 0              # orbes disponíveis para gastar na loja
var portal_progress := 0   # pontos coletados neste bioma (libera o portal)
var biome_time_left: float = RunData.BIOME_TIME
var level := 1
var xp := 0
var xp_need := XP_FIRST
var pending_levels := 0
var run_force := 2
var run_vit := 3
var run_agi := 1
var hp := 30.0
var harvest_bonus := 0     # pontos extras por cristal
var lifesteal := 0.0
var pickup_bonus := 0.0
var speed_bonus := 0.0
var sword_level := 0
var reach_bonus := 0.0      # alcance extra da espada, em pixels
var arc_bonus := 0.0        # abertura extra do golpe, em radianos
var armor := 0.0            # defesa extra contra ataques
var regen := 0.0            # vida recuperada por segundo
var xp_orb_value := 1       # XP por orbe coletado
var owned_abilities: Array[String] = []

var _save_timer := 0.0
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


func portal_open() -> bool:
	return portal_progress >= RunData.PORTAL_TARGET


func time_text() -> String:
	var t := int(maxf(0.0, biome_time_left))
	return "%02d:%02d" % [t / 60, t % 60]


# ---------- Ciclo da run ----------

func start_run() -> void:
	run_active = true
	paused = false
	floor_index = 0
	floors_cleared = 0
	kills = 0
	orbs = int(meta["points"]) * START_ORBS_BONUS
	portal_progress = 0
	biome_time_left = RunData.BIOME_TIME
	level = 1
	xp = 0
	xp_need = XP_FIRST
	pending_levels = 0
	harvest_bonus = 0
	lifesteal = 0.0
	pickup_bonus = 0.0
	speed_bonus = 0.0
	sword_level = 0
	reach_bonus = 0.0
	arc_bonus = 0.0
	armor = 0.0
	regen = 0.0
	xp_orb_value = 1
	owned_abilities.clear()
	run_force = 2 + int(meta["force"])
	run_vit = 3 + int(meta["vitality"])
	run_agi = 1 + int(meta["agility"])
	hp = max_hp()
	runs_played += 1
	run_started.emit()
	floor_changed.emit(floor_index)
	message.emit("Bioma 1: colete %d pontos de cristal para abrir o portal." % RunData.PORTAL_TARGET)
	changed.emit()


func end_run(victory: bool, reason := "") -> void:
	if not run_active:
		return
	run_active = false
	paused = true
	var earned := floors_cleared * 2 + kills / 3
	if victory:
		earned += 5
	fragments += earned
	best_floor = maxi(best_floor, floors_cleared)
	last_summary = {
		"victory": victory,
		"reason": reason,
		"floors": floors_cleared,
		"kills": kills,
		"level": level,
		"earned": earned,
	}
	save_game()
	run_ended.emit(last_summary)
	changed.emit()


# Sai do bioma pelo portal. No bioma 1 isso encerra a run como vitória.
# Os pontos acumulados continuam disponíveis; só o progresso do portal recomeça.
func descend() -> void:
	if not run_active or not paused:
		return
	floors_cleared += 1
	workshop_closed.emit()
	if floor_index + 1 >= RunData.PLAYABLE_BIOMES:
		end_run(true, "vitoria")
		return
	floor_index += 1
	portal_progress = 0
	biome_time_left = RunData.BIOME_TIME
	paused = false
	floor_changed.emit(floor_index)
	message.emit("Você desce para %s." % zone()["name"])
	changed.emit()


func open_workshop() -> void:
	if paused or not run_active:
		return
	paused = true
	workshop_opened.emit()


# ---------- Coleta no mapa ----------

func crystal_value() -> int:
	return 1 + harvest_bonus


func collect_crystal() -> void:
	var was_open := portal_open()
	var value := crystal_value()
	portal_progress += value
	if not was_open and portal_open():
		message.emit("Portal liberado!")
	changed.emit()


func collect_sap() -> void:
	hp = minf(max_hp(), hp + SAP_HEAL)
	changed.emit()


# Orbe: vira moeda para comprar habilidades e também dá XP. Ao completar o nível, o jogador escolhe uma melhoria.
func collect_orb() -> void:
	orbs += 1
	_add_xp(xp_orb_value)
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

func _add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_need:
		xp -= xp_need
		xp_need += 2
		level += 1
		pending_levels += 1
		message.emit("Nível %d! Escolha uma melhoria." % level)
	if pending_levels > 0 and not paused:
		_offer_upgrades()


func _offer_upgrades() -> void:
	paused = true
	var pool: Array = RunData.LEVEL_UPGRADES.duplicate()
	pool.shuffle()
	level_offer.emit(pool.slice(0, 3))


func pick_upgrade(id: String) -> void:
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
			xp_orb_value += 1
	pending_levels -= 1
	if pending_levels > 0:
		_offer_upgrades()
	else:
		paused = false
		level_offer_closed.emit()
	changed.emit()


# ---------- Oficina e loja do portal ----------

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
			end_run(false, "tempo")
			return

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


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
