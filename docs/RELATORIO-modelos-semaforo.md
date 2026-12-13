# Relatório — modelos de semáforo e temporizador

> Change `add-traffic-signal-models`. Modelos de semáforo (avenida e rua) com
> temporizador, um controlador por cruzamento e uma vitrine de teste isolada do
> cenário. O cenário continua **sem** semáforos: o posicionamento é a próxima
> etapa.

## Pedido

Criar os semáforos conforme o desenho (avenida em "T" com dois vermelhos; rua
vertical), todos com temporizador, e mostrá-los funcionando: vermelho 30 s,
amarelo 5 s e verde 30 s. O usuário também apontou o risco de os semáforos de um
mesmo cruzamento abrirem juntos se cada um tiver seu próprio tempo, pediu uma
pesquisa sobre isso e um teste com um semáforo funcionando junto do outro.

## Pesquisa: como semáforos reais evitam o conflito

Referência: *Manual Brasileiro de Sinalização de Trânsito, Vol. V —
Sinalização Semafórica* (CONTRAN) e prática de controladores em geral.

- **Um controlador por cruzamento** comanda todas as cabeças. Nenhuma cabeça tem
  relógio próprio.
- As aproximações formam **grupos semafóricos**. Grupos que se cruzam são
  **conflitantes** e nunca recebem verde juntos.
- O **ciclo** é dividido em **estágios**. Na troca de estágio há o
  **entreverdes** = amarelo + **vermelho geral** (todos vermelhos), para o último
  veículo que entrou no amarelo liberar o cruzamento. O manual indica amarelo de
  3 a 5 s e vermelho geral tipicamente de 1 a 2 s.
- Por isso o **vermelho não é um tempo escolhido**: é o que sobra do ciclo
  (`vermelho_A = vermelho geral + verde_B + amarelo_B + vermelho geral`).

Com "vermelho 30 / amarelo 5 / verde 30" por cabeça, a conta não fecha: para o
outro grupo ter 30 s de verde mais 5 s de amarelo, este precisa ficar vermelho
pelo menos 35 s. Qualquer diferença de início vira dois verdes ao mesmo tempo.

## Plano adotado (padrão)

Verde **30 s**, amarelo **5 s**, vermelho geral **2 s** → ciclo **74 s** e
vermelho de **39 s** por grupo.

| t no ciclo (s) | Grupo A (avenida) | Grupo B (rua) |
|---|---|---|
| 0 – 30 | verde | vermelho |
| 30 – 35 | amarelo | vermelho |
| 35 – 37 | vermelho (geral) | vermelho (geral) |
| 37 – 67 | vermelho | verde |
| 67 – 72 | vermelho | amarelo |
| 72 – 74 | vermelho (geral) | vermelho (geral) |

Os tempos são parâmetros do controlador (`green_seconds`, `amber_seconds`,
`all_red_seconds`). Para o vermelho ficar em 30 s, basta verde = 23 s (ciclo de
60 s); o teste `P15/P16` confirma que as regras continuam valendo.

## O que foi construído

| Arquivo | Papel |
|---|---|
| `scripts/traffic/traffic_signal_plan.gd` | Plano de tempos puro: `state_at(t, grupo)` sai de `t mod ciclo` |
| `scripts/traffic/traffic_signal_controller.gd` | Único relógio do cruzamento (tempo real × velocidade); entrega aspecto e temporizador às cabeças |
| `scripts/traffic/traffic_signal_head.gd` | Modelos AVENUE (T) e STREET (vertical), com palas, temporizador, suporte e toco de braço |
| `scripts/traffic/traffic_signal_kit.gd` | Materiais/malhas compartilhados: 6 materiais de lente, carcaça, metal, textura de LED |
| `shaders/signal_countdown.gdshader` | Dois dígitos de 7 segmentos em matriz de pontos de LED |
| `scenes/testing/TrafficSignalShowcase.tscn` + `scripts/testing/traffic_signal_showcase.gd` | Vitrine |
| `run_signals.sh` | Abre a vitrine (`-e` no editor) |
| `tools/validate_traffic_signals.gd` | Suíte 8 do `run_tests.sh` |
| `tools/capture_traffic_signals.gd` | Capturas desta página |

### Decisões

- **Estado é função do tempo** do controlador: duas cabeças do mesmo grupo não
  conseguem divergir, e grupos conflitantes não conseguem se sobrepor — é
  estrutural, não depende de sincronizar timers.
- **Tempo real**, não o relógio do jogo (no relógio do jogo, 30 s passam em 1 s
  real). Pausa da árvore é respeitada; a vitrine acelera 1×/5×/20×.
- **Temporizador** mostra os segundos restantes do aspecto atual, arredondados
  para cima, na cor do aspecto. O vermelho conta até o **próximo verde**
  (39 → 01). No amarelo mostra dígitos âmbar (`show_amber_countdown = false`
  apaga, como alguns aparelhos reais).
