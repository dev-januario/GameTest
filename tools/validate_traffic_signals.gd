extends SceneTree
## Testes automatizados dos SEMÁFOROS (change `add-traffic-signal-models`).
##
## Uso:
##   godot --headless --path . --script tools/validate_traffic_signals.gd
##
## Cada verificação imprime [OK]/[FAIL]; código de saída 1 se alguma falhar.
##
## Cobre:
##   P  plano de tempos (puro): sem conflito, vermelho geral, durações, ordem
##   C  controlador do cruzamento: deltas variados, speed-up, set_time, contador
##   M  modelos: layout das lentes, timer, braço, lentes acesas/apagadas
##   V  vitrine: cena instancia e roda um ciclo inteiro sem conflito
##
## Os scripts são carregados com `load()` (e não pelo `class_name`) para que a
## ausência de um deles vire um [FAIL] legível, não um erro de parse.

const PLAN_PATH := "res://scripts/traffic/traffic_signal_plan.gd"
const CONTROLLER_PATH := "res://scripts/traffic/traffic_signal_controller.gd"
const HEAD_PATH := "res://scripts/traffic/traffic_signal_head.gd"
const KIT_PATH := "res://scripts/traffic/traffic_signal_kit.gd"
const COUNTDOWN_SHADER := "res://shaders/signal_countdown.gdshader"
const SHOWCASE_SCENE := "res://scenes/testing/TrafficSignalShowcase.tscn"

## Variantes (espelham `TrafficSignalHead.Variant`).
const AVENUE := 0
const STREET := 1

## Aspectos (espelham `TrafficSignalPlan.Aspect`).
const RED := 0
const AMBER := 1
const GREEN := 2

const SAMPLE_STEP := 0.05
const EPS := 0.0001

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	print("== Validação dos semáforos ==")
	_test_plan()
	_test_controller()
	_test_models()
	await _test_showcase()
	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)


# ------------------------------------------------------------ Helpers -----

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


func _load_script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Script


func _new_plan(green: float = 30.0, amber: float = 5.0, all_red: float = 2.0) -> RefCounted:
	var script := _load_script(PLAN_PATH)
	if script == null:
		return null
	var plan: RefCounted = script.new()
	plan.configure([green, green], amber, all_red)
	return plan


## Mede, amostrando o plano, as durações contínuas de cada aspecto do grupo e
## se há conflito / vermelho geral. Devolve um resumo.
func _sample_plan(plan: RefCounted, cycles: int) -> Dictionary:
	var cycle: float = plan.cycle_length()
	var total := cycle * float(cycles)
	var conflicts := 0
	var all_red_time := 0.0
	var bad_order := 0
	var durations := [{}, {}]  # grupo -> aspecto -> Array[float]
	var run_start := [0.0, 0.0]
	var prev := [-1, -1]
	var t := 0.0
	while t <= total + EPS:
		var a0: int = plan.state_at(t, 0)["aspect"]
		var a1: int = plan.state_at(t, 1)["aspect"]
		if a0 != RED and a1 != RED:
			conflicts += 1
		if a0 == RED and a1 == RED:
			all_red_time += SAMPLE_STEP
		var now := [a0, a1]
		for g in 2:
			if prev[g] != -1 and now[g] != prev[g]:
				# Ordem válida: verde -> amarelo -> vermelho -> verde.
				var expected := {GREEN: AMBER, AMBER: RED, RED: GREEN}
				if expected[prev[g]] != now[g]:
					bad_order += 1
				if run_start[g] > EPS:  # descarta o primeiro trecho (parcial)
					var list: Array = durations[g].get(prev[g], [])
					list.append(t - run_start[g])
					durations[g][prev[g]] = list
				run_start[g] = t
			prev[g] = now[g]
		t += SAMPLE_STEP
	return {
		"conflicts": conflicts,
		"all_red_per_cycle": all_red_time / float(cycles),
		"bad_order": bad_order,
		"durations": durations,
	}


func _durations_close(list: Array, expected: float) -> bool:
	if list.is_empty():
		return false
	for d in list:
		if absf(float(d) - expected) > SAMPLE_STEP * 1.5:
			return false
	return true


# ---------------------------------------------------------- P: plano ------

