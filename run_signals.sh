#!/usr/bin/env bash
# Abre a vitrine dos semáforos (TrafficSignalShowcase.tscn).
#
# Uso:
#   ./run_signals.sh          -> abre a vitrine
#   ./run_signals.sh -e       -> abre a vitrine no editor
#
# Teclas na vitrine: 1/2/3 velocidade 1×/5×/20× · Espaço pausa · Tab câmera ·
#                    N dia/noite · R reinicia o ciclo · Esc sai.
set -euo pipefail
cd "$(dirname "$0")"

# Corrige os avisos "Unicode parsing error ... Invalid UTF-8 leading byte"
# (bundle de CAs do sistema com certificados DER). Idempotente.
if [[ -x tools/fix-ca-bundle.sh ]]; then
	tools/fix-ca-bundle.sh || true
fi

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
SCENE="res://scenes/testing/TrafficSignalShowcase.tscn"

if [[ "${1:-}" == "-e" || "${1:-}" == "--editor" ]]; then
	exec "$GODOT_BIN" --path . -e "$SCENE"
else
	exec "$GODOT_BIN" --path . "$SCENE"
fi
