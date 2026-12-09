shader_type sky;
render_mode disable_fog;

// ============================================================================
// Céu atmosférico procedural — MyGameMyLife (renderer Compatibility / OpenGL).
//
// Desenha TUDO em um único shader de céu, sem texturas:
//   • gradiente de céu que acompanha a elevação do Sol (dia / crepúsculo / noite);
//   • disco solar com cor quente graduada pela elevação, limb darkening,
//     granulação sutil e halo atmosférico em TRÊS escalas (núcleo, aureola e
//     brilho largo) — não é mais um círculo branco chapado;
//   • Lua com iluminação FISICAMENTE coerente (terminador calculado pela normal
//     da esfera lunar contra a direção do Sol), maria, crateras e limb darkening;
//   • campo de estrelas em três camadas (brilho e cintilação variáveis);
//   • Via Láctea sutil (banda galáctica modulada por ruído);
//   • NUVENS PROCEDURAIS em DUAS CAMADAS com perspectiva real, domain warping
//     (formas orgânicas, sem blocos), erosão de borda, sombreamento vertical,
//     quatro MORFOLOGIAS (cirrus, stratus, cumulus, cumulonimbus) e cobertura
//     controlada por uma TABELA DE LIMIARES calibrada (`CLOUD_THR`) — assim o
//     céu fecha em qualquer clima, não só em tempestade;
//   • escurecimento/relâmpago para tempestades.
//
// Todos os parâmetros vêm de uniforms controlados por `AtmosphereController`
// (GDScript). O shader NÃO usa TIME: a animação das nuvens é feita por
// `cloud_time`, avançado pelo controlador — assim podemos pausar e testar.
//
// Qualidade: `cloud_detail` (nuvens) e `celestial_detail` (Sol/Lua) são 0..1 e
// vêm do preset gráfico. Só o preset ALTO usa o conjunto completo; os presets
// Econômico/Equilibrado reduzem oitavas/halo sem mudar o comportamento.
// ============================================================================

// --- Astros ---------------------------------------------------------------
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_direction = vec3(0.0, -1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.90);
// Cor da LUZ lunar (tinge apenas o halo e o earthshine, NUNCA a superfície).
uniform vec3 moon_color : source_color = vec3(0.78, 0.83, 0.98);
// 0 = noite total, 1 = dia pleno (derivado da elevação do Sol).
uniform float day_factor = 1.0;
// Intensidade visual do disco solar e do luar.
uniform float sun_visibility = 1.0;
// Brilho aparente da Lua (elevação × fração iluminada) — usado SÓ no halo.
uniform float moon_brightness = 0.0;
uniform float moon_phase = 0.5;
// Escala APARENTE do disco lunar (0.75..1.35). Independente da fase.
uniform float moon_scale = 1.0;
// Oclusão atmosférica da Lua: 0 = céu limpo, 1 = totalmente encoberta.
uniform float moon_occlusion = 0.0;

// --- Texturas reais da Lua (NASA LRO / CGI Moon Kit, domínio público) -----
// Reprojetadas para o disco ortográfico por tools/make_moon_textures.py.
uniform sampler2D moon_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D moon_height : hint_default_black, filter_linear_mipmap, repeat_disable;

// --- Parâmetros artísticos (todos vindos do AtmosphereConfig) ------------
// Lado iluminado da crescente: +1 = direita, -1 = esquerda (hemisfério sul).
uniform float moon_lit_side = -1.0;
// Albedo máximo (0..1). Evita branco puro e preserva as crateras.
uniform float moon_albedo_max = 0.85;
// Intensidade do relevo (perturbação da normal pelo heightmap).
uniform float moon_relief = 1.0;
// INCLINAÇÃO do eixo dos chifres, em graus. Gira APENAS a direção da luz em
// torno do eixo de visão (z): a textura e o disco NÃO giram. 0 = eixo vertical
// (comportamento antigo); 40 = lado iluminado voltado para BAIXO.
uniform float moon_tilt_deg = 40.0;
// Earthshine (luz da Terra no lado escuro).
// PADRÃO 0: o lado escuro tem de ser IDÊNTICO ao céu (a Lua real não mostra
// o lado não iluminado). Teto de ajuste fino: 0.01.
uniform float moon_earthshine = 0.0;
// Intensidade do halo (fração do disco). O halo nasce só do LADO ILUMINADO.
uniform float moon_halo_strength = 0.10;
// Largura da borda suavizada do disco, em pixels (~1.5 px).
uniform float moon_edge_px = 1.5;

// Detalhe dos astros (0..1): usado pelo Sol.
uniform float celestial_detail = 1.0;

// --- Estrelas / Via Láctea -----------------------------------------------
uniform float star_intensity = 0.0;
uniform float milky_way_strength = 0.0;

// --- Nuvens ---------------------------------------------------------------
uniform float cloud_coverage = 0.25;
uniform float cloud_density = 0.5;
uniform float cloud_speed = 0.02;
uniform float cloud_time = 0.0;
uniform float storminess = 0.0;
// Escala de detalhe das nuvens (qualidade). 1 = padrão; < 1 = menos oitavas.
uniform float cloud_detail = 1.0;
// Morfologia dominante: 0 cirrus, 1 stratus, 2 cumulus, 3 cumulonimbus.
uniform float cloud_kind = 2.0;
// Altura relativa das camadas (parallax/profundidade).
uniform float cloud_projection = 1.7;

// --- Nuvens v2: textura de ruído tileável e camadas -----------------------
//
// Uma textura PRÉ-COMPUTADA (resources/cloud_noise.png, 512², 3 canais)
// substitui o ruído procedural por pixel. Motivo medido: o `fbm2` de 3-4
// oitavas do shader antigo NÃO TEM bordas definidas — é ruído suave por
// construção, e era isso que produzia as "manchas borradas". Subir as oitavas
// até aparecer borda custaria muito mais caro no renderer Compatibility.
// Com a textura, o detalhe de alta frequência sai de graça (mipmaps +
// trilinear) e o custo por pixel é uma ou duas amostras.
//
//   R = forma base (massas)   G = detalhe (bordas/escama)   B = fiapos
uniform sampler2D cloud_noise : source_color, filter_linear_mipmap, repeat_enable;
// Vento em unidades de textura por segundo (já multiplicado pelo clima).
uniform vec2 cloud_wind = vec2(0.0, 0.0);
// Quantas camadas desenhar: 0 = nenhuma, 1 = só baixa, 2 = baixa + alta.
// Vem do preset gráfico (Econômico = 1).
uniform float cloud_layers = 2.0;
// 0 = sem iluminação falsa (preset Econômico), 1 = 1 amostra, 2 = 2 amostras.
uniform float cloud_light_samples = 1.0;
// Oclusão do Sol pelas nuvens na direção do Sol (0 = livre, 1 = encoberto).
// Calculada 1x por frame no GDScript (leve) e aplicada ao disco e à aura.
uniform float sun_cloud_occlusion = 0.0;

// --- Paletas (controladas pelo horário) ----------------------------------
uniform vec3 day_zenith : source_color = vec3(0.16, 0.36, 0.66);
uniform vec3 day_horizon : source_color = vec3(0.66, 0.76, 0.86);
uniform vec3 night_zenith : source_color = vec3(0.090, 0.115, 0.230);
uniform vec3 night_horizon : source_color = vec3(0.150, 0.175, 0.300);
uniform vec3 sunset_color : source_color = vec3(0.95, 0.45, 0.20);
uniform vec3 ground_color : source_color = vec3(0.045, 0.055, 0.070);

