# =====================================================================
# Terreno.gd  —  O mundo aberto inteiro, gerado ao começar (Módulo 14)
# ---------------------------------------------------------------------
# Vai no StaticBody3D "Chao" (grupo "navegacao"). Gera, com FastNoiseLite,
# um mundo de 420 x 420 m (1 vértice por metro) cercado de MAR:
#
#   PLANÍCIE DA TOCA (centro)  plana, grama — a Toca, o Bosque de carvalhos
#   FLORESTA DENSA (oeste)     colinas, chão de agulhas, pinheiros e carvalhos
#   DESERTO ÁRIDO (leste)      dunas de areia, aloés, pedregulhos
#   TUNDRA NEVADA (noroeste)   montanhas com rocha nas encostas e neve no alto
#   ILHAS SOMBRIAS (norte, no mar) a ilha do Altar da Sombra Anciã, ligada
#                              ao continente por um BANCO DE AREIA raso
#   PRAIAS em toda a costa e 2 RIACHOS que descem até o mar (nade ou faça
#   pontes com o item "Piso / Ponte").
#
# O mar fica em NIVEL_MAR (1 m abaixo do chão da Toca, que é y = 0: assim
# tudo o que já existia continua no lugar). A água é desenhada por Agua.
# Monta: a malha (ArrayMesh, shader terreno.gdshader), a colisão
# (HeightMapShape3D) e guarda alturas e biomas para quem precisar:
#   Terreno.altura_em(x, z)   Terreno.bioma_em(x, z)   (busca pelo grupo "terreno")
# =====================================================================
class_name Terreno
extends StaticBody3D

const NIVEL_MAR := -1.0
const TAMANHO := 420                 # metros (de -210 a +210)
const N := TAMANHO + 1               # vértices por lado

# centros dos biomas (x, z)
const CENTRO_TOCA := Vector2(0, 3)
const CENTRO_FLORESTA := Vector2(-118, 12)
const CENTRO_DESERTO := Vector2(118, 18)
const CENTRO_TUNDRA := Vector2(-100, -72)
const CENTRO_ILHA := Vector2(0, -172)
const RAIO_ILHA := 31.0
const ILHOTAS := [Vector2(-46, -188), Vector2(42, -194), Vector2(-34, -150)]
# riachos: linhas (x, z) da nascente até o mar
const RIACHOS := [
	[Vector2(-92, -88), Vector2(-74, -42), Vector2(-64, 8), Vector2(-58, 56), Vector2(-34, 108), Vector2(-18, 160), Vector2(-10, 215)],
	[Vector2(74, -70), Vector2(64, -20), Vector2(66, 38), Vector2(84, 96), Vector2(98, 150), Vector2(110, 215)],
]
const LARGURA_RIACHO := 3.2          # meia-largura da água (m)
const FUNDO_RIACHO := NIVEL_MAR - 1.3

@export var semente := 2026
@export var tex_grama: Texture2D = preload("res://assets/biomas/texturas/grama_cor.jpg")
@export var nor_grama: Texture2D = preload("res://assets/biomas/texturas/grama_normal.jpg")
@export var tex_areia: Texture2D = preload("res://assets/biomas/texturas/areia_cor.jpg")
@export var nor_areia: Texture2D = preload("res://assets/biomas/texturas/areia_normal.jpg")
@export var tex_rocha: Texture2D = preload("res://assets/biomas/texturas/rocha_cor.jpg")
@export var nor_rocha: Texture2D = preload("res://assets/biomas/texturas/rocha_normal.jpg")
@export var tex_neve: Texture2D = preload("res://assets/biomas/texturas/neve_cor.jpg")
@export var nor_neve: Texture2D = preload("res://assets/biomas/texturas/neve_normal.jpg")
@export var tex_floresta: Texture2D = preload("res://assets/texturas/biomas/chao_pinheiral.png")
@export var nor_floresta: Texture2D = preload("res://assets/texturas/biomas/chao_pinheiral_normal.png")
@export var tex_sombrio: Texture2D = preload("res://assets/texturas/biomas/chao_sombrio.png")
@export var nor_sombrio: Texture2D = preload("res://assets/texturas/biomas/chao_sombrio_normal.png")

