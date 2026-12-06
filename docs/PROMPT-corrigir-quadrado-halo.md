# Prompt — corrigir o "quadrado" no halo da luz dos postes

> Copie o bloco abaixo e cole em uma sessão do agente dentro deste repositório
> (`GameTest`, Godot 4.7 + GDScript + renderer **gl_compatibility**).

---

## PROMPT

Corrija o artefato visual do halo das luminárias dos postes: em volta da luz do poste
aparece um **quadrado/retângulo translúcido** com bordas retas, em vez de um brilho
circular suave. A luz dos postes **deve continuar acesa** e o halo **deve continuar
existindo** — o objetivo é eliminar apenas a borda quadrada do billboard.

### Contexto técnico (já verificado por sonda neste projeto)

O halo é um `MeshInstance3D` com `QuadMesh` de 2,2 m e um `StandardMaterial3D`
compartilhado, criado em `scripts/scenario/scenario_lights.gd`:

- `_build_halo_material()` — cria o material;
- `_make_halo_texture()` — gera a textura radial 64×64;
- `_make_halo()` — instancia o quad por luminária (billboard);
- `_apply_night_state()` — liga/desliga os halos e aplica a rampa do anoitecer.

O renderer **gl_compatibility** tem duas armadilhas que se somam neste caso:

1. **`BLEND_MODE_ADD` ignora o canal alfa do material.** Se o falloff radial estiver
   no alfa (`TRANSPARENCY_ALPHA`), o quad inteiro é desenhado e aparece como um
   **quadrado sólido** de cor âmbar. O falloff precisa estar no **RGB** da textura
   (branco no centro → preto nas bordas), com `transparency = TRANSPARENCY_DISABLED`.
   Preto não soma nada em blending aditivo.

2. **A névoa (fog) do `Environment` é aplicada DEPOIS do blending.** Em ADD, os cantos
   "pretos" que não somavam nada passam a somar a **cor da névoa** — e o retângulo do
   billboard reaparece, principalmente no **crepúsculo**, quando a névoa é mais clara.
   É obrigatório `disable_fog = true` no material do halo.

Além disso, o falloff precisa **fechar antes da borda do quad**: com raio de falloff
igual a 1,0 o valor residual na moldura ainda desenha um contorno retangular sutil.
Use um raio de falloff de **0,80** (constante `HALO_FALLOFF_RADIUS`), garantindo que
toda a moldura do quad tenha RGB exatamente 0.

### O que fazer

Em `scripts/scenario/scenario_lights.gd`:

1. Em `_build_halo_material()`, garanta:
   - `shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED`
   - `transparency = BaseMaterial3D.TRANSPARENCY_DISABLED`
   - `blend_mode = BaseMaterial3D.BLEND_MODE_ADD`
   - `billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED`
   - `no_depth_test = false` (o halo deve ser ocluído por fachadas/muros)
   - `depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED` (não ocluir o difusor)
   - `cull_mode = BaseMaterial3D.CULL_DISABLED`
   - **`disable_fog = true`**
2. Em `_make_halo_texture()`, gere o falloff no **RGB** (alfa sempre 1):
   `a = clamp(1 - d / 0.80, 0, 1)`, elevado ao cubo, escrito como
   `Color(a, a, a, 1.0)`.
3. Em `_apply_night_state()`, aplique a rampa de intensidade **no RGB** de
   `albedo_color` (o alfa não é usado), sem nunca desligar a `SpotLight3D` da
   luminária — o acionamento continua dependendo **apenas do horário**.

### Restrições

- **Não** altere energia, cor, alcance, ângulo, orçamento de sombras nem a lógica
  liga/desliga das `SpotLight3D` (o estado deve continuar sendo só pelo horário).
- **Não** remova o halo nem o difusor emissivo (`lamp_lens`).
- **Não** mude `lamp_pole`/`lamp_lens` para `cast_shadow = ON` (o housing projeta um
  retângulo escuro no chão, porque a spot nasce dentro do corpo da luminária).
- `BaseMaterial3D.TRANSPARENCY_SCISSOR` **não existe**; o nome correto é
  `TRANSPARENCY_ALPHA_SCISSOR`.

### Critérios de aceite (medidos por pixel, não "no olho")

Com o preset ALTO e a câmera de frente para o difusor de um poste, comparando a cena
**com o halo visível** contra a mesma cena **com o halo escondido**:

- delta de brilho no **centro** do quad: alto (o halo continua existindo);
- delta nos **4 cantos** do quad e nos pontos médios das bordas: **≤ 6/255**
  (idealmente 0–1), nos horários 21h, 18h30, 18h, 17h36 e 6h18;
- nenhuma borda reta visível em zoom 4× sobre o halo.

### Testes

- `./run_tests.sh` deve passar inteiro (0 falhas).
- Adicione/valide as verificações de regressão em `tools/validate_atmosphere.gd`:
  `58b` (sem transparência por alfa), `58c` (falloff radial no RGB),
  `58d` (`disable_fog = true`), `58e` (moldura do quad com RGB 0).
- Rode `godot --path . --script tools/capture_refinement.gd -- --out=/tmp/ref` e
  confira as capturas `11_lamps_near_buildings.png`, `12_avenue_night.png` e
  `22_aerial_night_lamps.png`.

### Causa raiz (para o resumo final)

O billboard do halo era desenhado com blending aditivo; nesse renderer o alfa é
ignorado e a névoa do `Environment` é somada por cima de toda a área do quad. Com o
falloff no RGB, transparência desligada, `disable_fog` ligado e o falloff fechando em
0,80 do raio, só o disco central soma luz — e o retângulo deixa de existir.
