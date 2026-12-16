class_name RunData
extends RefCounted

# Dados do roguelike: regras de cada bioma, poderes (escolhidos ao subir de nível com cristais, valem
# só na run) e melhorias da sessão (compradas com orbes, valem em todas as runs).
# Todo o balanceamento dos poderes está em POWER_STATS.

const FLOOR_COUNT := 5          # biomas planejados no total
const PLAYABLE_BIOMES := 1      # biomas já jogáveis (foco atual: bioma 1)
const BIOME_TIME := 20.0 * 60.0 # duração de cada bioma em segundos
const PLAYTEST_TIME := 4.0 * 60.0
const TIER_COUNT := 4          # a cada 1/4 da run (5 min nos 20 min) chega um inimigo novo
const WAVE_REWARD_ORBS := 5
const REGEN_INTERVALS := [2.0, 1.5, 1.0, 0.5]

# Poderes: ataques automáticos. A cada nível da run, o jogador escolhe um poder novo (até MAX_POWERS
# diferentes) ou sobe o nível de um que já tem (até POWER_MAX_LEVEL). Somem quando a run acaba.
# No nível máximo o poder se transforma: troca de nome e de funcionamento ("evolved").
const POWER_MAX_LEVEL := 8
const MAX_POWERS := 6
const POWERS := [
	{"id": "onda", "name": "Onda de choque", "short": "Onda", "evolved": "Terremoto",
		"desc": "Pulso ao redor do explorador que fere e afasta as criaturas perto",
		"evolved_desc": "libera três ondas de choque consecutivas"},
	{"id": "lanca", "name": "Lança de cristal", "short": "Lança", "evolved": "Barragem de cristais",
		"desc": "Dispara lanças contra a criatura mais próxima",
		"evolved_desc": "dispara várias lanças que atravessam tudo"},
	{"id": "orbital", "name": "Lâminas orbitais", "short": "Lâminas", "evolved": "Saturno",
		"desc": "Lâminas giram em volta do explorador e cortam quem encostar",
		"evolved_desc": "cria dois anéis de lâminas girando em sentidos opostos"},
	{"id": "raio", "name": "Raio em cadeia", "short": "Raio", "evolved": "Tempestade elétrica",
		"desc": "Atinge a criatura mais próxima e salta para as vizinhas",
		"evolved_desc": "muitos saltos e duas cadeias independentes"},
	{"id": "gelo", "name": "Pulso congelante", "short": "Gelo", "evolved": "Zero absoluto",
		"desc": "Onda de gelo que congela as criaturas próximas (chefes só ficam lentos)",
		"evolved_desc": "criaturas congeladas explodem em gelo ao morrer"},
	{"id": "meteoro", "name": "Chuva de meteoros", "short": "Meteoros", "evolved": "Armagedom",
		"desc": "Meteoros caem onde há mais criaturas juntas",
		"evolved_desc": "os meteoros deixam o chão em chamas"},
	{"id": "buraco", "name": "Buraco negro", "short": "Buraco", "evolved": "Singularidade",
		"desc": "Atrai as criaturas por 2 segundos e explode (chefes resistem à atração)",
		"evolved_desc": "atração muito maior e uma segunda explosão"},
	{"id": "veneno", "name": "Rastro tóxico", "short": "Veneno", "evolved": "Contaminação alienígena",
		"desc": "Deixa uma trilha venenosa por onde o explorador passa",
		"evolved_desc": "quem morre envenenado deixa uma poça tóxica"},
	{"id": "drone", "name": "Drone de combate", "short": "Drone", "evolved": "Esquadrão aéreo",
		"desc": "Um drone acompanha o explorador e atira nas criaturas",
		"evolved_desc": "quatro drones com disparos duplos"},
	{"id": "escudo", "name": "Escudo energético", "short": "Escudo", "evolved": "Barreira de plasma",
		"desc": "Barreira que absorve ataques; recarrega depois de perder todas as cargas",
		"evolved_desc": "três cargas e uma explosão ao perder a última"},
	{"id": "minas", "name": "Minas de proximidade", "short": "Minas", "evolved": "Campo minado",
		"desc": "Planta minas que explodem quando uma criatura chega perto",
		"evolved_desc": "cada mina gera duas minas menores ao explodir"},
	{"id": "erupcao", "name": "Erupção de cristais", "short": "Erupção", "evolved": "Cataclismo cristalino",
		"desc": "Cristais brotam do chão sob as criaturas, ferindo e interrompendo ataques",
		"evolved_desc": "fileiras de erupções cortam o cenário"},
	{"id": "laser", "name": "Laser rotativo", "short": "Laser", "evolved": "Aniquilador",
		"desc": "Um feixe gira ao redor do explorador atravessando as criaturas",
		"evolved_desc": "quatro feixes, em pares de direções opostas"},
	{"id": "infeccao", "name": "Infecção alienígena", "short": "Infecção", "evolved": "Epidemia",
		"desc": "Infecta criaturas; ao morrer, elas passam a infecção adiante",
		"evolved_desc": "a infecção se espalha por uma área enorme"},
	{"id": "clone", "name": "Clone espectral", "short": "Clone", "evolved": "Exército espectral",
		"desc": "Uma cópia translúcida do explorador persegue e golpeia criaturas",
		"evolved_desc": "até três clones ao mesmo tempo"},
	{"id": "bumerangue", "name": "Bumerangue de plasma", "short": "Bumerangue", "evolved": "Foice dimensional",
		"desc": "Lâmina que atravessa criaturas e volta, ferindo na ida e na volta",
		"evolved_desc": "várias lâminas gigantes perfurantes"},
	{"id": "tempo", "name": "Distorção temporal", "short": "Tempo", "evolved": "Ruptura temporal",
		"desc": "Campo que deixa criaturas mais lentas no movimento e no ataque",
		"evolved_desc": "três campos com lentidão de até 70%"},
	{"id": "canhao", "name": "Ataque orbital", "short": "Canhão", "evolved": "Canhão planetário",
		"desc": "Feixe do céu sobre a criatura com mais vida, com dano em área",
		"evolved_desc": "três impactos consecutivos"},
	{"id": "tornado", "name": "Tornado elemental", "short": "Tornado", "evolved": "Supercélula",
		"desc": "Tornados vagam pelo cenário ferindo e empurrando criaturas",
		"evolved_desc": "tornados enormes que soltam descargas elétricas"},
]

