extends RefCounted

# Guerreiro de oito direções desenhado a partir de um único quadro por direção.
# A animação é feita por "rig": cada pose é cortada em tronco e duas pernas, e as partes
# se movem separadamente ao andar (passadas, balanço, sobe e desce) e ao atacar
# (preparação, avanço, torção do tronco acompanhando a lâmina). Parado, ele respira.

const ATLAS := preload("res://assets/sprites/warrior.png")
const WALK_ATLAS := preload("res://assets/sprites/warrior_walk.png")
const SWORD := preload("res://assets/sprites/warrior_sword.svg")
const FRAME_SIZE := Vector2(250.0, 281.0)
const BODY_SCALE := 0.40
# Folha de caminhada: 8 linhas (direções, mesma ordem de FEET) x 7 quadros. Cada quadro tem os pés em WALK_FEET.
const WALK_CELL := Vector2(248.0, 288.0)
const WALK_FEET := Vector2(124.0, 250.0)
const WALK_FRAMES := 7
const WALK_SCALE := 0.47
const SWORD_DRAW_SIZE := Vector2(59.0, 15.7)
const SWORD_GRIP := Vector2(8.4, 7.85)
const SWORD_BLADE_LENGTH := 59.0 - 8.4   # distância do cabo até a ponta, sem escala

# Rig (medidas em pixels da folha, relativas aos pés).
const HIP_HEIGHT := 64.0         # altura do quadril: abaixo dela ficam as pernas
const TORSO_OVERLAP := 16.0      # o tronco cobre o topo das pernas para não abrir fenda
const LEG_OVERLAP := 8.0         # as pernas começam um pouco acima do quadril

# Caminhada
const STEP_BOB := 7.0            # quanto o tronco desce quando os pés tocam o chão
const STEP_LIFT := 9.0           # quanto o pé de trás sobe durante a passada
const STEP_STRIDE := 12.0        # avanço/recuo de cada pé na direção do movimento
const STEP_SHEAR := 0.22         # inclinação da perna nas poses de lado
const WALK_SWAY := 0.05          # balanço do tronco, em radianos
const WALK_LEAN := 0.07          # inclinação para a frente ao andar, em radianos

# Respiração parado
const BREATH_SPEED := 2.6
const BREATH_AMOUNT := 0.015

# Ataque (curvas em função da fase do golpe, 0 a 1)
const WINDUP_END := 0.3          # fim da preparação
const STRIKE_START := 0.2        # começo do avanço
const WINDUP_PULL := 10.0        # recuo do corpo na preparação
const STRIKE_PUSH := 16.0        # avanço do corpo no golpe
const WINDUP_TWIST := -0.16      # torção do tronco para trás, em radianos
const STRIKE_TWIST := 0.20       # torção do tronco acompanhando a lâmina
const STRIKE_STEP := 14.0        # passo à frente da perna de ataque

# Coordenadas na folha, na ordem: sul, sudeste, leste, nordeste, norte, noroeste, oeste, sudoeste.
const FEET := [
	Vector2(123, 241), Vector2(379, 241), Vector2(629, 248), Vector2(874, 249),
	Vector2(123, 529), Vector2(381, 529), Vector2(627, 533), Vector2(880, 532),
]
const GRIP := [
	Vector2(60, 156), Vector2(331, 154), Vector2(605, 155), Vector2(929, 162),
	Vector2(186, 431), Vector2(441, 414), Vector2(588, 414), Vector2(825, 424),
]
const REST_ANGLE := [0.97, 0.78, 0.47, 0.18, 0.44, -0.45, 2.63, 2.27]


func pose_index(facing: float) -> int:
	return posmod(2 - roundi(facing / (PI / 4.0)), 8)


# Estado da animação passado pelo mundo a cada quadro:
#   step   fase da passada (radianos), avança com a distância percorrida
#   stride 0 parado, 1 andando (suavizado, para entrar e sair da caminhada sem tranco)
#   swing  fase do golpe (0 a 1) ou -1 sem golpe
#   time   tempo corrido, para a respiração
static func make_anim(step: float, stride: float, swing: float, time: float) -> Dictionary:
	return {"step": step, "stride": stride, "swing": swing, "time": time}


