shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================================
// Fachada procedural de prédio urbano.
//
// Nenhuma textura de imagem: janelas, andares, peitoris e o térreo comercial
// são desenhados por matemática sobre a superfície. A variação por instância
// vem de INSTANCE_CUSTOM (tint RGB + razão de vidro), permitindo UM material
// compartilhado para centenas de prédios — poucos draw calls, essencial para
// o renderer Compatibility.
//
// As janelas usam WORLD_POSITION em metros, então não esticam quando o prédio
// é largo (o box é escalado por instância no MultiMesh).
// ============================================================================

uniform vec3 glass_color : source_color = vec3(0.09, 0.13, 0.18);
uniform vec3 lit_color : source_color = vec3(1.0, 0.86, 0.58);
uniform vec3 roof_color : source_color = vec3(0.30, 0.30, 0.31);
uniform float window_width : hint_range(0.5, 3.0) = 1.45;
uniform float floor_height : hint_range(2.2, 5.0) = 3.4;
uniform float ground_floor_height : hint_range(2.5, 6.0) = 4.2;
uniform float lit_ratio : hint_range(0.0, 1.0) = 0.20;
uniform float default_glass_ratio : hint_range(0.0, 1.0) = 0.25;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.35;
// Detalhes arquitetônicos (revisão gráfica):
//   pilaster_ratio — fração da largura ocupada por pilastras de canto
//   band_ratio     — espessura da faixa/laje entre andares
//   sill_depth     — intensidade da sombra do peitoril sob a janela
uniform float pilaster_ratio : hint_range(0.0, 0.30) = 0.055;
uniform float band_ratio : hint_range(0.0, 0.30) = 0.10;
uniform float sill_depth : hint_range(0.0, 1.0) = 0.55;
// Cor de tinta por MATERIAL (usada quando a fachada é geometria mesclada, e
// não um MultiMesh com INSTANCE_CUSTOM). Branco = neutro (comportamento antigo).
uniform vec3 albedo_tint : source_color = vec3(1.0);
// 0 = sem vitrine comercial no térreo (residencial); 1 = vitrine (comércio).
uniform float shop_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 inst;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	inst = INSTANCE_CUSTOM;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec3 n = normalize(world_normal);

	// Tinta da fachada por instância (se não vier, usa cinza neutro).
	// Tinta da fachada: INSTANCE_CUSTOM quando existir (MultiMesh); caso
	// contrário usa `albedo_tint` (geometria mesclada de material único).
	vec3 tint = inst.rgb;
	if (dot(tint, tint) < 0.01) {
		tint = albedo_tint;
		if (dot(tint, tint) < 0.01) {
			tint = vec3(0.62, 0.60, 0.56);
		}
	} else {
		tint *= albedo_tint;
	}
	float glass_ratio = inst.a > 0.001 ? inst.a : default_glass_ratio;

	// --- Cobertura / telhado ------------------------------------------------
	// Godot 4 não permite `return` em fragment(): a cobertura é tratada por
	// mistura (mix) em vez de saída antecipada.
	float is_roof = step(0.55, n.y);
	float grain = value_noise(world_pos.xz * 0.5);
	vec3 roof_albedo = roof_color * mix(0.85, 1.08, grain);

	// Coordenada horizontal contínua da face voltada ao observador.
	float horiz = abs(n.x) > abs(n.z) ? world_pos.z : world_pos.x;

	float ww = max(0.6, window_width);
	float fh = max(2.2, floor_height);
	float y = world_pos.y;

	// --- Grade de janelas ---------------------------------------------------
	vec2 cell = vec2(horiz / ww, y / fh);
	vec2 cell_id = floor(cell);
	vec2 cell_uv = fract(cell);

	float margin_x = 0.24;
	float margin_y = 0.24;
	float in_window = step(margin_x, cell_uv.x) * step(cell_uv.x, 1.0 - margin_x)
		* step(margin_y, cell_uv.y) * step(cell_uv.y, 1.0 - margin_y);

	// --- Detalhes de fachada ------------------------------------------------
	float is_ground = 1.0 - step(ground_floor_height, y);
	// Faixa/laje horizontal a cada andar (leitura de pavimentos empilhados).
	float band = (1.0 - step(band_ratio, cell_uv.y)) * (1.0 - is_ground);
	// Caixilho claro em volta da janela.
	float frame_x = step(margin_x - 0.055, cell_uv.x) * step(cell_uv.x, 1.0 - margin_x + 0.055)
		* step(margin_y - 0.045, cell_uv.y) * step(cell_uv.y, 1.0 - margin_y + 0.045);
	float frame = clamp(frame_x - in_window, 0.0, 1.0);
	// Peitoril: sombra projetada logo abaixo da janela.
	float sill = step(cell_uv.y, margin_y) * step(margin_y - 0.10, cell_uv.y);
	// Pilastras verticais (reforço estrutural aparente), a cada ~6 janelas.
	float pil = fract(horiz / max(2.5, ww * 6.0));
	float pilaster = (1.0 - step(pilaster_ratio, pil)) * (1.0 - step(pil, 1.0 - pilaster_ratio))
		* (1.0 - is_ground);
	// Parapeito no topo do prédio (borda sólida acima da última janela).
	float parapet = step(1.0 - 0.055, fract(y / (fh * 6.0)));

	// --- Térreo comercial ---------------------------------------------------
	float shop_u = fract(horiz / 3.4);
	float shop_v = y / ground_floor_height;
	float shop_window = step(0.07, shop_u) * step(shop_u, 0.93)
		* step(0.28, shop_v) * step(shop_v, 0.88) * shop_strength;
	// Toldo/letreiro acima da vitrine.
	float awning = step(0.86, shop_v) * step(shop_v, 0.95) * is_ground * shop_strength;

	// --- Variação por célula ------------------------------------------------
	float rnd = hash12(cell_id + vec2(tint.r * 91.0, tint.g * 57.0));
	float lit = step(1.0 - lit_ratio, rnd);
	float blind = step(0.78, hash12(cell_id.yx + 13.7));

	// --- Parede -------------------------------------------------------------
	float grime = value_noise(vec2(horiz, y) * 0.075);
	// Grão fino de reboco/pintura (quebra a superfície "de plástico").
	float stucco = value_noise(vec2(horiz, y) * 5.5) * 0.5
		+ value_noise(vec2(horiz, y) * 17.0) * 0.5;
	// 0.80: compensa a exposição do tonemap — fachadas de GTA SA não são brancas.
	vec3 wall = tint * 0.80 * mix(1.0 - grime_strength * 0.35, 1.0 + grime_strength * 0.18, grime);
	wall *= mix(0.90, 1.10, stucco);

	// --- Vidro --------------------------------------------------------------
	float glass_mask = max(in_window, is_ground * shop_window);
	// Torres envidraçadas: fachada quase toda de vidro.
	glass_mask = max(glass_mask, step(0.62, glass_ratio) * in_window);
	// Vidro não ocupa o térreo inteiro quando o prédio é residencial.
	glass_mask *= (1.0 - is_ground * step(glass_ratio, 0.35) * 0.65);

	vec3 glass = glass_color;
	glass = mix(glass, glass * 1.9 + vec3(0.04, 0.06, 0.09), clamp(cell_uv.y * 0.7 + 0.2, 0.0, 1.0));
	glass = mix(glass, vec3(0.16, 0.19, 0.23), blind * 0.45);
	glass = mix(glass, lit_color * 1.25, lit * 0.75);

	vec3 albedo = mix(wall, glass, glass_mask);
	// Caixilho claro em volta do vidro.
	albedo = mix(albedo, wall * 1.30, frame * 0.55 * (1.0 - is_ground));
	// Peitoril mais escuro sob cada janela (sombra de contato).
	albedo = mix(albedo, wall * 0.66, sill * sill_depth * (1.0 - is_ground));
	// Faixa/laje entre pavimentos.
	albedo = mix(albedo, wall * 0.82, band * 0.6);
	// Pilastras de canto mais claras (pedra/concreto aparente).
	albedo = mix(albedo, wall * 1.15, pilaster * 0.45);
	// Parapeito no topo.
	albedo = mix(albedo, wall * 0.92, parapet * 0.7);
	// Toldo escuro do comércio.
	albedo = mix(albedo, wall * 0.45, awning * 0.75);

	// Cobertura: substitui toda a fachada quando a normal aponta para cima.
	albedo = mix(albedo, roof_albedo, is_roof);

	ALBEDO = albedo;
	ROUGHNESS = mix(mix(0.93, 0.14, glass_mask), 0.95, is_roof);
	METALLIC = mix(mix(0.0, 0.6, glass_mask), 0.0, is_roof);
	SPECULAR = mix(mix(0.22, 0.65, glass_mask), 0.2, is_roof);

	// Micro-relevo (PBR): perturba a normal com ruído de estuco/concreto e com
	// a profundidade das juntas de janela/peitoril. Dá "grão" à fachada em vez
	// de superfície lisa de plástico. Custo: poucos hashes por pixel.
	float micro = value_noise(world_pos.xz * 3.7 + world_pos.y * 2.9) - 0.5;
	float micro2 = value_noise(world_pos.xy * 8.3 + world_pos.z * 5.1) - 0.5;
	vec3 nrm = world_normal;
	// Inclinação horizontal/vertical proporcional ao ruído e à moldura/sill.
	vec3 tX = normalize(vec3(nrm.z, 0.0, -nrm.x) + vec3(0.0001));
	vec3 tY = normalize(cross(nrm, tX));
	float bump = (micro * 0.55 + micro2 * 0.25)
		+ frame * 0.35 + sill * 0.25 + band * 0.30;
	nrm = normalize(nrm + tX * bump * 0.22 + tY * (micro2 * 0.10));
	NORMAL = nrm;

	// Janelas acesas emitem luz: substitui OmniLights (limite de 8 por mesh no
	// Compatibility) e mantém a cidade viva à noite sem custo de luz real.
	EMISSION = lit_color * (lit * glass_mask * 0.85 * (1.0 - is_roof));
}