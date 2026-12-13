shader_type spatial;

// Camadas planas do mundo simplificado do minimapa (terra, quadras, praças,
// água, vias, rota, halo do jogador).
//
// - Sem luz, sem sombra: a cor é exatamente a da paleta (MapStyle).
// - Sem teste de profundidade: as camadas são todas planas no chão e a ordem
//   de desenho vem do render_priority do material (contorno < preenchimento <
//   rota < halo), como um mapa em camadas. Nada de z-fighting.
// - Esmaecimento por distância à câmera: o chão longe (topo do minimapa
//   inclinado) se dissolve na cor de fundo, formando um "horizonte" suave.

render_mode unshaded, shadows_disabled, cull_disabled, depth_test_disabled,
	depth_draw_never, blend_mix;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 fade_color : source_color = vec4(0.949, 0.953, 0.961, 1.0);
uniform float fade_start = 100000.0;
uniform float fade_end = 200000.0;

void fragment() {
	// VERTEX está no espaço da câmera: o comprimento é a distância até ela.
	float f = smoothstep(fade_start, fade_end, length(VERTEX));
	ALBEDO = mix(albedo.rgb, fade_color.rgb, f);
	ALPHA = albedo.a;
}
