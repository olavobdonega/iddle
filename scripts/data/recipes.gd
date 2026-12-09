class_name Recipes
extends RefCounted

# Receitas de criação, nomes dos atributos e cores do protótipo.
# "attr" e "bonus" definem o bônus permanente que o item dá; drone tem attr vazio.

const RECIPES := [
	{"id": "pick", "name": "Picareta reforçada", "cost": 60, "attr": "force", "bonus": 1},
	{"id": "armor", "name": "Armadura de placas", "cost": 90, "attr": "agility", "bonus": 1},
	{"id": "helmet", "name": "Elmo reforçado", "cost": 90, "attr": "vitality", "bonus": 1},
	{"id": "drone", "name": "Drone de coleta", "cost": 15, "attr": "", "bonus": 0},
]

const ATTR_NAMES := {"force": "Força", "vitality": "Vitalidade", "agility": "Agilidade"}

const ZONE_COLORS := ["#3b3a2f", "#1d3b2a", "#2f3e5c", "#2e3a2a", "#4a1f1a"]
const CREATURE_COLORS := ["#c9a227", "#6bbf59", "#7fb3e0", "#8e5ea2", "#e0572f"]