func _test_plan() -> void:
	print("-- P: plano de tempos")
	var plan := _new_plan()
	_check(plan != null, "P1  script do plano existe (%s)" % PLAN_PATH)
	if plan == null:
		return

	_check(absf(plan.cycle_length() - 74.0) < EPS, "P2  ciclo padrão = 74 s (%.2f)" % plan.cycle_length())
	_check(absf(plan.red_length(0) - 39.0) < EPS and absf(plan.red_length(1) - 39.0) < EPS,
			"P3  vermelho calculado = 39 s nos dois grupos")

	var s := _sample_plan(plan, 5)
	_check(s["conflicts"] == 0, "P4  5 ciclos a cada 0,05 s: nunca A e B verdes/amarelos juntos (%d)" % s["conflicts"])
	_check(absf(s["all_red_per_cycle"] - 4.0) < SAMPLE_STEP * 3.0,
			"P5  vermelho geral = 2 s em cada troca (%.2f s/ciclo, esperado 4)" % s["all_red_per_cycle"])
	_check(s["bad_order"] == 0, "P6  ordem verde -> amarelo -> vermelho -> verde, sem pular")
	for g in 2:
		var d: Dictionary = s["durations"][g]
		_check(_durations_close(d.get(GREEN, []), 30.0), "P7  grupo %s: verde dura 30 s" % "AB"[g])
		_check(_durations_close(d.get(AMBER, []), 5.0), "P8  grupo %s: amarelo dura 5 s" % "AB"[g])
		_check(_durations_close(d.get(RED, []), 39.0), "P9  grupo %s: vermelho dura 39 s" % "AB"[g])

	# Linha do tempo de D2 em pontos exatos.
	var expect := [
		[0.5, GREEN, RED], [29.9, GREEN, RED], [30.1, AMBER, RED], [34.9, AMBER, RED],
		[35.5, RED, RED], [36.9, RED, RED], [37.1, RED, GREEN], [66.9, RED, GREEN],
		[67.1, RED, AMBER], [71.9, RED, AMBER], [72.5, RED, RED], [74.5, GREEN, RED],
	]
	var timeline_ok := true
	for e in expect:
		if plan.state_at(e[0], 0)["aspect"] != e[1] or plan.state_at(e[0], 1)["aspect"] != e[2]:
			timeline_ok = false
			print("        divergência em t=%.1f" % e[0])
	_check(timeline_ok, "P10 linha do tempo de D2 (A verde 0-30, amarelo 30-35, geral 35-37, B verde 37-67, ...)")

	# Tempo restante (base do temporizador).
	_check(absf(plan.state_at(0.0, 0)["remaining"] - 30.0) < EPS, "P11 início do verde: restam 30 s")
	_check(absf(plan.state_at(0.0, 1)["remaining"] - 37.0) < EPS,
			"P12 grupo B em t=0: faltam 37 s para o verde (já passou parte do vermelho)")
	_check(absf(plan.state_at(35.0, 0)["remaining"] - 39.0) < EPS, "P13 início do vermelho de A: restam 39 s")
	_check(plan.display_seconds(30.0) == 30 and plan.display_seconds(0.4) == 1
			and plan.display_seconds(29.01) == 30 and plan.display_seconds(150.0) == 99,
			"P14 contador = ceil(restante), limitado a 99")

	# Plano customizado: verde 23 -> vermelho 32, regras mantidas.
	var custom := _new_plan(23.0, 5.0, 2.0)
	_check(absf(custom.red_length(0) - 32.0) < EPS and absf(custom.cycle_length() - 60.0) < EPS,
			"P15 plano verde 23 s: vermelho 32 s, ciclo 60 s")
	var cs := _sample_plan(custom, 5)
	_check(cs["conflicts"] == 0 and cs["bad_order"] == 0
			and absf(cs["all_red_per_cycle"] - 4.0) < SAMPLE_STEP * 3.0,
			"P16 plano customizado mantém sem conflito, ordem e vermelho geral")

	# Tempo negativo e muito grande continuam coerentes (função de t mod ciclo).
	_check(plan.state_at(-74.0 + 10.0, 0)["aspect"] == GREEN
			and plan.state_at(74.0 * 1000.0 + 10.0, 0)["aspect"] == GREEN,
			"P17 estado é periódico (t negativo e t grande)")


# ---------------------------------------------------- C: controlador ------

func _new_controller() -> Node:
	var script := _load_script(CONTROLLER_PATH)
	if script == null:
		return null
	var c: Node = script.new()
	root.add_child(c)
	# Os testes avançam o tempo à mão; o _process não deve somar frames reais.
	c.set_process(false)
	return c


