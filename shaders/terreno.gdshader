// =====================================================================
// terreno.gdshader  —  Chão do mundo com 6 texturas misturadas (Módulo 14)
// ---------------------------------------------------------------------
// As texturas (Poly Haven, 1K) REPETEM pelo mundo (tiling nítido): a UV vem
// da posição no mundo (x, z), então nada fica esticado. Na rocha das
// encostas usa projeção "triplanar" (de 3 lados), que não estica em
// paredes íngremes.
// Quanto de cada textura vai em cada ponto vem da malha (Terreno.gd):
//   COLOR.r = areia (praias, deserto)   COLOR.g = rocha (encostas, alto)
//   COLOR.b = neve (tundra, picos)      COLOR.a = chão de floresta
//   UV2.x   = chão sombrio (Ilhas Sombrias)
//   o resto = grama (Planície da Toca)
// =====================================================================
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_grama : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_grama : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_areia : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_areia : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rocha : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_rocha : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_neve : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_neve : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_floresta : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_floresta : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sombrio : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_sombrio : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// metros que UMA repetição da textura cobre
uniform float metros_textura = 5.0;
uniform float forca_normal = 0.9;

varying vec3 pos_mundo;
varying vec3 normal_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = NORMAL;
	// tangentes para o normal map (u = +x, v = +z do mundo)
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x);
	BINORMAL = normalize(cross(TANGENT, NORMAL));
}

vec4 triplanar(sampler2D t, vec3 p, vec3 n, float escala) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return texture(t, p.zy * escala) * w.x + texture(t, p.xz * escala) * w.y + texture(t, p.xy * escala) * w.z;
}

void fragment() {
	float e = 1.0 / metros_textura;
	vec2 uv = pos_mundo.xz * e;
	// pesos
	float areia = COLOR.r;
	float rocha = COLOR.g;
	float neve = COLOR.b;
	float floresta = COLOR.a;
	float sombrio = UV2.x;
	float grama = clamp(1.0 - areia - rocha - neve - floresta - sombrio, 0.0, 1.0);
	float soma = grama + areia + rocha + neve + floresta + sombrio + 0.0001;

	// grama: a mesma textura em 2 escalas, uma girada, misturadas por manchas
	// grandes — esconde a "grade" de repetição
	vec2 uv_girada = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * pos_mundo.xz * e * 0.43;
	float mancha = smoothstep(0.25, 0.75, texture(tex_areia, pos_mundo.xz * 0.011).r);
	vec3 c_grama = mix(texture(tex_grama, uv).rgb, texture(tex_grama, uv_girada).rgb, 0.35 + 0.3 * mancha)
			* (0.85 + 0.25 * mancha) * vec3(0.8, 1.0, 0.68);   // mais verde (de longe parecia palha)
	vec3 c_areia = texture(tex_areia, uv * 0.8).rgb;
	vec3 c_rocha = triplanar(tex_rocha, pos_mundo, normal_mundo, e * 0.7).rgb;
	vec3 c_neve = texture(tex_neve, uv * 0.7).rgb;
	vec3 c_floresta = texture(tex_floresta, uv * 0.9).rgb;
	vec3 c_sombrio = texture(tex_sombrio, uv).rgb * 0.55;   // chão sombrio, mais escuro

	vec3 cor = (c_grama * grama + c_areia * areia + c_rocha * rocha + c_neve * neve
			+ c_floresta * floresta + c_sombrio * sombrio) / soma;

	vec3 n_grama = texture(nor_grama, uv).rgb;
	vec3 n_areia = texture(nor_areia, uv * 0.8).rgb;
	vec3 n_rocha = texture(nor_rocha, uv * 0.7).rgb;
	vec3 n_neve = texture(nor_neve, uv * 0.7).rgb;
	vec3 n_floresta = texture(nor_floresta, uv * 0.9).rgb;
	vec3 n_sombrio = texture(nor_sombrio, uv).rgb;
	vec3 nor = (n_grama * grama + n_areia * areia + n_rocha * rocha + n_neve * neve
			+ n_floresta * floresta + n_sombrio * sombrio) / soma;

	ALBEDO = cor;
	NORMAL_MAP = nor;
	NORMAL_MAP_DEPTH = forca_normal;
	ROUGHNESS = mix(0.95, 0.55, neve / soma);
	SPECULAR = 0.3;
}