var _alturas := PackedFloat32Array()
var _bioma := PackedByteArray()      # 0 planície 1 floresta 2 deserto 3 tundra 4 sombrio 5 praia 6 água
const NOMES_BIOMA := ["Planície da Toca", "Floresta Densa", "Deserto Árido", "Tundra Nevada", "Ilhas Sombrias", "Praia", "Água"]
const IDS_BIOMA := ["planicie", "floresta", "deserto", "tundra", "sombrio", "praia", "agua"]


func _ready() -> void:
	add_to_group("terreno")
	var t0 := Time.get_ticks_msec()
	_gerar()
	print("[Terreno] Mundo de %dx%d m gerado em %d ms" % [TAMANHO, TAMANHO, Time.get_ticks_msec() - t0])


# ---------------------------------------------------------------------
# Consultas
# ---------------------------------------------------------------------
## Altura do chão (m) num ponto do mundo (x, z) — igual à malha.
func altura_em(x: float, z: float) -> float:
	var u := clampf(x + TAMANHO / 2.0, 0.0, TAMANHO - 0.001)
	var v := clampf(z + TAMANHO / 2.0, 0.0, TAMANHO - 0.001)
	var i := int(u)
	var j := int(v)
	var fx := u - i
	var fz := v - j
	var a := lerpf(_alturas[j * N + i], _alturas[j * N + i + 1], fx)
	var b := lerpf(_alturas[(j + 1) * N + i], _alturas[(j + 1) * N + i + 1], fx)
	return lerpf(a, b, fz)


## "planicie", "floresta", "deserto", "tundra", "sombrio", "praia" ou "agua".
func bioma_em(x: float, z: float) -> String:
	return IDS_BIOMA[_bioma_idx(x, z)]


func nome_bioma_em(x: float, z: float) -> String:
	return NOMES_BIOMA[_bioma_idx(x, z)]


func _bioma_idx(x: float, z: float) -> int:
	var i := clampi(roundi(x + TAMANHO / 2.0), 0, N - 1)
	var j := clampi(roundi(z + TAMANHO / 2.0), 0, N - 1)
	return _bioma[j * N + i]


## Inclinação do chão (0 = plano, 1 = parede) num ponto.
func inclinacao_em(x: float, z: float) -> float:
	var dx := altura_em(x + 1.0, z) - altura_em(x - 1.0, z)
	var dz := altura_em(x, z + 1.0) - altura_em(x, z - 1.0)
	return 1.0 - Vector3(-dx, 2.0, -dz).normalized().y


# ---------------------------------------------------------------------
# Geração
# ---------------------------------------------------------------------
func _ruido(semente_extra: int, frequencia: float, oitavas: int, tipo := FastNoiseLite.TYPE_SIMPLEX_SMOOTH,
		fractal := FastNoiseLite.FRACTAL_FBM) -> PackedFloat32Array:
	# Gera N x N valores de uma vez (rápido: é código nativo do Godot)
	var r := FastNoiseLite.new()
	r.seed = semente + semente_extra
	r.noise_type = tipo
	r.frequency = frequencia
	r.fractal_type = fractal
	r.fractal_octaves = oitavas
	r.offset = Vector3(-TAMANHO / 2.0, -TAMANHO / 2.0, 0)
	var img := r.get_image(N, N, false, false, false)
	var dados := PackedFloat32Array()
	dados.resize(N * N)
	var bytes := img.get_data()   # formato L8 (0..255)
	for k in N * N:
		dados[k] = bytes[k] / 127.5 - 1.0
	return dados


