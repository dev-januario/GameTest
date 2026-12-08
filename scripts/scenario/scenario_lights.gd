extends Node3D
class_name ScenarioLights
## Iluminação pública NOTURNA do cenário experimental.
##
## ACIONAMENTO (centralizado):
##  - Cada poste tem UMA luminária lógica. O estado ligado/desligado depende
##    EXCLUSIVAMENTE do horário do ciclo dia/noite (rampa no crepúsculo).
##  - Nenhuma luz, poça ou halo existe sem um poste correspondente.
##
## DESEMPENHO — POOL DE LUZES REAIS:
##  - Só os N postes MAIS PRÓXIMOS do jogador usam SpotLight3D real (pool fixo
##    de `REAL_LIGHT_POOL`, com fade in/out na troca para não haver "pop").
##  - Os demais postes usam uma POÇA BARATA: um quad aditivo no chão, na mesma
##    posição e raio do cone, mais o difusor emissivo e o halo. Sem custo de
##    luz dinâmica.
##  - 33 SpotLights simultâneas custavam caro e, no renderer Compatibility,
##    excediam o limite de 8 luzes por objeto nos tiles do chão (iluminação
##    descontínua). O pool resolve os dois problemas.
##
## SOMBRAS DOS POSTES: DESLIGADAS por padrão (`LAMP_SHADOWS_ENABLED = false`).
##  Medido nesta build (Iris Xe, gl_compatibility): ligar `shadow_enabled` numa
##  SpotLight de poste deixa o chão 1,5–1,6× MAIS CLARO (luz "inventada") e,
##  com o orçamento reatribuído conforme o jogador anda, produz degraus de
##  brilho entre luminárias. Além disso, em ângulo rasante o shadow map gera
##  faixas no chão. A sombra não compensa: o luar é fraco e as poças já dão a
##  leitura. Deixe `false` salvo se as sombras ficarem estáveis e sem listras.

## Cor da luz dos postes: BRANCO levemente frio (~5000 K, LED moderno).
##
## O usuário preferiu o visual de LED branco ao âmbar antigo. A MESMA cor é
## usada no bulbo emissivo, na luz dinâmica, no halo e na poça barata, para
## que perto e longe do poste a leitura seja idêntica.
const LIGHT_COLOR := Color(0.93, 0.96, 1.0)
## Energia do cone de luz (SpotLight). Branco "bate" mais forte que o âmbar
## antigo e estourava o asfalto perto do poste (16 → 13).
## v1.7: reduzido mais 15% (13 → 11,05) para evitar áreas lavadas sob o poste.
const LIGHT_ENERGY := 11.05
## Alcance do cone em metros (do difusor até o chão e um pouco além).
const SPOT_RANGE := 19.0
## Abertura do cone em graus: cobre a pista e a calçada sob o poste.
const SPOT_ANGLE := 64.0
## Suavidade da borda do cone (evita círculo de borda dura).
const SPOT_ANGLE_ATTENUATION := 0.55
## Atenuação ao longo do alcance (> 1 concentra a luz perto da fonte).
const SPOT_ATTENUATION := 0.9
## Altura do difusor em relação ao solo do poste (topo do braço).
const HEAD_HEIGHT := 7.15
## Alcance do braço em direção à via (o difusor fica sobre a pista).
const HEAD_REACH := 2.6

