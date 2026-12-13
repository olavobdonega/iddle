extends SceneTree
# Renderiza o herói 3D em PNGs brutos (768 px) para montar o atlas 2D com tools/bake_warrior.py.
# Uso: xvfb-run -a godot --resolution 800x600 -s tools/bake_warrior.gd -- <pasta de saída>
# Linhas = direções na tela (N, NE, L, SE, S, SO, O, NO); colunas 0-7 = corrida, 8-15 = ataque.
const RENDER_SIZE := 768
const RUN_FRAMES := 8
const ATTACK_FRAMES := 8

func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var w = load("res://scripts/ui/warrior_3d.gd").new()
	root.add_child(w)
	await process_frame
	await process_frame
	w.viewport.size = Vector2i(RENDER_SIZE, RENDER_SIZE)
	for d in 8:
		var facing := deg_to_rad((d - 2) * 45.0)  # 0 = leste; ângulos de tela (y para baixo)
		for c in RUN_FRAMES + ATTACK_FRAMES:
			var moving := c < RUN_FRAMES
			var swing := -1.0
			if moving:
				# Entra no estado de corrida e fixa a fase do ciclo diretamente (c / 8 do clipe).
				w.imported_state = ""
				w.animate(1.0, facing, true, -1.0, 0.0)
				w.run_phase = float(c) / RUN_FRAMES * TAU
			else:
				var k := c - RUN_FRAMES
				swing = 1.0 if k == ATTACK_FRAMES - 1 else (float(k) + 0.5) / ATTACK_FRAMES
			w.animate(1.0, facing, moving, swing, 0.0)
			await process_frame
			await process_frame
			var img: Image = w.texture().get_image()
			img.save_png("%s/%d_%02d.png" % [out, d, c])
	print("BAKE OK")
	quit()
