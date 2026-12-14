extends RefCounted

# Explorador de oito direções com poses próprias de repouso e caminhada. No ataque,
# a lâmina gira a partir da mão e o setor de acerto também desenha o rastro.

const IDLE_ATLAS := preload("res://assets/sprites/warrior_idle.png")
const WALK_ATLAS := preload("res://assets/sprites/warrior_walk.png")
# Atlas combinado gerado do modelo 3D (tools/bake_warrior.gd + tools/bake_warrior.py):
# 16 colunas por 8 linhas de 256 px (cobrem 170 px de mundo), corrida 0-7 e ataque 8-15; a coluna 15 também é o repouso.
# Mesma escala e âncora do modelo 3D ao vivo, então o herói não muda de tamanho entre 2D e 3D.
# Efeitos da espada (raios, faíscas, brilho e rastro) vêm de folhas prontas: tools/bake_fx.py.
const COMBINED_PATH := "res://assets/sprites/warrior_combined.png"
const COMBINED_CELL := Vector2(256, 256)
const COMBINED_FEET := Vector2(128, 213.8)
const COMBINED_SCALE := 170.0 / 256.0
const FX_SHEET := preload("res://assets/sprites/warrior_fx.png")
const SWORD_DATA := preload("res://scripts/ui/warrior_sword_data.gd")
const FX_FRAME := Vector2(256, 128)
const FX_BLADE_START := 48.0
const FX_BLADE_LENGTH := 160.0
const FX_FRAME_RATE := 24.0
# Giro da espada: o corpo fica parado e só os braços varrem a lâmina. Folha própria (tools/bake_astro.gd, modo spin):
# 16 colunas (ângulo da lâmina, de 22,5° em 22,5°, crescendo para a esquerda do herói) por 8 linhas (direção do corpo).
const SPIN_ATLAS := preload("res://assets/sprites/warrior_spin.png")
const SPIN_DATA := preload("res://scripts/ui/warrior_spin_data.gd")
const SPIN_CELL := Vector2(192, 192)
const SPIN_FEET := Vector2(96, 160.1)
const SPIN_SCALE := 170.0 / 192.0
const SPIN_STEPS := 16
const SPIN_WAIST_TEXEL := 150.5       # linha (no atlas combinado) onde as pernas começam; acima dela vale o tronco do giro
const SPIN_TRAIL_ARC := deg_to_rad(150.0)
const SPIN_TRAIL_POINTS := 20
const TIP_GLOW_RADIUS := 15.0
const ATTACK_ATLAS := preload("res://assets/sprites/warrior_attack.png")
const ATTACK_CELL := Vector2(170, 170)
const ATTACK_SCALE := 0.69
# Folha de golpe animado: oito direções e oito quadros, com espada e rastro na arte.
const ATTACK_ANIM_CELL := Vector2(192, 192)
const ATTACK_ANIM_FEET := Vector2(96, 182)
const ATTACK_ANIM_SCALE := 0.65
const ATTACK_ANIM_FRAMES := 8
# Pose de combate na ordem da folha: norte, nordeste, leste, sudeste, sul, sudoeste, oeste, noroeste.
const ATTACK_FEET := [
	Vector2(84, 149), Vector2(257, 149), Vector2(425, 149), Vector2(596, 151),
	Vector2(85, 321), Vector2(253, 323), Vector2(426, 322), Vector2(595, 322),
]
const ATTACK_GRIP := [
	Vector2(115, 93), Vector2(282, 101), Vector2(433, 106), Vector2(569, 96),
	Vector2(50, 263), Vector2(228, 268), Vector2(431, 268), Vector2(626, 262),
]
const BLADE := Color("#12edff")
const TIP := Color("#a85aff")
const CORE := Color("#e4fcff")

# Mantém o centro, o alcance e a abertura de cada direção do golpe.
const SWING_CENTER := Vector2(0, -30.55)
const SWING_FROM := [-89, -56, -35, 0, -64, -137, -100, -67]
const SWING_TO := [134, 170, 141, 138, 171, 98, 62, 99]
const SWING_RADIUS := [48.88, 46.06, 53.11, 54.99, 53.11, 49.35, 57.81, 56.87]
# A folha antiga tem 4 colunas; a nova tem 8. Ambas usam células de 160 px.
const WALK_FRAMES_LEGACY := 4
const WALK_FRAMES_EXTENDED := 8
const LOCOMOTION_CELL := Vector2(160, 160)
const LOCOMOTION_FEET := Vector2(80, 150)
const LOCOMOTION_SCALE := 0.72