## Quantas luminárias usam luz REAL (SpotLight3D) ao mesmo tempo. As demais
## usam poça barata. Faixa recomendada: 4–8.
const REAL_LIGHT_POOL := 6
## Tempo (s) do fade in/out de uma luminária ao entrar/sair do pool.
const POOL_FADE_SECONDS := 0.35
## Cor da POÇA BARATA (aditiva, no chão): BRANCA, mesmo tom do bulbo.
##
## A amplitude é aplicada no RGB junto com a rampa global do relé (ver
## `_apply_night_state`). Calibrada por medição para o perfil do chão da poça
## acompanhar o da luz real — assim o reforço da luz dinâmica, quando o poste
## entra no pool, aparece como "luz chegando perto" e nunca como interruptor.
## v1.7: calibrada para o chão ficar ~15% mais escuro que a referência v1.6
## (0,2716 → 0,2319 = -14,6%). A luz dinâmica não toca mais o piso (ver
## `LIGHT_CULL_MASK`), então a poça é a única fonte de luz do chão; a amplitude
## foi medida com a MESMA métrica do harness (`tools/calibrate_decal_5views.gd`).
const POOL_TINT := Color(0.433, 0.433, 0.459)
## Perfil radial da poça: expoente e raio de corte.
## O halo usa queda cúbica em raio 0,80 (fica bonito no ar), mas essa curva cai
## rápido demais no chão: a 4 m já vale ~3 % do centro, enquanto a luz real
## ainda tem ~30 %. A poça precisa ser mais PLANA para imitar a luz real.
const POOL_PROFILE_EXPONENT := 1.0
const POOL_PROFILE_RADIUS := 0.60
## Intervalo (s) entre reavaliações de quais luminárias estão no pool.
const POOL_REFRESH := 0.25

## Sombras de poste (ver comentário do topo). Mantidas desligadas.
const LAMP_SHADOWS_ENABLED := false
## Quantas luminárias projetariam sombra SE `LAMP_SHADOWS_ENABLED` fosse true.
var shadow_budget: int = 0

## ---------------------------------------------------------------------
## RELÉ FOTOELÉTRICO (acendimento GLOBAL)
## ---------------------------------------------------------------------
## O acendimento é GLOBAL: existe UMA decisão ligado/desligado para a cidade
## inteira ("fotocélula"), baseada na ELEVAÇÃO DO SOL. Assim que ela dispara,
## TODOS os postes acendem juntos — bulbo, halo e poça no chão — com um único
## fade global. Nenhum poste acende por o jogador se aproximar: o pool de
## luzes dinâmicas troca apenas COMO o poste é representado (luz real ↔ poça),
## nunca SE ele está aceso.
##
## Elevação do Sol (seno) que dispara o relé: ~3° acima do horizonte, ou seja,
## os postes acendem no crepúsculo, antes de escurecer de vez.
const PHOTOCELL_SUN_ELEVATION := 0.05
## Duração do fade GLOBAL de acendimento/apagamento (s). 2–5 s: suave, sem
## "pop", e claramente simultâneo em todos os postes.
const SWITCH_DELAY_SECONDS := 3.0
## Fallback (sem controlador atmosférico): janela de horas do relé.
const FALLBACK_ON_HOUR := 17.5
const FALLBACK_OFF_HOUR := 6.5

## Janela de acendimento gradual (horas) — MANTIDA apenas como fallback
## quando não há controlador atmosférico (a elevação do Sol não está
## disponível). Com o controlador, o gatilho é `PHOTOCELL_SUN_ELEVATION`.
const DUSK_START := 17.0
const DUSK_FULL := 19.0
const DAWN_START := 5.0
const DAWN_END := 7.0

## Máscara de camadas que a luz do poste NÃO ilumina.
##
## O chão está na camada `GROUND_RENDER_LAYER` (ver `ScenarioBuilder`). Como
## quem ilumina o piso é SEMPRE a poça aditiva (global, da fotocélula), a luz
## dinâmica não deve tocar o chão — senão o piso mudaria de brilho quando o
## jogador se aproximasse (o poste "acenderia" ao chegar perto). A luz real
## continua iluminando personagem, veículos, fachadas e árvores.
const LIGHT_CULL_MASK := 0xFFFFF & ~(1 << (ScenarioBuilder.GROUND_RENDER_LAYER - 1))