func _gerar() -> void:
	var borda := _ruido(1, 0.008, 3)
	var colinas := _ruido(2, 0.018, 4)
	var dunas := _ruido(3, 0.03, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED)
	# montanhas: massas arredondadas (FBM suave) + um pouco de crista (ridged)
	var montes := _ruido(4, 0.011, 3)
	var cristas := _ruido(6, 0.02, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED)
	var detalhe := _ruido(5, 0.06, 2)

	_alturas.resize(N * N)
	_bioma.resize(N * N)
	var cores := PackedColorArray()
	cores.resize(N * N)
	var uv2 := PackedVector2Array()
	uv2.resize(N * N)
	var meio := TAMANHO / 2.0

	for j in N:
		var z := j - meio
		for i in N:
			var x := i - meio
			var k := j * N + i
			var p := Vector2(x, z)
			# --- continente (tudo fora vira mar) ---
			# (ao norte a costa chega antes: sobra mar entre o continente e as ilhas)
			var raio := Vector2(x, z * (1.3 if z < 0.0 else 1.05)).length() + borda[k] * 22.0
			var terra := 1.0 - smoothstep(158.0, 186.0, raio)
			# --- pesos dos biomas ---
			var w_flo := 1.0 - smoothstep(48.0, 88.0, p.distance_to(CENTRO_FLORESTA) + borda[k] * 10.0)
			var w_des := 1.0 - smoothstep(48.0, 88.0, p.distance_to(CENTRO_DESERTO) + borda[k] * 10.0)
			var w_tun := 1.0 - smoothstep(40.0, 85.0, p.distance_to(CENTRO_TUNDRA) + borda[k] * 12.0)
			var planicie := 1.0 - smoothstep(52.0, 78.0, p.distance_to(CENTRO_TOCA))
			# --- relevo de cada bioma ---
			var h := 0.6 + colinas[k] * 1.2 + detalhe[k] * 0.25          # campo
			h = lerpf(h, 1.8 + colinas[k] * 4.0, w_flo)                  # colinas da floresta
			h = lerpf(h, 1.0 + (dunas[k] * 0.5 + 0.5) * 3.2, w_des)      # dunas
			var massa := clampf(montes[k] * 0.6 + 0.55, 0.0, 1.0)
			var pico := 4.0 + pow(massa, 1.7) * 34.0 + (cristas[k] * 0.5 + 0.5) * 4.0 * massa + colinas[k] * 2.0
			h = lerpf(h, pico, w_tun)                                     # montanhas
			h = lerpf(h, 0.0, planicie)                                   # Planície da Toca: plana em y = 0
			# --- costa: praia e mar ---
			h = lerpf(NIVEL_MAR - 7.0, h, terra)
			if terra > 0.02 and terra < 0.9:
				# perto do mar o chão desce suave (praia de areia)
				h = minf(h, lerpf(NIVEL_MAR - 3.0, 1.2, smoothstep(0.02, 0.9, terra)))
			# --- Ilhas Sombrias + banco de areia ---
			var d_ilha := p.distance_to(CENTRO_ILHA) + borda[k] * 6.0
			var ilha := 1.0 - smoothstep(RAIO_ILHA - 6.0, RAIO_ILHA + 4.0, d_ilha)
			var plato := 0.08 + detalhe[k] * 0.05
			h = maxf(h, lerpf(NIVEL_MAR - 6.0, plato, ilha))
			for c in ILHOTAS:   # ilhotas
				var ilhota := 1.0 - smoothstep(6.0, 13.0, p.distance_to(c) + borda[k] * 4.0)
				h = maxf(h, lerpf(NIVEL_MAR - 6.0, 0.4 + colinas[k], ilhota))
			if absf(x) < 7.0 and z < -110.0 and z > -150.0:
				# banco de areia: 30 cm de água, dá para atravessar a pé
				var banco := 1.0 - smoothstep(3.0, 7.0, absf(x + sin(z * 0.15) * 2.0))
				h = maxf(h, lerpf(h, NIVEL_MAR - 0.3, banco))
			# --- riachos ---
			var d_rio := _distancia_riacho(p)
			var rio := 0.0
			# o vale abre mais onde o chão é alto (na montanha vira um vale em V, não uma vala)
			var margem_vale := 5.0 + maxf(h, 0.0) * 1.4
			if d_rio < LARGURA_RIACHO + margem_vale and terra > 0.3:
				rio = 1.0 - smoothstep(LARGURA_RIACHO - 0.5, LARGURA_RIACHO + margem_vale, d_rio)
				h = lerpf(h, minf(h, FUNDO_RIACHO), rio)
			_alturas[k] = h

			# --- bioma (para colocar plantas e para o HUD) ---
			var b := 0
			if h < NIVEL_MAR - 0.05:
				b = 6
			elif ilha > 0.5:
				b = 4
			elif h < NIVEL_MAR + 1.4 and terra < 0.95:
				b = 5
			elif w_tun > 0.5:
				b = 3
			elif w_des > 0.5:
				b = 2
			elif w_flo > 0.5:
				b = 1
			_bioma[k] = b

			# --- texturas (pesos do shader) ---
			var areia := maxf(w_des, 0.0)
			# praia = faixa perto do MAR (não só "baixo": a planície também é baixa)
			var praia := 1.0 - smoothstep(0.55, 0.97, terra)
			praia = maxf(praia, (1.0 - smoothstep(NIVEL_MAR + 0.2, NIVEL_MAR + 0.9, h)) * (1.0 - rio))   # fundo raso
			areia = maxf(areia, praia * (1.0 - ilha))
			var neve := clampf(w_tun * smoothstep(7.0, 13.0, h), 0.0, 1.0)
			var floresta := w_flo * (1.0 - areia)
			cores[k] = Color(areia, 0.0, neve, floresta)
			uv2[k] = Vector2(ilha, 0.0)

	# rocha: onde é íngreme ou alto (calculada com as alturas prontas)
	var normais := PackedVector3Array()
	normais.resize(N * N)
	for j in N:
		for i in N:
			var k := j * N + i
			var hl := _alturas[j * N + maxi(i - 1, 0)]
			var hr := _alturas[j * N + mini(i + 1, N - 1)]
			var hd := _alturas[maxi(j - 1, 0) * N + i]
			var hu := _alturas[mini(j + 1, N - 1) * N + i]
			var n := Vector3(hl - hr, 2.0, hd - hu).normalized()
			normais[k] = n
			var c := cores[k]
			var rocha := clampf((1.0 - n.y) * 4.0 - 0.35, 0.0, 1.0) + smoothstep(14.0, 22.0, _alturas[k]) * (1.0 - c.b)
			rocha = clampf(rocha, 0.0, 1.0)
			# rocha tira o lugar das outras (a neve fica por cima no alto plano)
			rocha *= 1.0 - c.b * 0.75   # nos picos a neve cobre a rocha
			c.g = rocha
			c.r *= 1.0 - rocha
			c.a *= 1.0 - rocha
			c.b *= 1.0 - rocha * 0.3
			cores[k] = c
			uv2[k].x *= 1.0 - rocha * 0.5

	_montar_malha(normais, cores, uv2)
	_montar_colisao()
	_montar_agua()


