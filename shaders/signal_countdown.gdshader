shader_type spatial;
// Mostrador do temporizador do semáforo (D8): dois dígitos de 7 segmentos
// desenhados como matriz de pontos de LED, como nos temporizadores reais.
//
// Um ShaderMaterial por GRUPO semafórico (criado pelo controlador): mudar o
// número é mudar o uniform `value` uma vez por segundo, para todas as cabeças
// do grupo. Só operações simples de fragmento (vale para Compatibility).

uniform int value = 0;
uniform vec4 digit_color : source_color = vec4(1.0, 0.15, 0.08, 1.0);
uniform bool lit = true;
uniform float emission_energy = 3.5;
// Tela escura e pontos apagados um pouco mais claros (lê como painel de LED).
uniform vec4 screen_color : source_color = vec4(0.045, 0.048, 0.055, 1.0);
uniform vec4 led_off_color : source_color = vec4(0.085, 0.088, 0.095, 1.0);
// Resolução da matriz de LED (pontos em X e Y na tela inteira).
uniform vec2 dots = vec2(32.0, 24.0);

// Segmentos ligados por dígito, bit 0 = a ... bit 6 = g.
//   a: topo, b: superior direito, c: inferior direito, d: base,
//   e: inferior esquerdo, f: superior esquerdo, g: meio.
const int DIGITS[10] = { 63, 6, 91, 79, 102, 109, 125, 7, 127, 111 };

float in_rect(vec2 p, vec4 r) {
	return step(r.x, p.x) * step(p.x, r.z) * step(r.y, p.y) * step(p.y, r.w);
}

// 1.0 se o ponto `p` (0..1 dentro da célula do dígito, y para cima) cai num
// segmento aceso do dígito `d`.
float digit_mask(vec2 p, int d) {
	if (p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) {
		return 0.0;
	}
	int bits = DIGITS[clamp(d, 0, 9)];
	float m = 0.0;
	m = max(m, float((bits >> 0) & 1) * in_rect(p, vec4(0.10, 0.85, 0.90, 1.00))); // a
	m = max(m, float((bits >> 1) & 1) * in_rect(p, vec4(0.80, 0.52, 1.00, 0.96))); // b
	m = max(m, float((bits >> 2) & 1) * in_rect(p, vec4(0.80, 0.04, 1.00, 0.48))); // c
	m = max(m, float((bits >> 3) & 1) * in_rect(p, vec4(0.10, 0.00, 0.90, 0.15))); // d
	m = max(m, float((bits >> 4) & 1) * in_rect(p, vec4(0.00, 0.04, 0.20, 0.48))); // e
	m = max(m, float((bits >> 5) & 1) * in_rect(p, vec4(0.00, 0.52, 0.20, 0.96))); // f
	m = max(m, float((bits >> 6) & 1) * in_rect(p, vec4(0.10, 0.43, 0.90, 0.57))); // g
	return m;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	// Amostra o dígito no CENTRO de cada ponto de LED: o número sai "pixelado"
	// em pontos, como no painel real.
	vec2 cell = floor(uv * dots);
	vec2 c = (cell + 0.5) / dots;
	vec2 f = fract(uv * dots) - 0.5;
	float led = 1.0 - smoothstep(0.28, 0.42, length(f));
	// De longe (ponto de LED com menos de ~2 px na tela) o pixel cairia no vão
	// entre os pontos e o número sumiria. Como o olho faz com o painel real,
	// os pontos se fundem num segmento cheio conforme encolhem.
	vec2 cells_per_px = fwidth(uv * dots);
	float far = smoothstep(0.3, 0.8, max(cells_per_px.x, cells_per_px.y));
	led = mix(led, 1.0, far);

	float on = 0.0;
	if (lit) {
		int v = clamp(value, 0, 99);
		int tens = v / 10;
		int ones = v - tens * 10;
		// Dígitos: dezenas em x 0.08..0.44, unidades em 0.56..0.92; y 0.12..0.88.
		on = max(digit_mask((c - vec2(0.08, 0.12)) / vec2(0.36, 0.76), tens),
				digit_mask((c - vec2(0.56, 0.12)) / vec2(0.36, 0.76), ones));
	}
	vec3 base = mix(screen_color.rgb, led_off_color.rgb, led);
	float glow = on * led;
	ALBEDO = mix(base, digit_color.rgb * 0.5, glow);
	EMISSION = digit_color.rgb * emission_energy * glow;
	ROUGHNESS = 0.45;
	SPECULAR = 0.4;
}