# Números de cada poder, um valor por nível (nível 1 primeiro, nível 8 por último).
# Dano ("dmg", "dps", ...) é multiplicador do ataque do explorador (Força x 3). Tempos em segundos,
# distâncias em pixels. Chaves de efeito exclusivo do nível 8 ("shatter", "burn", ...) são 0 antes dele.
const POWER_STATS := {
	"onda": {"cooldown": [3.0, 3.0, 3.0, 2.5, 2.5, 2.5, 2.5, 2.5], "dmg": [1.0, 1.3, 1.3, 1.3, 1.3, 1.7, 1.7, 1.9],
		"radius": [120, 120, 150, 150, 150, 150, 185, 200], "push": [0, 0, 0, 0, 240, 240, 240, 320],
		"waves": [1, 1, 1, 1, 1, 1, 1, 3]},
	"lanca": {"cooldown": [1.1, 1.1, 1.1, 1.1, 1.1, 0.9, 0.9, 0.9], "dmg": [1.25, 1.6, 1.6, 1.6, 1.6, 2.0, 2.0, 2.2],
		"range": [320, 320, 400, 400, 400, 400, 460, 500], "count": [1, 1, 1, 2, 2, 2, 3, 5],
		"pierce": [0, 0, 0, 0, 1, 1, 2, 99]},
	"orbital": {"dmg": [0.65, 0.85, 0.85, 0.85, 1.0, 1.0, 1.2, 1.3], "blades": [2, 2, 2, 3, 3, 3, 4, 4],
		"size": [10, 10, 12, 12, 12, 14, 14, 16], "speed": [2.6, 2.6, 2.6, 2.6, 3.2, 3.2, 3.6, 3.8],
		"radius": [74, 74, 74, 84, 84, 92, 92, 96], "rings": [1, 1, 1, 1, 1, 1, 1, 2]},
	"raio": {"cooldown": [2.0, 2.0, 2.0, 1.7, 1.7, 1.7, 1.4, 1.4], "dmg": [0.85, 1.1, 1.1, 1.1, 1.1, 1.4, 1.4, 1.5],
		"jumps": [3, 3, 4, 4, 5, 5, 6, 9], "jump": [140, 140, 140, 170, 170, 190, 190, 210],
		"chains": [1, 1, 1, 1, 1, 1, 1, 2]},
	"gelo": {"cooldown": [6.0, 6.0, 6.0, 5.0, 5.0, 5.0, 4.5, 4.5], "dmg": [0.4, 0.6, 0.6, 0.6, 0.6, 0.9, 0.9, 1.0],
		"radius": [130, 130, 160, 160, 160, 160, 195, 215], "freeze": [1.0, 1.0, 1.3, 1.3, 1.5, 1.5, 2.0, 2.2],
		"shatter": [0, 0, 0, 0, 0, 0, 0, 1.6]},
	"meteoro": {"cooldown": [5.0, 5.0, 5.0, 4.2, 4.2, 4.2, 3.6, 3.6], "dmg": [1.6, 2.0, 2.0, 2.0, 2.0, 2.6, 2.6, 2.8],
		"area": [60, 60, 80, 80, 80, 80, 100, 110], "count": [1, 1, 1, 1, 2, 2, 3, 4],
		"burn": [0, 0, 0, 0, 0, 0, 0, 0.9]},
	"buraco": {"cooldown": [12.0, 12.0, 12.0, 10.0, 10.0, 10.0, 8.5, 8.5], "dmg": [2.0, 2.0, 2.5, 2.5, 2.5, 3.2, 3.2, 3.5],
		"radius": [150, 150, 190, 190, 190, 190, 230, 260], "pull": [160, 200, 200, 200, 200, 260, 260, 380],
		"duration": [2.0, 2.0, 2.0, 2.0, 2.4, 2.4, 2.8, 3.0], "second": [0, 0, 0, 0, 0, 0, 0, 0.7]},
	"veneno": {"dps": [0.5, 0.7, 0.7, 0.7, 0.7, 1.0, 1.0, 1.1], "width": [26, 26, 36, 36, 36, 46, 46, 56],
		"duration": [3.0, 3.0, 3.0, 3.5, 4.0, 4.0, 5.0, 5.0], "puddle": [0, 0, 0, 0, 0, 0, 0, 1]},
	"drone": {"dmg": [1.0, 1.2, 1.2, 1.2, 1.2, 1.5, 1.5, 1.7], "range": [260, 260, 320, 320, 320, 320, 380, 420],
		"interval": [1.5, 1.5, 1.5, 1.5, 1.2, 1.2, 1.0, 0.9], "count": [1, 1, 1, 2, 2, 3, 3, 4],
		"shots": [1, 1, 1, 1, 1, 1, 1, 2]},
	"escudo": {"charges": [1, 1, 2, 2, 2, 3, 3, 3], "recharge": [20.0, 17.0, 17.0, 14.0, 12.0, 12.0, 11.0, 10.0],
		"blast": [0, 0, 0, 0, 0, 0, 0, 3.0]},
	"minas": {"interval": [4.0, 4.0, 4.0, 3.4, 3.4, 3.0, 2.6, 2.6], "dmg": [1.5, 1.9, 1.9, 1.9, 1.9, 2.4, 2.4, 2.6],
		"radius": [70, 70, 80, 90, 90, 90, 110, 110], "count": [1, 1, 1, 1, 2, 2, 3, 3],
		"life": [12, 12, 12, 12, 12, 12, 12, 12], "secondary": [0, 0, 0, 0, 0, 0, 0, 2]},
	"erupcao": {"cooldown": [5.0, 5.0, 5.0, 4.2, 4.2, 4.2, 3.6, 3.6], "dmg": [1.2, 1.5, 1.5, 1.5, 1.5, 2.0, 2.0, 2.2],
		"area": [45, 45, 60, 60, 60, 60, 75, 80], "count": [3, 3, 3, 4, 5, 5, 6, 6],
		"sequence": [0, 0, 0, 0, 0, 0, 0, 1]},
	"laser": {"cooldown": [8.0, 8.0, 8.0, 6.5, 6.5, 6.5, 5.5, 5.5], "dmg": [0.9, 1.2, 1.2, 1.2, 1.2, 1.6, 1.6, 1.8],
		"range": [200, 200, 240, 240, 240, 240, 290, 320], "duration": [2.0, 2.0, 2.0, 2.0, 2.4, 2.4, 2.8, 3.0],
		"beams": [1, 1, 1, 1, 2, 2, 2, 4]},
	"infeccao": {"cooldown": [4.0, 4.0, 4.0, 3.5, 3.5, 3.5, 3.0, 3.0], "dps": [0.35, 0.5, 0.5, 0.5, 0.5, 0.7, 0.7, 0.8],
		"duration": [5.0, 5.0, 5.0, 6.0, 6.0, 7.0, 7.0, 8.0], "spread": [90, 90, 110, 110, 110, 110, 140, 200],
		"targets": [1, 1, 1, 1, 2, 2, 3, 4], "chain": [2, 2, 2, 2, 2, 3, 3, 6]},
	"clone": {"cooldown": [15.0, 15.0, 15.0, 12.0, 12.0, 12.0, 10.0, 10.0], "dmg": [0.8, 1.1, 1.1, 1.1, 1.1, 1.4, 1.4, 1.6],
		"interval": [0.9, 0.9, 0.9, 0.7, 0.7, 0.7, 0.6, 0.55], "duration": [5.0, 5.0, 6.0, 6.0, 6.0, 7.0, 8.0, 8.0],
		"count": [1, 1, 1, 1, 2, 2, 2, 3]},
	"bumerangue": {"cooldown": [3.0, 3.0, 3.0, 2.6, 2.6, 2.6, 2.2, 2.2], "dmg": [1.0, 1.3, 1.3, 1.3, 1.3, 1.7, 1.7, 1.9],
		"range": [260, 260, 320, 320, 320, 320, 380, 420], "size": [14, 14, 14, 18, 18, 22, 22, 28],
		"count": [1, 1, 1, 1, 2, 2, 3, 4]},
	"tempo": {"cooldown": [10.0, 10.0, 10.0, 8.5, 8.5, 8.5, 7.0, 7.0], "duration": [3.0, 3.0, 3.5, 3.5, 3.5, 4.0, 4.5, 5.0],
		"radius": [130, 130, 160, 160, 160, 160, 190, 200], "slow": [0.30, 0.35, 0.35, 0.40, 0.45, 0.50, 0.55, 0.70],
		"fields": [1, 1, 1, 1, 1, 1, 1, 3]},
	"canhao": {"cooldown": [10.0, 10.0, 10.0, 8.5, 8.5, 8.5, 7.0, 7.0], "dmg": [3.0, 3.8, 3.8, 3.8, 3.8, 4.8, 4.8, 5.0],
		"area": [70, 70, 90, 90, 90, 90, 110, 120], "shots": [1, 1, 1, 1, 2, 2, 2, 3]},
	"tornado": {"cooldown": [6.0, 6.0, 6.0, 5.0, 5.0, 5.0, 4.5, 4.5], "dps": [0.9, 1.1, 1.1, 1.1, 1.1, 1.5, 1.5, 1.7],
		"duration": [5.0, 5.0, 5.0, 6.0, 6.0, 7.0, 7.0, 7.0], "count": [1, 1, 1, 1, 2, 2, 3, 3],
		"size": [40, 40, 55, 55, 55, 55, 65, 80], "push": [60, 60, 60, 90, 90, 120, 120, 150]},
}

