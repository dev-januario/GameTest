extends Resource
class_name CameraProfileSet
## Conjunto central de perfis de câmera por atividade.
##
## Ponto único de verdade para o enquadramento. O CameraDirector escolhe UM
## perfil por vez (prioridade única) e interpola entre eles. Adicionar um novo
## perfil (ex.: mira) é adicionar um campo aqui e mapear no director — sem
## espalhar números fixos pelos scripts.
##
## Todos os valores vivem em resources/camera_profiles.tres.

## Andar/parado/agachado/furtivo: enquadramento próximo (tronco).
@export var walk: CameraProfile
## Corrida: corpo inteiro, leve deslocamento à esquerda.
@export var run: CameraProfile
## Pulo/queda/aterrissagem/parkour: corpo inteiro + pés + chão.
@export var jump: CameraProfile
## Dentro de veículo: personagem/veículo centralizado.
@export var vehicle: CameraProfile
## Debaixo da água, parado.
@export var swim_idle: CameraProfile
## Debaixo da água, nadando (qualquer velocidade de nado).
@export var swim_move: CameraProfile
## Mira (RESERVADO — não usado no gameplay ainda). Personagem a ~25% da tela,
## foco acima da cintura e zoom adicional.
@export var aim: CameraProfile

## Altura de foco quando agachado. Aplicada como modificador sobre o foco do
## perfil ativo (via _crouch_blend), preservando distância e offset.
@export var crouch_focus_height: float = 0.98


## Fábrica com os valores padrão do projeto. Usada quando nenhum recurso é
## atribuído, garantindo que a câmera nunca fique sem perfis.
static func default() -> CameraProfileSet:
	var set := CameraProfileSet.new()

	set.walk = _make(0.15, 0.95, 1.42, 70.0)
	set.run = _make(0.05, 2.20, 1.35, 70.0)
	set.jump = _make(0.05, 2.10, 1.45, 70.0)
	set.vehicle = _make(0.00, 0.95, 1.42, 70.0)
	set.swim_idle = _make(0.15, 0.95, 1.42, 70.0)
	set.swim_move = _make(0.05, 2.20, 1.30, 70.0)
	set.aim = _make(0.25, 0.95, 1.42, 55.0)
	set.crouch_focus_height = 0.98
	return set


static func _make(offset: float, distance: float, focus: float, fov: float) -> CameraProfile:
	var profile := CameraProfile.new()
	profile.horizontal_offset_ratio = offset
	profile.distance = distance
	profile.focus_height = focus
	profile.fov = fov
	return profile


## Garante que todos os perfis existam (preenche nulos com os padrões).
## Retorna `self` para uso encadeado.
func ensure_complete() -> CameraProfileSet:
	var defaults := CameraProfileSet.default()
	if walk == null:
		walk = defaults.walk
	if run == null:
		run = defaults.run
	if jump == null:
		jump = defaults.jump
	if vehicle == null:
		vehicle = defaults.vehicle
	if swim_idle == null:
		swim_idle = defaults.swim_idle
	if swim_move == null:
		swim_move = defaults.swim_move
	if aim == null:
		aim = defaults.aim
	return self