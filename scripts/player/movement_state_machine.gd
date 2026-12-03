extends Node
class_name MovementStateMachine
## Máquina de estados simples de movimentação.
##
## Ela apenas registra o estado atual e notifica mudanças. A lógica de
## movimentação fica no PlayerController; a lógica de animação fica no
## PlayerAnimationController. Isso evita dependências circulares.

signal state_changed(previous: int, current: int)

enum State {
	IDLE,
	WALK,
	RUN,
	CROUCH,
	CROUCH_WALK,
	JUMP,
	FALL,
	LAND,
	VAULT,
	CLIMB,
	BLOCKED,
	SWIM,
	STEP_UP,
}

const NAMES := {
	State.IDLE: "Idle",
	State.WALK: "Walk",
	State.RUN: "Run",
	State.CROUCH: "Crouch",
	State.CROUCH_WALK: "Crouch Walk",
	State.JUMP: "Jump",
	State.FALL: "Fall",
	State.LAND: "Land",
	State.VAULT: "Vault",
	State.CLIMB: "Climb",
	State.BLOCKED: "Blocked",
	State.SWIM: "Swim",
	State.STEP_UP: "StepUp",
}

var current: int = State.IDLE
var previous: int = State.IDLE


## Troca de estado. Retorna true se houve mudança real.
func change(new_state: int) -> bool:
	if new_state == current:
		return false
	previous = current
	current = new_state
	state_changed.emit(previous, current)
	return true


## Nome legível do estado atual.
func current_name() -> String:
	return NAMES.get(current, "Unknown")


## Nome legível de um estado qualquer.
func name_of(state: int) -> String:
	return NAMES.get(state, "Unknown")


## True para estados em que o personagem está no chão e andando.
func is_grounded_movement() -> bool:
	return current in [State.WALK, State.RUN, State.CROUCH_WALK, State.IDLE, State.CROUCH, State.STEP_UP]


## True para estados de transposição de obstáculo.
func is_traversing() -> bool:
	return current in [State.VAULT, State.CLIMB]