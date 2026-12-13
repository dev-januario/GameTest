# Design

## Context

- O cenário hoje **não tem semáforos**: foram removidos em
  `2026-12-09-remove-traffic-signals-and-signs` (com materiais, specs e malhas), e a
  spec `street-furniture` exige zero semáforos no cenário. Esta change não toca no
  cenário: os modelos vivem só numa cena de teste.
- A geometria do projeto é procedural: `ScenarioMesh` já oferece `box()`,
  `cylinder()`, `tube()` e `commit()`; os materiais são `StandardMaterial3D` criados
  em código (`ScenarioKit._emissive()` é o padrão de material emissivo).
- Relógio do jogo: `TimeConfig.real_seconds_per_game_minute = 2.0`, ou seja,
  1 s de jogo = 1/30 s real. Um semáforo medido no relógio do jogo trocaria de cor
  quase uma vez por segundo real.
- Já existe precedente de cena de teste isolada: `scenes/testing/MovementTestArena.tscn`
  + `run_arena.sh`, e de suíte headless com `[OK]/[FAIL]` (`tools/validate_*.gd`)
  ligada em `run_tests.sh`. Capturas usam ferramentas `tools/capture_*.gd` que
  precisam de display e salvam em `docs/capturas/<tema>/`.
- Renderer: Forward+ no desktop, Compatibility no mobile — shaders têm de ser
  simples o bastante para os dois.

## Goals / Non-Goals

**Goals:**

- O estado de qualquer semáforo é **função pura do tempo do controlador**: não há
  estado acumulado por cabeça que possa derivar.
- Modelos baratos para replicar depois em dezenas de cruzamentos (materiais
  compartilhados, nada de material único por lente).
- Testes que provem as regras de segurança amostrando o ciclo, sem depender de
  display.

**Non-Goals:**

- Poste, braço longo, altura de montagem e posição no cenário.
- Fases de pedestre, setas de conversão, amarelo piscante (noite/falha), "onda
  verde" entre cruzamentos (o `offset` fica previsto, mas não é usado).
- Luz dinâmica projetada pelo semáforo (só emissão no material).

## Decisions

### D1. Como semáforos reais evitam o conflito (pesquisa)

Referência: *Manual Brasileiro de Sinalização de Trânsito, Vol. V — Sinalização
Semafórica* (CONTRAN) e prática de controladores em geral:

- Um **controlador** por cruzamento comanda todas as cabeças. As cabeças não têm
  relógio próprio; o "tempo do semáforo" é um só.
- As aproximações são divididas em **grupos semafóricos**. Grupos que se cruzam são
  **conflitantes** e nunca recebem verde juntos.
- O **ciclo** é dividido em **estágios**; em cada estágio, um conjunto de grupos não
  conflitantes tem verde.
- Na troca de estágio há o **entreverdes** = amarelo do grupo que sai + **vermelho
  geral** (todos vermelhos), que dá tempo de o último veículo que entrou no amarelo
  liberar o cruzamento. O manual indica amarelo de 3 a 5 s conforme a velocidade da
  via e vermelho geral tipicamente de 1 a 2 s.
- Consequência: o vermelho de um grupo **não é um tempo independente**; ele é
  derivado: `vermelho_A = vermelho_geral + verde_B + amarelo_B + vermelho_geral`.

Por isso "vermelho 30 s / amarelo 5 s / verde 30 s" por cabeça, cada uma com seu
timer, é exatamente o que causa o problema que o usuário intuiu: a soma não fecha
(o vermelho precisaria ser ≥ 35 s) e qualquer diferença de início vira sobreposição.

### D2. Plano padrão de dois estágios

Verde 30 s, amarelo 5 s (pedido do usuário, dentro da faixa do manual), vermelho
geral 2 s. Ciclo = 2 × (30 + 5 + 2) = **74 s**. Linha do tempo (t mod 74):

| t (s) | Grupo A | Grupo B |
|---|---|---|
| 0 – 30 | verde | vermelho |
| 30 – 35 | amarelo | vermelho |
| 35 – 37 | vermelho (geral) | vermelho (geral) |
| 37 – 67 | vermelho | verde |
| 67 – 72 | vermelho | amarelo |
| 72 – 74 | vermelho (geral) | vermelho (geral) |

Cada grupo: verde 30, amarelo 5, vermelho 39. Os três valores (verde por estágio,
amarelo, vermelho geral) são parâmetros do plano; o vermelho é sempre calculado.
O plano aceita verdes diferentes por grupo (avenida pode ter verde maior que a rua
depois), mas o padrão é simétrico.

