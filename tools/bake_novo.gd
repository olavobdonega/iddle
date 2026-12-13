extends SceneTree
# Gera quadros 2D de um GLB estático (sem esqueleto), por rig automático por regiões + animação procedural.
# Uso: xvfb-run -a godot --resolution 800x600 -s tools/bake_novo.gd -- <modelo.glb> <pasta de saída>
# Depois: python3 tools/bake_warrior.py <pasta de saída> <atlas.png>
# O modelo deve ter 1,0 de altura, pés em y=0, olhando para +Z, braços para baixo (A-pose), espada na mão -X.
const RENDER_SIZE := 768
const UNITS_PER_PIXEL := 4.6 / 144.0          # mesma câmera do herói 3D do jogo
const DRAW_SIZE := Vector2(192, 192)
const HERO_PX := 104.0                        # altura do herói na célula de 192 px
const S := HERO_PX * UNITS_PER_PIXEL          # escala do modelo em unidades do mundo
const CX := -0.005                            # eixo central do corpo (modelo)
# Ossos
const HIPS := 0
const CHEST := 1
const HEAD := 2
const UARM_L := 3
const FARM_L := 4
const UARM_R := 5
const FARM_R := 6
const THIGH_L := 7
const SHIN_L := 8
const FOOT_L := 9
const THIGH_R := 10
const SHIN_R := 11
const FOOT_R := 12
var skel: Skeleton3D
var vp: SubViewport
var rig_root: Node3D
var blade: ShaderMaterial
var halo: ShaderMaterial
var rest_pos: Array[Vector3] = []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	_scene()
	var model := _load_model(args[0])
	_rig(model)
	_sword()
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
	e.ambient_light_energy = 0.9
	env.environment = e
	vp.add_child(env)
	_light(Vector3(3, 5, 5), Color("#fff0dd"), 1.5)
	_light(Vector3(-4, 2, 2), Color("#8fc8ff"), 0.65)
	_light(Vector3(1, 3, -4), Color("#b4a3ff"), 1.0)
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

func _load_model(path: String) -> MeshInstance3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)
	assert(err == OK)
	var node := doc.generate_scene(st)
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			return n
		stack.append_array(n.get_children())
	return null

func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# Pesos por região: até 4 ossos por vértice, em coordenadas do modelo (altura 1,0).
func _weights(p: Vector3) -> Array:
	var dx := p.x - CX
	var ax := absf(dx)
	var y := p.y
	var right := dx < 0.0   # lado -X = mão da espada
	var w := {}
	var arm := 0.0
	if y >= 0.385 and y <= 0.88:
		var thr := lerpf(0.155, 0.115, _smooth(0.46, 0.56, y))
		if ax > thr:
			arm = 1.0 if y <= 0.80 else clampf((0.88 - y) / 0.08, 0.0, 1.0)
	if arm > 0.0:
		var up := _smooth(0.56, 0.66, y)
		w[UARM_R if right else UARM_L] = arm * up
		w[FARM_R if right else FARM_L] = arm * (1.0 - up)
	var rest := 1.0 - arm
	if rest > 0.0:
		var leg := 1.0 - _smooth(0.36, 0.46, y)
		var head := _smooth(0.85, 0.91, y) if ax < 0.10 else 0.0
		var body := (1.0 - leg) * (1.0 - head)
		var hips_w := 1.0 - _smooth(0.47, 0.62, y)
		w[HEAD] = w.get(HEAD, 0.0) + rest * (1.0 - leg) * head
		w[HIPS] = w.get(HIPS, 0.0) + rest * body * hips_w
		w[CHEST] = w.get(CHEST, 0.0) + rest * body * (1.0 - hips_w)
		if leg > 0.0:
			var thigh := _smooth(0.24, 0.33, y)
			var foot := 1.0 - _smooth(0.06, 0.11, y)
			var shin := (1.0 - thigh) * (1.0 - foot)
			var t := THIGH_R if right else THIGH_L
			w[t] = w.get(t, 0.0) + rest * leg * thigh
			w[t + 1] = w.get(t + 1, 0.0) + rest * leg * shin
			w[t + 2] = w.get(t + 2, 0.0) + rest * leg * foot * (1.0 - thigh)
	return _top4(w)

func _top4(w: Dictionary) -> Array:
	var keys := w.keys()
	keys.sort_custom(func(a, b): return w[a] > w[b])
	var ids := [0, 0, 0, 0]
	var ws := [0.0, 0.0, 0.0, 0.0]
	var total := 0.0
	for i in mini(4, keys.size()):
		ids[i] = keys[i]
		ws[i] = w[keys[i]]
		total += ws[i]
	if total <= 0.0:
		ws[0] = 1.0
		total = 1.0
	for i in 4:
		ws[i] = ws[i] / total
	return [ids, ws]

