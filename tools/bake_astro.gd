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
# Espada do modelo (medida na pose de repouso): eixo da lâmina e faixas ao longo dele.
const SWORD_C := Vector3(0.18285, 0.81997, 0.27008)
const SWORD_AX := Vector3(0.47103, 0.85462, 0.21853)
const BASE_T0 := -0.09                        # vértices da guarda/base da lâmina: t entre -0,09 e -0,05
const BASE_T1 := -0.05
const TIP_MIN_T := 0.14
const BLADE_HALF_WIDTH := 0.03                # meia largura da lâmina de plasma (unidades do modelo)
const BLADE_EXTRA := 0.012                    # a lâmina de plasma passa um pouco da ponta/base originais
const S := HERO_PX * UNITS_PER_PIXEL / MODEL_HEAD_TOP
var skel: Skeleton3D
var vp: SubViewport
var rig_root: Node3D
var idx := {}
var hips_rest := Vector3.ZERO
var cam: Camera3D
var model: Node3D
var body_mesh: MeshInstance3D
var sword_base_v: Array = []   # [vértice, ossos(4), pesos(4)] do grupo da base
var sword_tip_v: Array = []
var blade_node: MeshInstance3D
var blade_mat: ShaderMaterial
var halo_mat: ShaderMaterial
var sword_data := {}
var cape_vi := PackedInt32Array()      # vértices da capa
var cape_h := PackedFloat32Array()     # quanto cada um solta (0 preso no ombro, 1 solto na ponta)
var rest_arrays: Array = []
var body_mat: Material
var cape_state := {"mode": 0, "ph": 0.0, "s": 1.0, "twist": 0.0, "twist_lag": 0.0, "lean": 0.0}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	_scene()
	_load_model(args[0])
	for i in 4:
		await process_frame
	if args.size() > 2 and args[2] == "spin":
		await _bake_spin(out)
		return
	for d in 8:
		var facing := deg_to_rad((d - 2) * 45.0)
		for c in 16:
			_pose(c)
			rig_root.rotation.y = PI / 2.0 - facing
			var line := _blade_line()
			_place_blade(line[0], line[1], c)
			await process_frame
			await process_frame
			vp.get_texture().get_image().save_png("%s/%d_%02d.png" % [out, d, c])
			# Pontos da lâmina em px de mundo relativos aos pés (render de 768 px = 192 px de mundo).
			var b2: Vector2 = cam.unproject_position(line[0]) / 4.0 - Vector2(96, 151.2)
			var t2: Vector2 = cam.unproject_position(line[1]) / 4.0 - Vector2(96, 151.2)
			sword_data["%d_%d" % [d, c]] = [snappedf(b2.x, 0.01), snappedf(b2.y, 0.01), snappedf(t2.x, 0.01), snappedf(t2.y, 0.01)]
	var f := FileAccess.open("%s/sword.json" % out, FileAccess.WRITE)
	f.store_string(JSON.stringify(sword_data))
	f.close()
	print("BAKE OK")
	quit()

# Folha do giro: 8 direções do corpo x 16 ângulos da lâmina (colunas), corpo parado.
func _bake_spin(out: String) -> void:
	for d in 8:
		var facing := deg_to_rad((d - 2) * 45.0)
		for k in SPIN_STEPS:
			_pose(100 + k)
			rig_root.rotation.y = PI / 2.0 - facing
			var line := _blade_line()
			_place_blade(line[0], line[1], k)
			await process_frame
			await process_frame
			vp.get_texture().get_image().save_png("%s/%d_%02d.png" % [out, d, k])
			var b2: Vector2 = cam.unproject_position(line[0]) / 4.0 - Vector2(96, 151.2)
			var t2: Vector2 = cam.unproject_position(line[1]) / 4.0 - Vector2(96, 151.2)
			sword_data["%d_%d" % [d, k]] = [snappedf(b2.x, 0.01), snappedf(b2.y, 0.01), snappedf(t2.x, 0.01), snappedf(t2.y, 0.01)]
			if d == 2:
				print("k=%d yaw alvo=%.0f obtido=%.0f arm psi=%.0f" % [k, k * 22.5, rad_to_deg(wrapf(_blade_yaw(), 0, TAU)), rad_to_deg(spin_psi)])
	var f := FileAccess.open("%s/sword.json" % out, FileAccess.WRITE)
	f.store_string(JSON.stringify(sword_data))
	f.close()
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
	cam = Camera3D.new()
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
	model = doc.generate_scene(st)
	var stack: Array = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		if n is MeshInstance3D and (n as MeshInstance3D).skin != null:
			body_mesh = n
		stack.append_array(n.get_children())
	rig_root.add_child(model)
	for i in skel.get_bone_count():
		idx[skel.get_bone_name(i).replace("mixamorig:", "").replace("mixamorig_", "")] = i
	hips_rest = skel.get_bone_rest(idx["Hips"]).origin
	# Escala para o herói caber na célula e centraliza o corpo no eixo de giro (pés em y=0).
	model.scale = Vector3.ONE * S
	var hip: Vector3 = skel.get_bone_global_rest(idx["Hips"]).origin
	model.position = Vector3(-hip.x * S, 0.0, -hip.z * S)
	_find_sword_vertices()
	_make_blade_materials()

