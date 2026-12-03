extends Resource
class_name CameraProfile
## Perfil de enquadramento de câmera para UMA atividade do jogador.
##
## Cada campo é independente: mudar o deslocamento horizontal NUNCA altera a
## distância nem a altura/foco. Os valores são combinados pelo CameraDirector
## e interpolados suavemente entre si.
##
## Todos os valores são de "tuning" e ficam em resources/camera_profiles.tres,
## portanto podem ser ajustados no inspetor sem tocar em código.

## Deslocamento horizontal do personagem para a ESQUERDA, em fração da largura
## da viewport (0.0 = centralizado; 0.15 = 15% à esquerda, ou seja, x≈0.35).
## O sinal é aplicado pelo CameraDirector relativo aos eixos da câmera.
@export_range(0.0, 0.5, 0.01) var horizontal_offset_ratio: float = 0.0

## Distância do braço da câmera ao pivô (m). Distância curta = enquadramento
## próximo; longa = corpo inteiro.
@export var distance: float = 0.95

## Altura do pivô/ponto de foco em relação ao pé do personagem (m).
@export var focus_height: float = 1.42

## Campo de visão vertical da câmera (graus). Permite zoom óptico futuro
## (ex.: mira) sem alterar a distância física do braço.
@export var fov: float = 70.0


## Cópia superficial com os mesmos valores (útil para testes/overrides).
func duplicate_profile() -> CameraProfile:
	var copy := CameraProfile.new()
	copy.horizontal_offset_ratio = horizontal_offset_ratio
	copy.distance = distance
	copy.focus_height = focus_height
	copy.fov = fov
	return copy