var day_night: DayNightCycle
## Controlador atmosférico (opcional). Fornece a ELEVAÇÃO DO SOL, que é o
## gatilho real do relé fotoelétrico.
var atmosphere: AtmosphereController
## Material do BULBO (difusor) compartilhado por TODOS os postes. Como o
## cenário é uma malha única por material, mexer aqui acende/apaga todos os
## bulbos do mapa ao mesmo tempo — exatamente o efeito de relé desejado.
var bulb_material: StandardMaterial3D
## Energia emissiva do bulbo quando aceso (guardada para restaurar no fade).
var _bulb_energy_full: float = 4.0

## Uma entrada por luminária (mesma ordem de `ScenarioPlan.lamp_specs`).
var _lights: Array[SpotLight3D] = []
## Luzes que PODEM receber sombra (vazio enquanto sombras de poste estiverem
## desligadas).
var _shadowable: Array[SpotLight3D] = []
## Halos luminosos (billboards aditivos) por luminária.
var _halos: Array[MeshInstance3D] = []
## Poças baratas no chão (quads aditivos) por luminária.
var _pools: Array[MeshInstance3D] = []
## Posições das luminárias.
var _heads: Array[Vector3] = []
## Peso 0..1 de cada luminária no pool de luz real (para o fade).
var _pool_weight: Array[float] = []

var _is_night: bool = false
## Rampa GLOBAL de acendimento (0..1), movida por `SWITCH_DELAY_SECONDS`.
## É ÚNICA para toda a cidade — é o que garante o efeito de relé.
var _switch_level: float = 0.0
## Estado do relé fotoelétrico: true = todos os postes devem estar acesos.
## Exposto para o debug/HUD; o valor só muda pela elevação do Sol.
var is_streetlight_time: bool = false
var _halo_mat: StandardMaterial3D
## Material de CADA poça (um por luminária: ver `_make_pool_material`).
var _pool_mats: Array[StandardMaterial3D] = []
var _pool_timer: float = 0.0


## `day_night_cycle` é o relógio (autoridade do horário). `atmo` é OPCIONAL e
## fornece a elevação do Sol — sem ele o relé cai na janela de horas.
## `bulb` é o material do difusor (compartilhado por todos os postes).
func setup(day_night_cycle: DayNightCycle, atmo: AtmosphereController = null,
		bulb: StandardMaterial3D = null) -> void:
	day_night = day_night_cycle
	atmosphere = atmo
	bulb_material = bulb
	if bulb_material != null:
		_bulb_energy_full = bulb_material.emission_energy_multiplier
	_build_lights()
	# Aplica o estado imediatamente conforme a hora atual (sem fade).
	_apply_night_state(1.0)
	_apply_lod_pool(1.0)
	if day_night != null and not day_night.phase_changed.is_connected(_on_phase_changed):
		day_night.phase_changed.connect(_on_phase_changed)
	set_process(true)


## Cria uma luminária lógica por poste: luz real (pool), halo e poça barata.
func _build_lights() -> void:
	for child in get_children():
		child.queue_free()
	_lights.clear()
	_halos.clear()
	_pools.clear()
	_heads.clear()
	_pool_weight.clear()
	_shadowable.clear()
	_pool_mats.clear()
	_build_halo_material()

	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		var dir: Vector2 = (spec["dir"] as Vector2).normalized()
		var gy := ScenarioPlan.ground_y(p)
		var head := Vector3(p.x + dir.x * HEAD_REACH, gy + HEAD_HEIGHT,
			p.y + dir.y * HEAD_REACH)
		_heads.append(head)

		var l := SpotLight3D.new()
		l.name = "LampLight_%d" % _lights.size()
		l.light_color = LIGHT_COLOR
		l.light_energy = 0.0
		l.spot_range = SPOT_RANGE
		l.spot_angle = SPOT_ANGLE
		l.spot_angle_attenuation = SPOT_ANGLE_ATTENUATION
		l.spot_attenuation = SPOT_ATTENUATION
		# Não ilumina o CHÃO (ver `LIGHT_CULL_MASK`).
		l.light_cull_mask = LIGHT_CULL_MASK
		l.shadow_enabled = false
		l.shadow_bias = 0.03
		l.shadow_normal_bias = 1.2
		l.shadow_blur = 1.0
		l.shadow_opacity = 1.0
		l.distance_fade_enabled = false
		# Levemente abaixo do difusor e apontando para BAIXO (-Y).
		l.position = head - Vector3(0, 0.12, 0)
		l.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		l.visible = false
		add_child(l)
		_lights.append(l)
		if LAMP_SHADOWS_ENABLED:
			_shadowable.append(l)

		# Halo luminoso (billboard aditivo) no difusor.
		_halos.append(_make_halo(head - Vector3(0, 0.18, 0)))
		# Poça barata no chão, sob o difusor.
		_pools.append(_make_pool(Vector3(head.x, gy + 0.055, head.z)))
		_pool_weight.append(0.0)