# Nome mostrado de cada atributo nas descrições de evolução; chaves fora desta lista são efeitos do nível 8.
const STAT_LABELS := {
	"cooldown": "Recarga", "interval": "Intervalo", "recharge": "Recarga", "duration": "Duração", "freeze": "Congelamento",
	"dmg": "Dano", "dps": "Dano", "radius": "Alcance", "range": "Alcance", "area": "Área", "width": "Largura",
	"size": "Tamanho", "push": "Repulsão", "pull": "Atração", "slow": "Lentidão", "spread": "Alcance de transmissão",
	"jump": "Distância entre alvos", "speed": "Rotação", "count": "Quantidade", "blades": "Lâminas",
	"jumps": "Saltos", "chains": "Cadeias", "pierce": "Perfuração", "charges": "Cargas", "beams": "Feixes",
	"targets": "Infectados", "chain": "Propagação", "fields": "Campos", "shots": "Disparos", "waves": "Ondas",
	"rings": "Anéis",
}
const TIME_STATS := ["cooldown", "interval", "recharge", "duration", "freeze"]
const MULT_STATS := ["dmg", "dps"]


static func power_data(id: String) -> Dictionary:
	for power in POWERS:
		if power["id"] == id:
			return power
	return {}


# Valor de um atributo do poder no nível dado (1 a 8).
static func power_stat(id: String, key: String, level: int) -> float:
	var values: Array = POWER_STATS[id][key]
	return float(values[clampi(level, 1, values.size()) - 1])