const LIVE_MODEL := preload("res://scripts/ui/warrior_3d.gd")
var _model: Node
var _visual_interval := 1.0 / 30.0
var _visual_elapsed := 1.0
var _previous_swing := -1.0
var _previous_moving := false
var _live_enabled := true
var _quality_level := 1
var _combined_atlas: Texture2D


func _init() -> void:
	if ResourceLoader.exists(COMBINED_PATH):
		var candidate := ResourceLoader.load(COMBINED_PATH) as Texture2D
		if candidate != null and candidate.get_width() == 4096 and candidate.get_height() == 2048:
			_combined_atlas = candidate



func setup(parent: Node) -> void:
	_model = LIVE_MODEL.new()
	_model.name = "ProceduralWarrior3D"
	parent.add_child(_model)


func set_live_enabled(enabled: bool) -> void:
	if enabled == _live_enabled:
		return
	_live_enabled = enabled
	_visual_elapsed = 1.0
	if is_instance_valid(_model):
		_model.set_render_enabled(enabled)


func set_quality(level: int) -> void:
	_quality_level = clampi(level, 0, 3)
	var rates := [15.0, 24.0, 45.0, 60.0]
	_visual_interval = 1.0 / float(rates[clampi(level, 0, 3)])
	_visual_elapsed = _visual_interval
	if is_instance_valid(_model) and _live_enabled:
		_model.set_quality(level)


func update_visual(delta: float, facing: float, anim: Dictionary) -> void:
	if not _live_enabled or not is_instance_valid(_model):
		return
	_visual_elapsed += delta
	var swing := float(anim["swing"])
	var moving := bool(anim["moving"])
	var attacking := swing >= 0.0
	var interval := _visual_interval
	if _quality_level == 0:
		interval = maxf(interval, 0.125 if not attacking and not moving else delta * 1.9)
	# Mesmo em qualidade baixa, exibe a passagem pelo impacto do golpe.
	var crossed_impact := _previous_swing < 0.5 and swing >= 0.5
	var same_pose := attacking == (_previous_swing >= 0.0) and moving == _previous_moving
	if _visual_elapsed < interval and same_pose and not crossed_impact:
		return
	var elapsed := minf(_visual_elapsed, 0.1)
	_visual_elapsed = 0.0
	_previous_swing = swing
	_previous_moving = moving
	_model.animate(elapsed, pose_angle(facing) if attacking else facing, moving, swing, float(anim["step"]))


func pose_index(facing: float) -> int:
	return posmod(2 - roundi(facing / (PI / 4.0)), 8)


# Estado da animação passado pelo mundo a cada quadro:
#   step    fase da passada (radianos), avança com a distância percorrida
#   moving  indica se houve deslocamento neste quadro
#   swing   fase do golpe (0 a 1), ou -1 sem golpe
#   spin    giro da espada do explorador: {"angle": ângulo atual da lâmina, "from": início, "radius": alcance}
static func make_anim(step: float, moving: bool, swing: float, spin: Dictionary = {}) -> Dictionary:
	return {"step": step, "moving": moving, "swing": swing, "spin": spin}


# Direção (em radianos) da pose usada para desenhar quem olha para "facing": a arte tem só 8 direções.
func pose_angle(facing: float) -> float:
	return deg_to_rad((2 - pose_index(facing)) * 45.0)


# Setor de acerto do golpe, em pixels de tela: centro relativo aos pés, raio e ângulos absolutos.
func swing_sector(facing: float) -> Dictionary:
	var pose := pose_index(facing)
	var base := pose_angle(facing)
	return {
		"center": SWING_CENTER,
		"radius": SWING_RADIUS[pose],
		"from": base + deg_to_rad(SWING_FROM[pose]),
		"to": base + deg_to_rad(SWING_TO[pose]),
	}


func is_impact_frame(swing: float) -> bool:
	return swing >= 3.0 / 7.0 and swing < 4.0 / 7.0


