// Vento das árvores (change `improve-urban-trees`, D4).
//
// O balanço é todo calculado aqui, no vertex shader: a CPU só escreve o uniform
// `wind` quando o clima muda. Cada vértice traz em COLOR:
//   r = peso de balanço × altura da árvore / WIND_COLOR_SCALE (0 na base)
//   g = fase da árvore (0..1) — árvores vizinhas não balançam juntas
//   b = peso de tremor (folhas > 0, casca = 0)
// As constantes abaixo têm cópia em `TreeGenerator` (max_offset), usada pelos
// testes. Mudou aqui, mude lá.

uniform float wind : hint_range(0.0, 1.0) = 0.12;
uniform vec2 wind_dir = vec2(0.8, 0.6);

const float WIND_BREEZE = 0.028;
const float WIND_STORM = 0.20;
const float WIND_REF_HEIGHT = 9.0;
const float WIND_COLOR_SCALE = 14.0;
const float WIND_SWAY_CAP = 1.25;
const float WIND_SIDE = 0.25;
const float WIND_FLUTTER_CALM = 0.006;
const float WIND_FLUTTER_STORM = 0.03;
const float WIND_CALM = 0.1;
const float WIND_FULL = 0.8;

// Deslocamento em espaço de MUNDO do vértice `wpos` com cor `col`.
vec3 tree_wind_offset(vec3 wpos, vec4 col, float t) {
	float k = clamp((wind - WIND_CALM) / (WIND_FULL - WIND_CALM), 0.0, 1.0);
	float sway = min(col.r * WIND_COLOR_SCALE / WIND_REF_HEIGHT, WIND_SWAY_CAP);
	float amp = sway * mix(WIND_BREEZE, WIND_STORM, k);
	float ph = col.g * 6.2831853;
	// Duas frequências não múltiplas (~0,30 e ~0,47 Hz): o balanço não se repete
	// de forma mecânica. A soma dos pesos é 1, então |s| <= 1.
	float s = 0.65 * sin(t * 1.9 + ph) + 0.35 * sin(t * 2.95 + ph * 1.7);
	float side = sin(t * 1.3 + ph * 2.3);
	vec2 d = normalize(wind_dir);
	vec2 perp = vec2(-d.y, d.x);
	vec2 h = d * (s * amp) + perp * (side * amp * WIND_SIDE);
	vec3 off = vec3(h.x, 0.0, h.y);
	// Tremor das folhas, por vértice (posição entra na fase).
	float flutter = col.b * mix(WIND_FLUTTER_CALM, WIND_FLUTTER_STORM, k);
	float f = sin(t * 9.0 + ph * 5.0 + dot(wpos, vec3(3.1, 2.3, 2.7)));
	off += vec3(0.6, 1.0, -0.4) * (f * flutter);
	return off;
}
