# Relatório — Sinalização da rua ligada à avenida

Change: `add-avenue-street-class-markings`.

## O que mudou

A rua residencial ganhou a sinalização do desenho de referência. O padrão ficou
guardado como a **classe de rua "ligada à avenida"**
(`scripts/scenario/street_class.gd`). Cada braço da rua declara a sua classe em
`ScenarioPlan.street_arms()`, e a classe decide o que é pintado. Uma rua nova
ligada a uma avenida recebe a mesma sinalização só por ser declarada com essa
classe. A classe "rua ligada a outra rua" fica para depois.

A avenida não mudou.

## Mão de direção

Os veículos andam pela direita, como no Brasil. Em cada braço, quem vai para a
avenida usa a faixa à sua direita, e a retenção fica nessa faixa:

| Braço | Quem vai para a avenida anda em | Direita dessa pessoa | Faixa de aproximação |
|---|---|---|---|
| `z > 0` (onde o jogador nasce) | `−z` | `+x` | `0 ≤ x ≤ 3`, ao lado da calçada do spawn |
| `z < 0` | `+z` | `−x` | `−3 ≤ x ≤ 0` |

A regra é calculada a partir do sentido do braço (`dir`), sem lado fixo no código
de desenho. Um braço em outra direção recebe a retenção do lado certo
automaticamente.

## Medidas

Distâncias `s` a partir do centro do cruzamento, ao longo do braço. `t` é o
deslocamento lateral, positivo para o lado da aproximação.

| Peça | Cor | `s` | `t` |
|---|---|---|---|
| Linha central contínua | amarela, 0,10 m | 20,6 → 30,6 | −0,05 → +0,05 |
| Linha central tracejada | amarela, 0,10 m | traços de 2 m e espaços de 2 m: 32,6–34,6, 36,6–38,6 e 40,6–42,6 | −0,05 → +0,05 |
| Linha de retenção | branca, 0,40 m | 20,6 → 21,0 (1,6 m depois da faixa de pedestre) | +0,05 → +5,45 |
| Vaga, lado da aproximação | contorno branco de 0,10 m | 21,1 → 44,65 | +3,00 → +5,45 |
| Vaga, outro lado | contorno branco de 0,10 m | 21,1 → 44,65 | −5,45 → −3,00 |

Notas sobre as medidas:

- As vagas começam a 5 m do alinhamento dos lotes da avenida (`16,1 + 5`), a
  distância mínima do CTB para estacionar perto de uma via transversal.
- Tudo termina 1 m antes do fim do asfalto, junto à praça.
- A tinta fica a 0,2 m da sarjeta, longe das bocas de lobo.
- O trecho contínuo de 10 m e os traços de 2 m seguem o desenho, não uma norma.
  São constantes de `StreetClass` e podem ser ajustados.

As peças não se sobrepõem. A retenção encosta na linha central sem cobri-la, e
cada vaga é contornada por 4 peças sem sobreposição. A tinta usa as malhas que já
existiam (`M_paint_white`, `M_paint_yellow`), na mesma cota da faixa de pedestre
(`ROAD_Y + 0,006`), e molha na chuva.

## Testes

Checagens novas em `tools/validate_scenario.gd`, de `46a` a `46i`. As medidas
esperadas estão escritas no teste, e o lado da aproximação é calculado pelo
próprio teste.

| Checagem | O que confere |
|---|---|
| 46a | Dois braços, classe ligada à avenida |
| 46b | Retenção à direita de quem vai para a avenida, nos dois braços |
| 46c | Linha central contínua |
| 46d | Tracejado 2/2 com 3 traços, asfalto antes da retenção e no fim |
| 46e | Retenção de 0,40 m a 1,6 m da faixa, só do lado da aproximação |
| 46f | Vagas dos dois lados, no mesmo trecho, com miolo e entorno em asfalto |
| 46g | Nenhuma tinta empilhada (grade densa e junções) |
| 46h | Os dois braços iguais girando 180° pelo centro |
| 46i | Tinta em `ROAD_Y + 0,006` com asfalto embaixo |

A checagem `17` passou a aceitar a tinta na área dos braços (`|x| ≤ 5,45`,
`|z|` de 20,6 a 44,65).

- **Antes da implementação:** 8 falhas, todas novas (`46a`–`46f`, `46h`, `46i`).
  `46g` passava, porque não havia tinta.
- **Depois da implementação:** `46g` acusou 2 pontos por braço. Eram amostras
  minhas exatamente sobre a aresta comum entre retenção e linha central, que
  tocam as duas peças sem haver área sobreposta (a grade densa não acusou nada).
  As amostras foram movidas 1 cm para cada lado da aresta, e todas as checagens
  passam.

**Custo:** 188 malhas (sem mudança) e 37.417 triângulos (+52). Isso dá 9,6% acima
da base, dentro da tolerância de 10%. Sobram cerca de 150 triângulos. A próxima
change de pintura deve atualizar a base de `measure_scenario_cost` de propósito.

## Capturas

Em `docs/capturas/rua/`, pares `_antes` / `_depois` gerados por
`tools/capture_street_markings.gd`:

| Vista | O que mostra |
|---|---|
| `spawn` | Do lugar onde o jogador nasce, olhando a avenida (como a foto de referência): retenção na faixa ao lado da calçada, linha amarela contínua até ela e as duas vagas |
| `topo_norte` | O braço `z > 0` inteiro, de cima (como o desenho): faixa de pedestre, retenção à direita de quem desce para a avenida, trecho contínuo, 3 traços e vagas dos dois lados |
| `topo_sul` | O braço `z < 0`: o mesmo padrão girado 180°, com a retenção do lado oposto da rua |
| `rasante` | Baixo, sobre a retenção: linhas nítidas, sem cintilar |
| `chuva` | Dia de chuva: a tinta escurece e fica brilhante com o asfalto |
| `noite_chuva` | Noite de chuva, sob os postes |

## Limitações

- A ponta distante da rua é a praça, não outra via. O padrão termina 1 m antes
  dela. Quando houver ruas ligadas a outras ruas, a ponta de um braço pode precisar
  de marcação própria, o que fica para a change da segunda classe.
- Não há marcas de vagas individuais, setas, pintura de guia amarela nem placas.