# Nome do poder no nível: o nome evoluído no nível máximo.
static func power_name(id: String, level: int) -> String:
	var data := power_data(id)
	return String(data["evolved"] if level >= POWER_MAX_LEVEL else data["name"])


# O que muda ao chegar neste nível, escrito a partir das tabelas (mudanças principais, no máximo 3).
static func power_level_text(id: String, level: int) -> String:
	var data := power_data(id)
	if level <= 1:
		return String(data["desc"])
	var parts: Array[String] = []
	for key in STAT_LABELS.keys():
		if not POWER_STATS[id].has(key):
			continue
		var before := power_stat(id, key, level - 1)
		var after := power_stat(id, key, level)
		if is_equal_approx(before, after):
			continue
		var label: String = STAT_LABELS[key]
		if MULT_STATS.has(key):
			parts.append("%s +%d%%" % [label, roundi((after / before - 1.0) * 100.0)])
		elif TIME_STATS.has(key):
			parts.append("%s %s s → %s s" % [label, _num(before), _num(after)])
		elif key == "slow":
			parts.append("%s %d%% → %d%%" % [label, roundi(before * 100.0), roundi(after * 100.0)])
		else:
			parts.append("%s %s → %s" % [label, _num(before), _num(after)])
	var text := ", ".join(parts.slice(0, 3))
	if level >= POWER_MAX_LEVEL:
		text = "Transformação: %s%s" % [data["evolved_desc"], "" if text == "" else ". " + text]
	return text


