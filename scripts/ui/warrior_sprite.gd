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

# Mão da espada em cada direção, em pixels da folha relativa aos pés. Usada para ancorar a área de acerto.
const HAND_OFFSET := [
	Vector2(-63, -85), Vector2(-48, -87), Vector2(-24, -93), Vector2(55, -87),
	Vector2(63, -98), Vector2(60, -115), Vector2(-39, -119), Vector2(-55, -108),
]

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


# Posição da mão da espada, relativa aos pés, para a direção dada.
func grip_offset(facing: float) -> Vector2:
	return HAND_OFFSET[pose_index(facing)] * DRAW_SCALE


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