## Material do halo: billboard aditivo, sem sombra, sempre de frente.
##
## IMPORTANTE (renderer Compatibility) — DUAS armadilhas, ambas resolvidas:
##
## 1) `BLEND_MODE_ADD` IGNORA o canal ALFA. Um quad com textura de alpha
##    radial não suaviza a borda: ele vira um QUADRADO SÓLIDO. Por isso o
##    falloff radial vai no próprio RGB da textura (preto nas bordas, que não
##    soma nada em blending aditivo) e a transparência fica DESLIGADA.
##
## 2) A NÉVOA do Environment é aplicada DEPOIS do blending. Em ADD, o que não
##    somava nada (os cantos "pretos") recebe a cor da névoa e passa a somar —
##    o retângulo do quad reaparece com borda visível, principalmente no
##    crepúsculo (névoa mais clara). `disable_fog = true` mantém o quad
##    invisível fora do disco radial.
func _build_halo_material() -> void:
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_halo_mat.no_depth_test = false
	_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_halo_mat.disable_fog = true
	_halo_mat.albedo_texture = _make_halo_texture()


## Material da POÇA BARATA: quad deitado no chão, aditivo, com o mesmo falloff
## radial (no RGB) do halo. Substitui a luz real dos postes fora do pool.
##
## IMPORTANTE: cada poça precisa do SEU PRÓPRIO material. A poça e a luz real
## do mesmo poste se complementam (peso w e 1-w): com um material compartilhado
## todas as poças teriam a mesma cor e o fade cruzado ficaria errado.
func _make_pool_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Mesma armadilha do halo: a névoa pintaria o quad inteiro.
	m.disable_fog = true
	m.albedo_texture = _make_pool_texture()
	return m


## Gera uma textura radial com o falloff no RGB (branco no centro → PRETO nas
## bordas). Em blending aditivo, preto não soma nada, então as bordas somem
## suavemente sem depender do canal alfa (que é ignorado no Compatibility).
##
## O falloff é contido dentro de um raio de 0,80 (e não 1,0): assim TODA a
## moldura do quad — inclusive os pontos médios das bordas — fica com RGB
## exatamente 0 antes de chegar à geometria. Sem essa margem, o valor residual
## do falloff na borda ainda desenhava um contorno retangular sutil.
const HALO_FALLOFF_RADIUS := 0.80

func _make_halo_texture() -> Texture2D:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(1.0 - d / HALO_FALLOFF_RADIUS, 0.0, 1.0)
			a = a * a * a  # queda suave e contida
			img.set_pixel(x, y, Color(a, a, a, 1.0))
	return ImageTexture.create_from_image(img)


## Textura radial da POÇA, com perfil próprio (mais plano que o halo).
##
## Mesma técnica do halo (falloff no RGB, preto nas bordas, alfa irrelevante em
## blending aditivo), mas com expoente e raio calibrados para imitar a
## atenuação da luz real no chão.
func _make_pool_texture() -> Texture2D:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(1.0 - d / POOL_PROFILE_RADIUS, 0.0, 1.0)
			a = pow(a, POOL_PROFILE_EXPONENT)
			img.set_pixel(x, y, Color(a, a, a, 1.0))
	return ImageTexture.create_from_image(img)