static func _num(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v).replace(".", ",")


# Oferecida quando todos os poderes já estão no nível máximo.
const HEAL_OPTION := {"id": "heal", "name": "Fôlego", "desc": "Recupera metade da vida máxima"}
const HEAL_FRACTION := 0.5

# Melhorias da sessão compradas com orbes, na base ou na loja durante a run. Valem em todas as runs.
# Custo do próximo nível = "cost" x (nível atual + 1); "max" é o nível máximo.
const UPGRADES := [
	{"id": "force", "name": "Força", "desc": "+1 de Força (mais dano de espada e poderes)", "cost": 15, "max": 10},
	{"id": "vitality", "name": "Vitalidade", "desc": "+10 de vida máxima", "cost": 15, "max": 10},
	{"id": "agility", "name": "Agilidade", "desc": "+1 de defesa contra ataques", "cost": 15, "max": 10},
	{"id": "armor", "name": "Couraça", "desc": "+2 de defesa contra ataques", "cost": 25, "max": 5},
	{"id": "regen", "name": "Regeneração", "desc": "Recupera 0,5 de vida a cada 2 s. Cada nível seguinte reduz o intervalo em 0,5 s.", "cost": 25, "max": 4},
	{"id": "lifesteal", "name": "Vampirismo", "desc": "Recupera 0,5 de vida por nível a cada abate (máximo de 1)", "cost": 40, "max": 2},
	{"id": "sword", "name": "Espada veloz", "desc": "+25% de velocidade de ataque da espada", "cost": 30, "max": 6},
	{"id": "reach", "name": "Espada longa", "desc": "+18 de alcance da espada", "cost": 25, "max": 4},
	{"id": "arc", "name": "Arco amplo", "desc": "+45° no giro da espada (4 níveis = volta completa)", "cost": 25, "max": 4},
	{"id": "stride", "name": "Passos leves", "desc": "+15% de velocidade de movimento", "cost": 30, "max": 4},
	{"id": "magnet", "name": "Ímã de cristais", "desc": "Coleta cristais e itens de mais longe", "cost": 20, "max": 3},
	{"id": "harvest", "name": "Garimpeiro", "desc": "Cada orbe rende 1 a mais", "cost": 35, "max": 3},
	{"id": "wisdom", "name": "Sabedoria", "desc": "Cada cristal dá 1 de XP a mais", "cost": 60, "max": 2},
]