- **Materiais compartilhados**: as lentes só trocam entre materiais
  "aceso/apagado" já existentes, e o mostrador usa **um material por grupo** —
  pronto para multiplicar semáforos pela cidade sem material único por cabeça.
- **Lente apagada** é vidro escuro tingido da própria cor (como na foto); a acesa
  é emissiva com pontos de LED. A textura de LED usa `EMISSION_OP_MULTIPLY` — com
  o padrão (`ADD`) o branco da textura somava à cor e a lente ficava rosada.

### Medidas iniciais (ajustáveis)

Lente Ø 200 mm em módulo de 300 mm; carcaça da rua 0,30 × 0,90 m; avenida com
linha de cima 0,60 × 0,30 m e coluna 0,30 × 0,60 m; temporizador 0,46 × 0,40 m
(tela 0,38 × 0,30 m) a 0,10 m da carcaça; toco de braço de 0,40 m. Na vitrine as
cabeças estão a 2,6 m em postes **provisórios**.

## Vitrine

```bash
./run_signals.sh
```

- **Modelos**: avenida (grupo A) e rua (grupo B) lado a lado, alternando.
- **Cruzamento de teste**: 2 cabeças de avenida (grupo A, aproximações da avenida)
  e 2 de rua (grupo B, aproximações transversais), mão direita.
- **HUD**: aspecto e contador de cada grupo, posição no ciclo, velocidade e
  contador de conflitos (fica vermelho se algum dia A e B abrirem juntos).
- **Teclas**: `1/2/3` velocidade, `Espaço` pausa, `Tab` câmera (modelos /
  cruzamento de cima / motorista na avenida / motorista na rua), `N` dia/noite,
  `R` reinicia, `Esc` sai.

## Testes

`tools/validate_traffic_signals.gd` (suíte 8 do `./run_tests.sh`, headless):

- **P (plano)** — 5 ciclos amostrados a cada 0,05 s sem A e B abertos juntos;
  vermelho geral de 2 s em cada troca; verde 30 / amarelo 5 / vermelho 39;
  ciclo 74; ordem verde → amarelo → vermelho; linha do tempo acima; contador;
  plano customizado (verde 23 → vermelho 32).
- **C (controlador)** — deltas de 0,016 / 0,1 / 0,5 s e velocidade 20× dão
  exatamente o estado do plano; `set_time` para frente e para trás; contador
  30 → 01, amarelo 5, vermelho 39 → 01; sinais na ordem; pausa.
- **M (modelos)** — layout em T e vertical, palas, temporizador, suporte, toco de
  braço; só as lentes do aspecto acesas; os dois vermelhos juntos; lente apagada
  tingida; um material de temporizador por grupo com número e cor corretos.
- **V (vitrine)** — cena instancia; ciclo inteiro a 20× sem conflito; HUD e
  lentes coerentes em todos os frames; o detector acusa um conflito forçado.

Resultado: **67 verificações, 0 falhas**. Suíte completa: ver seção final.

## Capturas

Em `docs/capturas/semaforos/` (geradas por
`godot --path . --script tools/capture_traffic_signals.gd`):

| Captura | O que mostra |
|---|---|
| `modelos_1_A_verde.png` | A verde (20), B vermelho (27) |
| `modelos_2_A_amarelo.png` | A amarelo (03), B vermelho (05) |
| `modelos_3_vermelho_geral.png` | vermelho geral: A vermelho (38), B vermelho (01) |
| `modelos_4_B_verde.png` | A vermelho (24), B verde (17) |
| `modelos_5_B_amarelo.png` | A vermelho, B amarelo |
| `close_avenida_A_verde.png`, `close_avenida_A_vermelho.png` | close do modelo da avenida |
| `close_rua_B_verde.png`, `close_rua_B_vermelho.png` | close do modelo da rua |
| `cruzamento_topo_A_verde.png`, `cruzamento_topo_B_verde.png` | cruzamento de cima |
| `cruzamento_motorista_avenida_A_verde.png` | visão do motorista na avenida |
| `cruzamento_motorista_rua_B_verde.png` | visão do motorista na rua |
| `noite_modelos_A_verde.png`, `noite_modelos_B_verde.png` | modelos à noite |
| `noite_close_avenida_A_amarelo.png` | close noturno (LED da lente e do temporizador) |
| `noite_cruzamento_motorista_avenida_A_verde.png` | motorista na avenida à noite |

## Fora do escopo (próximas etapas)

Posicionamento no cenário (vai alterar a spec `street-furniture`, que hoje exige
zero semáforos), altura e postes/braços definitivos, qual modelo em cada via,
fases de pedestre, setas, amarelo piscante e reação de veículos/NPCs.
