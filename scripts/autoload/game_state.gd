extends Node

# Estado central do jogo: recursos, atributos, drones, zona atual, ameaças e salvamento.

signal changed
signal message(text: String)

const SAVE_PATH := "user://save.json"
const OFFLINE_CAP_SECONDS := 8.0 * 3600.0   # progresso offline com teto de 8 horas
const DRONE_RATE := 0.5                      # produção base de cada drone por segundo
const SAVE_INTERVAL := 30.0
const THREAT_INTERVAL := 10.0                # a cada quantos segundos a ameaça é checada
const THREAT_CHANCE := 0.35

var resources: Dictionary = {}
var attributes: Dictionary = {"force": 1, "vitality": 1, "agility": 1}
var drones: int = 0
var current_zone: int = 0
var last_exit_unix: float = 0.0

var _save_timer: float = 0.0
var _threat_timer: float = 0.0
var _emit_timer: float = 0.0


func _ready() -> void:
	for zone_data in Catalog.ZONES:
		resources[zone_data["resource"]] = 0.0
	load_game()
	_apply_offline_progress()
	save_game()


# ---------- Atributos e poder ----------

func player_hp() -> float:
	return attributes["vitality"] * 10.0


func player_atk() -> float:
	return attributes["force"] * 2.0


func player_def() -> float:
	return attributes["agility"] * 1.0


func combat_power() -> int:
	return int(player_hp() / 2.0 + player_atk() * 2.0 + player_def() * 3.0)


func attribute_cost(attr: String) -> int:
	return int(10.0 * pow(1.2, int(attributes[attr]) - 1))


func upgrade_attribute(attr: String) -> bool:
	if not spend("scrap", attribute_cost(attr)):
		message.emit("Sucata insuficiente para evoluir %s." % attr)
		return false
	attributes[attr] = int(attributes[attr]) + 1
	message.emit("%s subiu para %d." % [attr, attributes[attr]])
	changed.emit()
	return true


# ---------- Drones ----------

func drone_cost() -> int:
	return int(15.0 * pow(1.15, drones))


func buy_drone() -> bool:
	if not spend("scrap", drone_cost()):
		message.emit("Sucata insuficiente para construir um drone.")
		return false
	drones += 1
	message.emit("Novo drone de coleta ativo.")
	changed.emit()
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
	changed.emit()
	return true


# ---------- Ações ----------

func mine() -> void:
	resources[zone()["resource"]] += float(attributes["force"])
	changed.emit()


func spend(key: String, amount: float) -> bool:
	if float(resources.get(key, 0.0)) < amount:
		return false
	resources[key] -= amount
	return true


# ---------- Loop ----------

func _process(delta: float) -> void:
	if drones > 0:
		resources[zone()["resource"]] += drones * DRONE_RATE * float(zone()["rate"]) * delta

	_threat_timer += delta
	if _threat_timer >= THREAT_INTERVAL:
		_threat_timer = 0.0
		roll_threat()

	_emit_timer += delta
	if _emit_timer >= 0.25:
		_emit_timer = 0.0
		changed.emit()

	_save_timer += delta
	if _save_timer >= SAVE_INTERVAL:
		_save_timer = 0.0
		save_game()


func roll_threat() -> void:
	if drones <= 0 or randf() > THREAT_CHANCE:
		return

	var creatures: Array = zone()["creatures"]
	var enemy: Dictionary = creatures.pick_random()

	if Combat.fight(player_hp(), player_atk(), player_def(), enemy):
		var loot := float(enemy["hp"]) * 0.2 * float(zone()["rate"])
		resources[zone()["resource"]] += loot
		message.emit("Você afastou %s e recuperou %d materiais." % [enemy["name"], int(loot)])
	else:
		drones = maxi(0, drones - 1)
		message.emit("%s destruiu um drone de coleta." % enemy["name"])
	changed.emit()


# ---------- Salvamento ----------

func save_game() -> void:
	var data := {
		"resources": resources,
		"attributes": attributes,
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
	for key in saved_res:
		resources[key] = float(saved_res[key])

	var saved_attr: Dictionary = parsed.get("attributes", {})
	for key in saved_attr:
		attributes[key] = int(saved_attr[key])

	drones = int(parsed.get("drones", 0))
	current_zone = clampi(int(parsed.get("current_zone", 0)), 0, Catalog.ZONES.size() - 1)
	last_exit_unix = float(parsed.get("last_exit_unix", 0.0))


func _apply_offline_progress() -> void:
	if last_exit_unix <= 0.0 or drones <= 0:
		return
	var elapsed := clampf(Time.get_unix_time_from_system() - last_exit_unix, 0.0, OFFLINE_CAP_SECONDS)
	var gained := drones * DRONE_RATE * float(zone()["rate"]) * elapsed
	resources[zone()["resource"]] += gained
	message.emit("Enquanto você esteve fora, os drones coletaram %d materiais." % int(gained))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
