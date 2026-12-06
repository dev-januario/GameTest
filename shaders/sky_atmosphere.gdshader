shader_type sky;
render_mode disable_fog;

// ============================================================================
// Céu atmosférico procedural — MyGameMyLife (renderer Compatibility / OpenGL).
//
// Desenha TUDO em um único shader de céu, sem texturas:
//   • gradiente de céu que acompanha a elevação do Sol (dia / crepúsculo / noite);
//   • disco solar com gradiente de núcleo, halo atmosférico em duas escalas e
//     brilho de horizonte no nascer/pôr (não é mais uma bola branca);
//   • Lua com iluminação FISICAMENTE coerente (terminador calculado pela normal
//     da esfera lunar contra a direção do Sol), maria, crateras e limb darkening;
//   • campo de estrelas em três camadas (brilho e cintilação variáveis);
//   • Via Láctea sutil (banda galáctica modulada por ruído);
//   • NUVENS PROCEDURAIS em DUAS CAMADAS com perspectiva real, domain warping
//     (formas orgânicas, sem blocos), erosão de borda, sombreamento vertical e
//     quatro MORFOLOGIAS (cirrus, stratus, cumulus, cumulonimbus);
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

// Billow 2D: lóbulos arredondados (silhueta de cumulus).
float billow2(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		if (i >= octaves) {
			break;
		}
		v += a * (1.0 - abs(vnoise2(p) * 2.0 - 1.0));
		p = p * 2.05 + vec2(3.1, 7.7);
		a *= 0.5;
	}
	return v;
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

// Coordenadas da camada de nuvens por PROJEÇÃO PLANA suavizada.
//
// A direção de visão é projetada num plano horizontal na altura da camada:
//   p = d.xz / (d.y + k) · h
// O termo k evita o esticamento infinito junto ao horizonte (sem raios
// radiais) e o plano não tem polo no zênite (sem anéis). O resultado é a
// perspectiva natural: nuvens grandes no alto, pequenas e convergentes no
// horizonte.
vec2 cloud_layer(vec3 d, float h) {
	float y = max(d.y, 0.0);
	return d.xz / (y + 0.12) * h;
}

