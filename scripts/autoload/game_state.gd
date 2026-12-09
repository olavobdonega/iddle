extends Node

# Estado central: sucata, pontos, atributos, itens criados, drones, zonas, combate e salvamento.

signal changed
signal message(text: String)
signal zone_changed(index: int)

const SAVE_PATH := "user://save.json"
const OFFLINE_CAP_SECONDS := 8.0 * 3600.0   # progresso offline com teto de 8 horas
const DRONE_RATE := 0.5                      # sucata por segundo de cada drone (antes da taxa da zona)
const SAVE_INTERVAL := 30.0
const CRAFT_GROWTH := 1.5                    # cada item do mesmo tipo custa mais
const DEATH_LOSS := 0.1                      # fração da sucata perdida ao ser derrotado
const ATTR_KEYS := ["force", "vitality", "agility"]

var resources: Dictionary = {"scrap": 0.0}
var attributes: Dictionary = {"force": 1, "vitality": 1, "agility": 1}   # níveis evoluídos com pontos
var gear: Dictionary = {"force": 0, "vitality": 0, "agility": 0}        # bônus dos itens criados
var crafted: Dictionary = {}                                            # id da receita -> quantidade
var points: int = 0
var drones: int = 0
var current_zone: int = 0
var last_exit_unix: float = 0.0

var _save_timer := 0.0
var _emit_timer := 0.0


func _ready() -> void:
	load_game()
	_apply_offline_progress()
	save_game()


# ---------- Atributos e poder ----------

func total_attr(attr: String) -> int:
	return int(attributes[attr]) + int(gear[attr])


func player_hp() -> float:
	return total_attr("vitality") * 10.0


func player_atk() -> float:
	return total_attr("force") * 2.0


func player_def() -> float:
	return total_attr("agility") * 1.0


func combat_power() -> int:
	return int(player_hp() / 2.0 + player_atk() * 2.0 + player_def() * 3.0)


# ---------- Evolução (gasta pontos) ----------

func evolve_cost(attr: String) -> int:
	return int(attributes[attr])


func evolve(attr: String) -> bool:
	var cost := evolve_cost(attr)
	if points < cost:
		message.emit("Pontos insuficientes para evoluir.")
		return false
	points -= cost
	attributes[attr] = int(attributes[attr]) + 1
	message.emit("%s subiu para %d." % [Recipes.ATTR_NAMES[attr], attributes[attr]])
	changed.emit()
	return true


# ---------- Criação (gasta sucata) ----------

func craft_cost(recipe: Dictionary) -> int:
	return int(float(recipe["cost"]) * pow(CRAFT_GROWTH, int(crafted.get(recipe["id"], 0))))


func craft(recipe_id: String) -> bool:
	var recipe := _find_recipe(recipe_id)
	if recipe.is_empty():
		return false
	if not spend(craft_cost(recipe)):
		message.emit("Sucata insuficiente para criar %s." % recipe["name"])
		return false

	crafted[recipe_id] = int(crafted.get(recipe_id, 0)) + 1
	var attr := str(recipe["attr"])
	if attr != "":
		gear[attr] = int(gear[attr]) + int(recipe["bonus"])
	if recipe_id == "drone":
		drones += 1
	message.emit("%s criado!" % recipe["name"])
	changed.emit()
	return true


func _find_recipe(recipe_id: String) -> Dictionary:
	for recipe in Recipes.RECIPES:
		if recipe["id"] == recipe_id:
			return recipe
	return {}


func spend(amount: float) -> bool:
	if float(resources["scrap"]) < amount:
		return false
	resources["scrap"] = float(resources["scrap"]) - amount
	return true


# ---------- Zonas ----------

func zone() -> Dictionary:
	return Catalog.ZONES[current_zone]


func can_enter(index: int) -> bool:
	if index < 0 or index >= Catalog.ZONES.size():
		return false
	return combat_power() >= int(Catalog.ZONES[index]["required_cp"])


func enter_zone(index: int) -> bool:
	if not can_enter(index):
		message.emit("Poder insuficiente. Evolua seu personagem antes de entrar.")
		return false
	current_zone = index
	message.emit("Você entrou em %s." % zone()["name"])
	zone_changed.emit(index)
	changed.emit()
	return true


# ---------- Ações no mundo ----------

func collect_scrap() -> void:
	var amount := total_attr("force") * float(zone()["rate"])
	resources["scrap"] = float(resources["scrap"]) + amount
	changed.emit()


# Resolve um combate automático. Vitória dá ponto e sucata; derrota custa parte da sucata.
func resolve_fight(enemy: Dictionary) -> bool:
	var won := Combat.fight(player_hp(), player_atk(), player_def(), enemy)
	if won:
		points += 1
		var loot := float(enemy["hp"]) * 0.2 * float(zone()["rate"])
		resources["scrap"] = float(resources["scrap"]) + loot
		message.emit("Você derrotou %s: +1 ponto e +%d sucata." % [enemy["name"], int(loot)])
	else:
		var lost := float(resources["scrap"]) * DEATH_LOSS
		resources["scrap"] = float(resources["scrap"]) - lost
		message.emit("%s te derrotou. Você perdeu %d sucata." % [enemy["name"], int(lost)])
	changed.emit()
	return won


# ---------- Loop ----------

func _process(delta: float) -> void:
	if drones > 0:
		resources["scrap"] = float(resources["scrap"]) + drones * DRONE_RATE * float(zone()["rate"]) * delta

	_emit_timer += delta
	if _emit_timer >= 0.25:
		_emit_timer = 0.0
		changed.emit()

	_save_timer += delta
	if _save_timer >= SAVE_INTERVAL:
		_save_timer = 0.0
		save_game()


# ---------- Salvamento ----------

func save_game() -> void:
	var data := {
		"resources": resources,
		"attributes": attributes,
		"gear": gear,
		"crafted": crafted,
		"points": points,
		"drones": drones,
		"current_zone": current_zone,
		"last_exit_unix": Time.get_unix_time_from_system(),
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

	var saved_res: Dictionary = parsed.get("resources", {})
	resources["scrap"] = float(saved_res.get("scrap", 0.0))

	var saved_attr: Dictionary = parsed.get("attributes", {})
	for key in saved_attr:
		attributes[key] = int(saved_attr[key])

	var saved_gear: Dictionary = parsed.get("gear", {})
	for key in saved_gear:
		gear[key] = int(saved_gear[key])

	var saved_crafted: Dictionary = parsed.get("crafted", {})
	crafted = saved_crafted

	points = int(parsed.get("points", 0))
	drones = int(parsed.get("drones", 0))
	current_zone = clampi(int(parsed.get("current_zone", 0)), 0, Catalog.ZONES.size() - 1)
	last_exit_unix = float(parsed.get("last_exit_unix", 0.0))


func _apply_offline_progress() -> void:
	if last_exit_unix <= 0.0 or drones <= 0:
		return
	var elapsed := clampf(Time.get_unix_time_from_system() - last_exit_unix, 0.0, OFFLINE_CAP_SECONDS)
	var gained := drones * DRONE_RATE * float(zone()["rate"]) * elapsed
	resources["scrap"] = float(resources["scrap"]) + gained
	message.emit("Enquanto você esteve fora, os drones coletaram %d sucata." % int(gained))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
