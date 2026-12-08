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
// densidade. O campo (fbm + billow) NÃO tem distribuição uniforme: ele se
// concentra perto de 0.21 com desvio 0.15, e a cauda direita é longa. Por isso
// um mapeamento linear `thr = mix(1.05, 0.05, cov)` NÃO funciona: com cov=0.20
// o limiar ficava acima de todo o campo (0% de nuvem) e com cov=0.78 ele caía
// abaixo da mediana (céu quase fechado de uma vez).
//
// A tabela abaixo é a curva de cobertura→limiar INVERTIDA a partir da medição
// real no engine (câmera a 28° de elevação, métrica de diferença contra o céu
// limpo, incluindo tonemap e glow). Validada em 6 climas com erro médio de
// 0.6 ponto percentual.
//
// Nos a cada 0.05 de cobertura, de 0.00 a 1.00.
const float CLOUD_THR[21] = float[21](
	1.001000, 0.737851, 0.673521, 0.625778,
	0.581103, 0.541355, 0.505354, 0.471623,
	0.437919, 0.404563, 0.372733, 0.340353,
	0.307602, 0.271864, 0.230897, 0.186793,
	0.134714, 0.070563, -0.009910, -0.108540,
	-0.261000);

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

// PROJEÇÃO PLANA das nuvens num plano horizontal virtual.
//
//   p = d.xz / (d.y + k) · h
//
// O termo `k` (0.12) evita o esticamento infinito junto ao horizonte: sem ele
// a divisão por `d.y → 0` gera raios radiais saindo do ponto cardeal, que é
// exatamente o "estiramento" que se vê em implementações ingênuas. O plano não
// tem polo no zênite, então também não há anéis nem costura lá em cima.
//
// O resultado é a perspectiva natural: nuvens GRANDES no alto (onde o plano é
// cortado quase perpendicularmente) e pequenas e convergentes no horizonte.
vec2 cloud_layer(vec3 d, float h) {
	float y = max(d.y, 0.0);
	return d.xz / (y + 0.12) * h;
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

	// HDR: bem acima de 1.0 para o bloom existente (threshold 1.25) reagir.
	// A redução perto do horizonte é intencional (mais atmosfera no caminho).
	float hdr = mix(7.0, 3.2, smoothstep(0.0, 0.60, elev_t));
	hdr *= mix(1.0, 0.55, smoothstep(0.70, 1.0, elev_t));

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
	float r_norm = clamp(sd / SUN_RADIUS, 0.0, 1.0);
	float limb_dark = mix(1.0, 0.72, pow(r_norm, 2.5));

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
	// Externa: halo largo (~25-40°), cauda longa que clareia o céu em volta.
	//   Em radianos 30° ≈ 0.52; k ≈ 3.4 dá cauda até lá.
	float aura_outer = exp(-sd * 3.4);
	// A aura é MENOS ocluída que o disco: a luz difusa persiste atrás da nuvem.
	float aura_vis = mix(0.30, 1.0, sun_vis);

	// Pesos: a interna domina perto do disco, a externa sustenta o clarão
	// largo. Somadas ficam ACIMA de 1 (HDR) para o bloom reagir — era
	// exatamente o que faltava antes (pico de 1.04 contra threshold 1.25).
	float aura_amt = (aura_inner * 2.6 + aura_outer * 0.55)
		* sun_above * sun_visibility * aura_vis;
	// Crepúsculo alarga e intensifica (mais espalhamento na atmosfera).
	aura_amt *= mix(0.90, 1.55, twilight);

	vec3 aura_col = mix(sun_disk_col, sunset_color, twilight * 0.55);
	col += aura_col * aura_amt;

	// --- Clareamento do CÉU ao redor do Sol -------------------------------
	//
	// Termo ADICIONAL ao gradiente (não substitui): o céu perto do Sol fica
	// mais claro e mais quente, como numa foto real. É um `pow(dot, N)` largo
	// — N menor = alcance maior. Com N=12 o efeito morria em ~25°; N=6 chega
	// a ~45° e dá o "o céu inteiro clareia perto do Sol" que faltava.
	float sky_glow = pow(clamp(dot(d, s), 0.0, 1.0), 6.0);
	col += mix(aura_col, vec3(1.0), 0.35) * sky_glow * 0.42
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
	// Duas camadas projetadas num plano virtual (ver `cloud_layer`), amostrando
	// uma textura de ruído tileável. NÃO é textura colada no domo: a projeção
	// planar é o que dá a perspectiva correta (grande no alto, pequena no
	// horizonte) e evita o estiramento radial.
	//
	// Custo por pixel: 1-2 amostras de textura na camada baixa + 1 na alta,
	// mais 1-2 amostras de luz deslocada (preset). Sem raymarching.
	if (up > -0.02 && cloud_layers > 0.5) {
		float cov = clamp(cloud_coverage, 0.0, 1.0);
		float dens = clamp(cloud_density, 0.0, 1.0);
		float storm = clamp(storminess, 0.0, 1.0);
		float det = clamp(cloud_detail, 0.0, 1.0);
		float kind = clamp(cloud_kind, 0.0, 3.0);

		// Morfologia (mesma semântica de antes): k=0 cirrus, 1 stratus,
		// 2 cumulus, 3 cumulonimbus.
		float w_stratus = clamp(1.0 - abs(kind - 1.0), 0.0, 1.0);
		float w_cumulus = clamp(1.0 - abs(kind - 2.0), 0.0, 1.0);
		float w_cumulonim = clamp(1.0 - abs(kind - 3.0), 0.0, 1.0);

		// Direção do Sol projetada no plano (para a luz falsa).
		vec2 to_sun = normalize(vec2(s.x, s.z) + vec2(1e-4));

		// Fade junto ao horizonte: a camada some em ~0.08 de elevação e se
		// mistura com a cor do horizonte. É o que evita a "parede" de nuvem
		// esticada no fundo do quadro.
		float hfade_low = smoothstep(0.015, 0.115, up);
		float hfade_high = smoothstep(0.03, 0.20, up);

		// Vento: `cloud_wind` já vem em unidades de textura/segundo, com o
		// multiplicador do clima aplicado no controlador.
		vec2 wind = cloud_wind * cloud_time;

		// ================================================= CAMADA BAIXA =====
		// Cúmulos / estratocúmulos. Altura 1.0; deriva mais rápida.
		vec2 p_low = cloud_layer(d, 1.0 * cloud_projection) * 0.42;

		// UV da textura. A escala define quantas "células" de nuvem cabem no
		// céu visível; 0.42 acima dá cúmulos reconhecíveis com vãos de azul.
		vec2 uv_form = p_low + wind;
		// Detalhe: mesma região, MAS com frequência 3.2x e scroll em outra
		// direção. Assim a nuvem evolui internamente sem repetir o desenho e
		// sem loop visível.
		vec2 uv_det = p_low * 3.2 + wind * 1.7 + vec2(0.37, 0.71);

		float form = texture(cloud_noise, uv_form).r;
		float detail = texture(cloud_noise, uv_det).g;

		// Densidade da camada baixa.
		//
		// `form` define as massas; `detail` corrói as bordas (dá a escama).
		// O peso da erosão cresce com `det` (preset gráfico).
		float dens_low = form - (1.0 - detail) * mix(0.10, 0.26, det);
		// Stratus é uma camada FINA e uniforme: menos erosão, mais lisa.
		dens_low = mix(dens_low, form * 0.92 + 0.04, w_stratus * 0.7);

		// Cobertura → limiar. `cloud_threshold` é a tabela calibrada no engine
		// para ESTE campo (ver CLOUD_THR). A suavidade é pequena (0.10) para
		// as bordas serem definidas, mas não duras.
		float thr = cloud_threshold(cov);
		float soft = mix(0.10, 0.055, w_cumulus);
		float c_low = smoothstep(thr, thr + soft, dens_low);

		// ================================================== CAMADA ALTA =====
		// Cirros finos e esticados, deriva lenta (paralaxe real: 2.6x mais alto
		// e 3x mais lento).
		float c_high = 0.0;
		vec3 cir_col = vec3(1.0);
		if (cloud_layers > 1.5) {
			vec2 p_high = cloud_layer(d, 2.6 * cloud_projection) * 0.30;
			// Alongamento: comprime em X, estica em Y → fita de cirro.
			vec2 uv_cir = vec2(p_high.x * 0.55, p_high.y * 1.6)
				+ wind * 0.34 + vec2(0.13, 0.59);
			float fib = texture(cloud_noise, uv_cir).b;
			// Fiapos: só as cristas aparecem (ridged já vem da textura).
			float cir_amt = smoothstep(0.62, 0.95, fib);
			// Cirros aparecem mesmo em céu parcialmente limpo, mas somem em
			// tempestade (a camada alta é encoberta pela baixa).
			c_high = cir_amt * smoothstep(0.05, 0.45, cov + 0.10)
				* (1.0 - storm * 0.85);
			c_high *= mix(0.35, 0.60, det);
			c_high *= hfade_high;
		}

		// =============================================== LUZ FALSA (volume) ==
		//
		// Uma amostra de densidade deslocada NA DIREÇÃO DO SOL: quanto mais
		// densidade existe no caminho da luz, mais escura a região. É o que dá
		// topo claro / base escura sem iluminação real (sem raymarching).
		//
		// Custo: 1 amostra extra (preset Equilibrado), 2 no Alto.
		float lit_low = 0.5;
		if (cloud_light_samples > 0.5) {
			// Deslocamento na direção do Sol, proporcional à cobertura: em céu
			// fechado a luz quase não penetra, então o contraste é menor.
			float step_sun = mix(0.085, 0.045, cov);
			vec2 uv_sun = uv_form + to_sun * step_sun;
			float form_sun = texture(cloud_noise, uv_sun).r;
			float dens_sun = form_sun
				- (1.0 - texture(cloud_noise, uv_det + to_sun * step_sun).g)
				* mix(0.10, 0.26, det);
			// `here - sun` > 0 → esta região está mais densa que a do lado do
			// Sol, ou seja, está na SOMBRA da própria nuvem.
			float shade = (dens_low - dens_sun);
			lit_low = clamp(0.5 + shade * 5.0, 0.0, 1.0);

			// Segunda amostra (preset Alto): reforça o volume, principalmente
			// o contraste topo/base nas nuvens grandes.
			if (cloud_light_samples > 1.5) {
				vec2 uv_sun2 = uv_form + to_sun * step_sun * 2.1;
				float dens_sun2 = texture(cloud_noise, uv_sun2).r
					- (1.0 - texture(cloud_noise, uv_det + to_sun * step_sun * 2.1).g)
					* mix(0.10, 0.26, det);
				float shade2 = (dens_low - dens_sun2);
				lit_low = clamp(lit_low + shade2 * 1.6, 0.0, 1.0);
			}
		}

		// ================================================ CORES ==============
		//
		// Constantes ajustáveis (todas em espaço linear-ish antes do tonemap).
		// Topo branco, base cinza-azulada — a diferença é o "volume".
		vec3 top_day    = vec3(0.957, 0.965, 0.973);  // ~#F4F6F8
		vec3 base_day   = vec3(0.561, 0.627, 0.722);  // ~#8FA0B8
		vec3 top_over   = vec3(0.706, 0.725, 0.749);  // nublado, topo
		vec3 base_over  = vec3(0.431, 0.455, 0.502);  // ~#6E7480
		vec3 top_rain   = vec3(0.404, 0.420, 0.447);
		vec3 base_rain  = vec3(0.290, 0.314, 0.353);  // ~#4A505A

		// Mistura por clima. `storm` puxa para o cinza de chuva.
		float wetness_w = clamp(max(storm, cov * 0.55), 0.0, 1.0);
		vec3 c_top = mix(top_day, top_over, smoothstep(0.35, 0.80, cov));
		vec3 c_base = mix(base_day, base_over, smoothstep(0.30, 0.78, cov));
		c_top = mix(c_top, top_rain, wetness_w * 0.75);
		c_base = mix(c_base, base_rain, wetness_w * 0.80);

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

		// Volume: interpola topo/base por `lit_low`.
		vec3 cloud_col = mix(c_base, c_top, lit_low);

		// BORDA PRATEADA (espalhamento para frente).
		//
		// Perto do Sol, as bordas FINAS da nuvem brilham: a luz atravessa a
		// espessura pequena e é espalhada na direção do observador. É o que
		// faz a nuvem "reagir" ao Sol em vez de ser uma mancha opaca.
		// Usa `(1 - densidade)` para valorizar justamente as bordas finas.
		float sun_align = clamp(dot(d, s), 0.0, 1.0);
		float thin_edge = (1.0 - c_low) * c_low * 4.0;  // pico nas bordas
		float silver = pow(sun_align, 8.0) * thin_edge * (1.0 - sun_cloud_occlusion * 0.6);
		cloud_col += warm * silver * 0.55 * day;

		// Rim lighting crepuscular (mantido do sistema anterior).
		cloud_col += warm * pow(sun_align, 4.0) * twilight * 0.30;

		// Relâmpago ilumina a nuvem de dentro.
		cloud_col += vec3(0.75, 0.80, 1.0) * flash * (0.35 + c_low * 0.65);

		// ================================================ COMPOSIÇÃO ========
		// Cirros primeiro (atrás), depois a camada baixa (na frente).
		// `alpha_low` sobe com a densidade: cumulus é opaco, e a cobertura
		// decide QUANTO do céu tem nuvem, não quão transparente ela é.
		float alpha_low = c_low * mix(0.88, 1.0, dens) * hfade_low;

		if (c_high > 0.001) {
			vec3 cir_top = mix(vec3(0.96, 0.965, 0.975), warm, twilight * 0.7);
			cir_top = mix(cir_top, night_top * 1.6, night);
			cir_col = cir_top;
			col = mix(col, cir_col, clamp(c_high, 0.0, 1.0) * 0.85);
		}

		col = mix(col, cloud_col, clamp(alpha_low, 0.0, 1.0) * 0.98);
	}
	// Relâmpago no céu aberto (clareia o fundo durante o flash).
	col += vec3(0.55, 0.60, 0.80) * flash * 0.35;

	COLOR = col;
}