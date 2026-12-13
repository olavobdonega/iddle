extends Node
## Cavaleiro V8 e guerreiro V5 de reserva em um SubViewport transparente.
const SIZE := 256
# Margem para a ponta da espada e o halo. Preserva a escala e a posição dos pés.
const DRAW_SIZE := Vector2(192, 192)
const UNITS_PER_PIXEL := 4.6 / 144.0
const ANCHOR := Vector2(96, 151.2)
const V8_BASE := 0.40
const V8_TIP := 2.072
const TRAIL_START := 0.26
const TRAIL_END := 0.73
# O herói corre: um ciclo do clipe "run" a cada 128 px andados (a 200 px/s dá ~0,64 s, o tamanho do clipe).
# O passo do mundo marca 96 px por ciclo, então a fase da corrida é reescalada.
const RUN_STRIDE_SCALE := 96.0 / 128.0
var viewport: SubViewport
var root: Node3D
var body: Node3D
var head: Node3D
var sword: Node3D
var cape: Node3D
var arms: Array[Dictionary] = []
var legs: Array[Dictionary] = []
var armor: StandardMaterial3D
var shade: StandardMaterial3D
var textile: StandardMaterial3D
var rubber: StandardMaterial3D
var dark: StandardMaterial3D
var metal: StandardMaterial3D
var gold: StandardMaterial3D
var cyan: StandardMaterial3D
var visor: StandardMaterial3D
var cloth: StandardMaterial3D
var blade: ShaderMaterial
var halo: ShaderMaterial
var trail: MeshInstance3D
var sphere: SphereMesh
var clock := 0.0
var motion := 0.0
var phase := 0.0
var turned := false
const V8_PATH := "res://assets/cavaleiro_v8_jogo.glb"
var imported_player: AnimationPlayer
var imported_clips: Dictionary = {}
var imported_state := ""
var imported_idle_time := 0.0
var run_phase := 0.0
var last_step := 0.0

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "WarriorRender"
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#b9cee5")
	e.ambient_light_energy = 0.72
	env.environment = e
	scene.add_child(env)
	_light(scene, Vector3(3, 5, 5), Color("#fff0dd"), 1.5)
	_light(scene, Vector3(-4, 2, 2), Color("#8fc8ff"), 0.65)
	_light(scene, Vector3(1, 3, -4), Color("#b4a3ff"), 1.0)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = DRAW_SIZE.y * UNITS_PER_PIXEL
	camera.v_offset = 16.0 * UNITS_PER_PIXEL
	camera.position = Vector3(0, 5.4, 8)
	camera.look_at(Vector3(0, 1.4, 0))
	camera.current = true
	blade = ShaderMaterial.new()
	blade.shader = preload("res://scripts/shaders/neon_blade.gdshader")
	if _try_import_v8(scene):
		animate(0.0, 0.0, false, -1.0)
		return
	sphere = SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	sphere.radius = 1.0
	sphere.height = 2.0
	_make_materials()
	root = _group(scene)
	body = _group(root, Vector3(0, 1.48, 0))
	_build_body()
	_build_head()
	_build_limbs()
	_build_cape()
	_build_sword()
	animate(0.0, 0.0, false, -1.0)

# Usa o GLB exportado pelo Blender quando presente. Mantém a V5 como reserva.
func _try_import_v8(scene: Node3D) -> bool:
	if not ResourceLoader.exists(V8_PATH, "PackedScene"):
		return false
	var packed := ResourceLoader.load(V8_PATH, "PackedScene") as PackedScene
	if packed == null:
		return false
	var holder := _group(scene)
	var model := packed.instantiate()
	holder.add_child(model)
	var player := _find_animation_player(model)
	if player == null:
		holder.free()
		return false
	var clips: Dictionary = {}
	for clip in player.get_animation_list():
		var label := String(clip).get_file().to_lower()
		if label in ["idle", "walk", "run", "attack"]:
			clips[label] = StringName(clip)
	if not (clips.has("idle") and clips.has("walk") and clips.has("attack")):
		holder.free()
		return false
	root = holder
	imported_player = player
	imported_clips = clips
	# Controla a pose pela fase do jogo, não pelo relógio independente do GLB.
	imported_player.speed_scale = 0.0
	_setup_v8_sword(model)
	return true

func _setup_v8_sword(model: Node) -> void:
	var weapon := model.find_child("*Espada*", true, false) as MeshInstance3D
	if weapon == null or weapon.mesh == null:
		return
	var skeleton := weapon.get_parent() as Skeleton3D
	if skeleton == null:
		return
	var bone := skeleton.find_bone("Espada")
	if bone < 0:
		return
	# Somente a lâmina e o fio, sem modificar os materiais compartilhados do GLB.
	blade.set_shader_parameter("imported_blade", true)
	for i in weapon.mesh.get_surface_count():
		var material := weapon.get_active_material(i)
		if material == null:
			continue
		if material.resource_name.contains("Lâmina de plasma"):
			weapon.set_surface_override_material(i, blade)
		elif material.resource_name.contains("Aresta cristalina"):
			var edge := _material(Color("#51dcff"), 0.0, 1.0)
			edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			weapon.set_surface_override_material(i, edge)
	var mount := BoneAttachment3D.new()
	skeleton.add_child(mount)
	mount.bone_idx = bone
	_add_halo(mount, V8_BASE, V8_TIP)
	_build_trail(skeleton, bone)