## Mar + riachos: um plano só no NIVEL_MAR (onde o chão fica abaixo, aparece água).
func _montar_agua() -> void:
	var plano := PlaneMesh.new()
	plano.size = Vector2(TAMANHO * 4, TAMANHO * 4)   # mar até o horizonte
	plano.subdivide_width = 160
	plano.subdivide_depth = 160
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/agua.gdshader")
	for nome in ["ondas_a", "ondas_b"]:
		var ruido := FastNoiseLite.new()
		ruido.seed = semente + (7 if nome == "ondas_a" else 13)
		ruido.frequency = 0.02
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.as_normal_map = true
		tex.bump_strength = 6.0
		tex.noise = ruido
		mat.set_shader_parameter(nome, tex)
	var agua := MeshInstance3D.new()
	agua.name = "Agua"
	agua.mesh = plano
	agua.material_override = mat
	agua.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(agua)
	agua.position = Vector3(0, NIVEL_MAR, 0)


## Imagem do mapa (1 pixel = 1 m): cor do bioma + sombra do relevo. Para a tela do mapa (M).
func imagem_mapa() -> Image:
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	var cores_bioma := [
		Color(0.42, 0.62, 0.3),    # planície
		Color(0.2, 0.42, 0.2),     # floresta
		Color(0.86, 0.74, 0.48),   # deserto
		Color(0.62, 0.64, 0.6),    # tundra (vira neve no alto)
		Color(0.36, 0.22, 0.45),   # sombrio
		Color(0.9, 0.84, 0.62),    # praia
		Color(0.2, 0.45, 0.65),    # água
	]
	for j in N:
		for i in N:
			var k := j * N + i
			var h := _alturas[k]
			var b := _bioma[k]
			var c: Color = cores_bioma[b]
			if b == 6:
				# água: mais funda = mais escura
				c = Color(0.32, 0.66, 0.72).lerp(Color(0.08, 0.22, 0.42), clampf((NIVEL_MAR - h) / 6.0, 0.0, 1.0))
			else:
				if b == 3 and h > 11.0:
					c = c.lerp(Color(0.95, 0.96, 0.98), clampf((h - 11.0) / 5.0, 0.0, 1.0))
				# sombra do relevo (luz vindo do noroeste)
				var hx := _alturas[j * N + mini(i + 1, N - 1)] - _alturas[j * N + maxi(i - 1, 0)]
				var hz := _alturas[mini(j + 1, N - 1) * N + i] - _alturas[maxi(j - 1, 0) * N + i]
				var luz := clampf(1.0 - (hx + hz) * 0.18, 0.55, 1.35)
				c = Color(c.r * luz, c.g * luz, c.b * luz)
			img.set_pixel(i, j, c)
	return img


