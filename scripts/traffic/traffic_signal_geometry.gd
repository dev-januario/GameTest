extends RefCounted
class_name TrafficSignalGeometry
## Geometria única do semáforo (D4 de add-traffic-signal-placement).
##
## A vitrine (`TrafficSignalHead`, um nó por peça) e o cenário
## (`TrafficSignalJunction`, tudo mesclado) desenham o MESMO modelo chamando
## estas funções, que escrevem em acumuladores `ScenarioMesh`.
##
## Espaço local da cabeça: olha para +Z (lentes na face +Z), +X é a DIREITA de
## quem olha de frente, origem no centro da lente amarela.

const Aspect := TrafficSignalPlan.Aspect

## Valores iguais ao enum `TrafficSignalHead.Variant`.
const AVENUE := 0
const STREET := 1

# --- Medidas da cabeça, em metros --------------------------------------------
## Escala da cabeça sobre o módulo de 200 mm (2,0 = lentes de 400 mm): a 5,50 m
## de altura, o modelo real ficava pequeno de longe. Exagero de jogo, escolhido
## pelo usuário.
const HEAD_SCALE := 2.0
## Temporizador com 3,5× o tamanho original; TIMER_SCALE é o aumento EXTRA sobre a
## escala da cabeça, para o número ser lido a dezenas de metros.
const TIMER_TOTAL_SCALE := 3.5
const TIMER_SCALE := TIMER_TOTAL_SCALE / HEAD_SCALE
## Distância entre centros de lentes.
const LENS_PITCH := 0.30 * HEAD_SCALE
const LENS_RADIUS := 0.10 * HEAD_SCALE
const HOUSING_DEPTH := 0.22 * HEAD_SCALE
const FRONT_Z := HOUSING_DEPTH * 0.5
## Face da lente 3 mm à frente da carcaça.
const LENS_FACE_Z := FRONT_Z + 0.003
## Rua: carcaça única de 1 × 3 módulos.
const STREET_HOUSING := Vector3(0.30 * HEAD_SCALE, 0.90 * HEAD_SCALE, HOUSING_DEPTH)
## Avenida: linha de cima de 2 × 1 módulos (dois vermelhos) e coluna de 1 × 2.
const AVENUE_TOP := Vector3(0.60 * HEAD_SCALE, 0.30 * HEAD_SCALE, HOUSING_DEPTH)
const AVENUE_COLUMN := Vector3(0.30 * HEAD_SCALE, 0.60 * HEAD_SCALE, HOUSING_DEPTH)
## Topo da carcaça (igual nos dois modelos).
const HOUSING_TOP := 0.45 * HEAD_SCALE
## Pala (visor): casca sobre a metade de cima da lente, mais funda no topo.
const VISOR_RADIUS := 0.118 * HEAD_SCALE
const VISOR_DEPTH_TOP := 0.20 * HEAD_SCALE
const VISOR_DEPTH_SIDE := 0.10 * HEAD_SCALE
const VISOR_SEGMENTS := 12
const VISOR_OVERHANG := 0.35  # rad abaixo da horizontal, de cada lado
## Temporizador: caixa e tela.
const TIMER_SIZE := Vector3(0.46 * HEAD_SCALE * TIMER_SCALE, 0.40 * HEAD_SCALE * TIMER_SCALE,
		0.12 * HEAD_SCALE)
const TIMER_SCREEN := Vector2(0.38 * HEAD_SCALE * TIMER_SCALE, 0.30 * HEAD_SCALE * TIMER_SCALE)
## Topo do temporizador alinhado ao topo da carcaça.
const TIMER_CENTER_Y := HOUSING_TOP - TIMER_SIZE.y * 0.5
## Tela 3 mm à frente da caixa do temporizador.
const SCREEN_Z := TIMER_SIZE.z * 0.5 + 0.003
## Vão entre a carcaça e o temporizador (comprimento visível do suporte).
const BRACKET_GAP := 0.10 * HEAD_SCALE
const BRACKET_Y := 0.30 * HEAD_SCALE
const BRACKET_SECTION := Vector2(0.06 * HEAD_SCALE, 0.06 * HEAD_SCALE)

# --- Poste e braço (D2, D3), em metros ----------------------------------------
## Vão livre do asfalto até a base da cabeça.
const MOUNT_CLEARANCE := 5.50
## Braço horizontal na altura do suporte do temporizador.
const ARM_Y := BRACKET_Y
const ARM_RADIUS := 0.06
## Quanto o braço entra no temporizador (sem fresta).
const ARM_INSET := 0.01
## Raio do cotovelo (curva de um quarto de volta entre poste e braço).
const ELBOW_RADIUS := 0.45
const POLE_RADIUS_BASE := 0.10
const POLE_RADIUS_TOP := 0.085
const BASE_PLATE := Vector3(0.40, 0.02, 0.40)
const MOUNT_SEGMENTS := 10
const ELBOW_STEPS := 6


