// =====================================================================
// fisica_secundaria.gdshader — balanço elástico por REGIÃO da malha
// ---------------------------------------------------------------------
// Os modelos não têm ossos de cauda/orelhas/cabelo, então o balanço é
// feito aqui, movendo os vértices de cada região. Quem calcula "quanto"
// e "para onde" cada região balança é o script FisicaSecundaria.gd,
// que manda os valores para cá todo quadro (os "uniforms").
//
// Cada região tem:
//   ancora       -> ponto onde a parte "nasce" (base da cauda, topo da cabeça...)
//   eixo         -> direção da base para a ponta
//   comprimento  -> distância da base até a ponta
//   raio         -> tamanho da bolha que delimita a região
//   curva        -> 1 = ponta e meio balançam igual; >1 = só a ponta balança muito
//   deslocamento -> quanto mover a PONTA agora (vem da "mola" do script)
//
// O peso de cada vértice é: (está dentro da bolha?) x (quão longe da base está)^curva
// Assim a base fica presa no corpo e a ponta se move mais — parece elástico.
// =====================================================================
shader_type spatial;

#define MAX_REGIOES 4

// ---------- Aparência (copiada do material original do modelo) ----------
uniform vec4 cor_albedo : source_color = vec4(1.0);
uniform sampler2D textura_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool usar_textura = false;
uniform sampler2D textura_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool usar_normal = false;
uniform float forca_normal = 1.0;
uniform float rugosidade : hint_range(0.0, 1.0) = 0.8;
uniform float metalico : hint_range(0.0, 1.0) = 0.0;
// Textura "rm" do Tripo (padrão glTF): canal VERDE = rugosidade, canal AZUL = metal
uniform sampler2D textura_rm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool usar_rm = false;
// Pelo não é metal: limita o metal da textura (senão o modelo fica escuro/espelhado de dia)
uniform float metal_maximo : hint_range(0.0, 1.0) = 0.1;
uniform float rugosidade_minima : hint_range(0.0, 1.0) = 0.45;
// Multiplica a cor da textura (1 = original; >1 mais claro)
uniform float brilho_textura = 1.0;
// Tom do pelo (variação genética do filhote): 0 = textura original, 1 = totalmente tingida
uniform vec4 tom_pelo : source_color = vec4(1.0);
uniform float forca_tom : hint_range(0.0, 1.0) = 0.0;

// ---------- Regiões de balanço (preenchidas pelo script) ----------
uniform vec3 ancora[MAX_REGIOES];
uniform vec3 eixo[MAX_REGIOES];
uniform float comprimento[MAX_REGIOES];
uniform float raio[MAX_REGIOES];
uniform float curva[MAX_REGIOES];
uniform vec3 deslocamento[MAX_REGIOES];

// Liga no Inspetor do script para ver as regiões pintadas de rosa (ajuda a acertar o lugar)
uniform bool mostrar_regioes = false;
// Desligado quando o modelo tem ossos com mola (SpringBoneSimulator3D):
// aí NENHUM vértice é deslocado pelo shader (só cor, textura e luz).
uniform bool deformar = true;

varying float peso_visivel;


void vertex() {
	// VERTEX já vem com a animação do esqueleto aplicada (espaço da malha)
	vec3 total = vec3(0.0);
	float maior_peso = 0.0;
	peso_visivel = 0.0;
	for (int i = 0; i < MAX_REGIOES && deformar; i++) {
		if (raio[i] < 0.001) {
			continue;   // região desligada
		}
		vec3 d = VERTEX - ancora[i];
		// 1) Está dentro da bolha? (borda suave para não "rasgar" a malha)
		float dentro = 1.0 - smoothstep(raio[i] * 0.6, raio[i], length(d));
		// 2) Quão longe da base, na direção da ponta? (0 = base, 1 = ponta)
		float ao_longo = clamp(dot(d, eixo[i]) / max(comprimento[i], 0.001), 0.0, 1.0);
		float peso = dentro * pow(ao_longo, curva[i]);
		total += deslocamento[i] * peso;
		maior_peso = max(maior_peso, peso);
	}
	VERTEX += total;
	peso_visivel = maior_peso;
}


void fragment() {
	vec4 cor = cor_albedo;
	if (usar_textura) {
		cor *= texture(textura_albedo, UV);
	}
	cor.rgb *= brilho_textura;
	// Tinge a textura com a cor da variação, mantendo os detalhes (claro/escuro) dela
	float brilho = dot(cor.rgb, vec3(0.299, 0.587, 0.114));
	vec3 tingido = tom_pelo.rgb * (0.35 + brilho * 1.1);
	ALBEDO = mix(cor.rgb, tingido, forca_tom);
	if (mostrar_regioes) {
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.1, 0.6), peso_visivel);
	}
	float r = rugosidade;
	float m = metalico;
	if (usar_rm) {
		vec4 rm = texture(textura_rm, UV);
		r *= rm.g;
		m *= rm.b;
	}
	ROUGHNESS = max(r, rugosidade_minima);
	METALLIC = min(m, metal_maximo);
	if (usar_normal) {
		NORMAL_MAP = texture(textura_normal, UV).rgb;
		NORMAL_MAP_DEPTH = forca_normal;
	}
}
