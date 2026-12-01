# =====================================================================
# Terreno.gd  —  Chão do mundo esculpido pelo mapa de relevo (Módulo 14)
# ---------------------------------------------------------------------
# Vai no StaticBody3D "Chao" (grupo "navegacao"). Ao começar:
#   - lê res://assets/texturas/heightmap_mundo.png (preto = vale, branco = topo)
#   - monta uma malha de 240 x 240 m (1 vértice por metro) com essa altura
#   - troca a colisão por um HeightMapShape3D (mesma altura)
#   - pinta: grama do Bosque (textura + normal map) e, nas encostas e no
#     alto, um tom de terra/rocha (cor dos vértices)
# O vale do meio é plano: a Clareira, o Bosque e as Terras Sombrias ficam
# nele; as colinas e montanhas cercam o mundo.
# A malha de navegação (Navegacao) assa depois, já com o relevo.
# =====================================================================
class_name Terreno
extends StaticBody3D

@export var mapa_relevo: Texture2D = preload("res://assets/texturas/heightmap_mundo.png")
@export var tamanho: float = 240.0
@export var altura_maxima: float = 22.0
@export var textura: Texture2D = preload("res://assets/texturas/biomas/chao_bosque.png")
@export var textura_normal: Texture2D = preload("res://assets/texturas/biomas/chao_bosque_normal.png")
## Metros que uma repetição da textura cobre.
@export var metros_por_textura: float = 9.0

var _img: Image
var _n := 241


func _ready() -> void:
	_img = mapa_relevo.get_image()
	if _img.is_compressed():
		_img.decompress()
	_montar()


## Altura do terreno (m) num ponto do mundo (x, z).
func altura_em(x: float, z: float) -> float:
	var u := clampf((x / tamanho + 0.5) * (_img.get_width() - 1), 0.0, _img.get_width() - 1.0)
	var v := clampf((z / tamanho + 0.5) * (_img.get_height() - 1), 0.0, _img.get_height() - 1.0)
	var x0 := int(u)
	var y0 := int(v)
	var x1 := mini(x0 + 1, _img.get_width() - 1)
	var y1 := mini(y0 + 1, _img.get_height() - 1)
	var fx := u - x0
	var fy := v - y0
	var a := lerpf(_img.get_pixel(x0, y0).r, _img.get_pixel(x1, y0).r, fx)
	var b := lerpf(_img.get_pixel(x0, y1).r, _img.get_pixel(x1, y1).r, fx)
	return lerpf(a, b, fy) * altura_maxima


func _montar() -> void:
	var passo := tamanho / (_n - 1)
	var alturas := PackedFloat32Array()
	alturas.resize(_n * _n)
	for j in _n:
		for i in _n:
			alturas[j * _n + i] = altura_em(-tamanho / 2.0 + i * passo, -tamanho / 2.0 + j * passo)

	# manchas grandes de tom (disfarçam a repetição da textura)
	var manchas := FastNoiseLite.new()
	manchas.seed = 99
	manchas.frequency = 0.035
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grama := Color(1, 1, 1)
	var rocha := Color(0.62, 0.5, 0.4)
	for j in _n:
		for i in _n:
			var h := alturas[j * _n + i]
			var hl := alturas[j * _n + maxi(i - 1, 0)]
			var hr := alturas[j * _n + mini(i + 1, _n - 1)]
			var hd := alturas[maxi(j - 1, 0) * _n + i]
			var hu := alturas[mini(j + 1, _n - 1) * _n + i]
			var normal := Vector3(hl - hr, 2.0 * passo, hd - hu).normalized()
			var inclinacao := 1.0 - normal.y
			var mistura := clampf(inclinacao * 3.0 + clampf((h - 8.0) / 10.0, 0.0, 1.0), 0.0, 1.0)
			var p := Vector3(-tamanho / 2.0 + i * passo, h, -tamanho / 2.0 + j * passo)
			var tom := 0.86 + 0.16 * manchas.get_noise_2d(p.x, p.z)
			var cor := grama.lerp(rocha, mistura) * tom
			cor.g *= 0.97 + 0.06 * manchas.get_noise_2d(p.z * 1.7, p.x * 1.7)
			st.set_color(Color(cor.r, cor.g, cor.b, 1.0))
			st.set_normal(normal)
			st.set_uv(Vector2(p.x, p.z) / metros_por_textura)
			st.add_vertex(p)
	for j in _n - 1:
		for i in _n - 1:
			var a := j * _n + i
			var b := a + 1
			var c := a + _n
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_tangents()
	var malha := st.commit()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = textura
	mat.normal_enabled = true
	mat.normal_texture = textura_normal
	mat.normal_scale = 0.8
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var mi := get_node_or_null("Malha") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "Malha"
		add_child(mi)
	mi.mesh = malha
	mi.material_override = mat

	# colisão com a mesma altura (1 m entre pontos)
	var forma := HeightMapShape3D.new()
	forma.map_width = _n
	forma.map_depth = _n
	forma.map_data = alturas
	var col := get_node_or_null("Colisao") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "Colisao"
		add_child(col)
	col.shape = forma
	col.transform = Transform3D.IDENTITY
