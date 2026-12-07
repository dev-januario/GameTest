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

## Cor quente ~2800 K (âmbar suave).
const LIGHT_COLOR := Color(1.0, 0.80, 0.48)
## Energia do cone de luz (SpotLight).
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

## Quantas luminárias usam luz REAL (SpotLight3D) ao mesmo tempo. As demais
## usam poça barata. Faixa recomendada: 4–8.
const REAL_LIGHT_POOL := 6
## Tempo (s) do fade in/out de uma luminária ao entrar/sair do pool.
const POOL_FADE_SECONDS := 0.35
## Cor/intensidade da POÇA BARATA (aditiva, no chão). É o que "acende" os
## postes fora do pool de luz real. Ajustada para a poça ficar ~4x mais clara
## que o asfalto ao redor (mesma leitura da luz real, sem custo de luz).
const POOL_TINT := Color(1.09, 0.80, 0.39)
## Intervalo (s) entre reavaliações de quais luminárias estão no pool.
const POOL_REFRESH := 0.25

## Sombras de poste (ver comentário do topo). Mantidas desligadas.
const LAMP_SHADOWS_ENABLED := false
## Quantas luminárias projetariam sombra SE `LAMP_SHADOWS_ENABLED` fosse true.
var shadow_budget: int = 0

## Janela de acendimento gradual (horas): começa a acender às 17h e atinge o
## máximo às 19h; apaga suavemente entre 5h e 7h. Fora da janela, apagado.
const DUSK_START := 17.0
const DUSK_FULL := 19.0
const DAWN_START := 5.0
const DAWN_END := 7.0

var day_night: DayNightCycle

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
## Multiplicador de intensidade 0..1 (rampa do anoitecer/amanhecer).
var _intensity: float = 0.0
var _halo_mat: StandardMaterial3D
## Material de CADA poça (um por luminária: ver `_make_pool_material`).
var _pool_mats: Array[StandardMaterial3D] = []
var _pool_timer: float = 0.0


func setup(day_night_cycle: DayNightCycle) -> void:
	day_night = day_night_cycle
	_build_lights()
	# Aplica o estado imediatamente conforme a hora atual.
	_apply_night_state()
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
	_halo_mat.albedo_color = Color(1.0, 0.82, 0.5, 1.0)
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
	m.albedo_texture = _make_halo_texture()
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


## Lê o horário do ciclo e aplica a intensidade em TODAS as luminárias.
##
## Aqui só se decide LIGADO/DESLIGADO e a rampa de intensidade. QUAIS postes
## usam luz real é decidido pelo pool (`_update_pool`), sempre dentro do mesmo
## estado lógico ligado — o pool nunca "apaga" um poste, só troca o tipo de
## representação (luz real ↔ poça barata).
func _apply_night_state() -> void:
	_intensity = _compute_intensity()
	_is_night = _intensity > 0.001
	if _halo_mat != null:
		var k := 1.0 * _intensity
		_halo_mat.albedo_color = Color(1.0 * k, 0.82 * k, 0.5 * k, 1.0)
	for h in _halos:
		h.visible = _is_night
	# Atualiza imediatamente o pool com a nova intensidade.
	_pool_timer = 0.0
	_update_pool(0.0)


func _compute_is_night() -> bool:
	return _compute_intensity() > 0.001


# --------------------------------------------------- Sincronia com a hora --

## Mantém o estado alinhado ao relógio a cada frame (rampa suave + fade do
## pool). Barato: só recalcula a rampa quando ela muda de forma perceptível.
func _process(delta: float) -> void:
	var ni := _compute_intensity()
	if absf(ni - _intensity) > 0.004:
		_apply_night_state()
	_pool_timer -= delta
	if _pool_timer <= 0.0:
		_pool_timer = POOL_REFRESH
		_update_pool(delta)
	else:
		_update_pool(delta)


## Reatribui o pool de luzes reais às luminárias mais próximas e faz o FADE.
##
## Cada luminária tem um `_pool_weight` (0..1). A luz real usa esse peso como
## energia e a poça barata usa `1 - peso`, então a troca é contínua (sem pop).
func _update_pool(delta: float) -> void:
	if not _is_night:
		for i in _lights.size():
			_pool_weight[i] = 0.0
			_lights[i].light_energy = 0.0
			_lights[i].visible = false
			if i < _pools.size():
				_pools[i].visible = false
		return

	# Referência: jogador (ou câmera).
	var ref := Vector3.ZERO
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if player is Node3D:
		ref = (player as Node3D).global_position
	elif is_inside_tree() and get_viewport() != null and get_viewport().get_camera_3d() != null:
		ref = get_viewport().get_camera_3d().global_position

	# Ordena por distância e escolhe as N mais próximas para luz real.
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
	if delta <= 0.0:
		step = 1.0
	for i in _lights.size():
		var target := 1.0 if in_pool.has(i) else 0.0
		_pool_weight[i] = move_toward(_pool_weight[i], target, step)
		var w := _pool_weight[i] * _intensity
		var l := _lights[i]
		l.visible = w > 0.001
		l.light_energy = LIGHT_ENERGY * w
		# Poça barata cobre o que a luz real não cobre. O peso é aplicado no
		# RGB do material DA POÇA (o alfa é ignorado em blending aditivo), de
		# modo que luz real e poça somem uma na outra sem "pop".
		if i < _pools.size():
			var cheap := (1.0 - _pool_weight[i]) * _intensity
			_pools[i].visible = cheap > 0.001
			if i < _pool_mats.size():
				var kp := POOL_TINT * cheap
				_pool_mats[i].albedo_color = Color(kp.r, kp.g, kp.b, 1.0)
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


## Intensidade atual da rampa (0..1) — para HUD/testes.
func intensity() -> float:
	return _intensity