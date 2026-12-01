// =====================================================================
// agua.gdshader  —  Mar e riachos (Módulo 14)
// ---------------------------------------------------------------------
// Um plano grande no nível do mar (Terreno.NIVEL_MAR):
//   - ondas: o plano sobe e desce (vertex) e duas texturas de ruído
//     andando em direções diferentes fazem as ondinhas (normal map)
//   - reflexo: superfície lisa e brilhante (pouca rugosidade) reflete o céu
//   - margens rasas: compara a profundidade da água com o fundo (textura de
//     profundidade da tela) — onde é raso fica transparente, claro e com
//     espuma; onde é fundo fica azul-escuro
// =====================================================================
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D profundidade : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D ondas_a : hint_normal, repeat_enable;
uniform sampler2D ondas_b : hint_normal, repeat_enable;

uniform vec3 cor_rasa : source_color = vec3(0.25, 0.62, 0.62);
uniform vec3 cor_funda : source_color = vec3(0.03, 0.17, 0.3);
uniform vec3 cor_espuma : source_color = vec3(0.92, 0.96, 0.98);
uniform float altura_ondas = 0.07;
uniform float velocidade = 0.6;
uniform float profundidade_cor = 4.0;    // metros até ficar "azul-escuro"

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * velocidade;
	float onda = sin(pos_mundo.x * 0.35 + t * 1.3) * 0.6 + sin(pos_mundo.z * 0.27 - t) * 0.4
			+ sin((pos_mundo.x + pos_mundo.z) * 0.8 + t * 2.1) * 0.25;
	VERTEX.y += onda * altura_ondas;
}

void fragment() {
	float t = TIME * velocidade;
	vec3 na = texture(ondas_a, pos_mundo.xz * 0.06 + vec2(t * 0.02, t * 0.013)).rgb;
	vec3 nb = texture(ondas_b, pos_mundo.xz * 0.11 - vec2(t * 0.017, -t * 0.021)).rgb;
	NORMAL_MAP = normalize(na + nb - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;

	// profundidade: distância entre a superfície da água e o fundo atrás dela
	float d = texture(profundidade, SCREEN_UV).r;
	vec4 fundo = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	fundo.xyz /= fundo.w;
	float agua = clamp((VERTEX.z - fundo.z), 0.0, 100.0);   // metros de água na frente do fundo

	float fundura = clamp(agua / profundidade_cor, 0.0, 1.0);
	vec3 cor = mix(cor_rasa, cor_funda, fundura);
	// um pouco do que está embaixo (refração) nas partes rasas
	vec3 embaixo = texture(tela, SCREEN_UV + (na.xy - 0.5) * 0.015).rgb;
	cor = mix(embaixo * vec3(0.7, 0.9, 0.9), cor, clamp(agua * 0.8 + 0.25, 0.0, 1.0));
	// espuma na beirinha
	float espuma = 1.0 - smoothstep(0.0, 0.35, agua);
	espuma *= 0.6 + 0.4 * sin(pos_mundo.x * 3.0 + pos_mundo.z * 2.0 + t * 3.0);
	cor = mix(cor, cor_espuma, clamp(espuma, 0.0, 1.0) * 0.7);

	ALBEDO = cor;
	ALPHA = clamp(agua * 1.6 + 0.15, 0.0, 0.94);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