func _make_halo(head: Vector3) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	var mi := MeshInstance3D.new()
	mi.name = "LampHalo"
	mi.mesh = quad
	mi.material_override = _halo_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = head
	mi.visible = false
	add_child(mi)
	return mi


## Poça barata: quad deitado no chão, do tamanho do cone.
##
## O diâmetro é o do círculo que o cone desenha no solo:
##   2 · HEAD_HEIGHT · tan(SPOT_ANGLE)
## O falloff radial da textura aproxima a atenuação do cone real.
func _make_pool(ground_pos: Vector3) -> MeshInstance3D:
	var quad := QuadMesh.new()
	var diameter := 2.0 * HEAD_HEIGHT * tan(deg_to_rad(SPOT_ANGLE))
	quad.size = Vector2(diameter, diameter)
	var mi := MeshInstance3D.new()
	mi.name = "LampPool"
	mi.mesh = quad
	var mat := _make_pool_material()
	_pool_mats.append(mat)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# QuadMesh é vertical por padrão: deita no chão e olha para +Y.
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.position = ground_pos
	mi.visible = false
	add_child(mi)
	return mi


# --------------------------------- RELÉ FOTOELÉTRICO (acendimento global) --

## Reconecta o estado quando a fase muda (amanhecer/entardecer/noite/dia).
func _on_phase_changed(_phase: String) -> void:
	# A decisão em si é tomada por frame em `_process` (pela elevação do Sol);
	# aqui só antecipamos a atualização do pool para não haver 1 frame de atraso.
	_pool_timer = 0.0


## Elevação do Sol (seno) usada como gatilho da fotocélula.
##
## Preferimos a elevação REAL calculada pelo `AtmosphereController`; sem ele,
## caímos numa aproximação pela hora do dia (mesmo arco solar de 12 h usado em
## `CelestialSystem`: 6h nasce, 12h zênite, 18h se põe).
func sun_elevation() -> float:
	if atmosphere != null:
		return float(atmosphere._celestial.get("sun_elevation", 0.0))
	if day_night == null:
		return 1.0
	var phi := (day_night.current_hour() - 6.0) / 12.0 * PI
	# Declinação ~24°, igual à de `CelestialSystem.SUN_DECLINATION`.
	return sin(phi) * cos(0.42)


## Deve haver iluminação pública agora? (estado do relé fotoelétrico)
##
## Com controlador atmosférico: Sol abaixo de `PHOTOCELL_SUN_ELEVATION`
## (~3° acima do horizonte) → acesos. Isso é GLOBAL: não depende do jogador.
func _compute_streetlight_time() -> bool:
	if atmosphere != null or day_night != null:
		return sun_elevation() < PHOTOCELL_SUN_ELEVATION
	return false


## Fallback de intensidade (0..1) pela HORA — usado só sem controlador
## atmosférico, onde não há elevação do Sol disponível.
func _fallback_intensity() -> float:
	if day_night == null:
		return 0.0
	var h := day_night.current_hour()
	if h >= FALLBACK_ON_HOUR or h < FALLBACK_OFF_HOUR:
		return 1.0
	return 0.0