func _add_halo(parent: Node3D, base: float, tip: float) -> void:
	halo = ShaderMaterial.new()
	halo.shader = preload("res://scripts/shaders/neon_halo.gdshader")
	halo.set_shader_parameter("blade_length", tip - base)
	halo.render_priority = 1
	var glow := _mesh(parent, QuadMesh.new(), Vector3.UP * (base + tip) * 0.5, halo)
	glow.extra_cull_margin = tip - base

func _build_trail(skeleton: Skeleton3D, bone: int) -> void:
	# Amostra uma vez a fase de corte. A faixa acompanha o osso mesmo com poucos
	# quadros por golpe, sem depender do histórico de posições ou do FPS.
	var clip: StringName = imported_clips["attack"]
	var duration := imported_player.get_animation(clip).length
	imported_player.play(clip)
	const STEPS := 24
	var bases := PackedVector3Array()
	var tips := PackedVector3Array()
	for i in STEPS + 1:
		var t := lerpf(TRAIL_START, TRAIL_END, float(i) / STEPS)
		imported_player.seek(t * duration, true)
		var pose := skeleton.get_bone_global_pose(bone)
		bases.append(pose * (Vector3.UP * V8_BASE))
		tips.append(pose * (Vector3.UP * V8_TIP))
	# Suaviza as mudanças bruscas de direção e reserva espaço para o brilho.
	var strip := ImmediateMesh.new()
	strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(1, STEPS):
		var t := lerpf(TRAIL_START, TRAIL_END, float(i) / STEPS)
		var tip := (tips[i - 1] + tips[i] * 2.0 + tips[i + 1]) * 0.25
		strip.surface_set_uv(Vector2(t, 0.0))
		strip.surface_add_vertex(bases[i])
		strip.surface_set_uv(Vector2(t, 1.2))
		strip.surface_add_vertex(bases[i].lerp(tip, 1.2))
	strip.surface_end()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/neon_trail.gdshader")
	trail = _mesh(skeleton, strip, Vector3.ZERO, mat)
	trail.visible = false

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var result := _find_animation_player(child)
		if result != null:
			return result
	return null

func _animate_v8(delta: float, facing: float, moving: bool, swing: float, step: float) -> void:
	var yaw := PI / 2.0 - facing
	if swing >= 0.0 or not turned:
		root.rotation.y = yaw
		turned = true
	else:
		root.rotation.y = lerp_angle(root.rotation.y, yaw, 1.0 - exp(-delta * 22.0))
	var state := "idle"
	if swing >= 0.0:
		state = "attack"
	elif moving:
		state = "run" if imported_clips.has("run") else "walk"
	var clip: StringName = imported_clips[state]
	if imported_state != state:
		imported_player.play(clip)
		imported_state = state
		last_step = step   # a corrida continua de onde estava, sem salto de fase
		if state == "idle":
			imported_idle_time = 0.0
	var duration := imported_player.get_animation(clip).length
	var at := 0.0
	if state == "attack":
		at = clampf(swing, 0.0, 0.9999) * duration
	elif state == "run":
		# Acumula a variação do passo (que dá a volta em TAU) para a fase não pular no recomeço do ciclo.
		var advance := fposmod(step - last_step + PI, TAU) - PI
		last_step = step
		run_phase = fposmod(run_phase + advance * RUN_STRIDE_SCALE, TAU)
		at = run_phase / TAU * duration
	elif state == "walk":
		at = fposmod(step, TAU) / TAU * duration
	else:
		imported_idle_time = fposmod(imported_idle_time + delta, maxf(duration, 0.001))
		at = imported_idle_time
	imported_player.seek(at, true)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func set_render_enabled(enabled: bool) -> void:
	if is_instance_valid(viewport):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if enabled else SubViewport.UPDATE_DISABLED
		viewport.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED

# Reduz o custo do render 3D sem alterar sua dimensão no mundo 2D.
func set_quality(level: int) -> void:
	if not is_instance_valid(viewport):
		return
	var resolutions := [96, 160, 256, 256]
	var lod_thresholds := [8.0, 3.0, 1.0, 0.0]
	var i := clampi(level, 0, 3)
	var pixels: int = resolutions[i]
	viewport.size = Vector2i(pixels, pixels)
	# O Godot usa LODs de malha quando o importador os gerou.
	viewport.mesh_lod_threshold = float(lod_thresholds[i])
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func texture() -> Texture2D:
	if is_instance_valid(viewport):
		return viewport.get_texture()
	return null

