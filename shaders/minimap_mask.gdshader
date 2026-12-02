shader_type canvas_item;

// Máscara circular do minimapa, aplicada diretamente na TextureRect que exibe
// o SubViewport. Recorta o círculo, adiciona vinheta e um anel de borda.

uniform float radius_px = 110.0;
uniform float border_px = 5.0;
uniform vec4 border_color : source_color = vec4(0.10, 0.12, 0.15, 1.0);
uniform vec4 ring_color : source_color = vec4(0.85, 0.88, 0.92, 0.9);
uniform vec2 center_px = vec2(110.0, 110.0);

void fragment() {
	vec4 col = texture(TEXTURE, UV);

	// Distância em pixels até o centro do círculo.
	vec2 px = UV * radius_px * 2.0;
	float r = length(px - center_px);

	if (r > radius_px) {
		discard;
	}

	// Vinheta: escurece suavemente em direção à borda.
	float vignette = smoothstep(radius_px, radius_px * 0.55, r);
	col.rgb *= mix(0.74, 1.0, vignette);

	// Anel interno claro + borda escura.
	float ring = smoothstep(radius_px - border_px * 2.0, radius_px - border_px, r);
	col.rgb = mix(col.rgb, ring_color.rgb, ring * 0.5);
	float edge = smoothstep(radius_px - border_px, radius_px, r);
	col.rgb = mix(col.rgb, border_color.rgb, edge);

	COLOR = col;
}