## Atualiza o RELÉ e a rampa GLOBAL de acendimento.
##
## `delta` alimenta o fade (3 s). Com `delta >= 1` (aplicação imediata, ex. ao
## restaurar um save ou no setup) a rampa salta para o alvo, sem fade.
##
## PONTO CENTRAL DA CORREÇÃO: `_switch_level` é ÚNICO para toda a cidade. Todos
## os postes — bulbo, halo e poça — leem esse mesmo valor, então acendem e
## apagam no MESMO instante, como um relé fotoelétrico real.
func _apply_night_state(delta: float = 0.0) -> void:
	is_streetlight_time = _compute_streetlight_time()
	# Sem controlador atmosférico: usa a janela de horas como gatilho.
	if atmosphere == null and day_night != null:
		is_streetlight_time = _fallback_intensity() > 0.5

	var target := 1.0 if is_streetlight_time else 0.0
	if delta >= 1.0:
		_switch_level = target
	else:
		_switch_level = move_toward(_switch_level, target,
			delta / maxf(SWITCH_DELAY_SECONDS, 0.001))
	_is_night = _switch_level > 0.001

	# Halo: a cor (RGB) carrega a rampa global — o alfa é ignorado em ADD.
	if _halo_mat != null:
		var k := _switch_level
		_halo_mat.albedo_color = Color(LIGHT_COLOR.r * k, LIGHT_COLOR.g * k,
			LIGHT_COLOR.b * k, 1.0)
	# BULBO emissivo: mesma rampa global (todos os postes juntos). De dia fica
	# apagado (energia 0, só o albedo branco do difusor).
	if bulb_material != null:
		bulb_material.emission_energy_multiplier = _bulb_energy_full * _switch_level
	# Os halos ficam SEMPRE visíveis durante o dia também (visibilidade é
	# decidida pela cor acima), para o fade ser contínuo nos dois sentidos.
	for h in _halos:
		h.visible = _is_night
	# POÇA NO CHÃO: cor definida AQUI, pela rampa GLOBAL apenas.
	#
	# CRÍTICO: este é o único lugar que escreve a cor da poça. A distância do
	# jogador NÃO entra na conta — é isso que garante o efeito de fotocélula.
	# (A luz dinâmica do pool é aplicada DEPOIS, por adição, em
	# `_apply_lod_pool`; ela nunca altera a poça.)
	var pool_col := POOL_TINT * _switch_level
	var pool_rgb := Color(pool_col.r, pool_col.g, pool_col.b, 1.0)
	for i in _pool_mats.size():
		_pool_mats[i].albedo_color = pool_rgb
		_pools[i].visible = _switch_level > 0.001


func _compute_is_night() -> bool:
	return is_streetlight_time


# --------------------------------------------------- Sincronia com a hora --

## Mantém o estado alinhado ao relógio a cada frame (fade global + pool).
## Barato: o relé é um float; o pool só é reordenado a cada `POOL_REFRESH`.
func _process(delta: float) -> void:
	# CAMADA 1 — VISUAL, GLOBAL (fotocélula). Não depende da distância.
	_apply_night_state(delta)
	# CAMADA 2 — LOD da luz dinâmica. Depende da distância, mas não toca no
	# visual: só liga/desliga a `SpotLight3D` de reforço.
	_pool_timer -= delta
	if _pool_timer <= 0.0:
		_pool_timer = POOL_REFRESH
	_apply_lod_pool(delta)


## LOD DA LUZ DINÂMICA — a ÚNICA parte que depende da distância.
##
## Esta função é o "pool de performance": mantém no máximo `REAL_LIGHT_POOL`
## `SpotLight3D` reais (as mais próximas do jogador) e faz o fade de entrada e
## saída de cada uma.
##
## REGRA DE OURO: aqui NÃO se toca em nada do VISUAL (bulbo, halo, poça). A
## poça e o bulbo já estão acesos globalmente pela fotocélula
## (`_apply_night_state`). Se esta função alterasse a poça, o poste "acenderia"
## ao aproximar — exatamente o defeito que não pode voltar.
##
## A luz real entra por ADIÇÃO sobre a poça, que permanece acesa. Como a poça
## foi calibrada para reproduzir ~80 % da luminância de chão da luz real, o
## reforço ao entrar no pool fica pequeno (medido ≤ 0,03) e é percebido como
## "a luz chegando perto", não como um interruptor.
func _apply_lod_pool(delta: float) -> void:
	# De dia (relé desligado) não há luz dinâmica nenhuma.
	if _switch_level <= 0.001:
		for i in _lights.size():
			_pool_weight[i] = 0.0
			_lights[i].light_energy = 0.0
			_lights[i].visible = false
		return

	# Referência: jogador (ou câmera).
	var ref := Vector3.ZERO
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if player is Node3D:
		ref = (player as Node3D).global_position
	elif is_inside_tree() and get_viewport() != null and get_viewport().get_camera_3d() != null:
		ref = get_viewport().get_camera_3d().global_position

	# Ordena por distância e escolhe as N mais próximas para a luz real.
	var order: Array[int] = []
	for i in _lights.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _heads[a].distance_squared_to(ref) < _heads[b].distance_squared_to(ref))
	var n := mini(REAL_LIGHT_POOL, order.size())
	var in_pool := {}
	for k in n:
		in_pool[order[k]] = true

	var step := 1.0 / maxf(POOL_FADE_SECONDS, 0.001) * delta
	if delta >= 1.0:
		step = 1.0
	for i in _lights.size():
		var target := 1.0 if in_pool.has(i) else 0.0
		_pool_weight[i] = move_toward(_pool_weight[i], target, step)
		# Energia da luz real = peso do pool × rampa global do relé.
		var w := _pool_weight[i] * _switch_level
		var l := _lights[i]
		l.visible = w > 0.001
		l.light_energy = LIGHT_ENERGY * w
		# Sombra: só se habilitada por constante (ver topo do arquivo).
		l.shadow_enabled = LAMP_SHADOWS_ENABLED and w > 0.5 \
			and _shadow_budget_allows(i, order, n)