func _light(parent: Node3D, at: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	parent.add_child(light)
	light.position = at
	light.look_at(Vector3(0, 1.3, 0))
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = false

func _material(color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _surface_texture(base: Color, woven: bool) -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707 if woven else 1107
	for y in 128:
		for x in 128:
			var v := rng.randf_range(-0.035, 0.035)
			if woven:
				v += -0.06 if x % 4 == 0 or y % 4 == 0 else 0.02
			var c := base.lightened(maxf(v, 0.0)).darkened(maxf(-v, 0.0))
			img.set_pixel(x, y, c)
	if not woven:
		for n in 25:
			var x := rng.randi_range(0, 112)
			var y := rng.randi_range(0, 127)
			for j in rng.randi_range(3, 13):
				img.set_pixel(x + j, clampi(y + j / 3, 0, 127), base.darkened(0.23))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _make_materials() -> void:
	armor = _material(Color.WHITE, 0.28, 0.49)
	armor.albedo_texture = _surface_texture(Color("#d5d4cd"), false)
	shade = _material(Color("#a6a8a4"), 0.24, 0.55)
	textile = _material(Color.WHITE, 0.0, 0.93)
	textile.albedo_texture = _surface_texture(Color("#999994"), true)
	rubber = _material(Color("#41464a"), 0.03, 0.91)
	dark = _material(Color("#30363d"), 0.08, 0.77)
	metal = _material(Color("#747e84"), 0.48, 0.43)
	gold = _material(Color("#b78b43"), 0.48, 0.41)
	cyan = _material(Color("#8ff6ff"), 0.0, 0.35)
	cyan.emission_enabled = true
	cyan.emission = Color("#56d9ff")
	cyan.emission_energy_multiplier = 1.6
	cloth = _material(Color.WHITE, 0.0, 0.95)
	cloth.albedo_texture = _surface_texture(Color("#928e83"), true)
	visor = _material(Color.WHITE, 0.12, 0.25)
	# Reflexo azul-dourado calculado, inclusive o brilho da borda.
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var u := float(x) / 127.0
			var v := float(y) / 127.0
			var c := Color("#164554").lerp(Color("#9d7c3c"), smoothstep(0.44, 0.96, v))
			var g := exp(-Vector2((u - 0.28) * 2.0, (v - 0.24) * 1.4).length_squared() * 19.0)
			c = c.lerp(Color("#c7ffff"), g * 0.92)
			c = c.lerp(Color("#57c8df"), pow(absf(u - 0.5) * 2.0, 7.0) * 0.62)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	visor.albedo_texture = ImageTexture.create_from_image(img)
	visor.emission_enabled = true
	visor.emission = Color("#10313b")
	visor.emission_energy_multiplier = 0.35

func _group(parent: Node3D, at: Vector3 = Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _mesh(parent: Node3D, geometry: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geometry
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position = at
	return node

func _ell(parent: Node3D, at: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var m := _mesh(parent, sphere, at, mat)
	m.scale = radii
	return m

func _box(parent: Node3D, at: Vector3, dims: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	return _mesh(parent, mesh, at, mat)

func _cyl(parent: Node3D, at: Vector3, r: float, h: float, mat: Material, axis: String = "y") -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = 16
	var m := _mesh(parent, mesh, at, mat)
	if axis == "z":
		m.rotation.x = PI / 2.0
	elif axis == "x":
		m.rotation.z = PI / 2.0
	return m

func _line(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var m := _cyl(parent, (a + b) * 0.5, r, a.distance_to(b), mat)
	m.quaternion = Quaternion(Vector3.UP, (b - a).normalized())

func _array_mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# Perfil de tecido anatômico, com dobras calculadas ao redor da articulação.
func _sleeve(parent: Node3D, length: float, profile: Array, folds: float) -> void:
	const ROWS := 20
	const COLS := 20
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var a: Vector3 = profile[0]
		var b: Vector3 = profile[1]
		for j in profile.size() - 1:
			if t >= (profile[j] as Vector3).x:
				a = profile[j]
				b = profile[j + 1]
		var f := smoothstep(a.x, b.x, t)
		var rx := lerpf(a.y, b.y, f)
		var rz := lerpf(a.z, b.z, f)
		for j in COLS + 1:
			var u := float(j) / COLS
			var ang := u * TAU
			var wrinkle := folds * (0.4 + 0.6 * pow(absf(t - 0.5) * 2.0, 2.0)) * (sin(t * TAU * 3.8 + 1.7 * sin(ang)) + 0.35 * sin(t * TAU * 8.0 - ang * 2.0))
			v.append(Vector3((rx + wrinkle) * cos(ang), -t * length, (rz + wrinkle) * sin(ang)))
			n.append(Vector3(cos(ang), 0, sin(ang)))
			uv.append(Vector2(u, t))
			if i < ROWS and j < COLS:
				var k := i * (COLS + 1) + j
				ix.append_array(PackedInt32Array([k, k+1, k+COLS+1, k+1, k+COLS+2, k+COLS+1]))
	_mesh(parent, _array_mesh(v,n,uv,ix), Vector3.ZERO, textile)

# Placa curva esculpida em anéis, com bordas arredondadas em vez de caixas robóticas.
func _shell(parent: Node3D, at: Vector3, points: Array, bulge: float, mat: Material) -> MeshInstance3D:
	var outline: Array[Vector2] = []
	for i in points.size():
		var a: Vector2 = points[posmod(i-1, points.size())]
		var b: Vector2 = points[i]
		var c: Vector2 = points[(i+1)%points.size()]
		var d: Vector2 = points[(i+2)%points.size()]
		for q in 3:
			outline.append(b.cubic_interpolate(c, a, d, float(q)/3.0))
	var count := outline.size()
	var mx := 0.01
	var my := 0.01
	for p in outline:
		mx = maxf(mx, absf(p.x))
		my = maxf(my, absf(p.y))
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var rings := [0.001, 0.33, 0.67, 0.9, 1.0, 0.94]
	for i in rings.size():
		var r: float = rings[i]
		for j in count:
			var p := outline[j] * r
			var z := bulge * (1.0-r*r) - (0.025 if i == rings.size()-1 else 0.0)
			v.append(Vector3(p.x,p.y,z))
			n.append(Vector3(2.0*bulge*p.x/(mx*mx),2.0*bulge*p.y/(my*my),1.0).normalized())
			uv.append(Vector2(0.5+p.x/(2.0*mx),0.5-p.y/(2.0*my)))
			if i < rings.size()-1:
				var k := i*count+j
				var next := i*count+(j+1)%count
				ix.append_array(PackedInt32Array([k,next,k+count,next,next+count,k+count]))
	return _mesh(parent, _array_mesh(v,n,uv,ix),at,mat)

func _bolt(parent: Node3D, at: Vector3, r: float = 0.012) -> void:
	_cyl(parent,at,r,0.009,metal,"z")

func _stripe(parent: Node3D, at: Vector3, w: float, h: float) -> void:
	_box(parent,at,Vector3(w,h,0.012),dark)
	for i in 3:
		var part := _box(parent,at+Vector3((float(i)-1.0)*w*0.27,0,0.009),Vector3(w*0.16,h*0.88,0.006),gold)
		part.rotation.z = -0.34

func _build_body() -> void:
	_ell(body,Vector3(0,0.045,0),Vector3(0.33,0.247,0.24),textile)
	var torso := _group(body,Vector3(0,1.06,0))
	_sleeve(torso,1.06,[Vector3(0,0.27,0.20),Vector3(0.14,0.40,0.245),Vector3(0.31,0.405,0.27),Vector3(0.51,0.34,0.243),Vector3(0.68,0.265,0.205),Vector3(1,0.318,0.235)],0.014)
	_ell(body,Vector3(0,0.79,0),Vector3(0.408,0.33,0.255),textile)
	var chest := [Vector2(-0.39,0.105),Vector2(-0.33,0.213),Vector2(-0.19,0.246),Vector2(0,0.22),Vector2(0.19,0.246),Vector2(0.33,0.213),Vector2(0.39,0.105),Vector2(0.33,-0.075),Vector2(0.235,-0.17),Vector2(0,-0.20),Vector2(-0.235,-0.17),Vector2(-0.33,-0.075)]
	_shell(body,Vector3(0,0.79,0.23),chest,0.09,dark).scale = Vector3(1.035,1.035,1)
	_shell(body,Vector3(0,0.79,0.245),chest,0.09,armor)
	for i in 2:
		_shell(body,Vector3(0,0.33+i*0.115,0.215),[Vector2(-0.20,0.035),Vector2(-0.14,0.065),Vector2(0.14,0.065),Vector2(0.20,0.035),Vector2(0.17,-0.058),Vector2(-0.17,-0.058)],0.025,shade)
	_ell(body,Vector3(0,0.15,0),Vector3(0.339,0.066,0.25),dark)
	_box(body,Vector3(0,0.15,0.258),Vector3(0.15,0.095,0.057),metal)
	_box(body,Vector3(0,0.15,0.293),Vector3(0.103,0.055,0.016),dark)
	for s in [-1.0,1.0]:
		var trap := _ell(body,Vector3(s*0.23,0.965,-0.015),Vector3(0.23,0.15,0.208),textile)
		trap.rotation.z = -s*0.29
		var strap := _group(body,Vector3(s*0.265,0.967,0.255))
		strap.rotation.z = s*0.23
		strap.rotation.x = -0.29
		_box(strap,Vector3.ZERO,Vector3(0.083,0.23,0.031),dark)
		_box(strap,Vector3(0,-0.014,0.017),Vector3(0.10,0.059,0.045),metal)
		_bolt(body,Vector3(s*0.28,0.72,0.29))
		var pouch := _group(body,Vector3(s*0.257,0.045,0.225))
		pouch.rotation.y = s*0.37
		_ell(pouch,Vector3.ZERO,Vector3(0.076,0.095,0.055),dark)
		_box(pouch,Vector3(0,0.034,0.053),Vector3(0.12,0.055,0.024),rubber)
		_box(pouch,Vector3(0,-0.007,0.067),Vector3(0.027,0.05,0.012),metal)
	_stripe(body,Vector3(0.15,0.873,0.337),0.09,0.035)
	_shell(body,Vector3(-0.13,0.82,0.335),[Vector2(-0.05,0.035),Vector2(0,0.058),Vector2(0.05,0.035),Vector2(0.04,-0.025),Vector2(0,-0.05),Vector2(-0.04,-0.025)],0.006,gold)
	_shell(body,Vector3(-0.13,0.82,0.344),[Vector2(-0.035,0.025),Vector2(0,0.042),Vector2(0.035,0.025),Vector2(0.025,-0.025),Vector2(0,-0.035),Vector2(-0.025,-0.025)],0.006,dark)
	_line(body,Vector3(-0.13,0.795,0.354),Vector3(-0.13,0.845,0.354),0.008,cyan)
	# Mochila e cilindros de suporte de vida.
	var pack := _group(body,Vector3(0,0.76,-0.32))
	_ell(pack,Vector3.ZERO,Vector3(0.30,0.34,0.18),dark)
	_ell(pack,Vector3(0,0.01,-0.085),Vector3(0.26,0.30,0.17),armor)
	for s in [-1.0,1.0]:
		_cyl(pack,Vector3(s*0.28,-0.045,-0.07),0.095,0.44,metal)
		_ell(pack,Vector3(s*0.28,0.17,-0.07),Vector3(0.113,0.09,0.11),armor)
		_cyl(pack,Vector3(s*0.28,-0.30,-0.07),0.085,0.09,dark)
		_cyl(pack,Vector3(s*0.28,-0.35,-0.07),0.07,0.024,cyan)
		_line(pack,Vector3(s*0.20,0.29,-0.04),Vector3(s*0.20,0.60 if s<0 else 0.49,-0.04),0.009,metal)
		_line(pack,Vector3(s*0.17,0.26,-0.20),Vector3(s*0.26,0.10,-0.21),0.018,gold)
		_line(pack,Vector3(s*0.26,0.10,-0.21),Vector3(s*0.26,-0.20,-0.20),0.018,gold)

func _build_head() -> void:
	_ell(body,Vector3(0,1.079,0),Vector3(0.215,0.136,0.202),rubber)
	_cyl(body,Vector3(0,1.10,0),0.215,0.064,metal)
	head = _group(body,Vector3(0,1.275,0.019))
	head.scale = Vector3(0.86,0.90,0.91)
	_ell(head,Vector3(0,0.062,0),Vector3(0.31,0.337,0.306),armor)
	var face := [Vector2(-0.252,0.083),Vector2(-0.224,0.177),Vector2(-0.127,0.228),Vector2(0,0.244),Vector2(0.127,0.228),Vector2(0.224,0.177),Vector2(0.252,0.083),Vector2(0.236,-0.029),Vector2(0.176,-0.128),Vector2(0,-0.191),Vector2(-0.176,-0.128),Vector2(-0.236,-0.029)]
	_shell(head,Vector3(0,0.045,0.238),face,0.11,dark).scale = Vector3(1.06,1.06,1)
	_shell(head,Vector3(0,0.045,0.25),face,0.108,gold)
	_shell(head,Vector3(0,0.045,0.27),face,0.107,visor).scale = Vector3(0.89,0.89,1)
	_shell(head,Vector3(0,-0.17,0.218),[Vector2(-0.177,0.02),Vector2(0,-0.038),Vector2(0.177,0.02),Vector2(0.129,-0.064),Vector2(0,-0.083),Vector2(-0.129,-0.064)],0.034,armor)
	for s in [-1.0,1.0]:
		_cyl(head,Vector3(s*0.293,0.025,0),0.081,0.05,metal,"x")
		_cyl(head,Vector3(s*0.326,0.025,0),0.058,0.027,armor,"x")
		_ell(head,Vector3(s*0.253,0.151,0.124),Vector3(0.045,0.063,0.044),metal)
		_ell(head,Vector3(s*0.253,0.157,0.163),Vector3(0.021,0.025,0.012),cyan)
		_bolt(head,Vector3(s*0.116,-0.16,0.255))

func _build_limbs() -> void:
	for side in [-1.0,1.0]:
		var upper := _group(body)
		var fore := _group(body)
		var hand := _group(body)
		_sleeve(upper,0.473,[Vector3(0,0.135,0.132),Vector3(0.13,0.17,0.156),Vector3(0.31,0.16,0.145),Vector3(0.51,0.139,0.13),Vector3(1,0.109,0.11)],0.015)
		_ell(upper,Vector3(0,-0.045,0),Vector3(0.172,0.175,0.163),textile)
		var shoulder := _group(upper,Vector3(side*0.018,-0.055,0.01))
		shoulder.rotation.y = side*0.36
		_shell(shoulder,Vector3(0,0,0.133),[Vector2(-0.145,0.069),Vector2(-0.096,0.135),Vector2(0.056,0.144),Vector2(0.142,0.10),Vector2(0.167,0.015),Vector2(0.117,-0.107),Vector2(0.018,-0.148),Vector2(-0.104,-0.106)],0.062,armor)
		var lateral := _group(upper,Vector3(side*0.126,-0.055,-0.012))
		lateral.rotation.y = side*PI/2
		_shell(lateral,Vector3(0,0,0.02),[Vector2(-0.104,0.095),Vector2(0.087,0.12),Vector2(0.128,0.035),Vector2(0.1,-0.095),Vector2(0,-0.13),Vector2(-0.106,-0.073)],0.044,armor)
		_shell(upper,Vector3(0,-0.25,0.12),[Vector2(-0.094,0.05),Vector2(0.084,0.06),Vector2(0.099,-0.037),Vector2(0.054,-0.081),Vector2(-0.083,-0.069)],0.028,shade)
		_ell(fore,Vector3.ZERO,Vector3(0.112,0.112,0.113),rubber)
		_sleeve(fore,0.44,[Vector3(0,0.108,0.112),Vector3(0.19,0.13,0.125),Vector3(0.39,0.123,0.12),Vector3(0.68,0.101,0.103),Vector3(1,0.084,0.083)],0.017)
		_shell(fore,Vector3(0,-0.197,0.101),[Vector2(-0.089,0.13),Vector2(-0.056,0.16),Vector2(0.06,0.147),Vector2(0.10,0.073),Vector2(0.077,-0.121),Vector2(-0.045,-0.15),Vector2(-0.089,-0.07)],0.042,armor)
		if side < 0:
			_box(fore,Vector3(0,-0.18,0.149),Vector3(0.112,0.075,0.019),dark)
			for i in 4:
				_box(fore,Vector3(-0.027+i*0.018,-0.18,0.163),Vector3(0.009,0.025+(i%3)*0.008,0.006),cyan)
		_ell(hand,Vector3.ZERO,Vector3(0.087,0.10,0.071),rubber)
		_shell(hand,Vector3(0,0.013,0.057),[Vector2(-0.067,0.06),Vector2(0.065,0.06),Vector2(0.078,-0.02),Vector2(0.046,-0.058),Vector2(-0.05,-0.061)],0.018,armor)
		for i in 4:
			_ell(hand,Vector3(-0.057+i*0.038,-0.056,0.04),Vector3(0.02,0.039,0.025),rubber)
			_ell(hand,Vector3(-0.057+i*0.038,-0.053,0.06),Vector3(0.016,0.022,0.012),shade)
		_ell(hand,Vector3(side*0.07,-0.016,0.025),Vector3(0.026,0.052,0.027),rubber)
		arms.append({"s":side,"upper":upper,"lower":fore,"hand":hand})
		var thigh := _group(root)
		var shin := _group(root)
		var foot := _group(root)
		_sleeve(thigh,0.65,[Vector3(0,0.161,0.163),Vector3(0.20,0.183,0.181),Vector3(0.46,0.166,0.161),Vector3(0.74,0.137,0.134),Vector3(1,0.127,0.126)],0.022)
		_shell(thigh,Vector3(0,-0.225,0.146),[Vector2(-0.135,0.13),Vector2(-0.10,0.19),Vector2(0.105,0.17),Vector2(0.142,0.085),Vector2(0.11,-0.155),Vector2(0.035,-0.18),Vector2(-0.10,-0.135)],0.036,armor)
		_ell(thigh,Vector3(0,-0.42,0),Vector3(0.15,0.035,0.15),dark)
		if side < 0:
			_ell(thigh,Vector3(-0.17,-0.25,0.035),Vector3(0.075,0.12,0.085),dark)
			_box(thigh,Vector3(-0.17,-0.22,0.115),Vector3(0.075,0.045,0.015),metal)
		_ell(shin,Vector3.ZERO,Vector3(0.145,0.145,0.145),rubber)
		_shell(shin,Vector3(0,0,0.122),[Vector2(-0.123,0.053),Vector2(-0.08,0.117),Vector2(0.06,0.129),Vector2(0.129,0.052),Vector2(0.112,-0.068),Vector2(0.018,-0.135),Vector2(-0.076,-0.111)],0.077,armor)
		_sleeve(shin,0.63,[Vector3(0,0.126,0.127),Vector3(0.22,0.128,0.131),Vector3(0.48,0.144,0.145),Vector3(0.76,0.111,0.12),Vector3(1,0.095,0.105)],0.017)
		_shell(shin,Vector3(0,-0.36,0.096),[Vector2(-0.12,0.155),Vector2(-0.075,0.185),Vector2(0.095,0.17),Vector2(0.132,0.06),Vector2(0.10,-0.085),Vector2(0.043,-0.197),Vector2(-0.085,-0.177),Vector2(-0.123,-0.075)],0.075,armor)
		_stripe(shin,Vector3(0,-0.265,0.177),0.11,0.045)
		_ell(foot,Vector3(0,-0.139,0.077),Vector3(0.14,0.049,0.215),dark)
		_ell(foot,Vector3(0,-0.062,0.063),Vector3(0.13,0.098,0.192),rubber)
		_ell(foot,Vector3(0,-0.047,0.164),Vector3(0.128,0.072,0.13),armor)
		_shell(foot,Vector3(0,0.012,0.119),[Vector2(-0.108,0.024),Vector2(0.108,0.024),Vector2(0.107,-0.021),Vector2(-0.107,-0.021)],0.017,shade)
		for i in 4:
			_box(foot,Vector3(0,-0.169,-0.07+i*0.087),Vector3(0.22,0.024,0.044),rubber)
		legs.append({"s":side,"upper":thigh,"lower":shin,"foot":foot})

func _build_cape() -> void:
	cape = _group(body,Vector3(0,0.98,-0.27))
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	const COLS := 20
	const ROWS := 20
	for j in ROWS+1:
		var t := float(j)/ROWS
		for i in COLS+1:
			var u := float(i)/COLS
			var s := u*2.0-1.0
			var tear := (0.018+0.12*pow(absf(sin(u*37.0)),8.0)+0.19*pow(absf(sin(u*17.0+1.0)),12.0))*pow(t,10.0)
			var wave := sin(u*TAU*2.5-t*5.0)
			v.append(Vector3(s*(0.32+0.37*t)-0.16*t*t,-t*1.43+tear,-0.24*t-0.10*t*t+0.07*wave*t))
			n.append(Vector3(0,0,-1))
			uv.append(Vector2(u,t))
			if j<ROWS and i<COLS:
				var k := j*(COLS+1)+i
				ix.append_array(PackedInt32Array([k,k+1,k+COLS+1,k+1,k+COLS+2,k+COLS+1]))
	_mesh(cape,_array_mesh(v,n,uv,ix),Vector3.ZERO,cloth)
	for s in [-1.0,1.0]:
		_cyl(body,Vector3(s*0.355,0.99,-0.21),0.045,0.025,gold,"z")

func _build_sword() -> void:
	sword = _group(body)
	_cyl(sword,Vector3(0,-0.035,0),0.057,0.37,dark)
	for i in 6:
		_cyl(sword,Vector3(0,-0.20+i*0.06,0),0.065,0.015,metal)
	_cyl(sword,Vector3(0,-0.255,0),0.083,0.07,metal)
	_ell(sword,Vector3(0,-0.292,0),Vector3(0.045,0.037,0.045),cyan)
	_box(sword,Vector3(0,0.18,0),Vector3(0.35,0.10,0.115),metal)
	for s in [-1.0,1.0]:
		var guard := _box(sword,Vector3(s*0.17,0.19,0),Vector3(0.17,0.075,0.10),dark)
		guard.rotation.z = s*0.32
	_cyl(sword,Vector3(0,0.18,0),0.09,0.13,dark,"z")
	_ell(sword,Vector3(0,0.18,0.075),Vector3(0.052,0.052,0.025),cyan)
	_ell(sword,Vector3(0,0.18,-0.075),Vector3(0.052,0.052,0.025),cyan)
	_box(sword,Vector3(0,0.34,0),Vector3(0.11,0.22,0.09),metal)
	for i in 4:
		_box(sword,Vector3(0,0.27+i*0.045,0.054),Vector3(0.065,0.02,0.016),cyan)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var heights := [0.43,0.57,1.25,1.65,1.91]
	var widths := [0.045,0.115,0.10,0.062,0.001]
	for i in heights.size():
		for j in 4:
			var ang := j*PI/2.0
			v.append(Vector3(cos(ang)*float(widths[i]),float(heights[i]),sin(ang)*float(widths[i])*0.48))
			n.append(Vector3(cos(ang),0,sin(ang)))
			uv.append(Vector2(0.5 if j%2==1 else (0.0 if j==0 else 1.0),float(i)/4.0))
			if i<heights.size()-1:
				var k := i*4+j
				var next := i*4+(j+1)%4
				ix.append_array(PackedInt32Array([k,next,k+4,next,next+4,k+4]))
	_mesh(sword,_array_mesh(v,n,uv,ix),Vector3.ZERO,blade)
	_add_halo(sword, heights.front(), heights.back())

func _joint(a: Vector3,b: Vector3,l1: float,l2: float,pole: Vector3) -> Vector3:
	var d := (b-a).normalized()
	var length := clampf(a.distance_to(b),0.02,l1+l2-0.002)
	var along := (l1*l1-l2*l2+length*length)/(2.0*length)
	var h := sqrt(maxf(0.0,l1*l1-along*along))
	var p := pole-d*pole.dot(d)
	if p.length_squared()<0.000001:
		p = Vector3.BACK-d*d.z
	return a+d*along+p.normalized()*h

func _orient(node: Node3D,a: Vector3,b: Vector3) -> void:
	node.position = a
	node.quaternion = Quaternion(Vector3.DOWN,(b-a).normalized())

func animate(delta: float, facing: float, moving: bool, swing: float, step: float = 0.0) -> void:
	if not is_instance_valid(root):
		return
	clock += delta
	var pulse := 0.5 + 0.5 * sin(clock * 4.0)
	if swing >= 0.0:
		pulse = lerpf(pulse, 1.35, sin(PI * swing))
	blade.set_shader_parameter("pulse", pulse)
	if halo:
		halo.set_shader_parameter("pulse", pulse)
	if trail:
		trail.visible = swing > TRAIL_START and swing < 0.9
		if trail.visible:
			(trail.material_override as ShaderMaterial).set_shader_parameter("swing", swing)
	if is_instance_valid(imported_player):
		_animate_v8(delta, facing, moving, swing, step)
		return
	motion = lerpf(motion,1.0 if moving else 0.0,1.0-exp(-delta*14.0))
	if moving:
		phase = step
	# O personagem olha para +Z; a câmera converte +Z em sul na tela.
	var yaw := PI/2.0-facing
	if swing >= 0.0 or not turned:
		root.rotation.y = yaw
		turned = true
	else:
		root.rotation.y = lerp_angle(root.rotation.y,yaw,1.0-exp(-delta*22.0))
	var w := motion
	var ph := phase
	var breath := sin(clock*2.4)
	var p := Vector3(0.27+0.025*sin(ph)*w,0.55+0.012*breath+0.025*cos(ph*2.0)*w,0.55)
	var axis := Vector3(0.51+0.06*sin(ph)*w,0.85,0.13).normalized()
	var twist := 0.0
	var bob := 0.0
	var attack := 0.0
	if swing >= 0.0:
		var times := [0.0,0.16,0.30,0.41,0.53,0.68,0.85,1.0]
		var positions := [Vector3(0.29,0.56,0.57),Vector3(0.34,0.76,0.38),Vector3(0.28,1.01,0.31),Vector3(0.12,0.83,0.65),Vector3(-0.16,0.48,0.62),Vector3(-0.12,0.39,0.59),Vector3(0.24,0.53,0.57),Vector3(0.29,0.56,0.57)]
		var axes := [Vector3(0.51,0.85,0.13),Vector3(0.65,0.72,-0.45),Vector3(0.20,0.95,-0.38),Vector3(0.71,0.25,0.85),Vector3(-0.89,-0.12,0.40),Vector3(-0.80,-0.12,0.53),Vector3(0.42,0.87,0.20),Vector3(0.51,0.85,0.13)]
		var twists := [0.0,-0.23,-0.38,0.1,0.37,0.27,0.03,0.0]
		var bobs := [0.0,-0.045,-0.09,-0.055,-0.07,-0.045,-0.01,0.0]
		var index := 0
		for i in times.size()-1:
			if swing>=float(times[i]):
				index=i
		var f := smoothstep(float(times[index]),float(times[index+1]),swing)
		p = (positions[index] as Vector3).lerp(positions[index+1],f)
		axis = (axes[index] as Vector3).normalized().lerp((axes[index+1] as Vector3).normalized(),f).normalized()
		twist = lerpf(twists[index],twists[index+1],f)
		bob = lerpf(bobs[index],bobs[index+1],f)
		attack = sin(clampf(swing,0.0,1.0)*PI)
	body.position = Vector3(sin(ph)*0.021*w,1.48-0.048*w+(1.0-cos(ph*2.0))*0.023*w+0.008*breath*(1.0-w)+bob,0)
	body.rotation = Vector3(0.035*w+0.035*attack,sin(ph)*0.085*w+twist,sin(ph)*0.035*w-0.022*attack)
	head.rotation = Vector3(0.035-0.018*breath*(1.0-w),-body.rotation.y*0.47,0)
	for limb in legs:
		var s: float = limb["s"]
		var gait := ph+(0.0 if s>0 else PI)
		var lift := 0.13*w*pow(maxf(0.0,cos(gait)),1.2)
		var hip := body.transform*Vector3(s*0.195,-0.065,0)
		var ankle := Vector3(s*(0.31-0.09*w+0.055*attack),0.186+lift,sin(gait)*0.32*w+s*0.065*(1.0-w)+s*0.12*attack)
		if hip.distance_to(ankle)>1.278:
			ankle=hip+(ankle-hip).normalized()*1.278
		var knee := _joint(hip,ankle,0.65,0.63,Vector3(s*0.12,0,1))
		_orient(limb["upper"],hip,knee)
		_orient(limb["lower"],knee,ankle)
		var foot: Node3D = limb["foot"]
		foot.position = ankle
		foot.rotation = Vector3(-maxf(0.0,cos(gait))*0.20*w,s*0.105,0)
	sword.position = p
	sword.quaternion = Quaternion(Vector3.UP,axis)
	for i in 8:
		for limb in arms:
			var s: float = limb["s"]
			var sh := Vector3(s*0.465,0.90,0)
			var wr := sword.transform*Vector3(0,0.065 if s>0 else -0.135,0)
			var d := wr-sh
			if d.length()>0.907:
				sword.position -= d.normalized()*(d.length()-0.907)
	for limb in arms:
		var s: float = limb["s"]
		var shoulder := Vector3(s*0.465,0.90,0)
		var wrist := sword.transform*Vector3(0,0.065 if s>0 else -0.135,0)
		var elbow := _joint(shoulder,wrist,0.473,0.44,Vector3(s*0.65,-0.82,-0.12))
		_orient(limb["upper"],shoulder,elbow)
		_orient(limb["lower"],elbow,wrist)
		var hand: Node3D = limb["hand"]
		hand.position = wrist
		hand.quaternion = sword.quaternion
		hand.rotate_object_local(Vector3.BACK,-0.90 if s>0 else -1.25)
	cape.rotation = Vector3(-0.12*w+0.035*sin(clock*3.0),0.10*sin(clock*2.0)+0.08*attack,0.04*sin(clock*2.3))
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
