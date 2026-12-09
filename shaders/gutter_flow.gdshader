shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Escoamento da SARJETA durante a chuva.
//
// Desenha uma pelicula fina de agua corrente sobre o pano de sarjeta. O fluxo
// corre AO LONGO da guia em direcao a boca de lobo mais proxima, de modo que a
// agua parece convergir para a captacao em vez de simplesmente "molhar tudo".
//
// Efeito puro de TELA: nao simula hidraulica nem altera colisao. Desligado
// quando a superficie seca (wetness -> 0).

// 0..1 - quanto molhado esta (vem do AtmosphereController).
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
// Direcao do fluxo no plano XZ (unitaria, aponta guia abaixo).
uniform vec2 flow_dir = vec2(0.0, 1.0);
// Posicao (XZ) da boca de lobo mais proxima, para onde a agua converge.
uniform vec2 drain_pos = vec2(0.0, 0.0);
// Comprimento (m) do trecho de sarjeta representado por esta malha.
uniform float run_length = 20.0;
// Cor da pelicula (levemente azulada, como agua sobre concreto).
uniform vec3 water_tint : source_color = vec3(0.62, 0.70, 0.78);
// Intensidade maxima da pelicula.
uniform float film_strength : hint_range(0.0, 1.0) = 0.35;
// Escala das estrias de correnteza ao longo do fluxo.
uniform float streak_scale = 3.0;
// Velocidade aparente da correnteza.
uniform float flow_speed = 1.6;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wetness <= 0.001) {
		discard;
	}
	vec2 rel = world_pos.xz - drain_pos;
	float along = dot(world_pos.xz, normalize(flow_dir));
	float to_drain = length(rel);
	// Quanto mais perto da boca, mais "puxada" a agua (convergencia).
	float pull = 1.0 - clamp(to_drain / max(run_length, 0.001), 0.0, 1.0);

	// Estrias que deslizam guia abaixo, acelerando perto da captacao.
	float scroll = TIME * flow_speed * (0.6 + 0.9 * pull);
	float s = vnoise(vec2(along * streak_scale - scroll, world_pos.x * 2.2));
	s *= 0.65 + 0.35 * vnoise(vec2(along * streak_scale * 2.7 - scroll * 1.7,
		world_pos.z * 3.1));

	// A pelicula e mais espessa (mais visivel) perto da captacao.
	float body = mix(0.25, 1.0, pull);
	float alpha = wetness * film_strength * body * (0.45 + 0.55 * s);

	vec3 col = water_tint * (0.85 + 0.5 * s);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.9);
	EMISSION = water_tint * alpha * 0.25;
}