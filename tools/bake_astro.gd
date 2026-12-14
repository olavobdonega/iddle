extends SceneTree
# Gera quadros 2D de um GLB rigado (esqueleto Mixamo, sem animações) com corrida e golpe procedurais.
# Uso: xvfb-run -a godot --resolution 800x600 -s tools/bake_astro.gd -- <modelo.glb> <pasta de saída>
# Depois: python3 tools/bake_warrior.py <pasta de saída> <atlas.png>   (linhas = direções, colunas 0-7 corrida, 8-15 ataque)
const RENDER_SIZE := 768
const UNITS_PER_PIXEL := 4.6 / 144.0          # mesma câmera do herói 3D do jogo
const DRAW_SIZE := Vector2(192, 192)
const HERO_PX := 104.0                        # altura do capacete na célula de 192 px
const MODEL_HEAD_TOP := 0.96                  # altura do capacete no modelo
# Adução (rad) na corrida: a pose de combate do modelo é bem aberta, então coxas e canelas são
# trazidas para baixo do quadril. Valores por lado, porque o modelo não é simétrico.
const GATHER_THIGH := 0.66
const GATHER_SHIN_L := 0.13
const GATHER_SHIN_R := 0.28
const S := HERO_PX * UNITS_PER_PIXEL / MODEL_HEAD_TOP
var skel: Skeleton3D
var vp: SubViewport
var rig_root: Node3D
var idx := {}
var hips_rest := Vector3.ZERO

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	_scene()
	_load_model(args[0])
	for i in 4:
		await process_frame
	for d in 8:
		var facing := deg_to_rad((d - 2) * 45.0)
		for c in 16:
			_pose(c)
			rig_root.rotation.y = PI / 2.0 - facing
			await process_frame
			await process_frame
			vp.get_texture().get_image().save_png("%s/%d_%02d.png" % [out, d, c])
	print("BAKE OK")
	quit()

