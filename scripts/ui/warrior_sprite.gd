extends RefCounted

# Guerreiro de oito direções. Parado e andando usam warrior_walk.png; o golpe usa warrior_attack.png.
# Cada folha tem 8 linhas (direções, na ordem de HAND_OFFSET) x 7 quadros. A espada e o rastro
# já estão desenhados nos quadros, então nada é desenhado por cima. O quadro 3 do ataque é o impacto.

const WALK_ATLAS := preload("res://assets/sprites/warrior_walk.png")
const ATTACK_ATLAS := preload("res://assets/sprites/warrior_attack.png")
const CELL := Vector2(248.0, 288.0)     # tamanho de cada quadro nas duas folhas
const FEET := Vector2(124.0, 250.0)     # ponto dos pés dentro de cada quadro
const FRAMES := 7
const DRAW_SCALE := 0.47

# Área varrida pelo rastro no quadro de impacto (quadro 3), medida na folha de ataque para cada direção.
# Centro na cintura; ângulos relativos à direção em que o guerreiro olha; raio em pixels da folha.
const SWING_CENTER := Vector2(0, -65)
const SWING_FROM := [-89, -56, -35, 0, -64, -137, -100, -67]
const SWING_TO := [134, 170, 141, 138, 171, 98, 62, 99]
const SWING_RADIUS := [104, 98, 113, 117, 113, 105, 123, 121]
const IMPACT_FRAME := 3

# Caminhada
const WALK_FRAME_SPAN := 0.05           # abaixo disso o guerreiro está parado e mostra o primeiro quadro


func pose_index(facing: float) -> int:
	return posmod(2 - roundi(facing / (PI / 4.0)), 8)


# Estado da animação passado pelo mundo a cada quadro:
#   step    fase da passada (radianos), avança com a distância percorrida
#   stride  0 parado, 1 andando (suavizado para entrar e sair da caminhada sem tranco)
#   swing   fase do golpe (0 a 1), ou -1 sem golpe
static func make_anim(step: float, stride: float, swing: float) -> Dictionary:
	return {"step": step, "stride": stride, "swing": swing}


# Direção (em radianos) da pose usada para desenhar quem olha para "facing": a arte tem só 8 direções.
func pose_angle(facing: float) -> float:
	return deg_to_rad((2 - pose_index(facing)) * 45.0)


# Setor de acerto do golpe, em pixels de tela: centro relativo aos pés, raio e ângulos absolutos.
func swing_sector(facing: float) -> Dictionary:
	var pose := pose_index(facing)
	var base := pose_angle(facing)
	return {
		"center": SWING_CENTER * DRAW_SCALE,
		"radius": float(SWING_RADIUS[pose]) * DRAW_SCALE,
		"from": base + deg_to_rad(SWING_FROM[pose]),
		"to": base + deg_to_rad(SWING_TO[pose]),
	}


func is_impact_frame(swing: float) -> bool:
	return swing >= 0.0 and _attack_frame(swing) == IMPACT_FRAME


func draw(canvas: CanvasItem, feet: Vector2, facing: float, anim: Dictionary, tint: Color) -> void:
	var pose := pose_index(facing)
	var swing := float(anim["swing"])
	if swing >= 0.0:
		_draw_frame(canvas, ATTACK_ATLAS, feet, pose, _attack_frame(swing), tint)
	else:
		_draw_frame(canvas, WALK_ATLAS, feet, pose, _walk_frame(anim), tint)


# Golpe: os 7 quadros cobrem a fase de 0 a 1 do golpe.
func _attack_frame(swing: float) -> int:
	return clampi(floori(swing * FRAMES), 0, FRAMES - 1)


# Caminhada: a passada percorre os quadros; parado mostra o primeiro.
func _walk_frame(anim: Dictionary) -> int:
	if float(anim["stride"]) < WALK_FRAME_SPAN:
		return 0
	return floori(fposmod(float(anim["step"]), TAU) / TAU * FRAMES) % FRAMES


func _draw_frame(canvas: CanvasItem, atlas: Texture2D, feet: Vector2, pose: int, frame: int, tint: Color) -> void:
	var source := Rect2(Vector2(frame, pose) * CELL, CELL)
	var dest := Rect2(feet - FEET * DRAW_SCALE, CELL * DRAW_SCALE)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect_region(atlas, dest, source, tint)
