extends RefCounted

const ATLAS := preload("res://assets/sprites/warrior.png")
const SWORD := preload("res://assets/sprites/warrior_sword.svg")
const FRAME_SIZE := Vector2(250.0, 281.0)
const BODY_SCALE := 0.40
const SWORD_DRAW_SIZE := Vector2(59.0, 15.7)
const SWORD_GRIP := Vector2(8.4, 7.85)
const SWORD_BLADE_LENGTH := 59.0 - 8.4   # distância do cabo até a ponta, sem escala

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


# Posição da mão que segura a espada, relativa aos pés, para a pose dessa direção.
func grip_offset(facing: float) -> Vector2:
	var pose := pose_index(facing)
	return (GRIP[pose] - FEET[pose]) * BODY_SCALE


func draw(
	canvas: CanvasItem, feet: Vector2, facing: float, swing_angle: float,
	phase: float, blade_length: float, tint: Color
) -> void:
	var pose := pose_index(facing)
	var source := Rect2(Vector2(pose % 4, 1 if pose >= 4 else 0) * FRAME_SIZE, FRAME_SIZE)
	var body := Rect2(feet + (source.position - FEET[pose]) * BODY_SCALE, FRAME_SIZE * BODY_SCALE)
	var grip: Vector2 = feet + grip_offset(facing)
	var angle: float = REST_ANGLE[pose]
	if phase >= 0.0:
		var extension := smoothstep(0.0, 0.16, phase) * (1.0 - smoothstep(0.83, 1.0, phase))
		angle = lerp_angle(angle, swing_angle, extension)
	var sword_behind := pose == 5
	if sword_behind:
		_draw_blade(canvas, grip, angle, blade_length, tint)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect_region(ATLAS, body, source, tint)
	if not sword_behind:
		_draw_blade(canvas, grip, angle, blade_length, tint)


# A lâmina é esticada para que a ponta fique exatamente a blade_length pixels da mão.
func _draw_blade(canvas: CanvasItem, grip: Vector2, angle: float, blade_length: float, tint: Color) -> void:
	canvas.draw_set_transform(grip, angle)
	var blade_scale := Vector2(blade_length / SWORD_BLADE_LENGTH, 1.0)
	canvas.draw_texture_rect(SWORD, Rect2(-SWORD_GRIP * blade_scale, SWORD_DRAW_SIZE * blade_scale), false, tint)
