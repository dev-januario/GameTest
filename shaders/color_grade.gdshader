shader_type canvas_item;
render_mode blend_disabled;

// ============================================================================
// Color grading cinematográfico — pós-processamento fullscreen.
//
// Roda DEPOIS do tonemap (lê o backbuffer) e aplica, em um único passe:
//   • exposição;
//   • SATURAÇÃO POR CANAL (vermelhos/verdes/azuis independentes, por peso de
//     matiz) + master de saturação;
//   • curva de contraste em S que preserva sombras e altas-luzes;
//   • balanço de branco (temperatura quente/frio + tint verde/magenta);
//   • split-toning (lift nas sombras / gain nas altas-luzes) para a estética
//     cinematográfica (sombras frias, luzes quentes);
//   • vinheta sutil.
//
// Todos os parâmetros vêm de uniforms controlados por `ColorGrade`/`
// AtmosphereController`, que os ajusta conforme HORA e CLIMA. Compatível com o
// renderer Compatibility (usa screen texture).
// ============================================================================

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

uniform float exposure = 1.0;
// Contraste 1 = neutro; >1 aumenta a separação tonal (curva em S suave).
uniform float contrast = 1.05;
// Master de saturação (1 = neutro, <1 dessatura).
uniform float saturation_master = 0.92;
// Saturação por canal (1 = neutro).
uniform float sat_red = 1.0;
uniform float sat_green = 1.0;
uniform float sat_blue = 1.0;
// Balanço de branco: + = quente (mais R, menos B); - = frio.
uniform float temperature = 0.0;
// Tint: + = magenta (mais R+B), - = verde.
uniform float tint = 0.0;
// Split-toning: cor multiplicada nas sombras (lift) e nas altas-luzes (gain).
uniform vec3 shadow_tint : source_color = vec3(1.0);
uniform vec3 highlight_tint : source_color = vec3(1.0);
// Intensidade do split-toning (0..1).
uniform float split_amount = 0.35;
// Vinheta (0 = desligada).
uniform float vignette = 0.18;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;

	// 1) Exposição.
	c *= exposure;

	// 2) Balanço de branco (temperatura + tint).
	c.r *= 1.0 + temperature * 0.12;
	c.b *= 1.0 - temperature * 0.12;
	c.g *= 1.0 - tint * 0.10;
	c.r *= 1.0 + tint * 0.05;
	c.b *= 1.0 + tint * 0.05;

	// 3) Saturação POR CANAL por peso de matiz dominante.
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float chroma = mx - mn;
	// Peso de cada canal "puro" (quanto ele excede os outros).
	float rW = max(0.0, c.r - max(c.g, c.b));
	float gW = max(0.0, c.g - max(c.r, c.b));
	float bW = max(0.0, c.b - max(c.r, c.g));
	float wsum = rW + gW + bW + 1e-4;
	float chan_sat = (rW * sat_red + gW * sat_green + bW * sat_blue) / wsum;
	// Cinza de luminância (preserva brilho percebido).
	float l = dot(c, LUMA);
	vec3 gray = vec3(l);
	// Saturação efetiva: canal (por matiz) × master.
	float s = chan_sat * saturation_master;
	c = mix(gray, c, clamp(s, 0.0, 2.0));

	// 4) Contraste em S suave (preserva 0 e 1; afeta só o miolo).
	//    S(x) = x + k*x*(1-x)*(2x-1), com k = (contrast-1)*2.
	float k = clamp((contrast - 1.0) * 2.0, -1.0, 1.5);
	vec3 x = clamp(c, 0.0, 1.0);
	vec3 sc = x + k * x * (1.0 - x) * (2.0 * x - 1.0);
	// Fora de [0,1] (HDR residual) mantém linear para não cortar altas-luzes.
	c = mix(c, sc, step(0.0, c.r) * step(c.r, 1.0) * step(0.0, c.g)
		* step(c.g, 1.0) * step(0.0, c.b) * step(c.b, 1.0));

	// 5) Split-toning por luminância (sombras ← lift, luzes ← gain).
	float lum2 = clamp(dot(c, LUMA), 0.0, 1.0);
	float shadow_w = (1.0 - lum2) * (1.0 - lum2);
	float high_w = lum2 * lum2;
	vec3 toned = c;
	toned *= mix(vec3(1.0), shadow_tint, shadow_w * split_amount);
	toned *= mix(vec3(1.0), highlight_tint, high_w * split_amount);
	c = toned;

	// 6) Vinheta radial sutil.
	if (vignette > 0.001) {
		vec2 d = SCREEN_UV - vec2(0.5);
		float v = 1.0 - dot(d, d) * vignette * 2.2;
		c *= clamp(v, 0.0, 1.0);
	}

	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}