// --- Relâmpago (0..1, decai no controlador) ------------------------------
uniform float flash = 0.0;

// --- Neblina: COERÊNCIA entre o céu e a fog do cenário (D4) --------------
//
// O shader tem `render_mode disable_fog`, então a fog do `Environment` NUNCA
// toca o céu — por construção. Era essa a causa de D4: com Neblina ativa o
// cenário ficava enevoado e o céu continuava azul saturado, com nuvens
// contrastadas, como se fossem dois mundos diferentes.
//
// A correção não é ligar a fog no céu (ela escurece o zênite de forma errada e
// depende da distância da câmera, que num sky shader é infinita). É misturar
// explicitamente com a MESMA cor de fog que o `Environment` usa, com um peso
// que cresce com a densidade da neblina.
//
// `fog_color` é escrito pelo `AtmosphereController` a partir de
// `_env.fog_light_color` — a MESMA variável que pinta o cenário. Assim não há
// como divergirem: uma única fonte de verdade.
uniform vec3 fog_color : source_color = vec3(0.70, 0.76, 0.86);
// Peso da neblina no céu (0 = céu limpo, 1 = céu totalmente esbranquiçado).
// Vem do controlador, calculado a partir da densidade da fog do clima.
uniform float fog_sky_mix = 0.0;
// Quanto a neblina "achata" o contraste das nuvens (0 = normal, 1 = nuvens
// quase invisíveis). Separado de `fog_sky_mix` porque a neblina esconde as
// nuvens MAIS do que esbranquiça o fundo.
uniform float fog_cloud_flatten = 0.0;

// --- God rays (raios solares volumétricos fakes) -------------------------
uniform float godray_strength = 0.0;
uniform float godray_occlusion = 0.0;

// ============================================================ Ruído ========

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	// Quintic smoothstep: derivadas contínuas → bordas mais suaves que a
	// interpolação cúbica (menos "facetas").
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// FBM de 4 oitavas (céu/estrelas/via láctea).
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// ------------------------------------------------- Ruído 2D (nuvens) ------
//
// As nuvens são campos 2D (projetados no plano da camada). Ruído de valor 2D
// custa METADE de um ruído 3D (4 hashes por oitava em vez de 8) — importante
// para manter 60+ FPS no renderer Compatibility.
float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		if (i >= octaves) {
			break;
		}
		v += a * vnoise2(p);
		p = p * 2.07 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Billow 2D REMOVIDO na v2: as nuvens passaram a amostrar a textura
// `cloud_noise` (pré-computada, com bordas definidas), então o billow
// procedural por pixel deixou de ser usado. `fbm2` e `vnoise2` continuam
// porque a perturbação da aura solar ainda os usa.

// ------------------------------------------------- Limiar de cobertura -----
//
// A cobertura de nuvem é controlada por UM limiar aplicado ao campo de
// densidade. O campo NÃO tem distribuição uniforme, então um mapeamento linear
// `thr = mix(1.05, 0.05, cov)` NÃO funciona: com cov=0.20 o limiar ficaria
// acima de todo o campo (0% de nuvem) e com cov=0.78 cairia abaixo da mediana
// (céu quase fechado de uma vez).
//
// A tabela abaixo tem DUAS etapas de calibração, ambas MEDIDAS:
//
//   1. Quantil do campo. `tools/make_cloud_noise_v3.py` amostra a textura com
//      as MESMAS escalas e a MESMA fórmula do shader (400 mil amostras sobre
//      64 tiles) e devolve o quantil `(1 - cov)` da distribuição. Isso faz
//      "cobertura 0.50" significar metade do CAMPO.
//   2. Correção de TELA. Metade do campo coberto NÃO é metade do céu na tela:
//      a projeção planar não é uniforme no quadro (o horizonte comprime muito
//      mais campo por pixel que o zênite) e o fade de horizonte apaga uma faixa
//      inteira. `tools/calibrate_cloud_coverage.gd` varre `cloud_coverage` no
//      engine e mede a fração de céu que deixa de ser azul, pixel a pixel. A
//      curva medida foi então invertida e composta com a etapa 1.
//
// Resultado: `cloud_coverage` é literalmente a fração de céu coberta. Verificado
// no engine: 0.30→0.300, 0.48→0.481, 0.55→0.551, 0.80→0.802, 1.00→1.000.
//
// Nos a cada 0.05 de cobertura, de 0.00 a 1.00.
const float CLOUD_THR[21] = float[21](
	0.901446, 0.684420, 0.626572, 0.587091,
	0.554271, 0.524393, 0.496903, 0.469528,
	0.443541, 0.419539, 0.395051, 0.371129,
	0.346642, 0.320122, 0.293359, 0.262255,
	0.228486, 0.194113, 0.147778, -0.036111,
	-0.220000);

// Interpolação linear na tabela de limiares.
float cloud_threshold(float cov) {
	float f = clamp(cov, 0.0, 1.0) * 20.0;
	int i = min(int(floor(f)), 19);
	float t = f - float(i);
	// Indexação dinâmica de array const é permitida no GLSL ES 3.00 (apenas
	// arrays de samplers exigem índice constante).
	return mix(CLOUD_THR[i], CLOUD_THR[i + 1], t);
}


// ============================================================ Lua ==========
//
// A Lua é desenhada como um DISCO billboard (1 draw call) e a esfera é
// RECONSTRUÍDA no fragment shader:
//
//   p = coordenada do disco em [-1, 1] (x = direita, y = cima)
//   r = |p|,  z = sqrt(1 - r²)        (z aponta para o observador)
//   n = normalize(p.x, p.y, z)        (normal da esfera)
//
// A FASE vem da ILUMINAÇÃO, não de troca de textura: existe UMA textura real
// (NASA LRO) e uma direção de luz L. O terminador é a interseção da esfera com
// o plano perpendicular a L — portanto CURVO por construção, nunca uma reta.
//
// O relevo (heightmap LOLA) perturba a normal antes de dot(n, L), então as
// crateras ganham sombra própria perto do terminador.
//
// Superfície em CINZA NEUTRO (saturação <= 8%): o albedo vem do mapa NASA já
// remapeado para a paleta do projeto por tools/make_moon_textures.py. Nenhum
// ruído procedural é usado — era ele que produzia o aspecto de "nuvem".

// Perturba a normal da esfera com o gradiente do heightmap.
// `texel` = tamanho de 1 texel em UV (para o gradiente ser independente da
// resolução da textura). `strength` controla a profundidade aparente.
vec3 moon_perturb_normal(vec3 n, vec2 uv, float texel, float strength) {
	float hx1 = textureLod(moon_height, uv + vec2(texel, 0.0), 0.0).r;
	float hx0 = textureLod(moon_height, uv - vec2(texel, 0.0), 0.0).r;
	float hy1 = textureLod(moon_height, uv + vec2(0.0, texel), 0.0).r;
	float hy0 = textureLod(moon_height, uv - vec2(0.0, texel), 0.0).r;
	// Gradiente central → inclinação local da superfície.
	vec3 grad = vec3((hx1 - hx0) * 0.5, (hy1 - hy0) * 0.5, 0.0);
	// Projeta o gradiente no plano tangente e inclina a normal.
	vec3 t = vec3(1.0, 0.0, 0.0);
	vec3 b = vec3(0.0, 1.0, 0.0);
	vec3 bumped = n - (t * grad.x + b * grad.y) * strength * 40.0;
	return normalize(bumped);
}

