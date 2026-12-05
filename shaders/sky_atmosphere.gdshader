shader_type sky;
render_mode disable_fog;

// ============================================================================
// Céu atmosférico procedural — MyGameMyLife (renderer Compatibility / OpenGL).
//
// Desenha TUDO em um único shader de céu, sem texturas:
//   • gradiente de céu que acompanha a elevação do Sol (dia / crepúsculo / noite);
//   • disco solar com halo quente e "glow" lateral no nascer/pôr;
//   • Lua com FASES reais (iluminação calculada pela geometria Sol–Lua),
//     crateras sutis e halo atmosférico discreto;
//   • campo de estrelas em duas camadas (brilho e cintilação variáveis);
//   • Via Láctea sutil (banda galáctica modulada por ruído);
//   • NUVENS PROCEDURAIS em duas camadas com movimento independente, formatos
//     e densidades variáveis, iluminação coerente com o Sol;
//   • escurecimento/relâmpago para tempestades.
//
// Todos os parâmetros vêm de uniforms controlados por `AtmosphereController`
// (GDScript). O shader NÃO usa TIME: a animação das nuvens é feita por
// `cloud_time`, avançado pelo controlador — assim podemos pausar e testar.
//
// Custo: FBM de 4 oitavas apenas acima do horizonte; nada é calculado abaixo
// dele além do gradiente. Pensado para rodar a 60 FPS em GPU integrada.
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

// --- Estrelas / Via Láctea -----------------------------------------------
uniform float star_intensity = 0.0;
uniform float milky_way_strength = 0.0;

// --- Nuvens ---------------------------------------------------------------
uniform float cloud_coverage = 0.25;
uniform float cloud_density = 0.5;
uniform float cloud_speed = 0.02;
uniform float cloud_time = 0.0;
uniform float storminess = 0.0;

// --- Paletas (controladas pelo horário) ----------------------------------
uniform vec3 day_zenith : source_color = vec3(0.16, 0.36, 0.66);
uniform vec3 day_horizon : source_color = vec3(0.66, 0.76, 0.86);
uniform vec3 night_zenith : source_color = vec3(0.090, 0.115, 0.230);
uniform vec3 night_horizon : source_color = vec3(0.150, 0.175, 0.300);
uniform vec3 sunset_color : source_color = vec3(0.95, 0.45, 0.20);
uniform vec3 ground_color : source_color = vec3(0.045, 0.055, 0.070);

// --- Relâmpago (0..1, decai no controlador) ------------------------------
uniform float flash = 0.0;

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
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// FBM de 4 oitavas — barato o suficiente para o Compatibility.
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

// ============================================================ Lua ==========

// Cor/iluminação da superfície lunar para a direção de visão `d`.
// A FASE é calculada analiticamente (terminador elíptico), o que garante as
// oito fases visuais corretas (nova → crescente → cheia → minguante) sem
// depender de texturas. `disk_mask` recebe a cobertura do disco (0..1).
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

	float radius = 0.052; // raio angular da Lua (um pouco maior que o real)
	vec2 q = vec2(dot(to_d, right), dot(to_d, up)) / radius;
	float rr = dot(q, q);
	if (rr > 1.0) {
		return 0.0;
	}
	disk_mask = smoothstep(1.0, 0.90, rr);

	// --- Terminador elíptico (fase) ------------------------------------
	// k = cos(2π·fase): +1 nova, 0 quarto, -1 cheia.
	float k = cos(TAU * moon_phase);
	// Crescente ilumina à direita; minguante à esquerda.
	float x = (moon_phase < 0.5) ? q.x : -q.x;
	float term = k * sqrt(max(0.0, 1.0 - q.y * q.y));
	float lit = smoothstep(term - 0.03, term + 0.03, x);

	// Crateras/maria sutis (ruído em coordenadas da superfície).
	float maria = fbm(q * 2.6 + 4.0);
	float crater = fbm(q * 9.0 + 11.0);
	float albedo = mix(0.62, 1.0, maria) * mix(0.88, 1.0, crater);

	// Borda do disco levemente mais escura (limb darkening).
	float limb = mix(0.75, 1.0, disk_mask);

	return lit * albedo * limb;
}