func draw(canvas: CanvasItem, feet: Vector2, facing: float, anim: Dictionary, tint: Color) -> void:
	var direction := posmod(4 - pose_index(facing), 8)
	var swing := float(anim["swing"])
	canvas.draw_set_transform(Vector2.ZERO)
	var live_texture: Texture2D
	if _live_enabled and is_instance_valid(_model):
		live_texture = _model.texture()
	var spin: Dictionary = anim.get("spin", {})
	if swing >= 0.0 and not spin.is_empty():
		_draw_spin_trail(canvas, feet, facing, spin, swing, tint.a)
	elif swing >= 0.0 and _combined_atlas == null and (live_texture == null or _model.trail == null):
		var sector := swing_sector(facing)
		var start := float(sector["from"])
		var finish := lerpf(start, float(sector["to"]), smoothstep(0.13, 0.85, swing))
		_draw_trail(canvas, feet + (sector["center"] as Vector2), float(sector["radius"]), start, finish, swing, tint.a)
	if live_texture != null:
		canvas.draw_texture_rect(live_texture, Rect2(feet - LIVE_MODEL.ANCHOR, LIVE_MODEL.DRAW_SIZE), false, tint)
		return
	if _combined_atlas != null:
		_draw_combined(canvas, feet, direction, anim, tint, facing)
		return
	if swing >= 0.0:
		_draw_attack(canvas, feet, direction, facing, swing, tint)
	elif anim["moving"]:
		_draw_walk(canvas, feet, direction, float(anim["step"]), tint)
	else:
		_draw_idle(canvas, feet, direction, tint)


# Um único atlas e uma única âncora para repouso, caminhada e ataque.
func _draw_combined(canvas: CanvasItem, feet: Vector2, direction: int, anim: Dictionary, tint: Color, facing: float) -> void:
	var swing := float(anim["swing"])
	var spin: Dictionary = anim.get("spin", {})
	if swing >= 0.0 and not spin.is_empty():
		# Pernas: corrida (se andando) ou repouso, cortadas na cintura; o tronco vem da folha do giro.
		var leg_frame := 15
		if anim["moving"]:
			leg_frame = floori(fposmod(float(anim["step"]), TAU) / TAU * 8.0) % 8
		var leg_source := Rect2(leg_frame * COMBINED_CELL.x, direction * COMBINED_CELL.y + SPIN_WAIST_TEXEL, COMBINED_CELL.x, COMBINED_CELL.y - SPIN_WAIST_TEXEL)
		var leg_destination := Rect2(feet - COMBINED_FEET * COMBINED_SCALE + Vector2(0, SPIN_WAIST_TEXEL * COMBINED_SCALE), leg_source.size * COMBINED_SCALE)
		canvas.draw_texture_rect_region(_combined_atlas, leg_destination, leg_source, tint)
		var key := _spin_column(facing, float(spin["angle"]))
		var spin_source := Rect2(Vector2(key, direction) * SPIN_CELL, SPIN_CELL)
		var spin_destination := Rect2(feet - SPIN_FEET * SPIN_SCALE, SPIN_CELL * SPIN_SCALE)
		canvas.draw_texture_rect_region(SPIN_ATLAS, spin_destination, spin_source, tint)
		_draw_sword_fx(canvas, feet, SPIN_DATA.LINES.get("%d_%d" % [direction, key], Vector4.ZERO), true, tint)
		return
	var frame := 15
	if swing >= 0.0:
		frame = 8 + clampi(floori(swing * 8.0), 0, 7)
	elif anim["moving"]:
		frame = floori(fposmod(float(anim["step"]), TAU) / TAU * 8.0) % 8
	var source := Rect2(Vector2(frame, direction) * COMBINED_CELL, COMBINED_CELL)
	var destination := Rect2(feet - COMBINED_FEET * COMBINED_SCALE, COMBINED_CELL * COMBINED_SCALE)
	canvas.draw_texture_rect_region(_combined_atlas, destination, source, tint)
	_draw_sword_fx(canvas, feet, SWORD_DATA.LINES.get("%d_%d" % [direction, frame], Vector4.ZERO), swing >= 0.0, tint)


# Coluna do giro para a lâmina em "blade_angle" (ângulo de tela absoluto), com o corpo olhando para a direção da pose.
func _spin_column(facing: float, blade_angle: float) -> int:
	var yaw := pose_angle(facing) - blade_angle
	return posmod(roundi(yaw / (TAU / SPIN_STEPS)), SPIN_STEPS)


# Ponta da lâmina (px relativos aos pés) para um ângulo qualquer, interpolando as duas colunas vizinhas.
func _spin_tip(direction: int, facing: float, blade_angle: float) -> Vector2:
	var pos := fposmod((pose_angle(facing) - blade_angle) / (TAU / SPIN_STEPS), float(SPIN_STEPS))
	var a := floori(pos) % SPIN_STEPS
	var b := (a + 1) % SPIN_STEPS
	var la: Vector4 = SPIN_DATA.LINES.get("%d_%d" % [direction, a], Vector4.ZERO)
	var lb: Vector4 = SPIN_DATA.LINES.get("%d_%d" % [direction, b], Vector4.ZERO)
	return Vector2(la.z, la.w).lerp(Vector2(lb.z, lb.w), pos - floorf(pos))


