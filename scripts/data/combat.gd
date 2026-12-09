class_name Combat
extends RefCounted

# Combate automático por turnos. Cada lado causa (ataque - defesa), com mínimo de 1.
# Retorna {"won": bool, "hp_left": float}, pois a vida do explorador persiste na run.
static func fight(player_hp: float, player_atk: float, player_def: float, enemy: Dictionary) -> Dictionary:
	var enemy_hp: float = float(enemy["hp"])
	var hp: float = player_hp
	var enemy_atk: float = float(enemy["atk"])
	var enemy_def: float = float(enemy["def"])

	while enemy_hp > 0.0 and hp > 0.0:
		enemy_hp -= maxf(1.0, player_atk - enemy_def)
		if enemy_hp <= 0.0:
			break
		hp -= maxf(1.0, enemy_atk - player_def)

	return {"won": enemy_hp <= 0.0, "hp_left": maxf(0.0, hp)}