// Cor/iluminação da superfície lunar para a direção de visão `d`.
//
// Saídas:
//   `disk_mask`  cobertura do disco (0..1), com a borda suavizada;
//   `disk_p`     deslocamento no plano da tela, em raios do disco (VÁLIDO
//                FORA do disco também — é o que posiciona o halo);
//   `lit_dir`    direção do LADO ILUMINADO nesse mesmo plano (unitária);
//   `disk_alpha` máscara de luz (0..1): 0 = nada a desenhar, pixel = céu.
vec3 moon_surface(vec3 d, out float disk_mask, out vec2 disk_p,
		out vec2 lit_dir, out float disk_alpha) {
	disk_mask = 0.0;
	disk_p = vec2(0.0);
	lit_dir = vec2(0.0);
	disk_alpha = 0.0;

	vec3 m = normalize(moon_direction);
	vec3 to_d = d - m;

	// Base do disco: "direita" e "cima" no plano perpendicular à direção lunar.
	// Como `m` é a direção de VISÃO (câmera → Lua), a direita da tela é
	// cross(m, up_mundo) — a ordem importa: cross(up, m) daria a ESQUERDA e
	// espelharia a textura e o lado iluminado.
	vec3 right = cross(m, vec3(0.0, 1.0, 0.0));
	if (dot(right, right) < 1e-5) {
		right = vec3(1.0, 0.0, 0.0);
	}
	right = normalize(right);
	vec3 up = normalize(cross(right, m));

	// --- Coordenada do disco ------------------------------------------------
	// `moon_scale` (0.75 .. 10.35) muda o TAMANHO aparente entre aparições.
	// O teto alto é necessário para as escalas gigantes; o quad é o próprio
	// céu (sky shader), então não há frustum culling nem far plane envolvidos.
	float radius = 0.060 * clamp(moon_scale, 0.5, 20.0);
	vec2 p = vec2(dot(to_d, right), dot(to_d, up)) / radius;
	disk_p = p;                 // usado pelo halo, inclusive fora do disco
	float r = length(p);

	// --- Direção da LUZ (fase + inclinação) --------------------------------
	// Referencial local da Lua: +Z aponta para o OBSERVADOR. Sendo φ = 2π·phase,
	// a fração iluminada é f = (1 − cos φ)/2 e o ângulo de fase α obedece
	// cos α = 2f − 1 = −cos φ. Logo L.z = cos α = −cos φ.
	//
	// INCLINAÇÃO: giramos L em torno do eixo de visão (z) por `moon_tilt_deg`.
	// A fração iluminada NÃO muda (depende só de L.z), mas o eixo dos chifres
	// sai da vertical.
	//
	// ATENÇÃO ao sinal: `sinA` é a RAIZ POSITIVA sqrt(1 − cosA²). Se usássemos
	// `sin_phi` cru, ele fica NEGATIVO na minguante (phase > 0,5) e `L.y`
	// inverteria — a minguante ficaria iluminada para CIMA. Com `sinA >= 0`,
	// `L.y = −sinA·sin(θ)` é sempre ≤ 0 → lado iluminado voltado para BAIXO
	// nas duas fases, como na foto de referência.
	// O lado (esquerda/direita) continua vindo de `moon_lit_side * sin_phi`.
	float phi = TAU * moon_phase;
	float cos_phi = cos(phi);
	float sin_phi = sin(phi);
	float cosA = -cos_phi;
	float sinA = sqrt(max(0.0, 1.0 - cosA * cosA));
	float th = radians(moon_tilt_deg);
	float ct = cos(th);
	float st = sin(th);
	vec3 L = normalize(vec3(moon_lit_side * sin_phi * ct,
		-sinA * st,
		cosA));
	// Direção do lado iluminado no plano da tela (para o halo).
	vec2 lxy = vec2(L.x, L.y);
	if (dot(lxy, lxy) > 1e-6) {
		lit_dir = normalize(lxy);
	}

	if (r > 1.0) {
		return vec3(0.0);
	}

	// --- Borda suavizada (~moon_edge_px pixels) ----------------------------
	float edge = max(1e-4, moon_edge_px * 0.0011);
	disk_mask = smoothstep(1.0, 1.0 - edge, r);

	// --- Esfera reconstruída ----------------------------------------------
	float z = sqrt(max(0.0, 1.0 - r * r));
	vec3 n = normalize(vec3(p.x, p.y, z));

	// UV no mapa (disco inscrito): +V desce na imagem.
	vec2 uv = vec2(p.x, -p.y) * 0.5 + 0.5;

	// --- Relevo: perturba a normal com o heightmap -------------------------
	// `texel` vem da RESOLUÇÃO REAL da textura (1024 ou 2048), então o
	// gradiente é o mesmo em qualquer tamanho de mapa.
	vec2 tsz = vec2(textureSize(moon_height, 0));
	float texel = 1.0 / max(tsz.x, 1.0);
	vec3 nb = moon_perturb_normal(n, uv, texel, moon_relief * (0.25 + 0.75 * z));

	// --- Terminador ---------------------------------------------------------
	// Usa a normal GEOMÉTRICA `n` (esfera perfeita): com a perturbada, o ruído
	// do heightmap cruzava o limiar pixel a pixel e o contorno saía pontilhado.
	float ndl = dot(n, L);
	float ndl_bump = dot(nb, L);
	float lit = smoothstep(-0.08, 0.12, ndl);

	// --- Albedo real (cinza neutro) ---------------------------------------
	vec3 albedo = textureLod(moon_albedo, uv, 0.0).rgb;
	albedo = min(albedo, vec3(moon_albedo_max));

	// --- Sombreamento ------------------------------------------------------
	// Lambertiano com piso, sobre a normal PERTURBADA: é aqui que o relevo das
	// crateras aparece, e por ser multiplicativo não gera serrilhado.
	float shade = mix(0.55, 1.0, clamp(ndl_bump, 0.0, 1.0));
	float limb = mix(0.72, 1.0, pow(z, 0.45));

	// --- Superfície iluminada ----------------------------------------------
	vec3 col = albedo * lit * shade * limb;

	// Earthshine: por padrão 0 → o lado escuro é EXATAMENTE o céu.
	col += albedo * moon_color * moon_earthshine * (1.0 - lit);

	// Máscara de luz: é o "alpha" da composição. 0 na lua nova e no lado
	// escuro (pixel fica igual ao céu); 1 no disco iluminado.
	disk_alpha = clamp(lit + moon_earthshine * (1.0 - lit), 0.0, 1.0);

	return col;
}

// ============================================================ Estrelas =====