func _rig(mi: MeshInstance3D) -> void:
	var src: ArrayMesh = mi.mesh
	var mat: Material = src.surface_get_material(0)
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := verts.size()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(count * 4)
	weights.resize(count * 4)
	for i in count:
		var r := _weights(verts[i])
		var ids: Array = r[0]
		var ws: Array = r[1]
		for k in 4:
			bones[i * 4 + k] = ids[k]
			weights[i * 4 + k] = ws[k]
		verts[i] = verts[i] * S
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	skel = Skeleton3D.new()
	rig_root.add_child(skel)
	# Posições de repouso (globais, modelo) de cada osso.
	var gp := [
		Vector3(CX, 0.46, 0), Vector3(CX, 0.62, 0), Vector3(CX, 0.87, 0),
		Vector3(CX + 0.17, 0.83, 0), Vector3(CX + 0.175, 0.61, 0),
		Vector3(CX - 0.17, 0.83, 0), Vector3(CX - 0.175, 0.61, 0),
		Vector3(CX + 0.075, 0.45, 0), Vector3(CX + 0.075, 0.29, 0), Vector3(CX + 0.07, 0.08, 0),
		Vector3(CX - 0.075, 0.45, 0), Vector3(CX - 0.075, 0.29, 0), Vector3(CX - 0.07, 0.08, 0),
	]
	var parent := [-1, HIPS, CHEST, CHEST, UARM_L, CHEST, UARM_R, HIPS, THIGH_L, SHIN_L, HIPS, THIGH_R, SHIN_R]
	var names := ["hips", "chest", "head", "uarm_l", "farm_l", "uarm_r", "farm_r", "thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]
	for i in 13:
		skel.add_bone(names[i])
		rest_pos.append((gp[i] as Vector3) * S)
	for i in 13:
		skel.set_bone_parent(i, parent[i])
		var local: Vector3 = rest_pos[i] - (rest_pos[parent[i]] if parent[i] >= 0 else Vector3.ZERO)
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
	skel.reset_bone_poses()
	var skin := Skin.new()
	for i in 13:
		skin.add_bind(i, Transform3D(Basis.IDENTITY, rest_pos[i]).affine_inverse())
	var out := MeshInstance3D.new()
	out.mesh = mesh
	skel.add_child(out)
	out.skin = skin
	out.skeleton = NodePath("..")

func _sword() -> void:
	# Lâmina e guarda no mesmo estilo do herói atual, presos ao antebraço direito.
	var att := BoneAttachment3D.new()
	skel.add_child(att)
	att.bone_name = "farm_r"
	var grip := Node3D.new()
	att.add_child(grip)
	grip.position = Vector3(0.0, -0.17 * S, 0.02 * S)
	grip.rotation.x = deg_to_rad(70.0)
	grip.scale = Vector3.ONE * 1.15
	blade = ShaderMaterial.new()
	blade.shader = preload("res://scripts/shaders/neon_blade.gdshader")
	blade.set_shader_parameter("pulse", 0.7)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#30363d")
	dark.metallic = 0.1
	dark.roughness = 0.7
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#747e84")
	metal.metallic = 0.5
	metal.roughness = 0.4
	var cyan := StandardMaterial3D.new()
	cyan.albedo_color = Color("#8ff6ff")
	cyan.emission_enabled = true
	cyan.emission = Color("#56d9ff")
	var hilt := CylinderMesh.new()
	hilt.top_radius = 0.057
	hilt.bottom_radius = 0.057
	hilt.height = 0.37
	_mi(grip, hilt, Vector3(0, -0.035, 0), dark)
	var pommel := SphereMesh.new()
	pommel.radius = 0.06
	pommel.height = 0.12
	_mi(grip, pommel, Vector3(0, -0.26, 0), cyan)
	var guard := BoxMesh.new()
	guard.size = Vector3(0.42, 0.10, 0.12)
	_mi(grip, guard, Vector3(0, 0.18, 0), metal)
	var block := BoxMesh.new()
	block.size = Vector3(0.11, 0.22, 0.09)
	_mi(grip, block, Vector3(0, 0.34, 0), metal)
	# Lâmina em losango, a mesma construção do herói atual.
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var heights := [0.43, 0.57, 1.25, 1.65, 1.91]
	var widths := [0.045, 0.115, 0.10, 0.062, 0.001]
	for i in heights.size():
		for j in 4:
			var ang := j * PI / 2.0
			v.append(Vector3(cos(ang) * float(widths[i]), float(heights[i]), sin(ang) * float(widths[i]) * 0.48))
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
	var bm := ArrayMesh.new()
	bm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mi(grip, bm, Vector3.ZERO, blade)
	halo = ShaderMaterial.new()
	halo.shader = preload("res://scripts/shaders/neon_halo.gdshader")
	halo.set_shader_parameter("blade_length", 1.91 - 0.43)
	halo.set_shader_parameter("pulse", 0.7)
	halo.render_priority = 1
	var glow := _mi(grip, QuadMesh.new(), Vector3.UP * (0.43 + 1.91) * 0.5, halo)
	glow.extra_cull_margin = 1.5

func _mi(parent: Node3D, m: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = m
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position = at
	return node

# ---- Animação procedural ----
func _rx(bone: int, ang: float, twist := 0.0) -> void:
	skel.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(ang, twist, 0.0)))

