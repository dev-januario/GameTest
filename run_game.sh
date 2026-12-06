#!/usr/bin/env bash
# Roda o jogo MyGameMyLife (Godot 4.x, renderer Compatibility).
#
# Uso:
#   ./run_game.sh          -> abre o jogo
#   ./run_game.sh -e       -> abre o editor Godot
#   ./run_game.sh --shot   -> gera um screenshot em /tmp/mygame_shot.png

set -euo pipefail
cd "$(dirname "$0")"

# Corrige os avisos "Unicode parsing error ... Invalid UTF-8 leading byte" que o
# Godot imprime ao ler o bundle de CAs do sistema (certificados DER embutidos).
# Idempotente e silencioso quando não há nada a corrigir.
if [[ -x tools/fix-ca-bundle.sh ]]; then
        tools/fix-ca-bundle.sh || true
fi

# Localiza o Godot: variável GODOT, PATH, ou o binário baixado nesta máquina.
find_godot() {
	if [[ -n "${GODOT:-}" ]]; then echo "$GODOT"; return; fi
	if command -v godot >/dev/null 2>&1; then command -v godot; return; fi
	if command -v godot4 >/dev/null 2>&1; then command -v godot4; return; fi
	local local_bin="$HOME/.local/share/godot-bin/Godot_v4.7.2-stable_linux.x86_64"
	if [[ -x "$local_bin" ]]; then echo "$local_bin"; return; fi
	echo "ERRO: Godot 4.x não encontrado. Defina GODOT=/caminho/do/godot" >&2
	exit 1
}

GODOT_BIN="$(find_godot)"
echo "Godot: $GODOT_BIN"

case "${1:-}" in
	-e|--editor)
		exec "$GODOT_BIN" --path . -e
		;;
	--shot)
		OUT="${2:-/tmp/mygame_shot.png}"
		exec "$GODOT_BIN" --path . --script tools/capture_screenshot.gd -- --out="$OUT"
		;;
	--sky)
		OUT="${2:-/tmp/sky}"
		exec "$GODOT_BIN" --path . --script tools/capture_sky.gd -- --out="$OUT"
		;;
	--atmo)
		OUT="${2:-/tmp/atmo}"
		exec "$GODOT_BIN" --path . --script tools/capture_atmosphere.gd -- --out="$OUT"
		;;
	--val)
		OUT="${2:-/tmp/val}"
		exec "$GODOT_BIN" --path . --script tools/capture_validation.gd -- --out="$OUT"
		;;
	--ref)
		OUT="${2:-/tmp/ref}"
		exec "$GODOT_BIN" --path . --script tools/capture_refinement.gd -- --out="$OUT"
		;;
	--moon)
		OUT="${2:-/tmp/moon}"
		exec "$GODOT_BIN" --path . --script tools/capture_moon.gd -- --out="$OUT"
		;;
	--player)
		OUT="${2:-/tmp/plr}"
		exec "$GODOT_BIN" --path . --script tools/capture_player.gd -- --out="$OUT"
		;;
	*)
		exec "$GODOT_BIN" --path .
		;;
esac