# Posição da mão que segura a espada, relativa aos pés, já com a animação aplicada.
func grip_offset(facing: float, anim: Dictionary) -> Vector2:
	var pose := pose_index(facing)
	var rig := _rig(facing, anim)
	var torso: Transform2D = rig["torso"]
	return (torso * (GRIP[pose] - FEET[pose])) * BODY_SCALE


func draw(
	canvas: CanvasItem, feet: Vector2, facing: float, swing_angle: float,
	anim: Dictionary, blade_length: float, tint: Color
) -> void:
	# Fora do golpe, usa a folha de caminhada: a espada já está desenhada nos quadros.
	if float(anim["swing"]) < 0.0:
		_draw_walk(canvas, feet, facing, anim, tint)
		return
	var pose := pose_index(facing)
	var rig := _rig(facing, anim)
	var torso: Transform2D = rig["torso"]
	var frame_origin := Vector2(pose % 4, 1 if pose >= 4 else 0) * FRAME_SIZE
	var foot: Vector2 = FEET[pose]
	var place := Transform2D(0.0, Vector2(BODY_SCALE, BODY_SCALE), 0.0, feet)

	var grip: Vector2 = feet + grip_offset(facing, anim)
	var angle: float = REST_ANGLE[pose] + torso.get_rotation()
	var phase := float(anim["swing"])
	if phase >= 0.0:
		var extension := smoothstep(0.0, 0.16, phase) * (1.0 - smoothstep(0.83, 1.0, phase))
		angle = lerp_angle(angle, swing_angle, extension)

	var sword_behind := pose == 5
	if sword_behind:
		_draw_blade(canvas, grip, angle, blade_length, tint)

	# Pernas primeiro; o tronco é desenhado por cima e esconde a junção no quadril.
	var hip_y := foot.y - HIP_HEIGHT
	var legs_top := hip_y - LEG_OVERLAP
	var legs_bottom := frame_origin.y + FRAME_SIZE.y
	var left := Rect2(frame_origin.x, legs_top, foot.x - frame_origin.x, legs_bottom - legs_top)
	var right := Rect2(foot.x, legs_top, frame_origin.x + FRAME_SIZE.x - foot.x, legs_bottom - legs_top)
	_draw_part(canvas, place * rig["left_leg"], left, foot, tint)
	_draw_part(canvas, place * rig["right_leg"], right, foot, tint)

	var torso_rect := Rect2(frame_origin, Vector2(FRAME_SIZE.x, hip_y + TORSO_OVERLAP - frame_origin.y))
	_draw_part(canvas, place * torso, torso_rect, foot, tint)

	if not sword_behind:
		_draw_blade(canvas, grip, angle, blade_length, tint)
	canvas.draw_set_transform(Vector2.ZERO)


# Quadro da caminhada: parado mostra o primeiro quadro; andando, a passada percorre os quadros.
func _draw_walk(canvas: CanvasItem, feet: Vector2, facing: float, anim: Dictionary, tint: Color) -> void:
	var pose := pose_index(facing)
	var frame := 0
	if float(anim["stride"]) >= 0.05:
		frame = floori(fposmod(float(anim["step"]), TAU) / TAU * WALK_FRAMES) % WALK_FRAMES
	var source := Rect2(Vector2(frame, pose) * WALK_CELL, WALK_CELL)
	var dest := Rect2(feet - WALK_FEET * WALK_SCALE, WALK_CELL * WALK_SCALE)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect_region(WALK_ATLAS, dest, source, tint)


# Desenha um pedaço da folha com a transformação dada. As coordenadas locais têm origem nos pés.
func _draw_part(canvas: CanvasItem, xform: Transform2D, source: Rect2, foot: Vector2, tint: Color) -> void:
	canvas.draw_set_transform_matrix(xform)
	canvas.draw_texture_rect_region(ATLAS, Rect2(source.position - foot, source.size), source, tint)


