extends Node
class_name LightingDebug
## MODO DEBUG DE ILUMINAÇÃO (somente leitura + toggles).
##
## Serve para CONFIRMAR, com evidência, de onde vem cada artefato noturno:
## liga/desliga uma fonte por vez e mostra no HUD a elevação do Sol e da Lua, a
## intensidade de cada luz, QUAL luz projeta sombra e a luminância média do
## chão longe dos postes.
##
## Teclas (F2 abre/fecha; dentro do modo, números alternam as fontes):
##   F2  liga/desliga o modo (e o painel no HUD)
##   1   Sol            2  Lua            3  Ambiente
##   4   Postes         5  Sombra do Sol  6  Sombra dos postes
##   7   Névoa          8  Color grade    9  Brilho (glow)
##   0   restaura tudo
##
## IMPORTANTE: o `AtmosphereController` reescreve luzes/ambiente A CADA FRAME.
## Por isso este nó se aplica DEPOIS dele (é adicionado por último na árvore) e
## reaplica os toggles a cada frame — senão o controlador desfaria a mudança.

var enabled: bool = false

## Estado de cada fonte (true = ativa/normal; false = desligada pelo debug).
var sun_on: bool = true
var moon_on: bool = true
var ambient_on: bool = true
var lamps_on: bool = true
var sun_shadow_on: bool = true
var lamp_shadow_on: bool = true
var fog_on: bool = true
var grade_on: bool = true
var glow_on: bool = true

var _atmo: AtmosphereController
var _env: Environment
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _lights: ScenarioLights
var _grade: ColorGrade

## Luminância média do chão longe de postes (0..1) — amostrada do frame.
var _ground_luma: float = -1.0
var _luma_timer: float = 0.0
const LUMA_INTERVAL := 0.75
## Custo: ler o frame inteiro custa uma sincronização de GPU. Só é feito com o
## modo ligado, a cada 0,75 s, e é a única parte "cara" do debug.
var luma_samples: int = 0
var _sampling: bool = false
## Distância da amostra mais distante usada no cálculo (m).
var _ground_far_dist: float = 0.0


func setup(atmo: AtmosphereController, env: Environment,
		sun: DirectionalLight3D, moon: DirectionalLight3D,
		lights: ScenarioLights) -> void:
	_atmo = atmo
	_env = env
	_sun = sun
	_moon = moon
	_lights = lights
	if _atmo != null:
		_grade = _atmo.color_grade
	set_process(true)


func _process(delta: float) -> void:
	if not enabled:
		return
	_apply_toggles()
	_luma_timer -= delta
	if _luma_timer <= 0.0 and not _sampling:
		_luma_timer = LUMA_INTERVAL
		# A leitura do framebuffer só é válida APÓS o frame ser desenhado;
		# fazer isso dentro de `_process` devolve imagem vazia. Por isso a
		# amostragem roda em corrotina, esperando `frame_post_draw`.
		_sampling = true
		# A corrotina limpa `_sampling` ao terminar (não pode ser aqui: a
		# chamada retorna imediatamente no primeiro `await`).
		_sample_ground_luma()


## Reaplica os toggles por cima do que o controlador atmosférico escreveu.
func _apply_toggles() -> void:
	if _sun != null:
		if not sun_on:
			_sun.light_energy = 0.0
		if not sun_shadow_on:
			_sun.shadow_enabled = false
	if _moon != null and not moon_on:
		_moon.light_energy = 0.0
	if _env != null:
		if not ambient_on:
			_env.ambient_light_energy = 0.0
		if not fog_on:
			_env.fog_enabled = false
		_env.glow_enabled = glow_on and _env.glow_intensity > 0.001
	if _grade != null and not grade_on:
		_grade.set_enabled(false)
	if _lights != null:
		if not lamps_on:
			for l in _lights._lights:
				l.light_energy = 0.0
				l.visible = false
			for p in _lights._pools:
				p.visible = false
			for h in _lights._halos:
				h.visible = false
		if not lamp_shadow_on:
			for l in _lights._lights:
				l.shadow_enabled = false


