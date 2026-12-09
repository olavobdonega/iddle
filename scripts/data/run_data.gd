class_name RunData
extends RefCounted

# Dados do roguelike: chefes por bioma, melhorias ao subir de nível e melhorias permanentes.

const FLOOR_COUNT := 5
const META_MAX := 5

const BOSSES := [
	{"name": "Guardião de sucata", "hp": 45, "atk": 3, "def": 1},
	{"name": "Matriarca da floresta", "hp": 90, "atk": 6, "def": 2},
	{"name": "Colosso de cristal", "hp": 150, "atk": 8, "def": 4},
	{"name": "Hidra do pântano", "hp": 220, "atk": 11, "def": 6},
	{"name": "Coração do vulcão", "hp": 320, "atk": 14, "def": 8},
]

const LEVEL_UPGRADES := [
	{"id": "force", "name": "Força +1", "desc": "+1 de Força nesta run"},
	{"id": "vitality", "name": "Vitalidade +1", "desc": "+10 de vida máxima e cura de 10"},
	{"id": "agility", "name": "Agilidade +1", "desc": "+1 de Agilidade nesta run"},
	{"id": "harvest", "name": "Coleta +25%", "desc": "Mais sucata por vitória e por drone"},
	{"id": "drone", "name": "Drone extra", "desc": "Um drone coletor a mais"},
	{"id": "lifesteal", "name": "Vampirismo", "desc": "Recupera 5 de vida a cada vitória"},
]

const META_UPGRADES := [
	{"id": "force", "name": "Força inicial", "desc": "+1 de Força em toda run"},
	{"id": "vitality", "name": "Vida inicial", "desc": "+10 de vida em toda run"},
	{"id": "agility", "name": "Agilidade inicial", "desc": "+1 de Agilidade em toda run"},
	{"id": "scrap", "name": "Sucata inicial", "desc": "+30 de sucata no início da run"},
]