# Calcula as transformações do tronco e de cada perna (em pixels da folha, origem nos pés).
func _rig(facing: float, anim: Dictionary) -> Dictionary:
	var stride := clampf(float(anim["stride"]), 0.0, 1.0)
	var step := float(anim["step"])
	var phase := float(anim["swing"])
	var forward := Vector2.from_angle(facing)
	var hip := Vector2(0.0, -HIP_HEIGHT)
	var c := sin(step)

	# Caminhada: corpo desce no apoio, balança e inclina para a frente.
	var body_shift := Vector2(0.0, absf(c) * STEP_BOB * stride)
	var twist := c * WALK_SWAY * stride + forward.x * WALK_LEAN * stride
	var squash := Vector2.ONE
	var breath := sin(float(anim["time"]) * BREATH_SPEED) * BREATH_AMOUNT * (1.0 - stride)
	squash.y += breath
	squash.x -= breath * 0.5

	# Pernas: uma vai à frente enquanto a outra recua e levanta.
	var left_step := c * stride
	var right_step := -c * stride
	var left_extra := Vector2.ZERO
	var right_extra := Vector2.ZERO

	# Ataque: recua na preparação, avança no golpe e torce o tronco junto com a lâmina.
	if phase >= 0.0:
		var wind := sin(clampf(phase / WINDUP_END, 0.0, 1.0) * PI)
		var hit := sin(clampf((phase - STRIKE_START) / (1.0 - STRIKE_START), 0.0, 1.0) * PI)
		body_shift += forward * (STRIKE_PUSH * hit - WINDUP_PULL * wind)
		twist += WINDUP_TWIST * wind + STRIKE_TWIST * hit
		squash += Vector2(-0.03, 0.05) * wind + Vector2(0.05, -0.06) * hit
		# A perna do lado do golpe dá um passo à frente, a outra firma atrás.
		var lead_left := forward.x < 0.0 or (absf(forward.x) < 0.3 and forward.y > 0.0)
		var lead := forward * STRIKE_STEP * hit
		var brace := -forward * STRIKE_STEP * 0.35 * hit
		if lead_left:
			left_extra += lead
			right_extra += brace
		else:
			right_extra += lead
			left_extra += brace

	var torso := Transform2D().translated(body_shift) * _around(hip, twist, squash)
	return {
		"torso": torso,
		"left_leg": _leg(hip, forward, left_step, body_shift * Vector2(1.0, 0.0) + left_extra),
		"right_leg": _leg(hip, forward, right_step, body_shift * Vector2(1.0, 0.0) + right_extra),
	}


# Gira e escala em torno de um ponto (o quadril).
func _around(pivot: Vector2, angle: float, scale: Vector2) -> Transform2D:
	return Transform2D().translated(pivot) * Transform2D(angle, scale, 0.0, Vector2.ZERO) * Transform2D().translated(-pivot)


# Perna presa ao quadril: o pé avança/recua na direção do movimento e levanta quando vai para trás.
func _leg(hip: Vector2, forward: Vector2, amount: float, extra: Vector2) -> Transform2D:
	var foot_shift := forward * STEP_STRIDE * amount + extra
	var lift := maxf(0.0, -amount) * STEP_LIFT
	# Inclinação horizontal ancorada no quadril: o topo da perna fica parado, o pé se desloca.
	var shear := (foot_shift.x / HIP_HEIGHT) + forward.x * STEP_SHEAR * amount
	var lean := Transform2D(Vector2(1.0, 0.0), Vector2(shear, 1.0), Vector2(-shear * hip.y, 0.0))
	return Transform2D().translated(Vector2(0.0, foot_shift.y * 0.5 - lift)) * lean


# A lâmina é esticada para que a ponta fique exatamente a blade_length pixels da mão.
func _draw_blade(canvas: CanvasItem, grip: Vector2, angle: float, blade_length: float, tint: Color) -> void:
	canvas.draw_set_transform(grip, angle)
	var blade_scale := Vector2(blade_length / SWORD_BLADE_LENGTH, 1.0)
	canvas.draw_texture_rect(SWORD, Rect2(-SWORD_GRIP * blade_scale, SWORD_DRAW_SIZE * blade_scale), false, tint)