func _scene() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(RENDER_SIZE, RENDER_SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#b9cee5")
	e.ambient_light_energy = 0.62
	env.environment = e
	vp.add_child(env)
	_light(Vector3(3, 5, 5), Color("#fff0dd"), 1.9)
	_light(Vector3(-4, 2, 2), Color("#8fc8ff"), 0.8)
	_light(Vector3(1, 3, -4), Color("#b4a3ff"), 1.3)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = DRAW_SIZE.y * UNITS_PER_PIXEL
	cam.v_offset = 16.0 * UNITS_PER_PIXEL
	cam.look_at_from_position(Vector3(0, 5.4, 8), Vector3(0, 1.4, 0))
	cam.current = true
	rig_root = Node3D.new()
	vp.add_child(rig_root)

func _light(at: Vector3, color: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	vp.add_child(l)
	l.look_at_from_position(at, Vector3(0, 1.3, 0))
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = false

func _load_model(path: String) -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	assert(doc.append_from_file(path, st) == OK)
	var model: Node3D = doc.generate_scene(st)
	var stack: Array = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		stack.append_array(n.get_children())
	rig_root.add_child(model)
	for i in skel.get_bone_count():
		idx[skel.get_bone_name(i).replace("mixamorig:", "").replace("mixamorig_", "")] = i
	hips_rest = skel.get_bone_rest(idx["Hips"]).origin
	# Escala para o herói caber na célula e centraliza o corpo no eixo de giro (pés em y=0).
	model.scale = Vector3.ONE * S
	var hip: Vector3 = skel.get_bone_global_rest(idx["Hips"]).origin
	model.position = Vector3(-hip.x * S, 0.0, -hip.z * S)

func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# Gira o osso por uma rotação de MUNDO aplicada sobre a orientação de repouso, ao redor da articulação.
func _w(bone: String, r: Basis) -> void:
	var i: int = idx[bone]
	var parent := skel.get_bone_parent(i)
	var parent_g: Basis = skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var target: Basis = r * skel.get_bone_global_rest(i).basis
	skel.set_bone_pose_rotation(i, (parent_g.orthonormalized().inverse() * target).orthonormalized().get_rotation_quaternion())

func _rz(a: float) -> Basis:
	return Basis(Vector3.BACK, a)

func _rx(a: float) -> Basis:
	return Basis(Vector3.RIGHT, a)

func _ry(a: float) -> Basis:
	return Basis(Vector3.UP, a)

func _pose(c: int) -> void:
	skel.reset_bone_poses()
	var lean := 0.0     # tronco para a frente (+)
	var twist := 0.0    # tronco gira para a esquerda do herói (+)
	var bob := 0.0
	var arm := 0.0      # braços inteiros (negativo = sobem à frente da cabeça)
	var wrist := 0.0    # giro extra do pulso: inclina a lâmina (negativo = para trás, positivo = para frente/baixo)
	var gather := 0.0   # junta as pernas sob o corpo (a pose de combate do modelo é bem aberta)
	var th_l := 0.0
	var th_r := 0.0
	var kn_l := 0.0
	var kn_r := 0.0
	if c < 8:
		var ph := float(c) / 8.0 * TAU
		th_l = -0.75 * sin(ph)
		th_r = 0.75 * sin(ph)
		kn_l = 0.9 * maxf(0.0, cos(ph))
		kn_r = 0.9 * maxf(0.0, -cos(ph))
		gather = 1.0
		lean = 0.20
		twist = 0.10 * sin(ph)
		bob = -0.010 * absf(cos(ph)) + 0.006
		arm = 0.05 * cos(ph * 2.0)
	else:
		var s: float = 1.0 if c == 15 else (float(c - 8) + 0.5) / 8.0
		var keys := [
			# t,    lean,  twist, arm,  wrist, th_l, th_r
			[0.00, 0.00, 0.00, 0.00, 0.0, 0.0, 0.0],
			[0.18, -0.15, -0.55, -1.50, -0.2, 0.25, -0.15],
			[0.38, 0.10, -0.15, -1.10, 0.0, -0.35, 0.30],
			[0.55, 0.32, 0.65, -0.55, 1.5, -0.60, 0.50],
			[0.80, 0.20, 0.50, -0.20, 1.7, -0.30, 0.25],
			[1.00, 0.00, 0.00, 0.00, 0.0, 0.0, 0.0],
		]
		var k := 0
		for i in keys.size() - 1:
			if s >= float(keys[i][0]):
				k = i
		var a: Array = keys[k]
		var b: Array = keys[k + 1]
		var f := _smooth(float(a[0]), float(b[0]), s)
		lean = lerpf(a[1], b[1], f)
		twist = lerpf(a[2], b[2], f)
		arm = lerpf(a[3], b[3], f)
		wrist = lerpf(a[4], b[4], f)
		th_l = lerpf(a[5], b[5], f)
		th_r = lerpf(a[6], b[6], f)
		kn_l = 0.5 * absf(th_l)
		kn_r = 0.5 * absf(th_r)
		bob = -0.02 * sin(PI * s)
	skel.set_bone_pose_position(idx["Hips"], hips_rest + Vector3(0, bob, 0))
	_w("Hips", _ry(-twist * 0.5) * _rx(lean * 0.3))
	# Adução em torno do eixo Z do mundo, depois o balanço da passada em X: a perna anda num plano só.
	_w("LeftUpLeg", _rx(th_l) * _rz(-GATHER_THIGH * gather))
	_w("LeftLeg", _rx(th_l + kn_l) * _rz(-GATHER_SHIN_L * gather))
	_w("LeftFoot", _rx(-0.5 * (th_l + kn_l)) * _rz(-GATHER_SHIN_L * gather))
	_w("RightUpLeg", _rx(th_r) * _rz(GATHER_THIGH * gather))
	_w("RightLeg", _rx(th_r + kn_r) * _rz(GATHER_SHIN_R * gather))
	_w("RightFoot", _rx(-0.5 * (th_r + kn_r)) * _rz(GATHER_SHIN_R * gather))
	var chest: Basis
	_w("Spine", _ry(twist * 0.25) * _rx(lean * 0.35))
	_w("Spine1", _ry(twist * 0.6) * _rx(lean * 0.7))
	chest = _ry(twist) * _rx(lean)
	_w("Spine2", chest)
	_w("Neck", _ry(twist * 0.5) * _rx(lean * 0.5))
	_w("Head", _ry(twist * 0.3) * _rx(lean * 0.25))
	for side in ["Left", "Right"]:
		_w(side + "Arm", chest * _rx(arm))
		_w(side + "ForeArm", chest * _rx(arm))
		_w(side + "Hand", chest * _rx(arm + wrist))
