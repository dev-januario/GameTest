# Tasks

## 1. Plano de tempos (D1, D2)

- [x] 1.1 Criar `tools/validate_traffic_signals.gd` (headless, `[OK]/[FAIL]`, código de saída 1 em falha, no padrão de `validate_movement.gd`) com as checagens do plano de D10: amostragem a cada 0,05 s por 5 ciclos sem A e B verdes/amarelos juntos, vermelho geral de 2 s nas duas trocas, durações 30/5/39, ciclo 74 s, ordem verde → amarelo → vermelho, e plano customizado (verde 23 → vermelho 32) mantendo as regras. Verificar que a suíte roda e falha por falta do plano.
- [x] 1.2 Criar `scripts/traffic/traffic_signal_plan.gd` (`TrafficSignalPlan`) com `state_at(t, group) -> {aspect, remaining}` calculado de `t mod ciclo`, verdes por grupo, amarelo, vermelho geral e `offset`. Verificar que as checagens de plano de 1.1 passam com `godot --headless --path . --script tools/validate_traffic_signals.gd`.
- [x] 1.3 Ligar a suíte como item 8 em `run_tests.sh` (headless) e atualizar o cabeçalho do script. Verificar que `./run_tests.sh` roda as 8 suítes e todas passam.

## 2. Controlador do cruzamento (D3, D4, D5)

- [x] 2.1 Adicionar à suíte as checagens do controlador: avançar com deltas 0,016 / 0,1 / 0,5 s e com `speed` 20× resulta exatamente no estado do plano; `set_time` arbitrário idem; `remaining` exibido = `ceil` (verde 30 → 01, amarelo 5 → 1, vermelho 39 → 01). Verificar que falham.
- [x] 2.2 Criar `scripts/traffic/traffic_signal_controller.gd` (`TrafficSignalController`) com tempo acumulado por `_process` × `speed`, `set_time`, `aspect(group)`, `remaining(group)`, sinal `aspect_changed` e registro de cabeças, atualizando só em troca de cor ou de segundo inteiro. Verificar que as checagens de 2.1 passam.

## 3. Modelos e materiais (D6, D7, D8)

- [x] 3.1 Adicionar à suíte as checagens dos modelos: avenida com 2 vermelhos na mesma altura, amarelo e verde empilhados e centrados entre eles; rua com vermelho/amarelo/verde de cima para baixo; timer à direita com suporte nas duas variantes; toco de braço na rua; só as lentes do aspecto com material aceso; os dois vermelhos da avenida acendendo juntos; lentes apagadas ainda tingidas (albedo com o canal da própria cor dominante). Verificar que falham.
- [x] 3.2 Criar `scripts/traffic/traffic_signal_kit.gd` com os seis materiais de lente compartilhados (cor × aceso/apagado), a textura procedural de pontos de LED cacheada e o material escuro da carcaça. Verificar que materiais pedidos duas vezes são a mesma instância.
- [x] 3.3 Criar `shaders/signal_countdown.gdshader` (dois dígitos de 7 segmentos com máscara de LED, uniforms `value`, `digit_color`, `lit`) e fazer o controlador manter um `ShaderMaterial` por grupo. Verificar na suíte que o uniform `value` e `digit_color` acompanham o grupo e que o shader compila sem erro no log (headless e com display).
- [x] 3.4 Criar `scripts/traffic/traffic_signal_head.gd` (`TrafficSignalHead`) com `variant` AVENUE/STREET e `group`, construindo carcaça, palas, lentes, timer, suporte e (rua) toco de braço com as medidas de D6 em constantes, usando `ScenarioMesh`. Verificar que as checagens de 3.1 passam e que duas cabeças do mesmo grupo mostram sempre o mesmo aspecto e número.

## 4. Cena de vitrine (D9)

- [x] 4.1 Criar `scenes/testing/TrafficSignalShowcase.tscn` e `scripts/testing/traffic_signal_showcase.gd` com a área de modelos (avenida e rua lado a lado em postes provisórios), o cruzamento de teste (grupo A = 2 cabeças de avenida, grupo B = 2 cabeças de rua, um só controlador), a HUD de estados/tempo/ciclo/velocidade com alerta de conflito e os controles `1/2/3`, `Espaço`, `Tab` e `N`. Verificar abrindo a cena que as luzes trocam conforme a linha do tempo de D2.
- [x] 4.2 Criar `run_signals.sh` no padrão de `run_arena.sh` (com `-e` para abrir no editor). Verificar que `./run_signals.sh` abre a vitrine.
- [x] 4.3 Adicionar à suíte a checagem da vitrine: instanciar a cena headless, avançar um ciclo inteiro a 20× e confirmar zero conflitos entre as cabeças dos grupos A e B e HUD coerente com as lentes. Verificar que `./run_tests.sh` passa.

## 5. Capturas e relatório (D10)

- [x] 5.1 Criar `tools/capture_traffic_signals.gd` (precisa de display) que fixa o tempo em A verde, A amarelo, vermelho geral, B verde e B amarelo, de dia e de noite, mais close dos dois modelos. Gerar em `docs/capturas/semaforos/` e verificar que os arquivos existem e mostram uma só cor acesa por cabeça e o número certo no timer.
- [x] 5.2 Escrever `docs/RELATORIO-modelos-semaforo.md` (pedido, pesquisa de D1, linha do tempo de D2, decisões, testes, capturas). Verificar que todas as imagens citadas existem.

## 6. Verificação final

- [x] 6.1 Rodar `./run_tests.sh` completo e verificar 8/8 suítes verdes, incluindo `validate_scenario.gd` confirmando zero semáforos no cenário (spec `street-furniture` intacta).
- [x] 6.2 Rodar `openspec validate add-traffic-signal-models --strict` e verificar que passa.

## Workflow follow-up

- Mostrar a vitrine e as capturas ao usuário para aprovar formato, cores, medidas e tempos antes de qualquer posicionamento.
- Próxima change: posicionamento nos cruzamentos (altura, postes/braços, qual modelo em cada via), que vai modificar a spec `street-furniture`.
- Arquivar a change depois da aprovação.