## Amostra a luminância do chão LONGE de qualquer luminária.
##
## Em vez de exigir uma distância fixa (que pode não existir no enquadramento),
## coleta pontos de chão à frente da câmera, mede a distância de cada um à
## luminária mais próxima e devolve a média dos 25% MAIS DISTANTES. Assim o
## número sempre existe e representa o "chão sem poste" da cena atual.
func _sample_ground_luma() -> void:
	if not is_inside_tree() or get_viewport() == null:
		_sampling = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_sampling = false
		return
	# Espera o frame terminar de desenhar: antes disso o backbuffer está vazio.
	await RenderingServer.frame_post_draw
	if not enabled:
		_sampling = false
		return
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_sampling = false
		return
	var w := img.get_width()
	var h := img.get_height()
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 1e-5:
		_sampling = false
		return
	fwd = fwd.normalized()
	var right := Vector3(fwd.z, 0.0, -fwd.x)

	# Cada amostra: {distância à luminária mais próxima, luminância}.
	var samples: Array = []
	for dz in range(5, 56, 3):
		for dx in range(-16, 17, 4):
			var p := origin + fwd * float(dz) + right * float(dx)
			p.y = 0.03
			var sp := cam.unproject_position(p)
			if sp.x < 0 or sp.y < 0 or sp.x >= w - 1 or sp.y >= h - 1:
				continue
			var nearest := 1e9
			if _lights != null:
				for head in _lights._heads:
					nearest = minf(nearest,
						Vector2(p.x - head.x, p.z - head.z).length())
			var c := img.get_pixel(int(sp.x), int(sp.y))
			samples.append({
				"d": nearest,
				"v": 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b,
			})
	if samples.is_empty():
		_sampling = false
		return
	samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) > float(b["d"]))
	# Média do quartil mais distante (o "chão longe de poste").
	var take := maxi(1, samples.size() / 4)
	var acc := 0.0
	for i in take:
		acc += float(samples[i]["v"])
	_ground_luma = acc / float(take)
	_ground_far_dist = float(samples[0]["d"])
	luma_samples += 1
	_sampling = false


## Restaura todas as fontes ao estado normal.
func restore_all() -> void:
	sun_on = true
	moon_on = true
	ambient_on = true
	lamps_on = true
	sun_shadow_on = true
	lamp_shadow_on = true
	fog_on = true
	grade_on = true
	glow_on = true
	if _grade != null:
		_grade.set_enabled(true)
	if _env != null:
		_env.fog_enabled = true


## Alterna uma fonte pelo número (1..9). 0 restaura.
func toggle_index(i: int) -> void:
	match i:
		0: restore_all()
		1: sun_on = not sun_on
		2: moon_on = not moon_on
		3: ambient_on = not ambient_on
		4: lamps_on = not lamps_on
		5: sun_shadow_on = not sun_shadow_on
		6: lamp_shadow_on = not lamp_shadow_on
		7: fog_on = not fog_on
		8: grade_on = not grade_on
		9: glow_on = not glow_on


## Elevação (graus) de um vetor direção (do chão para o astro).
static func elevation_deg(dir: Vector3) -> float:
	return rad_to_deg(asin(clampf(dir.normalized().y, -1.0, 1.0)))


## Quais luzes projetam sombra agora, em texto curto.
func shadow_sources_text() -> String:
	var parts := PackedStringArray()
	if _sun != null and _sun.shadow_enabled:
		parts.append("Sol")
	if _moon != null and _moon.shadow_enabled:
		parts.append("Lua")
	if _lights != null:
		var c := 0
		for l in _lights._lights:
			if l.shadow_enabled:
				c += 1
		if c > 0:
			parts.append("%d poste(s)" % c)
	if parts.is_empty():
		return "nenhuma"
	return ", ".join(parts)


## Linhas de texto para o painel F1.
func hud_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("— ILUMINAÇÃO (F2) —")
	var sun_elev := 0.0
	var moon_elev := 0.0
	if _atmo != null:
		sun_elev = elevation_deg(Vector3(_atmo._celestial.get("sun_dir",
			Vector3.UP)))
		moon_elev = elevation_deg(Vector3(_atmo._celestial.get("moon_dir",
			Vector3.UP)))
	out.append("Sol: %s · elev %.0f° · E %.2f" % [
		"ON" if sun_on else "OFF", sun_elev, _sun.light_energy if _sun else 0.0])
	out.append("Lua: %s · elev %.0f° · E %.3f" % [
		"ON" if moon_on else "OFF", moon_elev, _moon.light_energy if _moon else 0.0])
	out.append("Ambiente: %s · E %.2f" % [
		"ON" if ambient_on else "OFF",
		_env.ambient_light_energy if _env else 0.0])
	out.append("Postes: %s · reais %d" % [
		"ON" if lamps_on else "OFF",
		_lights.real_light_count() if _lights else 0])
	# RELÉ FOTOELÉTRICO: estado global + rampa do fade + quantas luminárias
	# estão visualmente acesas (deve ser o TOTAL, nunca um subconjunto).
	if _lights != null:
		out.append("Relé: %s · rampa %.2f · acesas %d/%d" % [
			"NOITE" if _lights.is_streetlight_time else "DIA",
			_lights.intensity(), _lights.visual_lit_count(),
			_lights.head_count()])
	out.append("Sombras: %s" % shadow_sources_text())
	out.append("Chão longe de poste: %s" % (
		"%.3f (a %.0f m)" % [_ground_luma, _ground_far_dist]
		if _ground_luma >= 0.0 else "medindo…"))
	return out