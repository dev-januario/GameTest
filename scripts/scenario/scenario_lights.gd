extends Node3D
class_name ScenarioLights
## Iluminação pública NOTURNA do cenário experimental.
##
## CONTROLE DE ACIONAMENTO (centralizado):
##  - Cada poste tem UMA luz persistente, criada uma única vez e NUNCA
##    reatribuída. O conjunto de luzes é fixo e não depende do jogador.
##  - O estado ligado/desligado depende EXCLUSIVAMENTE do horário do ciclo
##    dia/noite. Nada mais (posição do jogador, câmera, streaming, culling ou
##    qualquer otimização) pode alterar esse estado.
##  - A posição do jogador e da câmera é irrelevante: os postes permanecem
##    ligados durante toda a noite e desligados durante todo o dia.
##
## QUALIDADE VISUAL E DESEMPENHO:
##  - Usa SpotLight3D apontado para BAIXO, formando um cone de luz (poça) no
##    chão, como um poste real. O cone cobre apenas os fragmentos sob a
##    luminária — muito mais barato que uma OmniLight3D (esfera) no renderer
##    Compatibility — e produz atenuação espacial natural (mais forte no centro,
##    mais fraca nas bordas), sem "círculos de borda dura".
##  - Cor quente ~2800 K, coerente com o difusor amarelo do poste.
##  - O difusor emissivo do próprio poste (`lamp_lens`) simula a fonte luminosa.
##
## OCLUSÃO (luz não atravessa paredes):
##  - O renderer Compatibility DESTA build aplica sombras de SpotLight3D
##    (verificado por sonda: até ~8 luzes com sombra simultâneas funcionam).
##  - Como sombra em 33 luzes custa caro, existe um ORÇAMENTO de sombras: só as
##    luminárias mais próximas do jogador projetam sombra. O orçamento é
##    definido pelo preset gráfico (ver `set_shadow_budget`).
##  - O halo do difusor é um billboard COM teste de profundidade: ele não
##    aparece mais através das fachadas.
##
## IMPORTANTE: NÃO há pool por distância das LUZES. Um pool por distância era a
## causa dos postes que "apagavam e acendiam" conforme o jogador andava. O que
## é redistribuído por distância é apenas QUEM projeta sombra — a luz em si
## continua sempre ligada/desligada só pelo horário.

## Cor quente ~2800 K (âmbar suave).
const LIGHT_COLOR := Color(1.0, 0.80, 0.48)
## Energia do cone de luz (SpotLight). Alta para ruas visivelmente mais claras.
const LIGHT_ENERGY := 16.0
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
## Janela de acendimento gradual (horas): começa a acender às 17h e atinge o
## máximo às 19h; apaga suavemente entre 5h e 7h. Fora da janela, apagado.
const DUSK_START := 17.0
const DUSK_FULL := 19.0
const DAWN_START := 5.0
const DAWN_END := 7.0

## Quantas luminárias projetam sombra ao mesmo tempo. O preset gráfico define
## (ver `GraphicsSettings`). 0 desliga as sombras de poste (presets baixos).
var shadow_budget: int = 6
## Quanto tempo (s) entre reavaliações de quais luzes projetam sombra. A
## redistribuição é feita por distância ao jogador, de forma barata.
const SHADOW_REFRESH := 0.35

var day_night: DayNightCycle

## Uma luz persistente por luminária (mesma ordem de `ScenarioPlan.lamp_specs`).
var _lights: Array[SpotLight3D] = []

## Luzes que PODEM receber sombra pelo orçamento.
##
## O `IntersectionFill` fica FORA: ele existe para preencher o vão central com
## luz suave e NUNCA deve projetar sombra. Como ele fica em (0, 12, 0), está
## sempre entre as luzes mais próximas do jogador no cruzamento; se entrasse no
## orçamento ganharia sombra e, por ser um cone muito aberto (64°) e alto,
## espalharia o shadow map por uma área enorme — texels grandes projetados no
## asfalto plano, que aparecem como MANCHAS RETANGULARES no chão do cruzamento
## e mudam conforme o jogador se move.
var _shadowable: Array[SpotLight3D] = []
## Halos luminosos (billboards aditivos) por luminária.
var _halos: Array[MeshInstance3D] = []
## Posições das luminárias (para sombras dinâmicas opcionais).
var _heads: Array[Vector3] = []