# Acha, na malha em repouso, os vértices da base e da ponta da lâmina (dominados pelos ossos das mãos).
func _find_sword_vertices() -> void:
	var arrays := body_mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / verts.size()
	var skin := body_mesh.skin
	var best_t := -1e9
	for i in verts.size():
		var top := 0
		for k in per:
			if weights[i * per + k] > weights[i * per + top]:
				top = k
		var bone_name := skel.get_bone_name(skin.get_bind_bone(bones[i * per + top]))
		if not bone_name.contains("Hand"):
			continue
		var t := (verts[i] - SWORD_C).dot(SWORD_AX)
		var rec := [verts[i], bones.slice(i * per, i * per + per), weights.slice(i * per, i * per + per)]
		if t >= BASE_T0 and t <= BASE_T1:
			sword_base_v.append(rec)
		if t > TIP_MIN_T and t > best_t:
			best_t = t
			sword_tip_v = rec
	print("SWORD base verts=", sword_base_v.size(), " tip=", sword_tip_v[0])
	# Capa: vértices atrás do corpo presos só ao osso da base da coluna, mais soltos quanto mais abaixo.
	rest_arrays = arrays
	body_mat = body_mesh.mesh.surface_get_material(0)
	for i in verts.size():
		var top := 0
		for k in per:
			if weights[i * per + k] > weights[i * per + top]:
				top = k
		var nm := skel.get_bone_name(skin.get_bind_bone(bones[i * per + top])).replace("mixamorig:", "").replace("mixamorig_", "")
		if nm == "Spine" and verts[i].z < -0.03 and verts[i].y < 0.64:
			cape_vi.append(i)
			cape_h.append(_smooth(0.60, 0.28, verts[i].y))
	print("CAPE verts=", cape_vi.size())

# Capa: solta para trás ao correr, atrasa em relação ao giro do tronco no golpe e balança no repouso.
func _apply_cape() -> void:
	var verts: PackedVector3Array = (rest_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var st := cape_state
	for n in cape_vi.size():
		var i := cape_vi[n]
		var h := cape_h[n]
		var v := verts[i]
		var d := Vector3.ZERO
		if int(st["mode"]) == 0:
			var ph: float = st["ph"]
			var wave := sin(ph * 2.0 - v.y * 14.0 + v.x * 18.0)
			d = Vector3(0.022 * wave, 0.014, -(0.050 + 0.020 * sin(ph * 2.0 + 1.0))) * h
		else:
			var s: float = st["s"]
			var lag: float = float(st["twist_lag"]) - float(st["twist"])
			d = Vector3(lag * 0.20 + 0.012 * sin(s * 18.0 - v.y * 14.0), 0.0, -(0.015 + 0.07 * maxf(0.0, float(st["lean"])))) * h
		if int(st["mode"]) == 2:
			d = Vector3(0.007 * sin(v.y * 12.0 + v.x * 10.0), 0.0, -0.006) * h
		verts[i] = v + d
	var arrays := rest_arrays.duplicate()
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, body_mat)
	body_mesh.mesh = mesh

func _skinned(rec: Array) -> Vector3:
	var v: Vector3 = rec[0]
	var bones: PackedInt32Array = rec[1]
	var weights: PackedFloat32Array = rec[2]
	var out := Vector3.ZERO
	var skin := body_mesh.skin
	for k in bones.size():
		if weights[k] <= 0.0:
			continue
		var bone := skin.get_bind_bone(bones[k])
		out += weights[k] * ((skel.get_bone_global_pose(bone) * skin.get_bind_pose(bones[k])) * v)
	return out

