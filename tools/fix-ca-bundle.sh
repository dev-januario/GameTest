#!/usr/bin/env bash
# Corrige os avisos "Unicode parsing error ... Invalid UTF-8 leading byte"
# que o Godot imprime ao iniciar nesta máquina.
#
# CAUSA
#   O Godot (mbedTLS) lê o bundle de certificados do sistema
#   (/etc/ssl/certs/ca-certificates.crt) como TEXTO UTF-8 para extrair os
#   certificados. Nesta máquina, o update-ca-certificates colou certificados
#   em formato DER (binário) dentro do bundle — vindos do proxy corporativo em
#   /usr/local/share/ca-certificates/extra/*.crt. Bytes binários não são UTF-8,
#   então o Godot avisa (uma vez por byte inválido) e segue funcionando.
#
# CORREÇÃO (sem sudo, sem alterar o sistema)
#   Gera um bundle APENAS com blocos PEM válidos em .cache/ca-bundle.pem e
#   aponta o Godot para ele via override.cfg (chave
#   network/tls/certificate_bundle_override). O override.cfg e o .cache são
#   ignorados pelo git; o script é idempotente e roda a cada execução.
#
# Uso:
#   ./tools/fix-ca-bundle.sh        # corrige (silencioso se já estiver ok)
#   ./tools/fix-ca-bundle.sh -v     # mostra o que está fazendo
#
# Correção definitiva (opcional, precisa de sudo — faça você mesmo):
#   sudo cp /usr/local/share/ca-certificates/extra/*.crt /tmp/der/
#   for f in /tmp/der/*.crt; do
#     openssl x509 -in "$f" -inform DER -out "/usr/local/share/ca-certificates/extra/$(basename "$f" .crt).pem"
#   done
#   sudo rm /usr/local/share/ca-certificates/extra/*.crt   # os DER antigos
#   sudo update-ca-certificates
set -uo pipefail
cd "$(dirname "$0")/.."

VERBOSE=0
[[ "${1:-}" == "-v" || "${1:-}" == "--verbose" ]] && VERBOSE=1
log() { [[ $VERBOSE -eq 1 ]] && echo "[fix-ca] $*"; }

SYSTEM_BUNDLE="/etc/ssl/certs/ca-certificates.crt"
CLEAN_BUNDLE=".cache/ca-bundle.pem"
OVERRIDE="override.cfg"

# Sem bundle do sistema (Windows/macOS), nada a fazer.
[[ -f "$SYSTEM_BUNDLE" ]] || { log "bundle do sistema ausente; nada a fazer"; exit 0; }

if iconv -f UTF-8 -t UTF-8 "$SYSTEM_BUNDLE" >/dev/null 2>&1; then
	log "bundle do sistema já é UTF-8 válido; nada a fazer"
	# Remove um override antigo que apontaria para um arquivo obsoleto.
	if [[ -f "$OVERRIDE" ]] && grep -q "certificate_bundle_override" "$OVERRIDE"; then
		rm -f "$OVERRIDE"
		log "override.cfg obsoleto removido"
	fi
	exit 0
fi

log "bundle do sistema tem bytes inválidos — gerando versão limpa"

# Atalho: se o bundle limpo já existe, é válido e é mais novo que o do sistema,
# reaproveita (evita ~50 ms de Python a cada execução do jogo).
if [[ -f "$CLEAN_BUNDLE" && "$CLEAN_BUNDLE" -nt "$SYSTEM_BUNDLE" ]] \
		&& iconv -f UTF-8 -t UTF-8 "$CLEAN_BUNDLE" >/dev/null 2>&1; then
	if [[ ! -f "$OVERRIDE" ]] || ! grep -q "certificate_bundle_override" "$OVERRIDE"; then
		cat > "$OVERRIDE" <<'CFG'
; Gerado por tools/fix-ca-bundle.sh — NÃO versionar (está no .gitignore).
; Contorna certificados DER embutidos no bundle de CAs do sistema, que faziam
; o Godot imprimir "Unicode parsing error ... Invalid UTF-8 leading byte".
[network]

tls/certificate_bundle_override="res://.cache/ca-bundle.pem"
CFG
	fi
	log "bundle limpo já está atualizado"
	exit 0
fi

if ! command -v python3 >/dev/null 2>&1; then
	echo "[fix-ca] python3 não encontrado; mantendo o comportamento padrão" >&2
	exit 0
fi

mkdir -p .cache
python3 - "$SYSTEM_BUNDLE" "$CLEAN_BUNDLE" <<'PY'
import re, sys

src, dst = sys.argv[1], sys.argv[2]
data = open(src, "rb").read()

# Mantém APENAS blocos PEM completos. Qualquer lixo binário (DER) é descartado.
blocks = re.findall(
    rb"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----\r?\n?",
    data, re.S,
)
if not blocks:
    sys.exit("[fix-ca] nenhum certificado PEM encontrado no bundle do sistema")

clean = b"".join(blocks)
open(dst, "wb").write(clean)

# Garante que o resultado é UTF-8 válido e que o Python SSL carrega os certs.
clean.decode("utf-8")
try:
    import ssl
    n = len(ssl.create_default_context(cafile=dst).get_ca_certs())
except Exception as exc:  # pragma: no cover
    sys.exit(f"[fix-ca] bundle gerado não carrega: {exc}")
print(f"[fix-ca] {len(blocks)} certificados PEM -> {dst} ({n} carregados)")
PY

status=$?
[[ $status -ne 0 ]] && exit 0   # falhou: não piora nada, segue sem override

# override.cfg é lido pelo Godot (jogo E editor) antes do project.godot.
# Caminho res:// é portátil; .cache/ está no .gitignore.
cat > "$OVERRIDE" <<'CFG'
; Gerado por tools/fix-ca-bundle.sh — NÃO versionar (está no .gitignore).
; Contorna certificados DER embutidos no bundle de CAs do sistema, que faziam
; o Godot imprimir "Unicode parsing error ... Invalid UTF-8 leading byte".
[network]

tls/certificate_bundle_override="res://.cache/ca-bundle.pem"
CFG

log "override.cfg escrito (res://$CLEAN_BUNDLE)"
exit 0