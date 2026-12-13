// Casca das árvores (troncos e galhos), com o vento de tree_wind.gdshaderinc.
// As malhas de árvore ficam em espaço de mundo (MeshInstance sem transformação),
// então a posição do vértice já é a posição no mundo.
shader_type spatial;

#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D bark_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D palm_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D phoenix_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.74, 0.64, 0.54);
// Estipe de palmeira (UV2.y = 1): cinza-claro, como nas fotos de referência.
uniform vec3 palm_tint : source_color = vec3(0.78, 0.74, 0.68);
// Estipe da fênix (UV2.y = 2): losangos castanho-claros.
uniform vec3 phoenix_tint : source_color = vec3(0.92, 0.86, 0.78);

varying float v_palm;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += (vec4(tree_wind_offset(wpos, COLOR, TIME), 0.0) * MODEL_MATRIX).xyz;
	v_palm = UV2.y;
}

void fragment() {
	vec3 c = mix(texture(bark_tex, UV).rgb * tint, texture(palm_tex, UV).rgb * palm_tint,
		step(0.5, v_palm));
	ALBEDO = mix(c, texture(phoenix_tex, UV).rgb * phoenix_tint, step(1.5, v_palm));
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
}