## Quais luminárias projetariam sombra (se habilitado): as mais próximas,
## respeitando `shadow_budget`.
func _shadow_budget_allows(index: int, order: Array[int], n: int) -> bool:
	if not LAMP_SHADOWS_ENABLED or shadow_budget <= 0:
		return false
	for k in mini(shadow_budget, n):
		if order[k] == index:
			return true
	return false


## Define o orçamento de sombras (chamado pelo preset gráfico). Sem efeito
## enquanto `LAMP_SHADOWS_ENABLED` for false — a API é mantida.
func set_shadow_budget(b: int) -> void:
	shadow_budget = maxi(0, b) if LAMP_SHADOWS_ENABLED else 0


# -------------------------------------------------------------- API ------

## Quantas luminárias estão LIGADAS agora (estado lógico: intensidade > 0).
func active_light_count() -> int:
	if not _is_night:
		return 0
	return _lights.size()


## Quantas luminárias usam LUZ REAL agora (pool).
func real_light_count() -> int:
	var c := 0
	for l in _lights:
		if l.visible and l.light_energy > 0.01:
			c += 1
	return c


## Quantas luminárias estão PLENAMENTE no pool (peso >= 0.5).
##
## Durante o fade (0,35 s) uma luminária que está saindo ainda tem energia
## > 0, então `real_light_count()` pode ser 1 acima do pool por um instante.
## Este é o número estável, usado pelos testes.
func pool_count() -> int:
	var c := 0
	for w in _pool_weight:
		if w >= 0.5:
			c += 1
	return c


## Total de luminárias (deve ser igual ao número de postes do plano).
func head_count() -> int:
	return _lights.size()


## Estado lógico atual (ligado/desligado) — independente de posição/câmera.
func is_night() -> bool:
	return _is_night


## Rampa GLOBAL de acendimento (0..1) — é a "intensidade" da fotocélula.
func intensity() -> float:
	return _switch_level


## Quantas luminárias estão VISUALMENTE acesas.
##
## É a contagem que importa para o relé fotoelétrico: deve ser o TOTAL de
## postes assim que a noite começa — nunca um subconjunto por proximidade.
##
## Uma luminária conta como acesa se a POÇA no chão está com cor OU se a luz
## real está com energia: durante o cross-fade um poste dentro do pool tem a
## poça zerada e a luz real cheia (e vice-versa), mas continua visualmente
## aceso o tempo todo.
func visual_lit_count() -> int:
	var c := 0
	for i in _lights.size():
		var pool_on := false
		if i < _pool_mats.size():
			var col := _pool_mats[i].albedo_color
			pool_on = col.r + col.g + col.b > 0.01
		var real_on := i < _lights.size() and _lights[i].visible \
			and _lights[i].light_energy > 0.01
		if pool_on or real_on:
			c += 1
	return c