# Rastro do giro: segue a ponta da lâmina (a elipse que ela desenha na tela), do início do arco até o ângulo atual.
func _draw_spin_trail(canvas: CanvasItem, feet: Vector2, facing: float, spin: Dictionary, swing: float, opacity: float) -> void:
	var direction := posmod(4 - pose_index(facing), 8)
	var finish := float(spin["angle"])
	var start := maxf(float(spin["from"]), finish - SPIN_TRAIL_ARC)
	if finish - start < 0.02:
		return
	var alpha := sin(swing * PI) * opacity
	var points := PackedVector2Array()
	var glow := PackedColorArray()
	var colors := PackedColorArray()
	var core := PackedColorArray()
	for i in SPIN_TRAIL_POINTS + 1:
		var t := float(i) / SPIN_TRAIL_POINTS
		points.append(feet + _spin_tip(direction, facing, lerpf(start, finish, t)))
		var color := TIP.lerp(BLADE, t)
		glow.append(Color(color, alpha * t * 0.26))
		colors.append(Color(color, alpha * t * 0.84))
		core.append(Color(CORE, alpha * t * t))
	canvas.draw_polyline_colors(points, glow, 13.0, true)
	canvas.draw_polyline_colors(points, colors, 5.0, true)
	canvas.draw_polyline_colors(points, core, 1.8, true)


# Raios, faíscas e brilho da ponta: só imagens prontas, sem cálculo por quadro.
func _draw_sword_fx(canvas: CanvasItem, feet: Vector2, line: Vector4, attacking: bool, tint: Color) -> void:
	if line == Vector4.ZERO:
		return
	var base := feet + Vector2(line.x, line.y)
	var tip := feet + Vector2(line.z, line.w)
	var blade := tip - base
	var length := blade.length()
	if length < 1.0:
		return
	var scale := length / FX_BLADE_LENGTH
	canvas.draw_set_transform(base, blade.angle(), Vector2(scale, scale))
	var now := Time.get_ticks_msec() * 0.001
	var bolt := floori(now * FX_FRAME_RATE) % 8
	var spark := floori(now * FX_FRAME_RATE * 0.5 + 3.0) % 8
	var pulse := 0.75 + 0.25 * sin(now * 9.0)
	var origin := Vector2(-FX_BLADE_START, -FX_FRAME.y * 0.5)
	canvas.draw_texture_rect_region(FX_SHEET, Rect2(origin, FX_FRAME), Rect2(Vector2(bolt * FX_FRAME.x, 0), FX_FRAME), Color(1, 1, 1, tint.a * pulse))
	canvas.draw_texture_rect_region(FX_SHEET, Rect2(origin, FX_FRAME), Rect2(Vector2(spark * FX_FRAME.x, FX_FRAME.y), FX_FRAME), Color(1, 1, 1, tint.a * (1.0 if attacking else 0.7)))
	canvas.draw_set_transform(Vector2.ZERO)
	var radius := TIP_GLOW_RADIUS * pulse
	canvas.draw_texture_rect_region(FX_SHEET, Rect2(tip - Vector2(radius, radius), Vector2(radius, radius) * 2.0),
		Rect2(0, FX_FRAME.y * 2.0, FX_FRAME.y, FX_FRAME.y), Color(1, 1, 1, tint.a * 0.9))


func _draw_attack(canvas: CanvasItem, feet: Vector2, direction: int, facing: float, swing: float, tint: Color) -> void:
	if ATTACK_ATLAS.get_width() == int(ATTACK_ANIM_CELL.x) * ATTACK_ANIM_FRAMES and ATTACK_ATLAS.get_height() == int(ATTACK_ANIM_CELL.y) * 8:
		var frame := clampi(floori(swing * ATTACK_ANIM_FRAMES), 0, ATTACK_ANIM_FRAMES - 1)
		var anim_source := Rect2(Vector2(frame, direction) * ATTACK_ANIM_CELL, ATTACK_ANIM_CELL)
		var anim_destination := Rect2(feet - ATTACK_ANIM_FEET * ATTACK_ANIM_SCALE, ATTACK_ANIM_CELL * ATTACK_ANIM_SCALE)
		canvas.draw_texture_rect_region(ATTACK_ATLAS, anim_destination, anim_source, tint)
		return
	# Compatibilidade com a folha antiga e sua lâmina procedural.
	var source := Rect2(Vector2(direction % 4, 1 if direction >= 4 else 0) * ATTACK_CELL, ATTACK_CELL)
	var sector := swing_sector(facing)
	var center: Vector2 = feet + (sector["center"] as Vector2)
	var start := float(sector["from"])
	var end := float(sector["to"])
	var radius := float(sector["radius"])
	var progress := smoothstep(0.13, 0.85, swing)
	var angle := lerpf(start, end, progress)
	var direction_vec := Vector2.from_angle(pose_angle(facing))
	var lunge := direction_vec * sin(swing * PI) * 4.0
	var grip: Vector2 = feet + lunge + (ATTACK_GRIP[direction] - ATTACK_FEET[direction]) * ATTACK_SCALE
	var rest := direction_vec.rotated(0.45) * 37.0 + Vector2(0, 16)
	var extension := smoothstep(0.0, 0.20, swing) * (1.0 - smoothstep(0.80, 1.0, swing))
	var tip := (grip + rest).lerp(center + Vector2.from_angle(angle) * radius, extension)
	var behind := direction == 6
	if behind:
		_draw_blade(canvas, grip, tip, tint.a)
	var body_offset: Vector2 = (source.position - ATTACK_FEET[direction]) * ATTACK_SCALE
	canvas.draw_texture_rect_region(ATTACK_ATLAS, Rect2(feet + lunge + body_offset, ATTACK_CELL * ATTACK_SCALE), source, tint)
	if not behind:
		_draw_blade(canvas, grip, tip, tint.a)