float star_layer(vec3 d, float scale, float threshold) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float h = hash13(cell);
	if (h < threshold) {
		return 0.0;
	}
	vec3 star_pos = vec3(hash13(cell + 1.7), hash13(cell + 7.3), hash13(cell + 13.9));
	float dist = length(f - star_pos);
	float point = smoothstep(0.16, 0.0, dist);
	float twinkle = 0.7 + 0.3 * sin(cloud_time * 2.2 + h * 63.0);
	return point * twinkle * (0.45 + 0.55 * hash13(cell + 3.1));
}

// ============================================================ Nuvens =======
//
// v3 — UMA camada baixa, textura Perlin+Worley e erosão só de borda.
//
// O que estava errado na v2 (medido nos prints de 09:16):
//   D1 LISTRAS — a camada ALTA (cirros) amostrava a textura com anisotropia
//      1.6 em Y contra 0.55 em X (~3:1) em frequência alta. Com o threshold
//      duro, isso virava um padrão de traços diagonais paralelos cobrindo o
//      céu. REMOVIDA por completo (`CIRRUS_ENABLED = false`).
//   D2 PAPEL RASGADO — a textura da v2 usava ruído de VALOR nos 3 canais, cuja
//      derivada é descontínua na fronteira da célula. O limiar duro
//      transformava essas descontinuidades em bordas em escada, e a erosão era
//      aplicada também no MIOLO, abrindo buracos ("queijo suíço").
//   D3 VÃOS ANGULOSOS — mesma origem: patamares do ruído de valor. Em cobertura
//      alta o limiar cai no meio de um patamar e sobram losangos azuis.
//
// A correção tem três partes:
//   1. TEXTURA nova (tools/make_cloud_noise_v3.py): R = Perlin 4 oitavas
//      (gradiente → campo suave, sem patamar), G = Worley invertido (formas
//      ARREDONDADAS), B = Perlin de alta frequência para o detalhe.
//   2. Erosão multiplicada por `(1 - shape)`: só corrói a BORDA, nunca o miolo.
//   3. `smoothstep(0, 1, density)` com SOFT largo: borda macia, miolo sólido.

// A camada alta foi DESLIGADA (ver D1 acima). Mantida como constante nomeada
// para o teste de regressão poder afirmar que ninguém a religou sem revisar a
// anisotropia.
const bool CIRRUS_ENABLED = false;

// PROJEÇÃO PLANA das nuvens num plano horizontal virtual.
//
//   p = d.xz / (d.y + k) · h
//
// O termo `k` (0.15) evita o esticamento infinito junto ao horizonte: sem ele
// a divisão por `d.y → 0` gera raios radiais saindo do ponto cardeal, que é
// exatamente o "estiramento" que se vê em implementações ingênuas. O plano não
// tem polo no zênite, então também não há anéis nem costura lá em cima.
//
// O resultado é a perspectiva natural: nuvens GRANDES no alto (onde o plano é
// cortado quase perpendicularmente) e pequenas e convergentes no horizonte.
vec2 cloud_layer(vec3 d, float h) {
	float y = max(d.y, 0.0);
	return d.xz / (y + 0.15) * h;
}

// --- Parâmetros da camada única (v3) -------------------------------------
//
// `CLOUD_SCALE` define quantas massas de nuvem cabem no céu visível. Calibrado
// por captura: no Parcial aparecem ~5 cúmulos grandes e arredondados olhando
// para cima com FOV 70°, com vãos largos de azul.
const float CLOUD_SCALE = 0.30;
// Escalas de amostragem dos três canais (as MESMAS usadas por
// tools/make_cloud_noise_v3.py para derivar a tabela de limiares).
const float WORLEY_SCALE = 0.95;
const float DETAIL_SCALE = 2.40;
// Peso do Worley na forma final: é ele que dá o contorno arredondado.
const float WORLEY_MIX = 0.35;
// Peso do detalhe na densidade (0.75 forma / 0.25 detalhe, conforme o spec).
const float DETAIL_MIX = 0.25;
// Amplitude MÁXIMA da erosão de borda (escalada por `cloud_detail`).
const float EROSION_MAX = 0.22;
// Largura da transição do limiar. Largo de propósito: um SOFT pequeno devolvia
// borda dura (serrilhado).
const float CLOUD_SOFT = 0.25;

// --- Campo de densidade da camada única ----------------------------------
//
//   shape = Perlin(R) + (Worley(G) - Perlin(R)) · WORLEY_MIX
//   d     = shape·0.75 + detalhe(B)·0.25  −  erosão
//
// A EROSÃO é multiplicada por `(1 - shape)`: no miolo (shape→1) ela vale zero,
// então o miolo fica SÓLIDO. Era exatamente o contrário antes (erosão aplicada
// em todo lugar), e era isso que abria os buracos de "queijo suíço" (D2).
//
// `det` (cloud_detail do preset) só ESCALA a erosão: no preset Econômico as
// bordas ficam mais lisas, mas o desenho da nuvem é o mesmo.
float cloud_field(vec2 uv_shape, vec2 uv_worley, vec2 uv_detail, float det) {
	float base = texture(cloud_noise, uv_shape).r;
	float worl = texture(cloud_noise, uv_worley).g;
	float deta = texture(cloud_noise, uv_detail).b;
	float shape = base + (worl - base) * WORLEY_MIX;
	float d = shape * (1.0 - DETAIL_MIX) + deta * DETAIL_MIX;
	d -= (1.0 - deta) * EROSION_MAX * det * (1.0 - shape);
	return d;
}

// --- Forma (SOMENTE massas, sem o canal de detalhe) ----------------------
//
// Usada pelo SOMBREAMENTO. Motivo medido: o sombreamento compara a densidade
// aqui com a densidade deslocada na direção do Sol, e uma diferença de dois
// campos DOMINADOS pelo canal de detalhe (frequência 2.4x) é ruído puro de
// alta frequência — foi o que produzia a "granulação" do céu nublado. A sombra
// de uma nuvem é determinada pelas MASSAS, não pela escama fina.
float cloud_shape_at(vec2 uv_shape, vec2 uv_worley) {
	float base = texture(cloud_noise, uv_shape).r;
	float worl = texture(cloud_noise, uv_worley).g;
	return base + (worl - base) * WORLEY_MIX;
}

