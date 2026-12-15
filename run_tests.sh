#!/usr/bin/env bash
# Roda toda a validação automatizada do projeto.
#
# Uso:
#   ./run_tests.sh
#
# Executa dez conjuntos:
#   1. tools/validate_project.gd           — fundação (cena, física, colisão, HUD)
#   2. tools/validate_movement.gd          — módulo de movimentação (arena)
#   3. tools/validate_scenario.gd          — cenário 100x100 (dados + geometria)
#   4. tools/validate_scenario_runtime.gd  — física do cenário em execução
#   5. tools/validate_time.gd              — escala de tempo e ciclo dia/noite
#   6. tools/validate_atmosphere.gd        — céu, sol, lua, clima, chuva
#   7. tools/validate_occlusion.gd         — oclusão dos postes (GRÁFICO)
#   8. tools/validate_traffic_signals.gd   — semáforos (plano, controlador, modelos, vitrine)
#   9. tools/validate_gps.gd               — GPS por faixas (faixas, rotas, contramão, bloqueio)
#  10. tools/validate_maps.gd              — minimapa e mapa completo (estilo, câmera, GPS, layout)
#
# As suítes 1–6, 8 e 9 rodam em --headless. A suíte 7 mede pixels de um shadow map e
# por isso precisa de framebuffer real: ela roda sem --headless quando existe
# DISPLAY/WAYLAND_DISPLAY e cai em headless (reportando PULADO) caso contrário.
#
# Os testes do gerador antigo de 25 km² ficam em tools/legacy_city/ e NÃO fazem
# parte da suíte atual (o cenário experimental substituiu aquele mapa).
#
# Código de saída: 0 = tudo passou, 1 = alguma falha.
set -uo pipefail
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
FILTER='Unicode parsing|F-8 leading|continuation byte'

run_suite() {
        local script="$1"
        local label="$2"
        local log
        log="$(mktemp)"
        echo ""
        echo "### $label ($script)"
        "$GODOT_BIN" --headless --path . --script "$script" >"$log" 2>&1
        local status=$?
        grep -vE "$FILTER" "$log" | grep -vE "^\s*$"
        rm -f "$log"
        return $status
}

# Suíte GRÁFICA: precisa de framebuffer real (mede pixels do shadow map).
# Roda sem --headless quando há display; em ambiente sem display cai no
# headless, que apenas reporta PULADO (não conta como falha).
run_gfx_suite() {
        local script="$1"
        local label="$2"
        local log
        log="$(mktemp)"
        echo ""
        if [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
                echo "### $label ($script) [framebuffer real]"
                "$GODOT_BIN" --path . --script "$script" >"$log" 2>&1
        else
                echo "### $label ($script) [headless: sem display, será PULADO]"
                "$GODOT_BIN" --headless --path . --script "$script" >"$log" 2>&1
        fi
        local status=$?
        grep -vE "$FILTER" "$log" | grep -vE "^\s*$"
        rm -f "$log"
        return $status
}

STATUS=0
run_suite tools/validate_project.gd "Validação da fundação" || STATUS=1
run_suite tools/validate_movement.gd "Validação da movimentação" || STATUS=1
run_suite tools/validate_scenario.gd "Validação do cenário (dados + geometria)" || STATUS=1
run_suite tools/validate_scenario_runtime.gd "Validação de runtime do cenário" || STATUS=1
run_suite tools/validate_time.gd "Validação da escala de tempo e ciclo dia/noite" || STATUS=1
run_suite tools/validate_atmosphere.gd "Validação do sistema atmosférico" || STATUS=1
run_gfx_suite tools/validate_occlusion.gd "Validação gráfica da oclusão dos postes" || STATUS=1
run_suite tools/validate_traffic_signals.gd "Validação dos semáforos" || STATUS=1
run_suite tools/validate_gps.gd "Validação do GPS por faixas" || STATUS=1
run_suite tools/validate_maps.gd "Validação dos mapas" || STATUS=1

echo ""
if [[ $STATUS -eq 0 ]]; then
        echo ">>> SUCESSO: todos os testes passaram."
else
        echo ">>> FALHA: veja os itens [FAIL] acima."
fi
exit $STATUS
