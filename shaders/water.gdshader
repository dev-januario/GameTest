shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Água do mar e do rio. Ondas e espuma são geradas por matemática (sem
// texturas), com reflexo especular barato. Funciona no renderer Compatibility.

uniform vec3 shallow_color : source_color = vec3(0.16, 0.48, 0.58);
uniform vec3 deep_color : source_color = vec3(0.04, 0.16, 0.30);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float wave_speed = 0.55;
uniform float wave_scale = 0.06;
uniform float foam_strength : hint_range(0.0, 1.0) = 0.45;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Deslocamento vertical das ondas (leve, para não afetar a colisão).
	float w = sin(world_pos.x * wave_scale + TIME * wave_speed)
		+ sin(world_pos.z * wave_scale * 1.37 + TIME * wave_speed * 0.8);
	VERTEX.y += w * 0.06;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	// Ondulação fina para variar o tom da superfície.
	float ripple = sin(world_pos.x * 0.35 + TIME * 0.9)
		* sin(world_pos.z * 0.28 - TIME * 0.7);
	vec3 water = mix(deep_color, shallow_color, ripple * 0.5 + 0.5);

	// Espuma: faixas claras que se movem lentamente.
	float foam_band = sin(world_pos.x * 0.12 + world_pos.z * 0.09 + TIME * 0.35);
	float foam = smoothstep(0.86, 0.99, foam_band) * foam_strength;
	water = mix(water, foam_color, foam * 0.55);

	ALBEDO = water;
	// Brilho contido: em LDR (Compatibility) um especular alto "estoura" a
	// água para branco puro. Rugosidade maior mantém o mar azul e legível.
	ROUGHNESS = mix(0.34, 0.62, foam);
	METALLIC = 0.08;
	SPECULAR = 0.32;
	ALPHA = opacity;
}