extends SceneTree
## Render final de VERIFICACAO: canteiro ("mato") perto do centro + cruzamento.
##
## O `IntersectionFill` fica em (0, 12, 0) com range 24 e angulo 64, entao o
## cone alcanca o chao num raio de ~7.5 m — cobrindo tambem o canteiro central.
## Este render confirma a melhoria nas duas areas que o usuario citou.
##
## Uso: godot --path . --script tools/verify_ground_fix.gd -- --out=/tmp/vg

var _out: String = "/tmp/vg"
var _cam: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	var world: Node = main.get_node_or_null("World/CityWorld")
	var player := main.get_node_or_null("Player") as Node3D
	world.atmosphere.set_manual(true)
	world.day_night.set_hour(22.0)
	world.atmosphere.set_weather("night_clear", true)
	player.visible = false
	player.set_physics_process(false)
	var pcam := _find_cam(player)
	if pcam != null:
		pcam.current = false

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_cam.far = 500.0
	root.add_child(_cam)
	for i in 40:
		await process_frame

	# Reporta o estado do fill (deve ser sempre false com a correcao).
	var lamps: Node = world.get_node_or_null("ScenarioLights")
	var fill: SpotLight3D = null
	for c in lamps.get_children():
		if c is SpotLight3D and String(c.name) == "IntersectionFill":
			fill = c
	print("[VG] IntersectionFill.shadow_enabled=", fill.shadow_enabled if fill != null else "n/a")

	var views := {
		# Cruzamento (area central relatada).
		"cross": [Vector3(0.5, 1.7, 8.0), Vector3(0.0, 0.0, -6.0)],
		"cross_down": [Vector3(0.5, 2.4, 5.0), Vector3(0.0, 0.0, 0.0)],
		# Canteiro ("mato") visto de perto do centro.
		"median_near": [Vector3(6.0, 1.7, 1.0), Vector3(20.0, 0.15, 1.0)],
		"median_center": [Vector3(-4.0, 1.7, 6.0), Vector3(4.0, 0.15, 0.5)],
		# Rasante pelo asfalto (o angulo em que o defeito aparecia).
		"grazing": [Vector3(0.5, 1.2, 20.0), Vector3(0.0, 0.0, -20.0)],
	}
	for key in views.keys():
		var v: Array = views[key]
		_cam.global_position = v[0]
		_cam.look_at(v[1], Vector3.UP)
		for i in 20:
			_cam.make_current()
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, key])

	print("[VG] done -> ", _out)
	quit(0)


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null