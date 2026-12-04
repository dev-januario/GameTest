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
##  - Sombras desligadas por padrão (custo); podem ser ligadas nos postes
##    próximos sem afetar o estado lógico da iluminação.
##
## IMPORTANTE: NÃO há pool por distância. Um pool por distância era a causa
## dos postes que "apagavam e acendiam" conforme o jogador andava.

## Cor quente ~2800 K (âmbar suave).
const LIGHT_COLOR := Color(1.0, 0.82, 0.52)
## Energia do cone de luz (SpotLight). Alta para ruas visivelmente mais claras.
const LIGHT_ENERGY := 9.0
## Alcance do cone em metros (do difusor até o chão e um pouco além).
const SPOT_RANGE := 11.0
## Abertura do cone em graus: cobre a pista e a calçada sob o poste.
const SPOT_ANGLE := 60.0
## Suavidade da borda do cone (evita círculo de borda dura).
const SPOT_ANGLE_ATTENUATION := 0.6
## Atenuação ao longo do alcance (> 1 concentra a luz perto da fonte).
const SPOT_ATTENUATION := 1.0
## Altura do difusor em relação ao solo do poste (topo do braço).
const HEAD_HEIGHT := 7.15
## Alcance do braço em direção à via (o difusor fica sobre a pista).
const HEAD_REACH := 2.6
## Sombra só nos postes a esta distância do jogador (custo), sem afetar o estado.
const SHADOW_NEAR_DISTANCE := 40.0

var day_night: DayNightCycle

## Uma luz persistente por luminária (mesma ordem de `ScenarioPlan.lamp_specs`).
var _lights: Array[SpotLight3D] = []
## Posições das luminárias (para sombras dinâmicas opcionais).
var _heads: Array[Vector3] = []

var _is_night: bool = false
var _player: Node3D
var _shadow_accum: float = 0.0


func setup(day_night_cycle: DayNightCycle) -> void:
	day_night = day_night_cycle
	_build_lights()
	# Aplica o estado imediatamente conforme a hora atual.
	_apply_night_state()
	if day_night != null and not day_night.phase_changed.is_connected(_on_phase_changed):
		day_night.phase_changed.connect(_on_phase_changed)
	set_process(true)


## Cria UMA luz persistente por poste (nunca reatribuída).
func _build_lights() -> void:
	for child in get_children():
		child.queue_free()
	_lights.clear()
	_heads.clear()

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
		l.shadow_enabled = false
		# Levemente abaixo do difusor e apontando para BAIXO (-Y).
		l.position = head - Vector3(0, 0.12, 0)
		l.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		add_child(l)
		_lights.append(l)


# ------------------------------------------------- Acionamento (só horário) --

## Reconecta o estado quando a fase muda (amanhecer/entardecer/noite/dia).
func _on_phase_changed(_phase: String) -> void:
	_apply_night_state()


## Lê o horário do ciclo e aplica liga/desliga em TODAS as luzes.
## Chamado na inicialização e a cada mudança de fase. Nada mais altera isso.
func _apply_night_state() -> void:
	var night := _compute_is_night()
	_is_night = night
	for l in _lights:
		l.visible = night


func _compute_is_night() -> bool:
	if day_night == null:
		return false
	var h := day_night.current_hour()
	return h < 6.5 or h >= 17.5


# -------------------------------------------- Sombras dinâmicas (opcional) --

## Liga sombra apenas nas luzes próximas do jogador — mas SEM mexer na
## visibilidade (estado ligado/desligado). É puramente de qualidade/custo.
func _process(delta: float) -> void:
	# Garante que o estado acompanhe a hora mesmo que a fase não tenha mudado
	# de rótulo (ex.: testes que chamam set_hour direto).
	var night := _compute_is_night()
	if night != _is_night:
		_apply_night_state()
	if not _is_night:
		return
	_shadow_accum += delta
	if _shadow_accum >= 0.5:
		_shadow_accum = 0.0
		_update_shadows()


func _update_shadows() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var pp := _player.global_position
	for i in _lights.size():
		var l := _lights[i]
		# Só altera sombra; visibilidade continua controlada pela hora.
		l.shadow_enabled = _heads[i].distance_squared_to(pp) \
			< SHADOW_NEAR_DISTANCE * SHADOW_NEAR_DISTANCE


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