## Confere se o controlador mostra exatamente o estado do plano no seu tempo.
func _controller_matches_plan(c: Node) -> bool:
	for g in 2:
		var st: Dictionary = c.get_plan().state_at(c.time, g)
		if c.aspect(g) != st["aspect"]:
			return false
		if absf(c.remaining(g) - st["remaining"]) > EPS:
			return false
		if c.display_value(g) != c.get_plan().display_seconds(st["remaining"]):
			return false
	return true


func _test_controller() -> void:
	print("-- C: controlador do cruzamento")
	var c := _new_controller()
	_check(c != null, "C1  script do controlador existe (%s)" % CONTROLLER_PATH)
	if c == null:
		return
	var cp: RefCounted = c.get_plan()
	_check(cp != null and absf(cp.cycle_length() - 74.0) < EPS
			and cp.group_count() == 2, "C2  padrão: 2 grupos, ciclo 74 s")
	c.queue_free()

	# Deltas variados (frame rate diferente) e speed-up dão o mesmo estado.
	for cfg in [[0.016, 1.0], [0.1, 1.0], [0.5, 1.0], [0.016, 20.0]]:
		var ctl := _new_controller()
		ctl.speed = cfg[1]
		var ok := true
		var steps := 0
		while ctl.time < 2.0 * 74.0 + 1.0:
			ctl.advance(cfg[0])
			steps += 1
			if not _controller_matches_plan(ctl):
				ok = false
				break
		var t_ok := absf(ctl.time - float(steps) * cfg[0] * cfg[1]) < 0.01
		_check(ok and t_ok, "C3  delta %.3f s, velocidade %.0f×: estado = plano em 2 ciclos" % [cfg[0], cfg[1]])
		ctl.queue_free()

	var c2 := _new_controller()
	var set_ok := true
	for t in [0.0, 29.99, 30.0, 35.5, 37.0, 71.9, 1234.5, 3.0]:
		c2.set_time(t)
		if not _controller_matches_plan(c2):
			set_ok = false
	_check(set_ok, "C4  set_time em instantes arbitrários (inclusive para trás) = plano")

	c2.set_time(0.0)
	var d0: int = c2.display_value(0)
	c2.set_time(29.5)
	var d1: int = c2.display_value(0)
	c2.set_time(30.0)
	var d2: int = c2.display_value(0)
	var a2: int = c2.aspect(0)
	c2.set_time(35.0)
	var d3: int = c2.display_value(0)
	c2.set_time(73.5)
	var d4: int = c2.display_value(0)
	_check(d0 == 30 and d1 == 1, "C5  verde conta 30 -> 01 (%d, %d)" % [d0, d1])
	_check(a2 == AMBER and d2 == 5, "C6  amarelo começa em 5 (%d)" % d2)
	_check(d3 == 39 and d4 == 1, "C7  vermelho conta 39 -> 01 até o próximo verde (%d, %d)" % [d3, d4])
	c2.queue_free()

	# Sinal aspect_changed na ordem certa ao longo de um ciclo.
	var c3 := _new_controller()
	var seen: Array = []
	c3.aspect_changed.connect(func(g: int, a: int) -> void:
		if g == 0:
			seen.append(a))
	for i in 760:  # 76 s
		c3.advance(0.1)
	_check(seen == [AMBER, RED, GREEN], "C8  aspect_changed do grupo A: amarelo, vermelho, verde (%s)" % str(seen))

	# Pausa congela o tempo.
	c3.paused = true
	var before: float = c3.time
	c3.advance(5.0)
	_check(absf(c3.time - before) < EPS, "C9  pausado: o tempo não avança")
	c3.queue_free()


# ------------------------------------------------------- M: modelos -------

func _new_head(variant: int, group: int = 0, controller: Node = null) -> Node3D:
	var script := _load_script(HEAD_PATH)
	if script == null:
		return null
	var h: Node3D = script.new()
	h.variant = variant
	h.group = group
	root.add_child(h)
	h.build()
	if controller != null:
		controller.register_head(h, group)
	return h


## Centro (local à cabeça) da AABB de um nó-malha filho.
func _local_center(head: Node3D, child: String) -> Vector3:
	var mi := head.get_node_or_null(child) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return Vector3.INF
	var box: AABB = mi.transform * mi.mesh.get_aabb()
	return box.get_center()


