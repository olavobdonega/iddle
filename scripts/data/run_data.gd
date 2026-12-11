class_name RunData
extends RefCounted

# Dados do roguelike: regras de cada bioma, poderes (escolhidos ao subir de nível com cristais, valem
# só na run) e melhorias permanentes (compradas com orbes, valem em todas as runs).

const FLOOR_COUNT := 5          # biomas planejados no total
const PLAYABLE_BIOMES := 1      # biomas já jogáveis (foco atual: bioma 1)
const BIOME_TIME := 17.0 * 60.0 # duração de cada bioma em segundos (15 a 20 minutos)
const PLAYTEST_TIME := 4.0 * 60.0
const REINFORCEMENT_PROGRESS := 0.2
const WAVE_REWARD_ORBS := 40

# Poderes: ataques extras que disparam sozinhos. A cada nível da run, o jogador escolhe um poder novo
# ou sobe o nível de um que já tem (cada nível aumenta dano e alcance). Somem ao fim da run.
const POWER_MAX_LEVEL := 8
const POWERS := [
	{"id": "onda", "name": "Onda de choque", "desc": "Pulso ao redor do explorador que atinge todas as criaturas perto"},
	{"id": "lanca", "name": "Lança de cristal", "desc": "Dispara contra a criatura mais próxima"},
	{"id": "orbital", "name": "Lâminas orbitais", "desc": "Lâminas giram em volta do explorador e cortam quem encostar"},
	{"id": "raio", "name": "Raio em cadeia", "desc": "Atinge a criatura mais próxima e salta para as vizinhas"},
]
# Oferecida quando todos os poderes já estão no nível máximo.
const HEAL_OPTION := {"id": "heal", "name": "Fôlego", "desc": "Recupera metade da vida máxima"}
const HEAL_FRACTION := 0.5

# Melhorias permanentes compradas com orbes, na base ou na loja durante a run. Valem em todas as runs.
# Custo do próximo nível = "cost" x (nível atual + 1); "max" é o nível máximo.
const UPGRADES := [
	{"id": "force", "name": "Força", "desc": "+1 de Força (mais dano de espada e poderes)", "cost": 15, "max": 10},
	{"id": "vitality", "name": "Vitalidade", "desc": "+10 de vida máxima", "cost": 15, "max": 10},
	{"id": "agility", "name": "Agilidade", "desc": "+1 de defesa contra ataques", "cost": 15, "max": 10},
	{"id": "armor", "name": "Couraça", "desc": "+2 de defesa contra ataques", "cost": 25, "max": 5},
	{"id": "regen", "name": "Regeneração", "desc": "Recupera 0,5 de vida por segundo", "cost": 25, "max": 4},
	{"id": "lifesteal", "name": "Vampirismo", "desc": "Recupera 5 de vida a cada criatura derrotada", "cost": 40, "max": 2},
	{"id": "sword", "name": "Espada veloz", "desc": "+25% de velocidade de ataque da espada", "cost": 30, "max": 6},
	{"id": "reach", "name": "Espada longa", "desc": "+18 de alcance da espada", "cost": 25, "max": 4},
	{"id": "arc", "name": "Arco amplo", "desc": "+15° de abertura no golpe da espada", "cost": 25, "max": 4},
	{"id": "stride", "name": "Passos leves", "desc": "+15% de velocidade de movimento", "cost": 30, "max": 4},
	{"id": "magnet", "name": "Ímã de cristais", "desc": "Coleta cristais e itens de mais longe", "cost": 20, "max": 3},
	{"id": "harvest", "name": "Garimpeiro", "desc": "Cada orbe rende 1 a mais", "cost": 35, "max": 3},
	{"id": "wisdom", "name": "Sabedoria", "desc": "Cada cristal dá 1 de XP a mais", "cost": 60, "max": 2},
]