var _is_night: bool = false
## Multiplicador de intensidade 0..1 (rampa do anoitecer/amanhecer).
var _intensity: float = 0.0
var _halo_mat: StandardMaterial3D


func setup(day_night_cycle: DayNightCycle) -> void:
	day_night = day_night_cycle
	_build_lights()
	# Aplica o estado imediatamente conforme a hora atual.
	_apply_night_state()
	if day_night != null and not day_night.phase_changed.is_connected(_on_phase_changed):
		day_night.phase_changed.connect(_on_phase_changed)
	set_process(true)


## Cria UMA luz persistente + halo por poste (nunca reatribuída).
func _build_lights() -> void:
	for child in get_children():
		child.queue_free()
	_lights.clear()
	_halos.clear()
	_heads.clear()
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
		l.light_energy = LIGHT_ENERGY
		l.spot_range = SPOT_RANGE
		l.spot_angle = SPOT_ANGLE
		l.spot_angle_attenuation = SPOT_ANGLE_ATTENUATION
		l.spot_attenuation = SPOT_ATTENUATION
		# SOMBRA: desligada aqui e atribuída por orçamento em
		# `_update_shadow_assignments()` (só as mais próximas do jogador). O
		# viés/normal bias são ajustados para o cone de poste (evita "peter
		# panning" e acne nas fachadas).
		l.shadow_enabled = false
		l.shadow_bias = 0.03
		l.shadow_normal_bias = 1.2
		l.shadow_blur = 1.0
		l.shadow_opacity = 1.0
		l.distance_fade_enabled = false
		# Levemente abaixo do difusor e apontando para BAIXO (-Y).
		l.position = head - Vector3(0, 0.12, 0)
		l.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		add_child(l)
		_lights.append(l)
		_shadowable.append(l)

		# Halo luminoso (billboard aditivo) no difusor: dá a "dispersão"
		# atmosférica visível mesmo sem neblina volumétrica (Compatibility).
		_halos.append(_make_halo(head - Vector3(0, 0.18, 0)))

	# Preenchimento do centro do cruzamento: os cones das esquinas não se
	# encontram exatamente em (0,0), deixando um losango escuro. Uma única luz
	# suave sobre a interseção fecha o vão, sem depender de um poste só.
	var center := SpotLight3D.new()
	center.name = "IntersectionFill"
	center.light_color = LIGHT_COLOR
	center.light_energy = 9.0
	center.spot_range = 24.0
	center.spot_angle = 64.0
	center.spot_angle_attenuation = 1.1
	center.spot_attenuation = 0.9
	center.shadow_enabled = false
	center.shadow_bias = 0.03
	center.shadow_normal_bias = 1.2
	center.shadow_blur = 1.0
	center.position = Vector3(0.0, 12.0, 0.0)
	center.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	add_child(center)
	_lights.append(center)
	_heads.append(Vector3(0.0, 12.0, 0.0))
	# NÃO entra em `_shadowable`: ver comentário na declaração do array.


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
	_halo_mat.albedo_color = Color(1.0, 0.82, 0.5, 1.0)
	# Teste de profundidade LIGADO: o halo é um brilho no ar ao redor do
	# difusor e precisa ser ocluído por fachadas/muros. Sem isso, ele aparecia
	# como um ponto branco "atravessando" as paredes. Não ESCREVE profundidade
	# para não ocluir o difusor emissivo nem as superfícies atrás dele.
	_halo_mat.no_depth_test = false
	_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# CRÍTICO: sem isto a névoa do Environment "pinta" o quad inteiro e a borda
	# quadrada do billboard fica visível (ver comentário acima, item 2).
	_halo_mat.disable_fog = true
	# Textura radial suave (gerada uma vez) para um halo redondo.
	_halo_mat.albedo_texture = _make_halo_texture()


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


# ------------------------------------------------- Acionamento (só horário) --

## Reconecta o estado quando a fase muda (amanhecer/entardecer/noite/dia).
func _on_phase_changed(_phase: String) -> void:
	_apply_night_state()