// Converte o campo em COBERTURA (0..1) usando a tabela de limiares.
// `smoothstep(0, 1, density)` com SOFT = 0.25 dá borda macia e miolo sólido.
float cloud_density_at(vec2 uv_shape, vec2 uv_worley, vec2 uv_detail,
		float det, float thr) {
	float d = cloud_field(uv_shape, uv_worley, uv_detail, det);
	float density = clamp((d - thr) / CLOUD_SOFT, 0.0, 1.0);
	return smoothstep(0.0, 1.0, density);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = d.y;

	// Fatores de horário.
	float day = clamp(day_factor, 0.0, 1.0);
	float night = 1.0 - day;
	vec3 s = normalize(sun_direction);
	float sun_h = s.y;
	float twilight = 1.0 - smoothstep(0.0, 0.32, abs(sun_h));
	// Crepúsculo "dourado" forte: Sol logo acima/abaixo do horizonte.
	float golden = smoothstep(0.45, 0.0, abs(sun_h)) * smoothstep(-0.18, 0.02, sun_h);

	// --- Gradiente base --------------------------------------------------
	float t = pow(clamp(up, 0.0, 1.0), 0.42);
	vec3 zenith = mix(night_zenith, day_zenith, day);
	vec3 horizon = mix(night_horizon, day_horizon, day);
	vec3 col = mix(horizon, zenith, t);

	// Aquecimento do horizonte no lado do Sol (nascer/pôr).
	//
	// IMPORTANTE: o lobo azimutal é ESTREITO (potência alta de `az`) e a faixa
	// vertical é BAIXA. Antes o `mix` com sunset_color usava um lobo largo
	// (az linear, faixa até 0.30 de elevação), o que pintava uma cunha quente
	// que atravessava o céu — o "leque" que o usuário via. O brilho quente
	// deve ficar colado ao horizonte e ao redor do azimute do Sol.
	vec2 flat_d = normalize(vec2(d.x, d.z) + vec2(1e-4));
	vec2 flat_s = normalize(vec2(s.x, s.z) + vec2(1e-4));
	float az = clamp(0.5 + 0.5 * dot(flat_d, flat_s), 0.0, 1.0);
	// Lobo estreito: só ~40° de azimute em volta do Sol recebe cor quente.
	float az_narrow = pow(az, 8.0);
	// Faixa vertical baixa e suave (só perto do horizonte).
	float low_band = 1.0 - smoothstep(0.0, 0.14, abs(up));
	// Intensidade moderada: cor de horizonte, não um clarão no céu.
	col = mix(col, sunset_color, twilight * az_narrow * low_band * 0.55);
	// Faixa dourada extra bem rente ao horizonte (mais quente, ainda estreita).
	float gold_band = (1.0 - smoothstep(0.0, 0.055, abs(up))) * golden * az_narrow;
	col += sunset_color * gold_band * 0.18;

	// Abaixo do horizonte: escurece para o "chão".
	col = mix(col, ground_color, smoothstep(0.02, -0.18, up));

	// --- Estrelas e Via Láctea (só de noite, céu acima) ------------------
	float night_sky = night * smoothstep(-0.02, 0.12, up);
	if (night_sky > 0.001) {
		vec3 sdir = d;
		float s1 = star_layer(sdir, 90.0, 0.90);
		float s2 = star_layer(sdir, 200.0, 0.94);
		float s3 = star_layer(sdir, 420.0, 0.965);
		float stars = (s1 * 1.0 + s2 * 0.75 + s3 * 0.55) * star_intensity * night_sky;
		stars *= 2.4;

		vec3 galactic = normalize(vec3(0.32, 0.48, 0.82));
		float band_axis = dot(sdir, galactic);
		float band = exp(-pow(band_axis / 0.17, 2.0));
		float mw_noise = fbm(vec2(sdir.x, sdir.z) * 3.2 + sdir.y * 1.7);
		float mw = band * mw_noise * milky_way_strength * night_sky;

		col += vec3(0.85, 0.90, 1.0) * stars;
		col += vec3(0.42, 0.48, 0.78) * mw * 0.30;
	}

// --- SOL ---------------------------------------------------------------
	//
	// DIAGNÓSTICO DO PROBLEMA ANTIGO (medido):
	//   * disco com raio 0.015..0.019 rad → 1.7°..2.2° de diâmetro, ok;
	//   * `disk_energy` = 0.92 + 0.12·detail → pico de ~1.04, e o
	//     `glow_hdr_threshold` é 1.25. O Sol NUNCA cruzava o limiar do bloom,
	//     então não havia brilho ao redor nenhum: só um disco chapado;
	//   * `halo_wide` tinha peso 0.055 — brilho largo inexistente;
	//   * nenhuma interação com nuvens.
	//
	// Agora: núcleo HDR (> 1 antes do tonemap, alimentando o bloom existente),
	// aura em duas camadas e oclusão por nuvens.
	float sd = distance(d, s);
	float sun_above = smoothstep(-0.06, 0.03, sun_h);

	// Raio angular: 2° de diâmetro APARENTE (o real é 0.5° — exagerado de
	// propósito, como num jogo). Constante: não depende mais do preset, porque
	// variar o tamanho fazia o Sol "mudar de corpo" entre qualidades.
	const float SUN_RADIUS = 0.01745;   // 1.0° de raio = 2.0° de diâmetro

	// Borda suavizada em ~10% do raio (smoothstep curto, não um degradê).
	float disk_edge = smoothstep(SUN_RADIUS, SUN_RADIUS * 0.90, sd);
	float disk_core = smoothstep(SUN_RADIUS * 0.72, 0.0, sd);

	// --- Cor por elevação -------------------------------------------------
	// Meio-dia branco-amarelado; abaixo de ~20° laranja progressivo; perto do
	// horizonte laranja-avermelhado e MENOS intenso.
	// `sun_h` é o seno da elevação: 0.34 ≈ 20°.
	float elev_t = clamp(1.0 - smoothstep(0.02, 0.34, sun_h), 0.0, 1.0);
	vec3 sun_noon = vec3(1.0, 0.975, 0.925);          // branco-amarelado
	vec3 sun_low = vec3(1.0, 0.690, 0.400);           // ~#FFB066
	vec3 sun_horizon = vec3(1.0, 0.478, 0.200);       // ~#FF7A33
	vec3 sun_disk_col = mix(sun_noon, sun_low, smoothstep(0.0, 0.55, elev_t));
	sun_disk_col = mix(sun_disk_col, sun_horizon, smoothstep(0.62, 1.0, elev_t));

	// --- Intensidade HDR e oclusão por nuvens -----------------------------
	//
	// `sun_cloud_occlusion` vem do GDScript (1 cálculo leve por frame). Nuvem
	// fina: disco suavizado e luz difusa passando. Nuvem espessa: sem disco.
	float sun_vis = clamp(1.0 - sun_cloud_occlusion, 0.0, 1.0);
	// O disco cai MUITO mais rápido que a aura. Medido antes: com
	// `pow(vis, 1.6)` e oclusão 0.68 o disco ainda aparecia como um disco
	// forte (luma 0.63) através de um céu fechado — o que é fisicamente
	// impossível. A potência 3.5 derruba o disco a ~3% em oclusão 0.68,
	// deixando só a mancha difusa (que é o comportamento real).
	float disk_vis = pow(sun_vis, 3.5);

	// HDR: acima de 1.0 para o bloom existente (threshold 1.25) reagir, mas NÃO
	// muito acima: medido, com `hdr = 7.0` o disco saturava em luma 0.9992 do
	// centro até a borda — o `limb_dark` de 1.0→0.72 era INVISÍVEL porque
	// 7.0·0.72 = 5.04 ainda mapeia para branco puro no tonemap ACES
	// (white = 6.0). Resultado: disco chapado, sem leitura de esfera.
	//
	// Com 2.6 de pico o bloom continua disparando (2.6 > 1.25) e a faixa
	// 1.0→0.35 do limb darkening sobrevive à compressão.
	float hdr = mix(2.60, 1.90, smoothstep(0.0, 0.60, elev_t));
	hdr *= mix(1.0, 0.72, smoothstep(0.70, 1.0, elev_t));

	// Granulação sutil na borda (quebra o contorno de vetor perfeito).
	// Amostrada só perto do disco para não custar em todo pixel de céu.
	float sun_grain = 0.5;
	if (sd < SUN_RADIUS * 2.2) {
		vec3 sun_right = normalize(cross(vec3(0.0, 1.0, 0.0), s) + vec3(1e-4));
		vec3 sun_up = normalize(cross(s, sun_right));
		vec2 sun_uv = vec2(dot(d, sun_right), dot(d, sun_up));
		sun_grain = fbm(sun_uv * 180.0 + vec2(11.3, 7.9));
	}
	disk_edge *= 1.0 + (sun_grain - 0.5) * 0.08;

	// Limb darkening: borda mais escura (dá a sensação de esfera).
	//
	// A faixa 1.0→0.15 e a potência 1.4 são medidas, não estéticas. O disco
	// tem só ~20 px de diâmetro a 720p, e os termos ADITIVOS que vêm depois
	// (aura, clareamento do céu, bloom) empurram a borda para o branco: com
	// 0.72 de queda a borda ainda somava ~1.9 antes do tonemap e saía 0.9992
	// na tela — idêntica ao centro, disco chapado. Com 0.15 de queda a borda
	// fica claramente mais escura que o núcleo.
	float r_norm = clamp(sd / SUN_RADIUS, 0.0, 1.0);
	float limb_dark = mix(1.0, 0.15, pow(r_norm, 1.4));

	// Disco: cor × HDR × visibilidade. O núcleo é mais branco que a borda.
	vec3 disk_col = mix(sun_disk_col, vec3(1.0, 0.99, 0.97), disk_core * 0.45);
	col += disk_col * disk_edge * limb_dark * hdr * disk_vis
		* sun_above * sun_visibility;

	// --- AURA: duas camadas aditivas --------------------------------------
	//
	// MEDIÇÃO que motivou estes números (tools/measure_sun_profile.gd, perfil
	// radial em anéis concêntricos):
	//
	//   raio   0° → 1.000   (disco saturado)
	//   raio   1° → 0.886   ← queda de só 0.11: praticamente sem aura
	//   raio   2° → 0.792
	//   raio   4° → 0.664
	//
	// Com o disco em 2° de diâmetro e uma queda tão suave, o Sol lia como um
	// disco pequeno e chapado. Note que a Lua tem 6.9° de diâmetro — o Sol era
	// 3.4x MENOR que a Lua na tela, o que explica o "parece uma lua cheia
	// pequena". Como o spec fixa o núcleo em ~2°, o peso visual tem que vir da
	// aura, não do disco.
	//
	// Interna: raio ~6x o do núcleo, queda exponencial. Dá o brilho "colado".
	//   exp(-sd*k): para cair a ~5% em 6 raios (0.105 rad), k ≈ 28.
	// Uma leve perturbação pela textura de nuvens quebra o círculo perfeito:
	// sem ela a aura lia como um alvo de tiro, com borda circular evidente.
	float aura_wobble = 1.0;
	if (sd < 0.20) {
		vec2 aura_uv = cloud_layer(d, 1.0 * cloud_projection) * 0.9
			+ cloud_wind * cloud_time * 0.6;
		aura_wobble = 0.80 + 0.40 * texture(cloud_noise, aura_uv).g;
	}
	float aura_inner = exp(-sd * 26.0 * aura_wobble) * (1.0 - disk_edge);
	// Externa: halo largo, mas CONTIDO. Antes `exp(-sd * 3.4)` chegava a 30°
	// com peso 0.35 (medido: +0.198 de excesso de luma sobre o céu a 30°, ou
	// seja, o halo lavava metade do quadro). Com k = 7.5 a cauda cai a ~2% já
	// em 8°, que é o alcance de um halo real.
	float aura_outer = exp(-sd * 7.5);
	// A aura é MENOS ocluída que o disco: a luz difusa persiste atrás da nuvem.
	float aura_vis = mix(0.30, 1.0, sun_vis);

	// Pesos MEDIDOS. A soma de todos os termos aditivos (aura interna + externa
	// + clareamento do céu + bloom) é o que decide se o disco "estoura": com
	// os pesos antigos (2.60 / 0.55 / 0.42) a borda do disco somava ~1.9 antes
	// do tonemap e saía branca igual ao centro. Reduzidos para 0.60 / 0.20 /
	// 0.18, a aura ainda dispara o bloom (o disco passa de 1.25 sozinho) mas
	// não apaga o gradiente do limb darkening.
	float aura_amt = (aura_inner * 0.60 + aura_outer * 0.20)
		* sun_above * sun_visibility * aura_vis;
	// Crepúsculo alarga e intensifica (mais espalhamento na atmosfera).
	aura_amt *= mix(0.90, 1.55, twilight);

	vec3 aura_col = mix(sun_disk_col, sunset_color, twilight * 0.55);
	col += aura_col * aura_amt;

	// --- Clareamento do CÉU ao redor do Sol -------------------------------
	//
	// Termo ADICIONAL ao gradiente (não substitui): o céu perto do Sol fica
	// mais claro e mais quente, como numa foto real.
	//
	// MEDIDO: com `pow(dot, 6.0)` e peso 0.42, a 30° do Sol o termo ainda valia
	// 0.42·cos(30°)^6 ≈ 0.20 de luma — metade do excesso de brilho do quadro
	// vinha daqui, não da aura. Era isso que fazia o halo parecer lavar o céu
	// inteiro. Com `pow(dot, 16.0)` e peso 0.30 o alcance cai para ~20° e o
	// valor a 30° vira 0.03: o brilho fica AO REDOR do Sol, como deve ser.
	float sky_glow = pow(clamp(dot(d, s), 0.0, 1.0), 16.0);
	col += mix(aura_col, vec3(1.0), 0.35) * sky_glow * 0.18
		* sun_above * sun_visibility * aura_vis;

	// Glow junto ao horizonte no nascer/pôr — faixa fina, não um clarão.
	float horizon_glow = exp(-abs(up) * 40.0) * pow(az, 4.0) * golden;
	col += mix(sun_disk_col, sunset_color, 0.6) * horizon_glow * 0.12
		* sun_visibility;
	// --- Sun shafts: poucos raios FINOS, MUITO discretos, junto ao disco ---
	//
	// Referência: o "sun shaft" de GTA San Andreas / GTA IV — uns poucos raios
	// estreitos e curtos saindo do disco. É um toque sutil, não um leque.
	if (godray_strength > 0.001 && sun_above > 0.01) {
		vec3 gr_right = normalize(cross(vec3(0.0, 1.0, 0.0), s) + vec3(1e-4));
		vec3 gr_up = normalize(cross(s, gr_right));
		vec2 rel = vec2(dot(d, gr_right), dot(d, gr_up));
		float ang = atan(rel.y, rel.x);
		float dist_s = length(rel);

		// Cone MUITO estreito (~7°): os raios morrem logo ao redor do disco.
		float cone = 1.0 - smoothstep(0.02, 0.12, dist_s);
		// Raios finos: ruído 1D de alta frequência sobre o ângulo.
		float a01 = ang / TAU + 0.5;
		float ray_n = max(vnoise(vec2(a01 * 120.0, 3.1)),
			vnoise(vec2(a01 * 233.0, 7.7)) * 0.9);
		float shafts = smoothstep(0.80, 0.94, ray_n);
		shafts *= smoothstep(0.008, 0.030, dist_s);   // não cobre o disco
		shafts *= exp(-dist_s * 9.0);                 // raios curtos

		// Só com o Sol MUITO baixo (nascer/pôr) e nuvens não bloqueando.
		float low_sun = 1.0 - smoothstep(0.04, 0.22, sun_h);
		float occl = 1.0 - clamp(godray_occlusion, 0.0, 1.0) * 0.9;
		float rays_amount = shafts * cone * low_sun * occl * godray_strength;
		// Contribuição bem baixa: brilho sutil, nunca um feixe branco.
		col += mix(sun_color, sunset_color, twilight * 0.85) * rays_amount * 0.16;
	}

	// --- Lua (disco com fase + halo direcional) -------------------------
	vec3 mdir = normalize(moon_direction);
	float moon_above = smoothstep(-0.03, 0.05, mdir.y);
	float disk_mask = 0.0;
	vec2 disk_p = vec2(0.0);
	vec2 lit_dir = vec2(0.0);
	float disk_alpha = 0.0;
	vec3 surf_col = moon_surface(d, disk_mask, disk_p, lit_dir, disk_alpha);
	// Fração iluminada da fase (0 nova .. 1 cheia) — usada no halo.
	float moon_illum = clamp((1.0 - cos(TAU * moon_phase)) * 0.5, 0.0, 1.0);
	// Oclusão atmosférica: nuvens/neblina/chuva escondem a Lua.
	float moon_vis = clamp(1.0 - moon_occlusion, 0.0, 1.0);

	// COMPOSIÇÃO POR ALPHA PRÉ-MULTIPLICADO (equivalente a One / OneMinusSrcAlpha):
	//     cor_final = céu·(1 − a) + superfície·a ,  a = máscara_de_luz·disco
	// Onde a = 0 (lua nova, lado escuro) o pixel é EXATAMENTE o céu — as
	// estrelas continuam visíveis e não sobra contorno nenhum. Onde a = 1
	// (disco iluminado) a Lua cobre o céu, como um corpo sólido real.
	float a = disk_alpha * disk_mask * moon_above * moon_vis;
	col = col * (1.0 - a) + surf_col * a;

	// HALO direcional: nasce SÓ do lado iluminado.
	// `halo_ring` vale 0 dentro do disco e cai até 1.3R; `dir_f` vale 1 na
	// direção da luz e 0 no lado oposto — nunca um anel circular completo.
	float rr = length(disk_p);
	float halo_ring = smoothstep(1.0, 1.05, rr) * (1.0 - smoothstep(1.05, 1.35, rr));
	float dir_f = 1.0;
	if (dot(lit_dir, lit_dir) > 1e-6 && rr > 1e-5) {
		dir_f = smoothstep(-0.15, 0.80, dot(disk_p / rr, lit_dir));
	}
	float moon_halo = halo_ring * moon_halo_strength * moon_above * moon_vis
		* moon_illum * dir_f;
	col += moon_color * moon_halo;

// ============================================================ NUVENS =====
	//
	// UMA camada baixa projetada num plano virtual (ver `cloud_layer`),
	// amostrando a textura tileável. NÃO é textura colada no domo: a projeção
	// planar é o que dá a perspectiva correta (grande no alto, pequena no
	// horizonte) e evita o estiramento radial.
	//
	// Custo por pixel: 3 amostras de textura (forma, worley, detalhe) + 1-2 de
	// luz deslocada. Sem raymarching, sem camada alta.
	if (up > -0.02 && cloud_layers > 0.5) {
		float cov = clamp(cloud_coverage, 0.0, 1.0);
		float dens = clamp(cloud_density, 0.0, 1.0);
		float storm = clamp(storminess, 0.0, 1.0);
		float det = clamp(cloud_detail, 0.0, 1.0);

		// Direção do Sol projetada no plano (para a luz falsa).
		vec2 to_sun = normalize(vec2(s.x, s.z) + vec2(1e-4));

		// Fade junto ao horizonte: a camada some perto de `dir.y = 0.04` e se
		// mistura com a cor do horizonte até ~0.22. É o que evita a "parede"
		// de nuvem esticada no fundo do quadro (e as faixas diagonais).
		float hfade = smoothstep(0.04, 0.22, up);

		// Vento: `cloud_wind` já vem em unidades de textura/segundo, com o
		// multiplicador do clima aplicado no controlador.
		vec2 wind = cloud_wind * cloud_time;

		// Projeção planar. `CLOUD_SCALE` define o tamanho aparente das massas.
		vec2 p = cloud_layer(d, cloud_projection) * CLOUD_SCALE;

		// UVs dos três canais. `uv_detail` usa OUTRA frequência e outro scroll:
		// a nuvem evolui internamente sem repetir o desenho.
		vec2 uv_shape = p + wind;
		vec2 uv_worley = p * WORLEY_SCALE + wind * 0.83 + vec2(0.13, 0.59);
		vec2 uv_detail = p * DETAIL_SCALE + wind * 1.7 + vec2(0.37, 0.71);

		// Cobertura → limiar (tabela derivada da distribuição real do campo).
		float thr = cloud_threshold(cov);
		float c_low = cloud_density_at(uv_shape, uv_worley, uv_detail, det, thr);

		// =============================================== LUZ FALSA (volume) ==
		//
		// Uma amostra de densidade deslocada NA DIREÇÃO DO SOL: quanto mais
		// densidade existe no caminho da luz, mais escura a região. É o que dá
		// topo claro / base escura sem iluminação real (sem raymarching).
		//
		// Custo: 3 amostras extra (preset Equilibrado), 6 no Alto. O preset
		// Econômico usa 0 (sem luz falsa, conforme o spec).
		float lit_low = 0.5;
		if (cloud_light_samples > 0.5) {
			// Deslocamento na direção do Sol, proporcional à cobertura: em céu
			// fechado a luz quase não penetra, então o contraste é menor.
			float step_sun = mix(0.055, 0.030, cov);
			vec2 off = to_sun * step_sun;
			// SOMENTE a forma: a diferença de detalhe fino virava granulação.
			float here = cloud_shape_at(uv_shape, uv_worley);
			float there = cloud_shape_at(uv_shape + off, uv_worley + off);
			// `here - there` > 0 → esta região está mais densa que a do lado do
			// Sol, ou seja, está na SOMBRA da própria nuvem.
			float shade = here - there;
			lit_low = clamp(0.5 + shade * 2.6, 0.0, 1.0);

			// Segunda amostra (preset Alto): reforça o volume, principalmente
			// o contraste topo/base nas nuvens grandes.
			if (cloud_light_samples > 1.5) {
				vec2 off2 = to_sun * step_sun * 2.4;
				float there2 = cloud_shape_at(uv_shape + off2, uv_worley + off2);
				float shade2 = here - there2;
				lit_low = clamp(lit_low + shade2 * 1.4, 0.0, 1.0);
			}
		}
		// O miolo da nuvem é mais claro que a borda por construção (mais
		// espessura = mais luz espalhada). Sem isso o miolo fica chapado.
		lit_low = clamp(lit_low * mix(0.80, 1.0, c_low) + c_low * 0.10, 0.0, 1.0);

		// ESPESSURA: quanto de nuvem existe ACIMA do limiar. `c_low` satura em
		// 1 assim que a densidade passa de `thr + SOFT`, então em cobertura alta
		// TODO o céu fica com o mesmo valor e a camada vira um cinza chapado
		// (foi exatamente o defeito do Nublado). A espessura continua crescendo
		// além do limiar e é o que dá relevo e variação de tom na camada cheia.
		float over = clamp((cloud_field(uv_shape, uv_worley, uv_detail, det) - thr)
			/ (CLOUD_SOFT * 2.4), 0.0, 1.0);
		float thickness = clamp(c_low * 0.35 + over * 0.65, 0.0, 1.0);

		// ================================================ CORES ==============
		//
		// Valores em espaço linear-ish, ANTES do tonemap ACES. O lado do Sol é
		// quase branco mas nunca estoura (#F2F4F7); o lado oposto e a base são
		// cinza-azulados (#8D9BB0). Nublado fecha em cinza-claro (não cinza
		// chapado escuro) e chuva desce para ~#555B66.
		//
		// ATENÇÃO: estes números são MAIORES que os hex de destino de propósito.
		// O tonemap ACES (exposure 0.92, white 6.0) + color grade comprimem a
		// faixa clara: medido, um topo de 0.949 saía #C2C3C4 na tela em vez de
		// #F2F4F7. O fator de compensação medido foi ~1.25.
		vec3 top_day    = vec3(1.190, 1.198, 1.210);  // -> ~#F2F4F7 na tela
		vec3 base_day   = vec3(0.690, 0.760, 0.865);  // -> ~#8D9BB0 na tela
		vec3 top_over   = vec3(1.070, 1.090, 1.115);  // nublado: claro, não sujo
		vec3 base_over  = vec3(0.745, 0.775, 0.825);
		vec3 top_rain   = vec3(0.470, 0.495, 0.545);
		vec3 base_rain  = vec3(0.378, 0.403, 0.451);  // -> ~#555B66

		// Mistura por clima. A cobertura é quem decide o quanto o céu "fecha";
		// `storm` só escurece.
		float wetness_w = clamp(max(storm, max(cov - 0.80, 0.0) * 2.5), 0.0, 1.0);
		vec3 c_top = mix(top_day, top_over, smoothstep(0.45, 0.90, cov));
		vec3 c_base = mix(base_day, base_over, smoothstep(0.40, 0.88, cov));
		c_top = mix(c_top, top_rain, wetness_w * 0.80);
		c_base = mix(c_base, base_rain, wetness_w * 0.85);

		// Noite: azul-escuro, prateado pela Lua conforme a fase.
		// `moon_brightness` já codifica a fase (cheia > crescente > nova) e a
		// elevação — reaproveitado, não recalculado.
		vec3 night_top = vec3(0.055, 0.062, 0.088);
		vec3 night_base = vec3(0.030, 0.035, 0.052);
		night_top += moon_color * moon_brightness * 0.16;
		night_base += moon_color * moon_brightness * 0.06;
		c_top = mix(c_top, night_top, night);
		c_base = mix(c_base, night_base, night);

		// Amanhecer/entardecer: bordas voltadas ao Sol laranja/rosadas,
		// bases arroxeadas/acinzentadas.
		vec3 warm = vec3(1.0, 0.698, 0.478);          // ~#FFB27A
		vec3 dusk_base = vec3(0.298, 0.310, 0.404);   // arroxeado
		c_base = mix(c_base, dusk_base, twilight * 0.55);
		c_top = mix(c_top, warm, twilight * 0.35);

		// Volume: interpola base/topo por `lit_low` — gradiente, não cor chapada.
		vec3 cloud_col = mix(c_base, c_top, lit_low);

		// RELEVO TONAL na camada cheia. Nublado/chuva não têm borda visível
		// (a camada cobre o céu inteiro), então a única leitura possível é a
		// VARIAÇÃO DE TOM: nuvem mais espessa = mais escura (menos luz
		// atravessa), mais fina = mais clara. Sem isso o Nublado fica um
		// retângulo de cinza uniforme.
		//
		// O peso cresce com a cobertura porque em céu parcial o volume já vem
		// do `lit_low` (sombra das massas); aqui é para o caso SEM bordas.
		float flat_w = smoothstep(0.60, 0.95, cov);
		cloud_col *= mix(1.0, mix(1.16, 0.82, thickness), flat_w);

		// BORDA PRATEADA (espalhamento para frente).
		//
		// Perto do Sol, as bordas FINAS da nuvem brilham: a luz atravessa a
		// espessura pequena e é espalhada na direção do observador. Usa
		// `(1 - c_low)` para valorizar justamente as bordas finas.
		float sun_align = clamp(dot(d, s), 0.0, 1.0);
		float thin_edge = (1.0 - c_low) * c_low * 4.0;  // pico nas bordas
		float silver = pow(sun_align, 8.0) * thin_edge * (1.0 - sun_cloud_occlusion * 0.6);
		cloud_col += warm * silver * 0.45 * day;

		// Rim lighting crepuscular (mantido do sistema anterior).
		cloud_col += warm * pow(sun_align, 4.0) * twilight * 0.30;

		// Relâmpago ilumina a nuvem de dentro.
		cloud_col += vec3(0.75, 0.80, 1.0) * flash * (0.35 + c_low * 0.65);

		// ================================================ COMPOSIÇÃO ========
		// `alpha_low` sobe com a densidade: cumulus é opaco, e a cobertura
		// decide QUANTO do céu tem nuvem, não quão transparente ela é.
		float alpha_low = c_low * mix(0.88, 1.0, dens) * hfade;

		// NEBLINA: as nuvens perdem contraste e cor. Feito ANTES de compor
		// porque o efeito é sobre a nuvem em si (o vapor d'água na frente dela),
		// não sobre o resultado final. `fog_cloud_flatten` vai a ~0.9 na
		// Neblina: as nuvens ficam quase invisíveis, como no mundo real.
		cloud_col = mix(cloud_col, fog_color, fog_cloud_flatten);

		col = mix(col, cloud_col, clamp(alpha_low, 0.0, 1.0) * 0.98);
	}
	// Relâmpago no céu aberto (clareia o fundo durante o flash).
	col += vec3(0.55, 0.60, 0.80) * flash * 0.35;

	// ============================================================ NEBLINA ===
	//
	// MISTURA FINAL com a cor da fog do cenário. Esta é a correção de D4.
	//
	// Por que aqui, no fim: a neblina real é um véu ATMOSFÉRICO entre a câmera
	// e tudo — céu, nuvens, Sol e Lua. Aplicar por último reproduz isso sem
	// precisar de ordem especial. O Sol e a Lua também são afetados (é o que
	// transforma o disco num clarão difuso em vez de um disco com borda dura).
	//
	// O peso cresce com a ELEVAÇÃO: perto do horizonte a neblina é mais densa
	// (mais ar no caminho) e no zênite menos. `up` é o seno da elevação. O fator
	// 1.18 no horizonte leva o peso a 1.0 lá (0.85 × 1.18 = 1.0), o que faz a
	// cor do céu junto aos prédios ser EXATAMENTE a da fog — sem linha de
	// emenda. No zênite fica em ~0.64, preservando um resto de gradiente.
	float fog_up = mix(1.18, 0.75, clamp(up, 0.0, 1.0));
	float fog_amt = clamp(fog_sky_mix * fog_up, 0.0, 1.0);
	col = mix(col, fog_color, fog_amt);

	COLOR = col;
}