# Base e ponta da lâmina neste quadro, em coordenadas de mundo.
func _blade_line() -> Array:
	var base := Vector3.ZERO
	for rec in sword_base_v:
		base += _skinned(rec)
	base /= float(sword_base_v.size())
	var tip := _skinned(sword_tip_v)
	return [model.global_transform * base, model.global_transform * tip]

func _make_blade_materials() -> void:
	blade_mat = ShaderMaterial.new()
	blade_mat.shader = preload("res://scripts/shaders/neon_blade.gdshader")
	blade_mat.set_shader_parameter("pulse", 0.8)
	halo_mat = ShaderMaterial.new()
	halo_mat.shader = preload("res://scripts/shaders/neon_halo.gdshader")
	halo_mat.set_shader_parameter("pulse", 0.8)
	halo_mat.render_priority = 1
	blade_node = MeshInstance3D.new()
	blade_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade_node.material_override = blade_mat
	vp.add_child(blade_node)
	var glow := MeshInstance3D.new()
	glow.mesh = QuadMesh.new()
	glow.material_override = halo_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.name = "Halo"
	blade_node.add_child(glow)

# Lâmina de plasma em losango (mesma forma do herói do jogo), com a origem na base e o eixo em +Y.
func _blade_mesh(length: float) -> ArrayMesh:
	var half := BLADE_HALF_WIDTH * S
	var heights := [0.0, 0.095, 0.555, 0.824, 1.0]
	var widths := [0.045, 0.115, 0.10, 0.062, 0.001]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in heights.size():
		for j in 4:
			var ang := j * PI / 2.0
			var w: float = float(widths[i]) / 0.115 * half
			v.append(Vector3(cos(ang) * w, float(heights[i]) * length, sin(ang) * w * 0.48))
			n.append(Vector3(cos(ang), 0, sin(ang)))
			uv.append(Vector2(0.5 if j % 2 == 1 else (0.0 if j == 0 else 1.0), float(i) / 4.0))
			if i < heights.size() - 1:
				var k := i * 4 + j
				var nx := i * 4 + (j + 1) % 4
				ix.append_array(PackedInt32Array([k, nx, k + 4, nx, nx + 4, k + 4]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _place_blade(base: Vector3, tip: Vector3, c: int) -> void:
	var dir := (tip - base)
	var extra := BLADE_EXTRA * S
	var length := dir.length() + 2.0 * extra
	var y := dir.normalized()
	var start := base - y * extra
	var view := (Vector3(0, 1.4, 0) - Vector3(0, 5.4, 8)).normalized()
	var x := y.cross(view).normalized()
	var z := x.cross(y).normalized()
	blade_node.mesh = _blade_mesh(length)
	blade_node.global_transform = Transform3D(Basis(x, y, z), start)
	blade_mat.set_shader_parameter("pulse", 0.65 + 0.3 * sin(float(c) * 1.3))
	halo_mat.set_shader_parameter("blade_length", length)
	var glow: MeshInstance3D = blade_node.get_node("Halo")
	glow.position = Vector3(0, length * 0.5, 0)
	glow.extra_cull_margin = length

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

const ATTACK_KEYS := [
	# t,    lean,  twist, arm,  wrist, th_l, th_r
	[0.00, 0.00, 0.00, 0.00, 0.0, 0.0, 0.0],
	[0.18, -0.15, -0.55, -1.50, -0.2, 0.25, -0.15],
	[0.38, 0.10, -0.15, -1.10, 0.0, -0.35, 0.30],
	[0.55, 0.32, 0.65, -0.55, 1.5, -0.60, 0.50],
	[0.80, 0.20, 0.50, -0.20, 1.7, -0.30, 0.25],
	[1.00, 0.00, 0.00, 0.00, 0.0, 0.0, 0.0],
]

# [lean, twist, arm, wrist, th_l, th_r] do golpe na fase s (0 a 1).
func _attack_key(s: float) -> Array:
	s = clampf(s, 0.0, 1.0)
	var k := 0
	for i in ATTACK_KEYS.size() - 1:
		if s >= float(ATTACK_KEYS[i][0]):
			k = i
	var a: Array = ATTACK_KEYS[k]
	var b: Array = ATTACK_KEYS[k + 1]
	var f := _smooth(float(a[0]), float(b[0]), s)
	var out := []
	for i in range(1, 7):
		out.append(lerpf(a[i], b[i], f))
	return out

# Giro só com os braços: o corpo fica parado olhando para a frente e a espada varre um círculo
# na horizontal. c = 100 + k, com k de 0 a 15 passos de 22,5° (0 = lâmina para a frente do herói).
const SPIN_STEPS := 16
const SPIN_LEAN := 0.20                 # igual à corrida, para o tronco casar com as pernas da corrida
const SPIN_ARM := -0.2
const SPIN_WRIST := 1.7
const SPIN_TWIST_SHARE := 0.25          # parte do giro que o tronco acompanha
const SPIN_TWIST_MAX := 0.6
const SPIN_BLADE_BIAS := 0.0            # ajuste fino: ângulo da lâmina quando o braço está sem giro
var spin_psi := 0.0

# Ângulo (rad) da lâmina no plano horizontal do herói: 0 = para a frente (+Z do modelo), positivo = para a esquerda.
func _blade_yaw() -> float:
	var l := _blade_line()
	var rel: Vector3 = l[1] - l[0]
	return atan2(rel.x, rel.z)

# Pose do giro para o ângulo de lâmina alvo "yaw" (0 = frente): acha o giro do braço que o produz.
func _pose_spin(yaw: float) -> void:
	var saved_rotation := rig_root.rotation.y
	rig_root.rotation.y = 0.0               # a medição do ângulo da lâmina é feita sem girar o corpo
	skel.reset_bone_poses()
	cape_state = {"mode": 2, "ph": 0.0, "s": 1.0, "twist": 0.0, "twist_lag": 0.0, "lean": SPIN_LEAN}
	var twist := clampf(yaw * SPIN_TWIST_SHARE, -SPIN_TWIST_MAX, SPIN_TWIST_MAX)
	skel.set_bone_pose_position(idx["Hips"], hips_rest)
	_w("Hips", _rx(SPIN_LEAN * 0.3))
	# Sem pernas: no jogo elas vêm do quadro de corrida ou de repouso, cortadas na cintura.
	for leg in ["LeftUpLeg", "RightUpLeg"]:
		skel.set_bone_pose_scale(idx[leg], Vector3.ZERO)
	_w("Spine", _ry(twist * 0.25) * _rx(SPIN_LEAN * 0.35))
	_w("Spine1", _ry(twist * 0.6) * _rx(SPIN_LEAN * 0.7))
	var chest := _ry(twist) * _rx(SPIN_LEAN)
	_w("Spine2", chest)
	_w("Neck", _ry(twist * 0.5) * _rx(SPIN_LEAN * 0.5))
	_w("Head", _ry(twist * 0.3) * _rx(SPIN_LEAN * 0.25))
	# Procura por bisseção/iteração o giro do braço que deixa a lâmina em "yaw".
	var psi := deg_to_rad(-119.0) + yaw * 0.83   # estimativa medida; as iterações acertam o resto
	for it in 8:
		_spin_arms(chest, psi)
		var err := wrapf(yaw - (_blade_yaw() + SPIN_BLADE_BIAS), -PI, PI)
		psi += err
	_spin_arms(chest, psi)
	spin_psi = psi
	_apply_cape()
	rig_root.rotation.y = saved_rotation

func _spin_arms(chest: Basis, psi: float) -> void:
	for side in ["Left", "Right"]:
		_w(side + "Arm", _ry(psi) * chest * _rx(SPIN_ARM))
		_w(side + "ForeArm", _ry(psi) * chest * _rx(SPIN_ARM))
		_w(side + "Hand", _ry(psi) * chest * _rx(SPIN_ARM + SPIN_WRIST))

func _pose(c: int) -> void:
	if c >= 100:
		_pose_spin(float(c - 100) / SPIN_STEPS * TAU)
		return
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
		cape_state = {"mode": 0, "ph": ph, "s": 0.0, "twist": twist, "twist_lag": twist, "lean": lean}
	else:
		var s: float = 1.0 if c == 15 else (float(c - 8) + 0.5) / 8.0
		var kv := _attack_key(s)
		lean = kv[0]
		twist = kv[1]
		arm = kv[2]
		wrist = kv[3]
		th_l = kv[4]
		th_r = kv[5]
		kn_l = 0.5 * absf(th_l)
		kn_r = 0.5 * absf(th_r)
		bob = -0.02 * sin(PI * s)
		cape_state = {"mode": 2 if c == 15 else 1, "ph": 0.0, "s": s, "twist": twist, "twist_lag": _attack_key(s - 0.12)[1], "lean": lean}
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
	_apply_cape()
