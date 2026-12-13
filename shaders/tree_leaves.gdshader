// Folhas, flores e frondes das árvores: cartões com recorte por alfa (sem blending, com
// profundidade), dupla face e leve translucidez, com o vento de
// tree_wind.gdshaderinc.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D frond_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.30, 0.48, 0.23);
// Flores (UV2.x = 1 amarelo, 2 rosa); UV2.x = 0 usa `tint`.
uniform vec3 flower_yellow : source_color = vec3(1.0, 0.86, 0.14);
uniform vec3 flower_pink : source_color = vec3(1.0, 0.62, 0.84);
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.42;
uniform float translucency : hint_range(0.0, 1.0) = 0.32;

varying float v_expo;
varying vec2 v_sel;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += (vec4(tree_wind_offset(wpos, COLOR, TIME), 0.0) * MODEL_MATRIX).xyz;
	v_expo = COLOR.a;
	v_sel = UV2;
}

void fragment() {
	// UV2.y escolhe a textura (0 = cacho de folhas, 1 = fronde de palmeira).
	// As duas são amostradas sempre (derivadas do mipmap em fluxo uniforme).
	vec4 t = mix(texture(leaf_tex, UV), texture(frond_tex, UV), step(0.5, v_sel.y));
	vec3 tc = v_sel.x < 0.5 ? tint : (v_sel.x < 1.5 ? flower_yellow : flower_pink);
	// Miolo da copa mais escuro que a borda (oclusão barata, sem luz extra).
	// Flores escurecem menos e deixam passar mais luz (pétalas finas): o rosa
	// e o amarelo continuam vivos contra o sol, como nas fotos de referência.
	float is_flower = step(0.5, v_sel.x);
	float shade = mix(mix(0.58, 1.05, v_expo), mix(0.82, 1.12, v_expo), is_flower);
	ALBEDO = t.rgb * tc * shade;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 0.82;
	SPECULAR = 0.22;
	// Com cull desligado o Godot inverte a normal da face de trás; as normais
	// do cartão já apontam para fora da copa, então desfazemos a inversão.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	BACKLIGHT = ALBEDO * mix(translucency, 0.6, is_flower);
}