Alternativa considerada: manter o vermelho em 30 s reduzindo o verde para 23 s.
Rejeitada como padrão porque o usuário especificou o verde de 30 s; fica documentada
como ajuste de um parâmetro.

### D3. Arquitetura: plano puro + controlador + cabeça

Novos scripts em `scripts/traffic/`:

- `traffic_signal_plan.gd` (`TrafficSignalPlan`, `RefCounted`): durações, número de
  grupos e `offset`; `state_at(t, group) -> {aspect, remaining}` calculado só a
  partir de `t mod ciclo`. Sem nós, sem estado — testável direto.
- `traffic_signal_controller.gd` (`TrafficSignalController`, `Node`): acumula o
  tempo, guarda um `TrafficSignalPlan`, expõe `aspect(group)`, `remaining(group)`,
  `set_time(t)`, `speed` e o sinal `aspect_changed(group, aspect)`. Cabeças se
  registram nele; a cada frame ele atualiza só o que mudou (troca de cor ou de
  segundo inteiro do contador).
- `traffic_signal_head.gd` (`TrafficSignalHead`, `Node3D`): `variant` (AVENUE /
  STREET) e `group`; constrói a malha em `_ready()` e aplica o aspecto recebido.
  Não tem timer.

Por que assim: como o estado sai de `plan.state_at(tempo)`, duas cabeças do mesmo
grupo **não conseguem** divergir, e grupos conflitantes não conseguem se sobrepor —
a garantia é estrutural, não depende de sincronizar timers.

Alternativa considerada: uma máquina de estados com `Timer` por cabeça.
Rejeitada: deriva com frame rate/pausa e exige sincronização explícita.

### D4. Base de tempo: tempo real, não relógio do jogo

O controlador avança com o `delta` de `_process` (respeita pausa da árvore),
multiplicado por `speed` (1× no jogo; a vitrine oferece 1×, 5×, 20×). Não usa
`DayNightCycle`/`TimeConfig`, porque 30 s de jogo = 1 s real (ver Context).
Para avanço grande (speed-up ou `set_time`) não há "pulo de estado" possível: o
estado é recalculado do zero a partir do tempo.

### D5. Semântica do temporizador

- Mostra `ceil(remaining)` do aspecto atual em dois dígitos (limitado a 99), na cor
  do aspecto: verde conta 30 → 01, amarelo 5 → 1, vermelho 39 → 01 (o vermelho
  conta até o **próximo verde**, incluindo os vermelhos gerais — é o que o motorista
  quer saber).
- No amarelo mostra dígitos âmbar. Muitos aparelhos reais apagam no amarelo; se o
  usuário preferir, é uma troca de um parâmetro (`show_amber_countdown`), mas o
  padrão segue a spec.
- Duas cabeças do mesmo grupo mostram sempre o mesmo número (mesma fonte de tempo).

### D6. Geometria dos modelos

Construída com `ScenarioMesh` (caixas, cilindros, tubos), em três malhas por
cabeça: **carcaça** (caixa + palas + suporte + braço, material escuro único),
**lentes** (uma `MeshInstance3D` por lente, para trocar material) e **mostrador**
do temporizador (um quad). Medidas iniciais (ajustáveis após a revisão visual):

| Item | Medida |
|---|---|
| Lente (foco) | Ø 200 mm, módulo de 300 mm |
| Pala (visor) | meio-tubo de 200 mm de profundidade, aberto embaixo |
| Rua: carcaça | 0,30 × 0,90 × 0,22 m (L × A × P) |
| Avenida: linha de cima | 0,60 × 0,30 m (dois vermelhos) |
| Avenida: coluna | 0,30 × 0,60 m (amarelo + verde), centrada sob a linha |
| Temporizador | caixa 0,46 × 0,40 × 0,12 m, tela 0,38 × 0,30 m |
| Suporte cabeça → timer | tubo retangular 0,10 × 0,06 m, 0,10 m de vão |
| Braço da rua (toco) | 0,40 m à direita do timer |

Cores: carcaça quase preta azulada (como o desenho, `#181f33` aprox.), palas e
suportes no mesmo material; braço em cinza metálico (`ScenarioKit.metal`
reaproveitado como referência de tom, mas o kit de semáforo é independente).
Um anteparo (backplate) não entra agora — o desenho não tem; fica fácil de somar.

### D7. Materiais das lentes: compartilhados, ligado/desligado

`traffic_signal_kit.gd` cria uma vez **seis** materiais: {vermelho, âmbar, verde} ×
{aceso, apagado}. A cabeça troca o `material_override` de cada lente só quando o
aspecto muda.

- Apagado: albedo escuro **tingido** (ex.: vermelho ≈ `#3a0c0a`), rugosidade baixa
  (vidro), emissão quase nula — lê como na foto de referência.