func _draw_trail(canvas: CanvasItem, center: Vector2, radius: float, start: float, angle: float, swing: float, opacity: float) -> void:
	if angle - start < 0.02:
		return
	var alpha := sin(swing * PI) * opacity
	var points := PackedVector2Array()
	var glow := PackedColorArray()
	var colors := PackedColorArray()
	var core := PackedColorArray()
	for i in 25:
		var t := float(i) / 24.0
		var heading := lerpf(start, angle, t)
		points.append(center + Vector2.from_angle(heading) * radius)
		var color := TIP.lerp(BLADE, t)
		glow.append(Color(color, alpha * t * 0.26))
		colors.append(Color(color, alpha * t * 0.84))
		core.append(Color(CORE, alpha * t * t))
	canvas.draw_polyline_colors(points, glow, 13.0, true)
	canvas.draw_polyline_colors(points, colors, 5.0, true)
	canvas.draw_polyline_colors(points, core, 1.8, true)


func _draw_blade(canvas: CanvasItem, grip: Vector2, tip: Vector2, opacity: float) -> void:
	var axis := (tip - grip).normalized()
	var normal := axis.orthogonal()
	var base := grip + axis * 8.0
	canvas.draw_line(grip - axis * 4.0, base, Color(0.10, 0.22, 0.30, opacity), 5.0, true)
	canvas.draw_line(base - normal * 6.0, base + normal * 6.0, Color(BLADE, opacity * 0.85), 2.5, true)
	var points := PackedVector2Array([base, tip])
	var glow := 0.25 + 0.12 * sin(Time.get_ticks_msec() * 0.004)
	canvas.draw_polyline_colors(points, PackedColorArray([Color(BLADE, opacity * glow), Color(TIP, opacity * glow)]), 12.0, true)
	canvas.draw_polyline_colors(points, PackedColorArray([Color(BLADE, opacity), Color(TIP, opacity)]), 6.0, true)
	canvas.draw_line(base, tip, Color(CORE, opacity), 2.4, true)


func _draw_walk(canvas: CanvasItem, feet: Vector2, direction: int, step: float, tint: Color) -> void:
	_draw_locomotion_frame(canvas, WALK_ATLAS, feet, Vector2(_walk_frame(step), direction), tint)


func _draw_idle(canvas: CanvasItem, feet: Vector2, direction: int, tint: Color) -> void:
	_draw_locomotion_frame(canvas, IDLE_ATLAS, feet, Vector2(direction % 4, 1 if direction >= 4 else 0), tint)


func _draw_locomotion_frame(canvas: CanvasItem, atlas: Texture2D, feet: Vector2, cell: Vector2, tint: Color) -> void:
	var source := Rect2(cell * LOCOMOTION_CELL, LOCOMOTION_CELL)
	var destination := Rect2(feet - LOCOMOTION_FEET * LOCOMOTION_SCALE, LOCOMOTION_CELL * LOCOMOTION_SCALE)
	canvas.draw_texture_rect_region(atlas, destination, source, tint)


func _walk_frame(step: float) -> int:
	var frames := WALK_FRAMES_LEGACY
	if WALK_ATLAS.get_width() >= int(LOCOMOTION_CELL.x) * WALK_FRAMES_EXTENDED:
		frames = WALK_FRAMES_EXTENDED
	return floori(fposmod(step, TAU) / TAU * frames) % frames