func _local_aabb(head: Node3D, child: String) -> AABB:
	var mi := head.get_node_or_null(child) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return AABB()
	return mi.transform * mi.mesh.get_aabb()


func _lenses_of(head: Node3D, aspect: int) -> Array:
	var out := []
	for info in head.lens_info():
		if info["aspect"] == aspect:
			out.append(info)
	return out


## Aspectos com lente acesa (pelo material aplicado, não por flag interna).
func _lit_aspects(head: Node3D, kit: Script) -> Array:
	var out := []
	for info in head.lens_info():
		var mi: MeshInstance3D = info["node"]
		if mi.material_override == kit.lens_material(info["aspect"], true):
			if not out.has(info["aspect"]):
				out.append(info["aspect"])
		elif mi.material_override != kit.lens_material(info["aspect"], false):
			out.append(-1)  # material desconhecido
	return out


func _test_models() -> void:
	print("-- M: modelos")
	var kit := _load_script(KIT_PATH)
	_check(kit != null, "M1  script do kit existe (%s)" % KIT_PATH)
	var ave := _new_head(AVENUE)
	var street := _new_head(STREET)
	_check(ave != null and street != null, "M2  script da cabeça existe (%s)" % HEAD_PATH)
	if kit == null or ave == null or street == null:
		return

	# Materiais compartilhados.
	var same := true
	for a in [RED, AMBER, GREEN]:
		for lit in [true, false]:
			if kit.lens_material(a, lit) != kit.lens_material(a, lit):
				same = false
	_check(same, "M3  materiais de lente pedidos duas vezes são a mesma instância")
	var tinted := true
	for a in [RED, AMBER, GREEN]:
		var on: StandardMaterial3D = kit.lens_material(a, true)
		var off: StandardMaterial3D = kit.lens_material(a, false)
		var hue_on := on.emission.h
		var hue_off := off.albedo_color.h
		var dh := absf(hue_on - hue_off)
		dh = minf(dh, 1.0 - dh)
		if dh > 0.06 or off.albedo_color.s < 0.5 or off.albedo_color.v > 0.45:
			tinted = false
			print("        lente %d apagada: %s (acesa %s)" % [a, off.albedo_color, on.emission])
		if not on.emission_enabled or on.emission_energy_multiplier < 3.0:
			tinted = false
	_check(tinted, "M4  lente apagada = vidro escuro tingido da própria cor; acesa = emissiva forte")
	var led_ok: bool = kit.lens_material(RED, true).emission_texture != null \
			and kit.lens_material(RED, true).emission_texture == kit.lens_material(GREEN, true).emission_texture
	_check(led_ok, "M5  textura de pontos de LED única e compartilhada pelas lentes acesas")

	# Layout da avenida: T.
	var reds := _lenses_of(ave, RED)
	var ambers := _lenses_of(ave, AMBER)
	var greens := _lenses_of(ave, GREEN)
	_check(reds.size() == 2 and ambers.size() == 1 and greens.size() == 1,
			"M6  avenida: 2 vermelhos, 1 amarelo, 1 verde")
	if reds.size() == 2 and ambers.size() == 1 and greens.size() == 1:
		var r0: Vector3 = reds[0]["position"]
		var r1: Vector3 = reds[1]["position"]
		var am: Vector3 = ambers[0]["position"]
		var gr: Vector3 = greens[0]["position"]
		var mid_x := (r0.x + r1.x) * 0.5
		_check(absf(r0.y - r1.y) < 0.001 and absf(r0.x - r1.x) > 0.2,
				"M7  avenida: vermelhos lado a lado na mesma altura")
		_check(am.y < r0.y - 0.1 and gr.y < am.y - 0.1,
				"M8  avenida: amarelo abaixo dos vermelhos e verde abaixo do amarelo")
		_check(absf(am.x - mid_x) < 0.001 and absf(gr.x - mid_x) < 0.001,
				"M9  avenida: amarelo e verde centrados entre os vermelhos")

	# Layout da rua: coluna vermelho / amarelo / verde.
	var sr := _lenses_of(street, RED)
	var sa := _lenses_of(street, AMBER)
	var sg := _lenses_of(street, GREEN)
	var col_ok := sr.size() == 1 and sa.size() == 1 and sg.size() == 1
	if col_ok:
		var pr: Vector3 = sr[0]["position"]
		var pa: Vector3 = sa[0]["position"]
		var pg: Vector3 = sg[0]["position"]
		col_ok = pr.y > pa.y + 0.1 and pa.y > pg.y + 0.1 \
				and absf(pr.x - pa.x) < 0.001 and absf(pa.x - pg.x) < 0.001
	_check(col_ok, "M10 rua: 1 vermelho, 1 amarelo, 1 verde empilhados de cima para baixo")

	# Lentes voltadas para a frente (+Z) e palas por cima de cada lente.
	var front_ok := true
	for h in [ave, street]:
		# A AABB da carcaça inclui as palas (que avançam em +Z); a face da
		# carcaça fica em FRONT_Z.
		for info in h.lens_info():
			if info["position"].z < h.FRONT_Z or info["position"].z > h.FRONT_Z + 0.02:
				front_ok = false
	_check(front_ok, "M11 lentes na face frontal (+Z) da carcaça")
	_check(ave.visor_count() == 4 and street.visor_count() == 3, "M12 uma pala por lente (4 na avenida, 3 na rua)")

	# Timer à direita com suporte; braço só na rua.
	for h in [ave, street]:
		var name: String = "avenida" if h == ave else "rua"
		var housing := _local_aabb(h, "Housing")
		var timer := _local_aabb(h, "Timer")
		var bracket := _local_aabb(h, "Bracket")
		var display := h.get_node_or_null("TimerDisplay") as MeshInstance3D
		_check(timer.size != Vector3.ZERO and timer.position.x > housing.end.x - 0.001,
				"M13 %s: temporizador à direita da carcaça" % name)
		_check(bracket.size != Vector3.ZERO and bracket.position.x <= housing.end.x + 0.01
				and bracket.end.x >= timer.position.x - 0.01,
				"M14 %s: suporte liga a carcaça ao temporizador" % name)
		_check(display != null and display.position.z > timer.end.z - 0.01,
				"M15 %s: mostrador na frente do temporizador" % name)
	var arm := _local_aabb(street, "ArmStub")
	_check(arm.size != Vector3.ZERO and arm.position.x >= _local_aabb(street, "Timer").end.x - 0.01,
			"M16 rua: toco de braço à direita do temporizador")
	_check(ave.get_node_or_null("ArmStub") == null, "M17 avenida: sem toco de braço (desenho)")

	# Lentes acesas conforme o aspecto.
	var asp_ok := true
	for h in [ave, street]:
		for a in [RED, AMBER, GREEN]:
			h.apply_aspect(a)
			if _lit_aspects(h, kit) != [a]:
				asp_ok = false
				print("        variante %d aspecto %d: acesas %s" % [h.variant, a, str(_lit_aspects(h, kit))])
	_check(asp_ok, "M18 só as lentes do aspecto atual acesas (vermelho, amarelo, verde)")
	ave.apply_aspect(RED)
	var both_red := true
	for info in _lenses_of(ave, RED):
		if info["node"].material_override != kit.lens_material(RED, true):
			both_red = false
	_check(both_red, "M19 avenida: os dois vermelhos acendem juntos")
	ave.queue_free()
	street.queue_free()

	# Temporizador: um material por grupo, acompanhando o controlador.
	_check(ResourceLoader.exists(COUNTDOWN_SHADER), "M20 shader do temporizador existe")
	var ctl := _new_controller()
	var a1 := _new_head(AVENUE, 0, ctl)
	var a2 := _new_head(STREET, 0, ctl)
	var b1 := _new_head(STREET, 1, ctl)
	var mat_a: ShaderMaterial = ctl.countdown_material(0)
	var mat_b: ShaderMaterial = ctl.countdown_material(1)
	var d_a1 := a1.get_node("TimerDisplay") as MeshInstance3D
	var d_a2 := a2.get_node("TimerDisplay") as MeshInstance3D
	var d_b1 := b1.get_node("TimerDisplay") as MeshInstance3D
	_check(mat_a != null and mat_b != null and mat_a != mat_b
			and d_a1.material_override == mat_a and d_a2.material_override == mat_a
			and d_b1.material_override == mat_b,
			"M21 um material de temporizador por grupo, compartilhado pelas cabeças do grupo")
	var timer_ok := true
	var same_group_ok := true
	var t := 0.0
	while t < 2.0 * 74.0:
		ctl.set_time(t)
		for g in 2:
			var m: ShaderMaterial = ctl.countdown_material(g)
			var want_color: Color = kit.digit_color(ctl.aspect(g))
			if int(m.get_shader_parameter("value")) != ctl.display_value(g) \
					or not (m.get_shader_parameter("digit_color") as Color).is_equal_approx(want_color) \
					or not bool(m.get_shader_parameter("lit")):
				timer_ok = false
		if _lit_aspects(a1, kit) != _lit_aspects(a2, kit) or _lit_aspects(a1, kit) != [ctl.aspect(0)]:
			same_group_ok = false
		if _lit_aspects(b1, kit) != [ctl.aspect(1)]:
			same_group_ok = false
		t += 0.25
	_check(timer_ok, "M22 temporizador: número = contador do grupo, na cor do aspecto, sempre aceso")
	_check(same_group_ok, "M23 cabeças do mesmo grupo sempre com o mesmo aspecto; grupo B segue o seu")
	ctl.set_time(0.0)
	_check(int(mat_a.get_shader_parameter("value")) == 30 and int(mat_b.get_shader_parameter("value")) == 37,
			"M24 t=0: A mostra 30 (verde) e B mostra 37 (vermelho até o verde)")
	for n in [a1, a2, b1, ctl]:
		n.queue_free()


