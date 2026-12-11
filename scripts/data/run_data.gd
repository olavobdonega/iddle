class_name RunData
extends RefCounted

# Dados do roguelike: regras de cada bioma, habilidades da loja, melhorias de nível e melhorias permanentes.

const FLOOR_COUNT := 5          # biomas planejados no total
const PLAYABLE_BIOMES := 1      # biomas já jogáveis (foco atual: bioma 1)
const BIOME_TIME := 17.0 * 60.0 # duração de cada bioma em segundos (15 a 20 minutos)
const PLAYTEST_TIME := 4.0 * 60.0
const REINFORCEMENT_PROGRESS := 0.2
const WAVE_REWARD_ORBS := 40
const META_MAX := 5

# Habilidades compradas na loja com orbes (permanentes durante a run).
const ABILITIES := [
	{"id": "magnet", "name": "Imã de cristais", "cost": 40, "desc": "Coleta cristais e itens de mais longe"},
	{"id": "plating", "name": "Carapaça", "cost": 60, "desc": "+2 de Agilidade nesta run"},
	{"id": "blade", "name": "Lâmina afiada", "cost": 60, "desc": "+2 de Força nesta run"},
	{"id": "engine", "name": "Motor auxiliar", "cost": 50, "desc": "+25% de velocidade de movimento"},
]

# Melhorias oferecidas nas escolhas de 3 cartas ao subir de nível.
# "max" limita quantas vezes a mesma melhoria pode ser escolhida numa run (sem "max" = sem limite).
const LEVEL_UPGRADES := [
	{"id": "force", "name": "Força +1", "desc": "+1 de Força nesta run"},
	{"id": "vitality", "name": "Vitalidade +1", "desc": "+10 de vida máxima e cura de 10"},
	{"id": "agility", "name": "Agilidade +1", "desc": "+1 de Agilidade nesta run"},
	{"id": "harvest", "name": "Garimpeiro", "desc": "Cada orbe rende 1 a mais", "max": 3},
	{"id": "lifesteal", "name": "Vampirismo", "desc": "Recupera 5 de vida a cada criatura derrotada", "max": 2},
	{"id": "sword", "name": "Espada veloz", "desc": "+25% de velocidade de ataque da espada", "max": 6},
	{"id": "reach", "name": "Espada longa", "desc": "+18 de alcance da espada", "max": 4},
	{"id": "arc", "name": "Arco amplo", "desc": "+15° de abertura no golpe da espada", "max": 4},
	{"id": "stride", "name": "Passos leves", "desc": "+15% de velocidade de movimento", "max": 4},
	{"id": "armor", "name": "Couraça", "desc": "+2 de defesa contra ataques"},
	{"id": "regen", "name": "Regeneração", "desc": "Recupera 0,5 de vida por segundo", "max": 4},
	{"id": "wisdom", "name": "Sabedoria", "desc": "Cada cristal dá 1 de XP a mais", "max": 1},
]

# Poderes vendidos na loja: ataques extras que disparam sozinhos. Depois de comprados, sobem de nível
# pelas escolhas de melhoria (cada nível aumenta dano e alcance).
const POWER_MAX_LEVEL := 5
const POWERS := [
	{"id": "onda", "name": "Onda de choque", "cost": 50, "desc": "Pulso ao redor do explorador que atinge todas as criaturas perto"},
	{"id": "lanca", "name": "Lança de cristal", "cost": 60, "desc": "Dispara contra a criatura mais próxima"},
	{"id": "orbital", "name": "Lâminas orbitais", "cost": 70, "desc": "Lâminas giram em volta do explorador e cortam quem encostar"},
]

# Melhorias permanentes compradas com fragmentos entre as runs.
const META_UPGRADES := [
	{"id": "force", "name": "Força inicial", "desc": "+1 de Força em toda run"},
	{"id": "vitality", "name": "Vida inicial", "desc": "+10 de vida em toda run"},
	{"id": "agility", "name": "Agilidade inicial", "desc": "+1 de Agilidade em toda run"},
	{"id": "points", "name": "Orbes iniciais", "desc": "+30 orbes no início da run"},
]