- Aceso: emissão forte na cor (energia ~6), com textura de emissão procedural de
  **pontos de LED** (imagem gerada e cacheada) para o close parecer LED, como na
  referência.

Alternativa: material por cabeça com parâmetro de cor. Rejeitada: N cabeças × N
materiais quebra batching quando os semáforos forem para a cidade.

### D8. Mostrador do temporizador: shader por grupo

`shaders/signal_countdown.gdshader` desenha dois dígitos de **7 segmentos** com
máscara de pontos de LED sobre a tela cinza-escura, com uniforms `value`,
`digit_color` e `lit`. O controlador mantém **um `ShaderMaterial` por grupo** e as
cabeças do grupo apontam para ele: atualizar o número é mudar um uniform por grupo,
não por cabeça.

Alternativas: `Label3D` (lê como texto de fonte, não como LED; e cada um é um nó com
texto próprio) e 14 malhas de segmento por cabeça (muitos nós). O shader é o mais
barato e o mais fiel à foto.

### D9. Cena de vitrine

`scenes/testing/TrafficSignalShowcase.tscn` + `scripts/testing/traffic_signal_showcase.gd`,
com ambiente simples (mesmo estilo da arena) e chão neutro:

- **Modelos**: cabeça de avenida e de rua lado a lado em postes provisórios (cilindro
  cinza, altura de olho, explicitamente provisória), mesmo controlador.
- **Cruzamento de teste**: duas faixas de chão em cruz; grupo A = duas cabeças de
  avenida (aproximações opostas da avenida), grupo B = duas cabeças de rua (as
  aproximações transversais). Todas do mesmo controlador.
- **HUD**: `Grupo A: VERDE 23 s | Grupo B: VERMELHO 30 s | ciclo 7,0 / 74 s | 1×`,
  em vermelho de alerta se algum dia houver conflito (não deve acontecer).
- **Controles**: `1/2/3` velocidade 1×/5×/20×; `Espaço` pausa; `Tab` alterna câmera
  (modelos / cruzamento de cima / cruzamento na altura do motorista); `N` alterna
  dia/noite (só ambiente e sol, para conferir o brilho).
- Lançador `run_signals.sh` no padrão de `run_arena.sh`.

### D10. Validação e evidências

- `tools/validate_traffic_signals.gd` (headless, `[OK]/[FAIL]`), suíte 8 do
  `run_tests.sh`:
  - plano: amostragem a cada 0,05 s por 5 ciclos — nunca A e B verdes/amarelos
    juntos; vermelho geral de 2 s nas duas trocas; durações 30/5/39 e ciclo 74;
    ordem verde → amarelo → vermelho; plano customizado (verde 23) mantém as regras;
  - controlador: avançar com deltas variados (0,016 / 0,1 / 0,5 s e speed 20×) dá
    exatamente o estado do plano; `set_time` arbitrário idem;
  - cabeças: layout das lentes (posições/contagem por variante), só as lentes do
    aspecto com material aceso, os dois vermelhos da avenida juntos, timer presente
    e uniform `value`/`digit_color` corretos; duas cabeças do mesmo grupo iguais;
  - a cena de vitrine instancia sem erros e não conflita ao longo de um ciclo.
- `tools/capture_traffic_signals.gd` (precisa de display): fixa o tempo em instantes
  representativos (A verde, A amarelo, vermelho geral, B verde, B amarelo), de dia e
  de noite, e em close dos dois modelos; salva em `docs/capturas/semaforos/`.
- Relatório curto `docs/RELATORIO-modelos-semaforo.md` com as capturas e a linha do
  tempo.

## Risks / Trade-offs

- [Lente acesa não "brilha" o bastante sem glow] → energia de emissão alta e
  verificação nas capturas dia/noite; o glow do ambiente principal será tratado na
  change de posicionamento.
- [Tempo real ignora o relógio do jogo] → aceitável agora; o modo noturno (amarelo
  piscante), se vier, pode ler o relógio sem mudar o controlador.
- [Shader de dígitos no Compatibility] → só operações básicas de fragmento (sem
  texturas extras nem loops dinâmicos).
- [Materiais compartilhados por grupo no timer] → se no futuro uma cabeça precisar
  mostrar algo diferente do grupo (ex.: pedestre), ganha seu próprio material.
- [Medidas iniciais podem não agradar] → todas em constantes no topo do script da
  cabeça; a vitrine existe justamente para ajustar antes de posicionar.

## Migration Plan

Mudança só aditiva (arquivos novos + uma linha em `run_tests.sh`). Reverter =
remover os arquivos novos e a linha da suíte. O cenário e os testes existentes não
mudam.