## Calcula a intensidade 0..1 do acendimento gradual conforme a hora.
## - Anoitecer: 0 em 17h, 1 em 19h.
## - Noite: 1.
## - Amanhecer: 1 em 5h, 0 em 7h.
## - Dia: 0.
func _compute_intensity() -> float:
	if day_night == null:
		return 0.0
	var h := day_night.current_hour()
	if h >= DUSK_FULL or h < DAWN_START:
		return 1.0
	if h >= DUSK_START and h < DUSK_FULL:
		return smoothstep(DUSK_START, DUSK_FULL, h)
	if h >= DAWN_START and h < DAWN_END:
		return 1.0 - smoothstep(DAWN_START, DAWN_END, h)
	return 0.0


## Lê o horário do ciclo e aplica a intensidade em TODAS as luzes/halos.
func _apply_night_state() -> void:
	_intensity = _compute_intensity()
	_is_night = _intensity > 0.001
	for l in _lights:
		l.visible = _is_night
		l.light_energy = LIGHT_ENERGY * _intensity
	for h in _halos:
		h.visible = _is_night
	# Todos os halos compartilham o mesmo material: a intensidade é aplicada
	# no RGB (o alfa não é usado — ver `_build_halo_material`).
	if _halo_mat != null:
		var k := 1.0 * _intensity
		_halo_mat.albedo_color = Color(1.0 * k, 0.82 * k, 0.5 * k, 1.0)


func _compute_is_night() -> bool:
	return _compute_intensity() > 0.001


# --------------------------------------------------- Sincronia com a hora --

## Mantém o estado alinhado ao relógio a cada frame (rampa suave). Barato:
## só recalcula quando a intensidade muda de forma perceptível.
func _process(_delta: float) -> void:
	var ni := _compute_intensity()
	if absf(ni - _intensity) > 0.004:
		_apply_night_state()
	_shadow_timer -= _delta
	if _shadow_timer <= 0.0:
		_shadow_timer = SHADOW_REFRESH
		_update_shadow_assignments()


## Distribui o ORÇAMENTO de sombras pelas luminárias mais próximas do jogador.
##
## A luz de cada poste continua sempre ligada à noite (estado só depende do
## horário). O que muda é QUEM projeta sombra: como o renderer Compatibility
## tem um limite prático de luzes com sombra simultâneas, só as mais próximas
## recebem sombra. Longe do jogador, a ausência de sombra é imperceptível —
## e perto (onde o problema "luz atravessando parede" aparece) ela existe.
func _update_shadow_assignments() -> void:
	var budget := maxi(0, shadow_budget)

	# IMPORTANTE: o `IntersectionFill` NUNCA projeta sombra (ver `_shadowable`).
	# Garantir isso aqui, além de excluí-lo do orçamento, blinda o estado caso
	# algo externo mexa na flag.
	for l in _lights:
		if not _shadowable.has(l):
			l.shadow_enabled = false

	if budget == 0 or _shadowable.is_empty():
		for l in _shadowable:
			l.shadow_enabled = false
		return
	# Origem de referência: jogador (ou câmera) — nunca altera o estado lógico.
	var ref := Vector3.ZERO
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if player is Node3D:
		ref = (player as Node3D).global_position
	elif is_inside_tree() and get_viewport() != null and get_viewport().get_camera_3d() != null:
		ref = get_viewport().get_camera_3d().global_position
	# Ordena por distância (N pequeno: 32 postes, custo desprezível).
	var order: Array[int] = []
	for i in _shadowable.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _shadowable[a].global_position.distance_squared_to(ref) \
			< _shadowable[b].global_position.distance_squared_to(ref))
	for rank in _shadowable.size():
		var l := _shadowable[rank]
		if not l.visible:
			l.shadow_enabled = false
			continue
		var idx := order.find(rank)
		l.shadow_enabled = idx >= 0 and idx < budget


var _shadow_timer: float = 0.0


## Define o orçamento de sombras (chamado pelo preset gráfico).
func set_shadow_budget(n: int) -> void:
	shadow_budget = maxi(0, n)
	_shadow_timer = 0.0
	_update_shadow_assignments()


# -------------------------------------------------------------- API ------

## Quantas luzes estão LIGADAS agora (estado lógico).
func active_light_count() -> int:
	var c := 0
	for l in _lights:
		if l.visible:
			c += 1
	return c


## Total de luminárias (deve ser igual ao número de postes do plano).
func head_count() -> int:
	return _lights.size()


## Estado lógico atual (ligado/desligado) — independente de posição/câmera.
func is_night() -> bool:
	return _is_night