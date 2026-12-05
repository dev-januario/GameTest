extends SceneTree
## Validação GRÁFICA da oclusão da iluminação pública (item 2 do pedido).
##
## Testa, num cenário mínimo (parede + spot com os MESMOS parâmetros de
## `ScenarioLights`), que:
##   • SEM sombra a luz atravessa a parede (o bug);
##   • COM sombra o chão atrás da parede fica escuro (a correção);
##   • a intensidade no lado iluminado NÃO é reduzida (a luz continua bonita).
##
## Requer framebuffer (display real). Em --headless, sai com código 0 sem
## testar (a suíte de texto valida apenas a configuração).
##
## Uso: godot --path . --script tools/validate_occlusion.gd

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	print("== Validação gráfica da oclusão dos postes ==")
	if DisplayServer.get_name() == "headless":
		print("  [SKIP] headless: sem framebuffer para medir pixels")
		print("RESULTADO: PULADO (headless)")
		quit(0)
		return

	var root3d := Node3D.new()
	root.add_child(root3d)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.01, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.01, 0.01, 0.02)
	env.environment = e
	root3d.add_child(env)

	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = pm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.55, 0.55, 0.55)
	fmat.roughness = 0.95
	floor_mi.material_override = fmat
	root3d.add_child(floor_mi)

	# Parede (fachada) entre a luminária e o quintal.
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(14.0, 6.0, 0.4)
	wall.mesh = bm
	wall.position = Vector3(0, 3.0, 0)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.7, 0.7, 0.7)
	wall.material_override = wmat
	root3d.add_child(wall)

	# Luminária com os parâmetros REAIS do jogo, sobre a rua.
	var spot := SpotLight3D.new()
	spot.light_color = ScenarioLights.LIGHT_COLOR
	spot.light_energy = ScenarioLights.LIGHT_ENERGY
	spot.spot_range = ScenarioLights.SPOT_RANGE
	spot.spot_angle = ScenarioLights.SPOT_ANGLE
	spot.spot_angle_attenuation = ScenarioLights.SPOT_ANGLE_ATTENUATION
	spot.spot_attenuation = ScenarioLights.SPOT_ATTENUATION
	spot.shadow_bias = 0.03
	spot.shadow_normal_bias = 1.2
	spot.position = Vector3(0.0, 7.15, -2.6)
	spot.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	root3d.add_child(spot)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 40.0, 10.0)
	cam.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	cam.fov = 70.0
	root3d.add_child(cam)
	cam.current = true

	var front_off := 0.0
	var behind_off := 0.0
	var front_on := 0.0
	var behind_on := 0.0
	for shadow_on in [false, true]:
		spot.shadow_enabled = shadow_on
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("/tmp/validate_occlusion_%s.png" % ("on" if shadow_on else "off"))
		var pf := cam.unproject_position(Vector3(0.0, 0.0, -5.0))
		var pb := cam.unproject_position(Vector3(0.0, 0.0, 2.0))
		var vf := img.get_pixel(int(pf.x), int(pf.y)).v
		var vb := img.get_pixel(int(pb.x), int(pb.y)).v
		if shadow_on:
			front_on = vf
			behind_on = vb
		else:
			front_off = vf
			behind_off = vb

	_check(behind_off > 0.3,
		"1. SEM sombra a luz atravessa a parede (bug: %.2f)" % behind_off)
	_check(behind_on < 0.10,
		"2. COM sombra a parede bloqueia a luz (%.2f)" % behind_on)
	_check(absf(front_on - front_off) < 0.10,
		"3. Lado iluminado mantém a intensidade (%.2f vs %.2f)" % [front_on, front_off])

	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)