func _pose(c: int) -> void:
	skel.reset_bone_poses()
	var lean := 0.0
	var twist := 0.0
	var bob := 0.0
	var th_l := 0.0
	var th_r := 0.0
	var sh_l := 0.0
	var sh_r := 0.0
	var el_l := -0.15
	var el_r := -0.15
	var sn_l := 0.0
	var sn_r := 0.0
	if c < 8:
		var ph := float(c) / 8.0 * TAU
		th_l = -0.7 * sin(ph)
		th_r = 0.7 * sin(ph)
		sn_l = 0.95 * maxf(0.0, cos(ph)) + 0.12
		sn_r = 0.95 * maxf(0.0, -cos(ph)) + 0.12
		sh_l = 0.8 * sin(ph)
		sh_r = -0.25 * sin(ph) - 0.2     # braço da espada quase parado, ligeiramente à frente
		el_l = -1.1 - 0.25 * sin(ph)
		el_r = -0.9
		lean = 0.22
		twist = 0.10 * sin(ph)
		bob = -0.012 - 0.018 * absf(cos(ph))
	else:
		var s: float = 1.0 if c == 15 else (float(c - 8) + 0.5) / 8.0
		var keys := [
			# t,    lean,  twist, sh_r,  el_r,  sh_l,  th_l,  th_r
			[0.00, 0.00, 0.00, 0.0, -0.15, 0.0, 0.0, 0.0],
			[0.18, -0.12, -0.55, -2.3, -0.9, 0.5, 0.35, -0.2],
			[0.38, 0.12, -0.05, -1.7, -0.5, -0.4, -0.45, 0.4],
			[0.55, 0.30, 0.65, -0.9, -0.3, -0.7, -0.7, 0.55],
			[0.80, 0.18, 0.45, -0.5, -0.3, -0.3, -0.3, 0.25],
			[1.00, 0.00, 0.00, 0.0, -0.15, 0.0, 0.0, 0.0],
		]
		var idx := 0
		for i in keys.size() - 1:
			if s >= float(keys[i][0]):
				idx = i
		var a: Array = keys[idx]
		var b: Array = keys[idx + 1]
		var f := _smooth(float(a[0]), float(b[0]), s)
		lean = lerpf(a[1], b[1], f)
		twist = lerpf(a[2], b[2], f)
		sh_r = lerpf(a[3], b[3], f)
		el_r = lerpf(a[4], b[4], f)
		sh_l = lerpf(a[5], b[5], f)
		th_l = lerpf(a[6], b[6], f)
		th_r = lerpf(a[7], b[7], f)
		sn_l = 0.35 * absf(th_l)
		sn_r = 0.35 * absf(th_r)
		el_l = -0.5
		bob = -0.03 * sin(PI * s)
	skel.set_bone_pose_position(HIPS, (skel.get_bone_rest(HIPS) as Transform3D).origin + Vector3(0, bob * S, 0))
	skel.set_bone_pose_rotation(HIPS, Quaternion.from_euler(Vector3(lean * 0.3, -twist * 0.4, 0)))
	skel.set_bone_pose_rotation(CHEST, Quaternion.from_euler(Vector3(lean * 0.7, -twist * 0.6, 0)))
	_rx(UARM_L, sh_l)
	_rx(FARM_L, el_l)
	_rx(UARM_R, sh_r)
	_rx(FARM_R, el_r)
	_rx(THIGH_L, th_l)
	_rx(SHIN_L, sn_l)
	_rx(THIGH_R, th_r)
	_rx(SHIN_R, sn_r)
	_rx(FOOT_L, -0.4 * sn_l)
	_rx(FOOT_R, -0.4 * sn_r)
