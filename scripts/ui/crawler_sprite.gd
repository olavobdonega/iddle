extends RefCounted

# Rastejante de oito direções. Andando usa crawler_walk.png (6 quadros); o ataque usa
# crawler_attack.png (8 quadros, a garra acerta no quadro 3). As linhas seguem a mesma ordem
# do guerreiro: baixo, baixo-direita, direita, cima-direita, cima, cima-esquerda, esquerda, baixo-esquerda.
# Cada quadro tem o centro do corpo no meio da célula.

const WALK_ATLAS := preload("res://assets/sprites/crawler_walk.png")
const ATTACK_ATLAS := preload("res://assets/sprites/crawler_attack.png")
const CELL := Vector2(128.0, 128.0)
const WALK_FRAMES := 6
const ATTACK_FRAMES := 8
const IMPACT_FRAME := 3
const DRAW_SCALE := 0.62
const STEP_LENGTH := 70.0               # pixels andados por ciclo completo da caminhada


func pose_index(facing: float) -> int:
	return posmod(2 - roundi(facing / (PI / 4.0)), 8)


# Fase do golpe (0 a 1) em que a garra acerta.
func impact_phase() -> float:
	return float(IMPACT_FRAME) / ATTACK_FRAMES


# step: distância andada (pixels); swing: fase do ataque (0 a 1) ou -1 sem ataque; scale: tamanho
# relativo (jovens são menores, blindados maiores).
func draw(canvas: CanvasItem, center: Vector2, facing: float, step: float, swing: float, tint: Color, scale := 1.0) -> void:
	var pose := pose_index(facing)
	var atlas: Texture2D = WALK_ATLAS
	var frame := floori(fposmod(step, STEP_LENGTH) / STEP_LENGTH * WALK_FRAMES) % WALK_FRAMES
	if swing >= 0.0:
		atlas = ATTACK_ATLAS
		frame = clampi(floori(swing * ATTACK_FRAMES), 0, ATTACK_FRAMES - 1)
	var source := Rect2(Vector2(frame, pose) * CELL, CELL)
	var size := CELL * DRAW_SCALE * scale
	canvas.draw_texture_rect_region(atlas, Rect2(center - size / 2.0, size), source, tint)
