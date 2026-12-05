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
uniform vec3 moon_color : source_color = vec3(0.78, 0.83, 0.98);
// 0 = noite total, 1 = dia pleno (derivado da elevação do Sol).
uniform float day_factor = 1.0;
// Intensidade visual do disco solar e do luar.
uniform float sun_visibility = 1.0;
uniform float moon_brightness = 0.0;
uniform float moon_phase = 0.5;
// Detalhe dos astros (0..1): crateras, halo, gradiente do disco.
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

// Crateras: alguns discos por célula de grade (barato e estável).
float crater_field(vec2 uv, float scale) {
	vec2 g = uv * scale;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float h = hash12(cell);
	// Só ~35% das células têm cratera.
	if (h > 0.65) {
		return 0.0;
	}
	vec2 c = (vec2(hash12(cell + 11.3), hash12(cell + 27.1)) - 0.5) * 0.55;
	float r = 0.12 + 0.22 * hash12(cell + 5.7);
	float d = length(f - c);
	// Borda iluminada + interior levemente escuro (relevo).
	float rim = smoothstep(r, r * 0.55, d) * smoothstep(r * 0.25, r * 0.7, d);
	float bowl = smoothstep(r * 0.95, 0.0, d);
	return bowl * 0.55 - rim * 0.35;
}

// Cor/iluminação da superfície lunar para a direção de visão `d`.
//
// A FASE é calculada por GEOMETRIA: a normal da esfera lunar é comparada com a
// direção do Sol no referencial da Lua. Isso gera o terminador correto para
// qualquer fase (nova, crescente, cheia, minguante) com COERÊNCIA de
// iluminação — não são quatro imagens independentes.
// `disk_mask` recebe a cobertura do disco (0..1).
float moon_surface(vec3 d, out float disk_mask) {
	disk_mask = 0.0;
	vec3 m = normalize(moon_direction);
	vec3 to_d = d - m;
	vec3 right = cross(vec3(0.0, 1.0, 0.0), m);
	if (dot(right, right) < 1e-5) {
		right = vec3(1.0, 0.0, 0.0);
	}
	right = normalize(right);
	vec3 up = normalize(cross(m, right));

	// Raio angular do disco (um pouco maior que o real para leitura à distância).
	float radius = 0.060;
	vec2 q = vec2(dot(to_d, right), dot(to_d, up)) / radius;
	float rr = dot(q, q);
	if (rr > 1.0) {
		return 0.0;
	}
	// Borda do disco suave (antialiasing do limbo).
	disk_mask = smoothstep(1.0, 0.93, rr);

	// --- Normal da esfera lunar no ponto visível -------------------------
	// q é a posição no disco ([-1,1]); z aponta para o observador.
	float nz = sqrt(max(0.0, 1.0 - rr));
	vec3 n = normalize(vec3(q.x, q.y, nz));

	// --- Direção do Sol no referencial da Lua ----------------------------
	// k = cos(2π·fase) = (1 - 2·iluminação): +1 = Lua nova (Sol atrás da Lua),
	// -1 = Lua cheia (Sol atrás do observador). A componente Z do Sol local é
	// portanto -k (z aponta para o observador).
	float k = cos(TAU * moon_phase);
	// Componente lateral: crescente ilumina à direita, minguante à esquerda.
	float side = (moon_phase < 0.5) ? 1.0 : -1.0;
	vec3 sun_local = normalize(vec3(side * sqrt(max(0.0, 1.0 - k * k)), 0.0, -k));
	// Inclina levemente o eixo de iluminação (evita terminador perfeitamente
	// vertical, que parece artificial).
	sun_local = normalize(sun_local + vec3(0.0, 0.10, 0.0));

	float ndl = dot(n, sun_local);
	// Terminador com penumbra pequena (a Lua não tem atmosfera: borda nítida).
	float lit = smoothstep(-0.03, 0.07, ndl);

	// --- Superfície: maria (manchas escuras) + crateras + limb -------------
	// Coordenadas de superfície "achatadas" para não esticar no limbo.
	vec2 surf = q * (0.65 + 0.35 * nz);
	float maria = fbm(surf * 1.9 + 4.0);
	float maria2 = fbm(surf * 4.3 + 9.0);
	// Maria: grandes regiões mais escuras (basaltos), com bordas suaves.
	float maria_mask = smoothstep(0.38, 0.70, maria * 0.75 + maria2 * 0.35);
	// Maria bem mais escuras que os highlands (contraste visível após tonemap).
	float albedo = mix(0.48, 1.0, 1.0 - maria_mask * 0.80);
	// Terreno claro (highlands) com variação fina.
	albedo *= mix(0.82, 1.0, fbm(surf * 11.0 + 2.0));

	if (celestial_detail > 0.35) {
		// Crateras em duas escalas (só no preset que liga o detalhe).
		float c1 = crater_field(surf, 5.0);
		float c2 = crater_field(surf * 1.7 + 13.0, 9.0);
		float crater = (c1 + c2 * 0.6);
		albedo *= 1.0 + crater * mix(0.12, 0.30, celestial_detail);
	}

	// Limb darkening: borda do disco levemente mais escura e fria.
	float limb = mix(0.62, 1.0, pow(nz, 0.55));

	return lit * albedo * limb;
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

	// --- Lua (disco com fase + halo discreto) ---------------------------
	vec3 mdir = normalize(moon_direction);
	float moon_above = smoothstep(-0.03, 0.05, mdir.y);
	float md = distance(d, mdir);
	float disk_mask = 0.0;
	float surf = moon_surface(d, disk_mask);
	float moon_disk = surf * disk_mask * moon_above * moon_brightness;
	// Halo lunar: bem mais discreto que o solar (a Lua não tem atmosfera densa,
	// mas há um leve espalhamento atmosférico da Terra).
	float moon_halo = exp(-md * 22.0) * 0.45 + exp(-md * 6.0) * 0.10;
	moon_halo *= moon_above * moon_brightness;
	// O disco NÃO deve estourar para branco puro: mantém a textura (maria,
	// crateras, limb) visível mesmo após o tonemap filmico + bloom. O brilho
	// do luar direcional (MoonLight) cuida da iluminação do cenário.
	col += moon_color * (moon_disk * 0.78 + moon_halo * 0.5);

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