// Sombra interna aproximada: compara a densidade com a densidade deslocada na
// direção do Sol. Dá volume (topo claro, base escura) sem iluminação real.
float cloud_shade2d(vec2 p, vec2 wind, vec2 to_sun, int octaves) {
	float here = fbm2(p + wind, octaves);
	float lit = fbm2(p + to_sun * 0.22 + wind, octaves);
	return clamp((here - lit) * 6.0, -1.0, 1.0);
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

// --- Sol (disco com gradiente + halo discreto) ------------------------
	float sd = distance(d, s);
	float sun_above = smoothstep(-0.06, 0.03, sun_h);
	// Raio angular do disco: um pouco maior no preset de detalhe alto.
	float disk_r = mix(0.015, 0.019, clamp(celestial_detail, 0.0, 1.0));
	float disk_edge = smoothstep(disk_r, disk_r * 0.62, sd);
	float disk_core = smoothstep(disk_r * 0.70, 0.0, sd);
	// Núcleo quase branco, borda com a cor do Sol (gradiente, não mancha).
	vec3 sun_core = mix(sun_color, vec3(1.0, 0.99, 0.96), 0.55);
	// Brilho do disco: mantido ABAIXO do limiar de bloom para o Sol não virar
	// um "leque branco". O brilho suave em volta vem do halo abaixo (controlado).
	vec3 disk_col = mix(sun_color, sun_core, disk_core);
	float disk_energy = 0.85 + 0.10 * clamp(celestial_detail, 0.0, 1.0);
	col += disk_col * (disk_edge * disk_energy + disk_core * 0.25) * sun_above * sun_visibility;

	// Halo atmosférico: brilho CONTIDO junto ao disco (duas escalas curtas).
	// É ele — não o bloom — que dá o aspecto luminoso do Sol.
	float halo_near = exp(-sd * 90.0);
	float halo_mid = exp(-sd * 22.0);
	float halo_amt = (halo_near * 0.55 + halo_mid * 0.16) * sun_above * sun_visibility;
	halo_amt *= mix(0.85, 1.15, twilight);
	halo_amt *= mix(0.7, 1.0, clamp(celestial_detail, 0.0, 1.0));
	vec3 halo_col = mix(sun_color, sunset_color, twilight * 0.65);
	col += halo_col * halo_amt;

	// Glow junto ao horizonte no nascer/pôr — faixa fina, não um clarão no céu.
	float horizon_glow = exp(-abs(up) * 40.0) * pow(az, 4.0) * golden;
	col += mix(sun_color, sunset_color, 0.6) * horizon_glow * 0.10 * sun_visibility;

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

	// --- Nuvens procedurais (duas camadas, quatro morfologias) -----------
	if (up > -0.02) {
		float cov = clamp(cloud_coverage, 0.0, 1.0);
		float dens = clamp(cloud_density, 0.0, 1.0);
		float storm = clamp(storminess, 0.0, 1.0);
		float det = clamp(cloud_detail, 0.0, 1.0);
		int oct_low = det > 0.85 ? 4 : 3;
		int oct_erode = det > 0.85 ? 3 : 2;

		// Vento em 2D (duas direções → cisalhamento entre camadas).
		vec2 wind1 = vec2(cloud_time * cloud_speed, cloud_time * cloud_speed * 0.12);
		vec2 wind2 = vec2(-cloud_time * cloud_speed * 1.2, cloud_time * cloud_speed * 0.3);
		// Direção do Sol projetada no plano (para o sombreamento).
		vec2 to_sun = normalize(vec2(s.x, s.z) + vec2(1e-4));

		// --- Camada BAIXA (cumulus/stratus/cumulonimbus) ----------------
		// Escala MUITO ampla: nuvens grandes, poucas e suaves (referência GTA).
		vec2 p_low = cloud_layer(d, 1.0 * cloud_projection) * 0.34;
		// Domain warping: desloca a amostra por ruído de baixa frequência.
		// É o que transforma "blocos" em formas orgânicas.
		vec2 warp = vec2(
			fbm2(p_low * 0.30 + wind2 + vec2(3.7, 1.1), 3),
			fbm2(p_low * 0.30 + wind2 + vec2(9.1, 4.4), 3)) - 0.5;
		float warp_amt = mix(0.45, 0.95, clamp(cloud_kind - 1.0, 0.0, 2.0) * 0.5);
		vec2 pw = p_low + warp * warp_amt;

		// Densidade base: billow (lóbulos) + fbm (variedade).
		float n_base = mix(fbm2(pw * 0.65 + wind1, oct_low),
			billow2(pw * 0.75 + wind1, oct_low), 0.55);
		// AGRUPAMENTO de larga escala: um campo lento separa as nuvens em
		// MASSAS discretas com céu limpo entre elas (referência GTA). Sem isso
		// o céu vira um padrão uniforme de "couve-flor" repetido.
		float cluster = fbm2(p_low * 0.11 + wind2 * 0.4, 2);
		// O agrupamento "corta" as nuvens nas bordas das massas.
		float cluster_mask = smoothstep(0.32, 0.62, cluster);
		// Erosão de borda SUAVE (média frequência, sem serrilhado).
		float n_erode = fbm2(pw * 1.7 + wind2, 2);
		float shape_low = n_base - n_erode * mix(0.06, 0.12, det);
		// Aplica o agrupamento só na camada baixa (cirrus fica independente).
		shape_low = mix(0.0, shape_low, cluster_mask);

		// --- Camada ALTA (cirrus finos) ---------------------------------
		vec2 p_high = cloud_layer(d, 2.4 * cloud_projection);
		// Cirrus: alongados (compressão numa direção) e delicados (ridged).
		vec2 pc = vec2(p_high.x * 0.45, p_high.y * 1.3) + wind2 * 1.4;
		float cir = 1.0 - abs(fbm2(pc * 0.75 + vec2(5.0, 0.0), 3) * 2.0 - 1.0);
		cir = pow(clamp(cir, 0.0, 1.0), 3.0);
		float cir_amt = smoothstep(0.45, 0.90, cir);

		// --- Morfologia dominante (mistura contínua) --------------------
		// k=0 cirrus, 1 stratus, 2 cumulus, 3 cumulonimbus.
		float kind = clamp(cloud_kind, 0.0, 3.0);
		float w_stratus = clamp(1.0 - abs(kind - 1.0), 0.0, 1.0);
		float w_cumulus = clamp(1.0 - abs(kind - 2.0), 0.0, 1.0);
		float w_cumulonim = clamp(1.0 - abs(kind - 3.0), 0.0, 1.0);
		float w_cirrus = clamp(1.0 - kind, 0.0, 1.0);

		// Transição SUAVE das bordas: mesmo cumulus tem borda macia (nuvens
		// reais não têm contorno duro). Cumulonimbus um pouco mais definido.
		float soft = mix(0.30, 0.20, w_cumulus) + w_stratus * 0.16 + w_cumulonim * 0.22;
		float thr = mix(1.05, 0.05, cov);

		// Combina as morfologias na densidade efetiva.
		float dens_field = shape_low;
		// Stratus suaviza o campo (menos irregularidade volumétrica).
		dens_field = mix(dens_field, mix(shape_low, 0.62, 0.35), w_stratus);
		// Cumulonimbus: mais cobertura/espessura e base muito densa.
		dens_field = mix(dens_field, max(shape_low, cov * 0.95), w_cumulonim);

		float c_low = smoothstep(thr, thr + soft, dens_field);
		// Cirrus é uma camada SEPARADA, adicionada por cima (não compete com a
		// cobertura baixa): aparece mesmo em céu parcialmente limpo.
		float c_high = cir_amt * w_cirrus * smoothstep(0.1, 0.7, cov + 0.15);
		c_high *= (1.0 - storm * 0.8);

		// Opacidade final das duas camadas.
		float alpha_low = c_low * mix(0.62, 1.0, dens);
		float alpha_high = c_high * 0.55 * mix(0.6, 1.0, det);

		// Esmaece junto ao horizonte (profundidade/atmosfera).
		float hfade = smoothstep(-0.02, 0.14, up);
		alpha_low *= hfade;
		alpha_high *= smoothstep(0.03, 0.22, up);

		// --- Iluminação das nuvens (coerente com Sol/Lua/horário) -------
		float sun_side = clamp(dot(d, s), 0.0, 1.0);
		vec3 cloud_top = mix(vec3(0.045, 0.055, 0.090), vec3(1.00, 0.99, 0.97), day);
		vec3 cloud_base = cloud_top * mix(0.38, 0.62, day);
		// Crepúsculo: bordas voltadas ao Sol ficam quentes.
		vec3 warm = sunset_color * 1.15;
		cloud_top = mix(cloud_top, warm, twilight * 0.75);
		cloud_base = mix(cloud_base, warm * 0.55, twilight * 0.55);
		// Rim lighting: borda voltada ao Sol mais quente/brilhante.
		cloud_top += warm * pow(sun_side, 4.0) * twilight * 0.75;
		// Luar: iluminação discreta e azulada.
		cloud_top = mix(cloud_top, moon_color * 0.30, night * 0.55);
		cloud_base = mix(cloud_base, moon_color * 0.10, night * 0.6);

		// Sombreamento vertical: base escura, topo claro (fake volumétrico).
		float shade_low = cloud_shade2d(pw, wind1, to_sun, oct_erode + 1);
		float lit_low = smoothstep(-0.35, 0.45, shade_low);
		vec3 cloud_low_col = mix(cloud_base, cloud_top, lit_low);
		// Cumulonimbus: base MUITO mais escura e densa.
		vec3 cb_base = mix(vec3(0.05, 0.055, 0.075), vec3(0.32, 0.33, 0.36), day);
		cloud_low_col = mix(cloud_low_col, cb_base, w_cumulonim * (1.0 - lit_low) * 0.85);

		// Tempestade: nuvens carregadas e escuras.
		vec3 storm_col = mix(vec3(0.06, 0.065, 0.080), vec3(0.20, 0.21, 0.24), day);
		cloud_low_col = mix(cloud_low_col, storm_col, storm * 0.75);
		// Relâmpago ilumina a nuvem de dentro.
		cloud_low_col += vec3(0.75, 0.80, 1.0) * flash * (0.35 + c_low * 0.65);

		// Cirrus: branco/rosado fino, levemente translúcido.
		vec3 cir_col = mix(vec3(0.10, 0.12, 0.18), vec3(1.0, 0.99, 0.98), day);
		cir_col = mix(cir_col, warm, twilight * 0.9);
		cir_col = mix(cir_col, moon_color * 0.35, night * 0.6);
		cir_col += warm * pow(sun_side, 6.0) * twilight * 0.5;

		// --- Composição: alta (fina) depois baixa (densa) ----------------
		col = mix(col, cir_col, alpha_high * 0.85);
		col = mix(col, cloud_low_col, alpha_low * 0.97);
	}

	// Relâmpago no céu aberto (clareia o fundo durante o flash).
	col += vec3(0.55, 0.60, 0.80) * flash * 0.35;

	COLOR = col;
}