// ============================================================ Estrelas =====

float star_layer(vec3 d, float scale, float threshold) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float h = hash13(cell);
	// Só as células que passam do limiar têm estrela (densidade controlada).
	if (h < threshold) {
		return 0.0;
	}
	// Posição da estrela dentro da célula (0..1) — comparada com a posição do
	// raio dentro da MESMA célula. Técnica clássica de starfield: cada direção
	// de visão cai em uma célula e vê a estrela se estiver perto do ponto.
	vec3 star_pos = vec3(hash13(cell + 1.7), hash13(cell + 7.3), hash13(cell + 13.9));
	float dist = length(f - star_pos);
	// Tamanho angular da estrela (menor com escala maior).
	float point = smoothstep(0.16, 0.0, dist);
	// Cintilação e variação de brilho por estrela.
	float twinkle = 0.7 + 0.3 * sin(cloud_time * 2.2 + h * 63.0);
	return point * twinkle * (0.45 + 0.55 * hash13(cell + 3.1));
}

// ============================================================ Céu ==========

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = d.y;

	// Fatores de horário.
	float day = clamp(day_factor, 0.0, 1.0);
	float night = 1.0 - day;
	float sun_h = normalize(sun_direction).y;
	// Quanto o Sol está baixo (crepúsculo) — 1 no horizonte, 0 no zênite.
	float twilight = 1.0 - smoothstep(0.0, 0.32, abs(sun_h));

	// --- Gradiente base --------------------------------------------------
	float t = pow(clamp(up, 0.0, 1.0), 0.42);
	vec3 zenith = mix(night_zenith, day_zenith, day);
	vec3 horizon = mix(night_horizon, day_horizon, day);
	vec3 col = mix(horizon, zenith, t);

	// Aquecimento do horizonte no lado do Sol (nascer/pôr).
	vec2 flat_d = normalize(vec2(d.x, d.z) + vec2(1e-4));
	vec2 flat_s = normalize(vec2(normalize(sun_direction).x, normalize(sun_direction).z) + vec2(1e-4));
	float az = 0.5 + 0.5 * dot(flat_d, flat_s);
	float low_band = 1.0 - smoothstep(0.0, 0.30, abs(up));
	col = mix(col, sunset_color, twilight * az * low_band * 1.15);
	// Faixa dourada extra junto ao horizonte, bem baixa.
	float gold = (1.0 - smoothstep(0.0, 0.12, abs(up))) * twilight * az;
	col += sunset_color * gold * 0.25;

	// Abaixo do horizonte: escurece para o "chão".
	col = mix(col, ground_color, smoothstep(0.02, -0.18, up));

	// --- Estrelas e Via Láctea (só de noite, céu acima) ------------------
	float night_sky = night * smoothstep(-0.02, 0.12, up);
	if (night_sky > 0.001) {
		vec3 sdir = d;
		// Três camadas: poucas estrelas grandes/brilhantes + muitas pequenas.
		float s1 = star_layer(sdir, 90.0, 0.90);
		float s2 = star_layer(sdir, 200.0, 0.94);
		float s3 = star_layer(sdir, 420.0, 0.965);
		float stars = (s1 * 1.0 + s2 * 0.75 + s3 * 0.55) * star_intensity * night_sky;
		// HDR moderado: pontos nítidos sobrevivem ao tonemap ACES sem virar névoa.
		stars *= 2.4;

		// Banda da Via Láctea (plano galáctico inclinado).
		vec3 galactic = normalize(vec3(0.32, 0.48, 0.82));
		float band_axis = dot(sdir, galactic);
		float band = exp(-pow(band_axis / 0.17, 2.0));
		float mw_noise = fbm(vec2(sdir.x, sdir.z) * 3.2 + sdir.y * 1.7);
		float mw = band * mw_noise * milky_way_strength * night_sky;

		col += vec3(0.85, 0.90, 1.0) * stars;
		col += vec3(0.42, 0.48, 0.78) * mw * 0.30;
	}

	// --- Sol (disco + halo) ---------------------------------------------
	vec3 s = normalize(sun_direction);
	float sd = distance(d, s);
	float sun_above = smoothstep(-0.06, 0.03, sun_h);
	float sun_disk = smoothstep(0.028, 0.016, sd) * sun_above * sun_visibility;
	float sun_glow = pow(max(0.0, 1.0 - sd * 1.35), 6.0) * sun_above;
	col += sun_color * (sun_disk * 2.4 + sun_glow * 0.45 * sun_visibility);

	// --- Lua (disco com fase + halo) ------------------------------------
	vec3 mdir = normalize(moon_direction);
	float moon_above = smoothstep(-0.03, 0.05, mdir.y);
	float md = distance(d, mdir);
	float disk_mask = 0.0;
	float surf = moon_surface(d, disk_mask);
	float moon_disk = surf * disk_mask * moon_above * moon_brightness;
	float halo = pow(max(0.0, 1.0 - md * 1.15), 9.0) * moon_above * moon_brightness;
	// HDR: o disco da Lua deve sobreviver ao tonemap ACES e brilhar de verdade.
	col += moon_color * (moon_disk * 3.2 + halo * 0.55);

	// --- Nuvens procedurais (duas camadas) ------------------------------
	if (up > -0.05) {
		// Projeção CILÍNDRICA: mapeia a direção para uma "cúpula" contínua em
		// todo o céu (sem colapsar no zênite como a projeção planar). O vento
		// desloca a amostragem, então as nuvens se movem de verdade.
		float azim = atan(d.z, d.x);
		float elev = asin(clamp(up, -1.0, 1.0));
		// Domo: azimute → x, elevação comprimida → y.
		vec2 dome = vec2(azim * 1.4, elev * 2.2);

		vec2 wind1 = vec2(cloud_time * cloud_speed, cloud_time * cloud_speed * 0.12);
		vec2 wind2 = vec2(-cloud_time * cloud_speed * 1.3, cloud_time * cloud_speed * 0.35);
		float n1 = fbm(dome * 0.9 + wind1);
		float n2 = fbm(dome * 2.1 + wind2);
		// Mistura das camadas: base ampla (stratus/cumulus) + detalhe.
		float shape = mix(n1, n2, 0.4);

		float cov = clamp(cloud_coverage, 0.0, 1.0);
		float thr = mix(1.02, 0.02, cov);
		float c = smoothstep(thr, thr + 0.18, shape);
		c *= mix(0.55, 1.0, clamp(cloud_density, 0.0, 1.0));

		// Esmaece nuvens junto ao horizonte (profundidade/atmosfera).
		float hfade = smoothstep(-0.05, 0.10, up);
		c *= hfade;

		// Iluminação das nuvens coerente com o Sol.
		float sun_side = clamp(dot(d, s), 0.0, 1.0);
		vec3 cloud_lit = mix(vec3(0.045, 0.055, 0.090), vec3(0.97, 0.98, 1.0), day);
		cloud_lit = mix(cloud_lit, sunset_color * 1.15, twilight * 0.85);
		// Bordas voltadas ao Sol ficam mais quentes/brilhantes.
		cloud_lit += sunset_color * pow(sun_side, 3.0) * twilight * 0.6;
		// Tempestade: nuvens carregadas e escuras.
		cloud_lit = mix(cloud_lit, vec3(0.10, 0.11, 0.13), clamp(storminess, 0.0, 1.0) * 0.8);

		// Sombreado interno (base da nuvem mais escura que o topo).
		vec3 cloud_shadow = cloud_lit * mix(0.42, 0.70, day);
		vec3 cloud_col = mix(cloud_shadow, cloud_lit, smoothstep(thr, thr + 0.35, shape));
		// Relâmpago ilumina a nuvem de dentro.
		cloud_col += vec3(0.7, 0.75, 0.95) * flash * (0.3 + c * 0.7);

		// Composição: nuvens cobrem céu, estrelas e astros.
		float occ = c * 0.96;
		col = mix(col, cloud_col, occ);
	}

	// Relâmpago no céu aberto (clareia o fundo durante o flash).
	col += vec3(0.55, 0.60, 0.80) * flash * 0.35;

	COLOR = col;
}