func _distancia_riacho(p: Vector2) -> float:
	var menor := INF
	for linha in RIACHOS:
		for s in range(linha.size() - 1):
			var a: Vector2 = linha[s]
			var b: Vector2 = linha[s + 1]
			# só calcula se estiver perto do trecho (economiza tempo)
			# (60 m: o vale do riacho na montanha chega a ~50 m de largura)
			if p.x < minf(a.x, b.x) - 60.0 or p.x > maxf(a.x, b.x) + 60.0 or p.y < minf(a.y, b.y) - 60.0 or p.y > maxf(a.y, b.y) + 60.0:
				continue
			var ab := b - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			menor = minf(menor, p.distance_to(a + ab * t))
	return menor


## true se o ponto (x, z) está na água de um riacho.
func eh_riacho(x: float, z: float) -> bool:
	return _distancia_riacho(Vector2(x, z)) < LARGURA_RIACHO + 1.0


func _montar_malha(normais: PackedVector3Array, cores: PackedColorArray, uv2: PackedVector2Array) -> void:
	var verts := PackedVector3Array()
	verts.resize(N * N)
	var meio := TAMANHO / 2.0
	for j in N:
		for i in N:
			verts[j * N + i] = Vector3(i - meio, _alturas[j * N + i], j - meio)
	var indices := PackedInt32Array()
	indices.resize((N - 1) * (N - 1) * 6)
	var w := 0
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			var b := a + 1
			var c := a + N
			var d := c + 1
			indices[w] = a; indices[w + 1] = b; indices[w + 2] = c
			indices[w + 3] = b; indices[w + 4] = d; indices[w + 5] = c
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normais
	arrays[Mesh.ARRAY_COLOR] = cores
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = indices
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/terreno.gdshader")
	for nome in ["grama", "areia", "rocha", "neve", "floresta", "sombrio"]:
		mat.set_shader_parameter("tex_" + nome, get("tex_" + nome))
		mat.set_shader_parameter("nor_" + nome, get("nor_" + nome))

	var mi := get_node_or_null("Malha") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "Malha"
		add_child(mi)
	mi.mesh = malha
	mi.material_override = mat


func _montar_colisao() -> void:
	var forma := HeightMapShape3D.new()
	forma.map_width = N
	forma.map_depth = N
	forma.map_data = _alturas
	var col := get_node_or_null("Colisao") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "Colisao"
		add_child(col)
	col.shape = forma
	col.transform = Transform3D.IDENTITY