# -------------------------------------------------------- V: vitrine ------

func _test_showcase() -> void:
	print("-- V: vitrine")
	_check(ResourceLoader.exists(SHOWCASE_SCENE), "V1  cena da vitrine existe (%s)" % SHOWCASE_SCENE)
	if not ResourceLoader.exists(SHOWCASE_SCENE):
		return
	var show: Node3D = load(SHOWCASE_SCENE).instantiate()
	root.add_child(show)
	await process_frame
	await process_frame
	var ctl: Node = show.controller
	_check(ctl != null, "V2  vitrine tem um controlador")
	if ctl == null:
		show.queue_free()
		return
	# O teste conduz o tempo; desliga o avanço por frame real.
	ctl.set_process(false)
	show.set_process(false)
	ctl.set_time(0.0)
	show.conflicts = 0

	var a: Array = show.heads_a
	var b: Array = show.heads_b
	var kinds_ok := a.size() == 3 and b.size() == 3
	for h in a:
		kinds_ok = kinds_ok and h.variant == AVENUE and h.group == 0
	for h in b:
		kinds_ok = kinds_ok and h.variant == STREET and h.group == 1
	_check(kinds_ok, "V3  grupo A = 3 cabeças de avenida (modelo + 2 no cruzamento); grupo B = 3 de rua")
	_check(show.camera_names().size() >= 3, "V4  câmeras: modelos, cruzamento e motorista")

	# Um ciclo inteiro a 20× em frames de 1/60 s.
	ctl.speed = 20.0
	var hud_ok := true
	var steps := 0
	var seen_a := {}
	var seen_b := {}
	while ctl.time < 74.0 + 1.0:
		ctl.advance(1.0 / 60.0)
		show.sample()
		steps += 1
		var aa: int = ctl.aspect(0)
		var ab: int = ctl.aspect(1)
		seen_a[aa] = true
		seen_b[ab] = true
		var txt: String = show.hud_text()
		if not txt.contains("Grupo A (avenida): %s  %02d s" % [_aspect_name(aa), ctl.display_value(0)]) \
				or not txt.contains("Grupo B (rua):     %s  %02d s" % [_aspect_name(ab), ctl.display_value(1)]):
			hud_ok = false
		for h in a:
			if h.aspect != aa:
				hud_ok = false
		for h in b:
			if h.aspect != ab:
				hud_ok = false
	_check(show.conflicts == 0, "V5  ciclo inteiro a 20× (%d frames): zero conflitos entre A e B" % steps)
	_check(seen_a.size() == 3 and seen_b.size() == 3, "V6  os dois grupos passaram por verde, amarelo e vermelho")
	_check(hud_ok, "V7  HUD e lentes coerentes com o controlador em todos os frames")

	# O detector de conflito funciona: forçar uma cabeça de B no verde enquanto
	# A está verde tem de ser acusado (e aparecer na HUD).
	ctl.set_time(10.0)
	show.conflicts = 0
	b[0].apply_aspect(GREEN)
	show.sample()
	_check(show.conflicts == 1 and show.hud_text().contains("CONFLITO"),
			"V8  detector de conflito acusa A e B abertos juntos (cabeça forçada)")
	show.queue_free()
	await process_frame


func _aspect_name(a: int) -> String:
	return ["VERMELHO", "AMARELO", "VERDE"][a]
