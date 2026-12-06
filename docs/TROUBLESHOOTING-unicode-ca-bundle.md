# Avisos "Unicode parsing error" ao rodar o jogo

## Sintoma

Ao executar `./run_game.sh` (ou qualquer binário Godot), aparece no terminal:

```
Unicode parsing error, some characters were replaced with  (U+FFFD): Invalid UTF-8 leading byte (82)
Unicode parsing error, some characters were replaced with  (U+FFFD): Invalid UTF-8 leading byte (a0)
...
Unicode parsing error: Byte d is not a correct continuation byte after f7
```

O jogo funciona normalmente — são **avisos**, não erros fatais.

## Causa (não é o projeto)

O Godot carrega o bundle de certificados do sistema (`/etc/ssl/certs/ca-certificates.crt`)
para validar conexões HTTPS. Ele lê o arquivo como **texto UTF-8** enquanto procura os
blocos `-----BEGIN CERTIFICATE-----`.

Nesta máquina, o `update-ca-certificates` colou no bundle certificados em formato
**DER (binário)** em vez de PEM. Eles vêm do pacote corporativo:

```
/usr/local/share/ca-certificates/extra/caCert.crt        (DER)
/usr/local/share/ca-certificates/extra/rootcaCert.crt    (DER)
/usr/local/share/ca-certificates/extra/root_ca.crt       (DER)
```

Bytes binários não são UTF-8 → o Godot avisa **uma vez por byte inválido** (7 avisos)
e continua.

Confirmado por `strace`: os avisos são escritos imediatamente após a leitura de
`/etc/ssl/certs/ca-certificates.crt`. Reproduz também em um projeto vazio, com `HOME`
isolado e em `--headless` — ou seja, independe do projeto.

## Correção aplicada (sem `sudo`, sem alterar o sistema)

`tools/fix-ca-bundle.sh`:

1. Extrai **apenas** os blocos PEM válidos do bundle do sistema;
2. Grava em `.cache/ca-bundle.pem` (ignorado pelo git);
3. Cria `override.cfg` com `network/tls/certificate_bundle_override` apontando para ele.

O `override.cfg` é lido pelo Godot **antes** do `project.godot`, então vale para o jogo
e para o editor. O script é idempotente e roda automaticamente a cada `run_game.sh`,
`run_tests.sh` e `run_arena.sh` (caminho rápido de ~60 ms quando já está atualizado).

Arquivos ignorados (adicionados ao `.gitignore`): `/.cache/` e `/override.cfg`.

### Se o bundle do sistema for corrigido

O script detecta que o bundle do sistema voltou a ser UTF-8 válido e **remove** o
`override.cfg` sozinho, voltando ao comportamento padrão.

## Correção definitiva (opcional — requer `sudo`)

Para corrigir na origem, converta os certificados DER para PEM e regenere o bundle.
Rode **você mesmo** no terminal (o agente não executa `sudo`):

```bash
# 1) converte cada DER em PEM
sudo mkdir -p /tmp/ca-pem
for f in /usr/local/share/ca-certificates/extra/*.crt; do
  if ! grep -q "BEGIN CERTIFICATE" "$f"; then
    sudo openssl x509 -in "$f" -inform DER \
      -out "/usr/local/share/ca-certificates/extra/$(basename "$f" .crt).pem"
    sudo rm "$f"
  fi
done

# 2) regenera o bundle do sistema
sudo update-ca-certificates

# 3) confirma que ficou válido
iconv -f UTF-8 -t UTF-8 /etc/ssl/certs/ca-certificates.crt >/dev/null && echo OK
```

Depois disso, rode `./run_game.sh` — o script detecta o bundle válido e remove o
`override.cfg` automaticamente.

## Verificação

```bash
./tools/fix-ca-bundle.sh -v     # mostra o que faz
godot --path . --quit-after 60  # deve imprimir só a versão e o renderer
```
