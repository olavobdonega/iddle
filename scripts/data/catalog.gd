class_name Catalog
extends RefCounted

# Dados das zonas (biomas) do planeta Orin Kappa.
# Prototipo: criaturas em dicionario. Depois podem virar Resource (CreatureData).
const ZONES := [
	{
		"name": "Planície de chegada",
		"resource": "pontos",
		"label": "Pontos",
		"rate": 1.0,
		"required_cp": 0,
		"creatures": [
			# "tier": a cada 5 min (1/4 da run) chega um inimigo novo. Os já liberados continuam nascendo.
			{"tier": 0, "name": "Rastejante jovem", "hp": 5, "atk": 3, "def": 0, "sprite": "crawler", "scale": 0.82},
			{"tier": 0, "name": "Rastejante", "hp": 5, "atk": 4, "def": 1, "sprite": "crawler"},
			{"tier": 1, "name": "Rastejante blindado", "hp": 12, "atk": 6, "def": 2, "sprite": "crawler", "scale": 1.15, "tint": Color(0.8, 0.88, 1.0)},
			{"tier": 2, "name": "Rastejante veloz", "hp": 8, "atk": 5, "def": 1, "sprite": "crawler", "scale": 0.9, "speed_mul": 1.25, "tint": Color(0.7, 1.3, 0.6)},
			{"tier": 3, "name": "Rastejante colosso", "hp": 40, "atk": 10, "def": 3, "sprite": "crawler", "scale": 1.5, "speed_mul": 0.85, "tint": Color(1.35, 0.7, 0.65)},
		],
	},
	{
		"name": "Floresta bioluminescente",
		"resource": "fiber",
		"label": "Fibra",
		"rate": 1.6,
		"required_cp": 30,
		"creatures": [
			{"name": "Predador veloz", "hp": 30, "atk": 6, "def": 2},
			{"name": "Lagarta-esporo", "hp": 35, "atk": 4, "def": 4},
		],
	},
	{
		"name": "Deserto de cristal",
		"resource": "crystal",
		"label": "Cristal",
		"rate": 2.5,
		"required_cp": 70,
		"creatures": [
			{"name": "Construto de cristal", "hp": 60, "atk": 9, "def": 6},
			{"name": "Espreitador de areia", "hp": 50, "atk": 10, "def": 3},
		],
	},
	{
		"name": "Pântano tóxico",
		"resource": "compound",
		"label": "Composto",
		"rate": 3.5,
		"required_cp": 130,
		"creatures": [
			{"name": "Serpente venenosa", "hp": 80, "atk": 13, "def": 5},
			{"name": "Sanguessuga gigante", "hp": 100, "atk": 11, "def": 7},
		],
	},
	{
		"name": "Núcleo vulcânico",
		"resource": "energy",
		"label": "Energia",
		"rate": 5.0,
		"required_cp": 220,
		"creatures": [
			{"name": "Salamandra ígnea", "hp": 120, "atk": 20, "def": 8},
			{"name": "Entidade de magma", "hp": 150, "atk": 18, "def": 10},
		],
	},
]
