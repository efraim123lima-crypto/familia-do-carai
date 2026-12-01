// =====================================================================
// fogo_raposa.gdshader  —  Chama do Fogo de Raposa (Kitsune-bi)
// ---------------------------------------------------------------------
// Vai num QuadMesh. Sempre de frente para a câmera (billboard), soma luz
// (blend_add) e não recebe sombra/luz (unshaded).
// Forma: uma "gota" de fogo; o ruído (FastNoiseLite) sobe pelo eixo Y e
// recorta línguas de fogo que mudam o tempo todo.
// Cor: núcleo branco HDR (passa de 1.0 = brilha com o glow) e bordas na
// cor_fogo (azul espectral, roxo sombrio, dourado...).
// =====================================================================
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 cor_fogo : source_color = vec4(0.25, 0.65, 1.0, 1.0);
uniform vec3 cor_nucleo = vec3(4.0, 5.0, 6.0);
uniform sampler2D ruido : repeat_enable, filter_linear;
uniform float velocidade = 1.4;      // quão rápido as línguas sobem
uniform float intensidade = 1.0;     // brilho geral (0 = apagada)
uniform float semente = 0.0;         // cada chama tremula diferente

void vertex() {
	// billboard que mantém a escala do nó
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	// p.x: -0.5..0.5 (centro = 0) | p.y: 0 embaixo .. 1 em cima
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float t = TIME * velocidade;
	float n1 = texture(ruido, vec2(UV.x * 1.1 + semente, UV.y * 0.9 + t)).r;
	float n2 = texture(ruido, vec2(UV.x * 2.4 - semente, UV.y * 1.8 + t * 1.7)).r;
	float n = n1 * 0.6 + n2 * 0.4;

	// gota: larga embaixo, afina até a ponta; o ruído entorta para os lados
	float largura = mix(0.34, 0.02, smoothstep(0.22, 0.98, p.y));
	float x = p.x + (n - 0.5) * 0.30 * p.y;
	float d = abs(x) / max(largura, 0.001);
	float base = smoothstep(0.02, 0.22, p.y);
	float forma = (1.0 - smoothstep(0.55, 1.0, d)) * base;
	// línguas: o ruído "come" a chama, mais forte perto da ponta
	forma *= smoothstep(0.0, 0.3, n - p.y * 0.75 + 0.42);

	// núcleo branco no meio e embaixo
	float nucleo = (1.0 - smoothstep(0.0, 0.5, d)) * (1.0 - smoothstep(0.18, 0.62, p.y));
	vec3 cor = mix(cor_fogo.rgb * 2.2, cor_nucleo, nucleo);

	ALBEDO = cor * intensidade;
	ALPHA = clamp(forma, 0.0, 1.0) * clamp(intensidade, 0.0, 1.0);
}