## Lentes do modelo: `[{aspect, center: Vector2 (x, y locais)}]`.
static func lens_layout(variant: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if variant == AVENUE:
		out.append({"aspect": Aspect.RED, "center": Vector2(-LENS_PITCH * 0.5, LENS_PITCH)})
		out.append({"aspect": Aspect.RED, "center": Vector2(LENS_PITCH * 0.5, LENS_PITCH)})
	else:
		out.append({"aspect": Aspect.RED, "center": Vector2(0.0, LENS_PITCH)})
	out.append({"aspect": Aspect.AMBER, "center": Vector2(0.0, 0.0)})
	out.append({"aspect": Aspect.GREEN, "center": Vector2(0.0, -LENS_PITCH)})
	return out


## Lado direito da carcaça (onde começa o suporte do temporizador).
static func housing_right(variant: int) -> float:
	return (AVENUE_TOP.x if variant == AVENUE else STREET_HOUSING.x) * 0.5


## Ponto mais baixo da cabeça, relativo à origem (base da carcaça nos dois
## modelos; o temporizador fica mais alto).
static func housing_bottom(variant: int) -> float:
	if variant == AVENUE:
		return -LENS_PITCH * 0.5 - AVENUE_COLUMN.y * 0.5
	return -STREET_HOUSING.y * 0.5


## Altura do centro da cabeça (origem) para a base ficar a `MOUNT_CLEARANCE`
## acima do asfalto em `road_y`.
static func head_center_y(variant: int, road_y: float) -> float:
	return road_y + MOUNT_CLEARANCE - housing_bottom(variant)


static func timer_center(variant: int) -> Vector3:
	return Vector3(housing_right(variant) + BRACKET_GAP + TIMER_SIZE.x * 0.5, TIMER_CENTER_Y, 0.0)


## Lado direito do temporizador (onde o braço do poste encosta).
static func timer_right(variant: int) -> float:
	return housing_right(variant) + BRACKET_GAP + TIMER_SIZE.x


## Centro da tela do temporizador (quad de `TIMER_SCREEN`, olhando para +Z).
static func screen_center(variant: int) -> Vector3:
	var c := timer_center(variant)
	return Vector3(c.x, c.y, SCREEN_Z)


## Desenha a cabeça no espaço `xf`.
##
## `sinks`:
##   - `housing`: ScenarioMesh da carcaça e das palas (material de carcaça);
##   - `timer`:   ScenarioMesh da caixa do temporizador (pode ser o mesmo);
##   - `metal`:   ScenarioMesh do suporte;
##   - `lens`:    Callable opcional `(aspect: int, face_center: Vector3)`
##                chamado por lente, no espaço LOCAL da cabeça;
##   - `visor_segments`: segmentos da pala (padrão `VISOR_SEGMENTS`).
##
## Devolve o número de palas desenhadas.
static func emit_head(variant: int, xf: Transform3D, sinks: Dictionary) -> int:
	var housing: ScenarioMesh = sinks["housing"]
	var timer: ScenarioMesh = sinks.get("timer", housing)
	var metal: ScenarioMesh = sinks["metal"]
	var lens_cb: Callable = sinks.get("lens", Callable())
	var visor_segments: int = sinks.get("visor_segments", VISOR_SEGMENTS)

	housing.push_transform(xf)
	if variant == AVENUE:
		housing.box(Vector3(0.0, LENS_PITCH, 0.0), AVENUE_TOP)
		housing.box(Vector3(0.0, -LENS_PITCH * 0.5, 0.0), AVENUE_COLUMN)
	else:
		housing.box(Vector3.ZERO, STREET_HOUSING)
	var visors := 0
	for lens in lens_layout(variant):
		var center: Vector2 = lens["center"]
		_emit_visor(housing, center, visor_segments)
		visors += 1
		if lens_cb.is_valid():
			lens_cb.call(lens["aspect"], Vector3(center.x, center.y, LENS_FACE_Z))
	housing.pop_transform()

	timer.push_transform(xf)
	timer.box(timer_center(variant), TIMER_SIZE)
	timer.pop_transform()

	var right := housing_right(variant)
	metal.push_transform(xf)
	# Entra 1 cm em cada caixa para não deixar fresta.
	metal.box(Vector3(right + BRACKET_GAP * 0.5, BRACKET_Y, 0.0),
			Vector3(BRACKET_GAP + 0.02, BRACKET_SECTION.x, BRACKET_SECTION.y))
	metal.pop_transform()
	return visors


## Desenha poste, cotovelo e braço de uma cabeça já posicionada em `head_xf`
## (só giro em Y + translação).
##
## - `pole_offset`: distância do centro da cabeça ao eixo do poste, no +X local
##   da cabeça (o poste fica à direita de quem olha a cabeça de frente);
## - `ground_y`: altura do piso sob o poste, no mesmo espaço de `head_xf`;
## - `sinks`: `metal` (ScenarioMesh) e, opcionais, `arm`, `elbow`, `pole` e
##   `plate` para separar as peças; `mount_segments` (padrão `MOUNT_SEGMENTS`).
##
## Devolve `{pole_base, pole_top, arm_length}` (pontos no espaço de `head_xf`).
static func emit_mount(variant: int, head_xf: Transform3D, pole_offset: float,
		ground_y: float, sinks: Dictionary) -> Dictionary:
	var metal: ScenarioMesh = sinks["metal"]
	var arm_sm: ScenarioMesh = sinks.get("arm", metal)
	var elbow_sm: ScenarioMesh = sinks.get("elbow", metal)
	var pole_sm: ScenarioMesh = sinks.get("pole", metal)
	var plate_sm: ScenarioMesh = sinks.get("plate", metal)
	var segments: int = sinks.get("mount_segments", MOUNT_SEGMENTS)

	var ground := ground_y - head_xf.origin.y
	var arm_from := timer_right(variant) - ARM_INSET
	var arm_to := pole_offset - ELBOW_RADIUS
	var pole_top := ARM_Y - ELBOW_RADIUS

	arm_sm.push_transform(head_xf)
	arm_sm.tube(PackedVector3Array([Vector3(arm_from, ARM_Y, 0.0), Vector3(arm_to, ARM_Y, 0.0)]),
			func(_f: float) -> float: return ARM_RADIUS, segments)
	arm_sm.pop_transform()

	# Cotovelo: do fim do braço, curva para baixo até o topo do poste.
	var curve := PackedVector3Array()
	for i in ELBOW_STEPS + 1:
		var phi := PI * 0.5 * float(i) / float(ELBOW_STEPS)
		curve.append(Vector3(arm_to + ELBOW_RADIUS * sin(phi),
				pole_top + ELBOW_RADIUS * cos(phi), 0.0))
	elbow_sm.push_transform(head_xf)
	elbow_sm.tube(curve, func(f: float) -> float: return lerpf(ARM_RADIUS, POLE_RADIUS_TOP, f), segments)
	elbow_sm.pop_transform()

	pole_sm.push_transform(head_xf)
	pole_sm.cylinder(Vector3(pole_offset, (ground + pole_top) * 0.5, 0.0), POLE_RADIUS_BASE,
			pole_top - ground, segments, POLE_RADIUS_TOP)
	pole_sm.pop_transform()

	plate_sm.push_transform(head_xf)
	plate_sm.box(Vector3(pole_offset, ground + BASE_PLATE.y * 0.5, 0.0), BASE_PLATE)
	plate_sm.pop_transform()

	return {
		"pole_base": head_xf * Vector3(pole_offset, ground, 0.0),
		"pole_top": head_xf * Vector3(pole_offset, pole_top, 0.0),
		"arm_length": arm_to - arm_from,
	}


## Só o disco frontal da lente (modo mesclado: a lateral fica dentro da
## carcaça). `face_center` e `xf` como em `emit_head`; normal para +Z local.
static func emit_lens_disc(sm: ScenarioMesh, xf: Transform3D, face_center: Vector3,
		segments: int, radius: float = LENS_RADIUS) -> void:
	sm.push_transform(xf)
	for s in segments:
		var a0 := TAU * float(s) / float(segments)
		var a1 := TAU * float(s + 1) / float(segments)
		var p0 := face_center + Vector3(cos(a0), sin(a0), 0.0) * radius
		var p1 := face_center + Vector3(cos(a1), sin(a1), 0.0) * radius
		sm.tri(face_center, p1, p0)
	sm.pop_transform()


## Pala: casca em arco sobre a lente, do lado de cima, mais funda no topo
## (protege do sol e dá a silhueta "de boné" das fotos de referência).
static func _emit_visor(sm: ScenarioMesh, center: Vector2, segments: int) -> void:
	var a_start := -VISOR_OVERHANG
	var a_end := PI + VISOR_OVERHANG
	for i in segments:
		var a0 := lerpf(a_start, a_end, float(i) / float(segments))
		var a1 := lerpf(a_start, a_end, float(i + 1) / float(segments))
		var p0 := center + Vector2(cos(a0), sin(a0)) * VISOR_RADIUS
		var p1 := center + Vector2(cos(a1), sin(a1)) * VISOR_RADIUS
		var d0 := lerpf(VISOR_DEPTH_SIDE, VISOR_DEPTH_TOP, maxf(sin(a0), 0.0))
		var d1 := lerpf(VISOR_DEPTH_SIDE, VISOR_DEPTH_TOP, maxf(sin(a1), 0.0))
		sm.quad(
				Vector3(p0.x, p0.y, FRONT_Z), Vector3(p1.x, p1.y, FRONT_Z),
				Vector3(p1.x, p1.y, FRONT_Z + d1), Vector3(p0.x, p0.y, FRONT_Z + d0))
