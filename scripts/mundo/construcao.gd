# =====================================================================
# Construcao.gd  —  Uma construção da família (Módulo 8)
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "construcao.tscn" (StaticBody3D).
# Escolha o "tipo" e o visual/efeito é montado por código:
#   totem    -> aumenta a Área Segura (o zona.gd conta quantos totens existem)
#   cama     -> à noite cura quem está perto; E = dormir até 06:00
#   fogueira -> luz + protege 5 m em volta das Sombras (grupo "protecao")
#   altar    -> mais chance de dons raros (o FamiliaManager confere se existe)
#
# "fantasma = true" é a versão transparente que aparece enquanto você
# escolhe onde construir: sem colisão e sem efeito.
# =====================================================================
extends StaticBody3D

@export_enum("totem", "cama", "fogueira", "altar") var tipo: String = "totem"
var fantasma: bool = false

const RAIO_FOGUEIRA := 5.0
const RAIO_CAMA := 3.0

var _materiais: Array[StandardMaterial3D] = []
var _luz: OmniLight3D = null
var _relogio_cura := 0.0


func _ready() -> void:
	_montar_visual()
	if fantasma:
		return
	add_to_group("construcao")
	if tipo == "fogueira":
		add_to_group("protecao")   # as Sombras respeitam o grupo "protecao"
	_criar_colisao()


func _process(delta: float) -> void:
	if fantasma:
		return
	match tipo:
		"fogueira":
			# Fogo "tremendo"
			_luz.light_energy = 2.5 + sin(Time.get_ticks_msec() / 90.0) * 0.4 + randf() * 0.2
		"cama":
			# À noite, 1 vez por segundo cura 3 de vida de quem está perto
			_relogio_cura += delta
			if _relogio_cura >= 1.0 and TimeManager.eh_noite():
				_relogio_cura = 0.0
				for no in get_tree().get_nodes_in_group("familia"):
					var membro := no as Node3D
					if membro and membro.global_position.distance_to(global_position) < RAIO_CAMA:
						var v := membro.get_node_or_null("Vida") as Vida
						if v and v.esta_ferido():
							v.curar(3.0)


## Usado pelas Sombras (grupo "protecao"): true se o ponto está perto da fogueira.
func contem(ponto: Vector3) -> bool:
	return Vector2(ponto.x - global_position.x, ponto.z - global_position.z).length() < RAIO_FOGUEIRA


# ---------------------------------------------------------------------
# Interação com o pai (E)
# ---------------------------------------------------------------------
func get_texto_interacao() -> String:
	match tipo:
		"cama":
			return "Dormir até de manhã" if _pode_dormir() else "Cama (só dá para dormir das 18h às 5h)"
		"totem":
			return "Totem Protetor (Área Segura +2 m)"
		"fogueira":
			return "Fogueira (espanta Sombras)"
		"altar":
			return "Altar Lunar (dons mais raros)"
	return ""


func interagir() -> void:
	if tipo == "cama" and _pode_dormir():
		_dormir()


func _pode_dormir() -> bool:
	return TimeManager.hora >= 18 or TimeManager.hora < 5


## Pula o tempo até 06:00 e recupera toda a vida da família.
func _dormir() -> void:
	var minuto_do_dia := TimeManager.hora * 60 + TimeManager.minuto
	var faltam := 360 - minuto_do_dia if minuto_do_dia < 360 else TimeManager.MINUTOS_POR_DIA - minuto_do_dia + 360
	print("[Cama] Boa noite... (dormindo %d minutos)" % faltam)
	TimeManager.avancar_minutos(faltam)
	for no in get_tree().get_nodes_in_group("familia"):
		var v := no.get_node_or_null("Vida") as Vida
		if v:
			v.curar(v.maximo)
	print("[Cama] Bom dia! A família acordou descansada.")


## Só para o fantasma: verde = pode construir aqui, vermelho = não pode.
func pintar_fantasma(pode: bool) -> void:
	var cor := Color(0.3, 1.0, 0.4, 0.45) if pode else Color(1.0, 0.25, 0.25, 0.45)
	for m in _materiais:
		m.albedo_color = cor


# ---------------------------------------------------------------------
# Visual (formas simples; troque por modelos .glb depois)
# ---------------------------------------------------------------------
func _montar_visual() -> void:
	match tipo:
		"totem":
			var pedra := Color(0.5, 0.5, 0.55)
			_forma(_cilindro(0.35, 0.45, 0.5), Vector3(0, 0.25, 0), pedra)
			_forma(_cilindro(0.28, 0.35, 0.5), Vector3(0, 0.75, 0), pedra.lightened(0.1))
			_forma(_cilindro(0.2, 0.28, 0.5), Vector3(0, 1.25, 0), pedra)
			_forma(_esfera(0.22), Vector3(0, 1.7, 0), Color(0.4, 1.0, 0.5), true)
		"cama":
			_forma(_caixa(Vector3(1.0, 0.2, 1.8)), Vector3(0, 0.1, 0), Color(0.45, 0.3, 0.15))
			_forma(_caixa(Vector3(0.9, 0.15, 1.7)), Vector3(0, 0.27, 0), Color(0.35, 0.6, 0.25))
			_forma(_caixa(Vector3(0.6, 0.15, 0.3)), Vector3(0, 0.4, 0.7), Color(0.85, 0.8, 0.6))
		"fogueira":
			for i in 6:
				var a := i * TAU / 6.0
				_forma(_esfera(0.15), Vector3(cos(a) * 0.45, 0.08, sin(a) * 0.45), Color(0.45, 0.45, 0.48))
			_forma(_cilindro(0.0, 0.25, 0.6), Vector3(0, 0.35, 0), Color(1.0, 0.5, 0.1), true)
			_forma(_cilindro(0.0, 0.15, 0.45), Vector3(0.1, 0.3, 0.05), Color(1.0, 0.85, 0.2), true)
			_luz = OmniLight3D.new()
			_luz.light_color = Color(1.0, 0.6, 0.25)
			_luz.omni_range = 7.0
			_luz.light_energy = 2.5
			_luz.position.y = 0.8
			add_child(_luz)
		"altar":
			_forma(_caixa(Vector3(1.2, 0.3, 1.2)), Vector3(0, 0.15, 0), Color(0.45, 0.45, 0.5))
			_forma(_caixa(Vector3(0.7, 0.6, 0.7)), Vector3(0, 0.6, 0), Color(0.55, 0.55, 0.6))
			var cristal := _cilindro(0.0, 0.2, 0.8)
			cristal.radial_segments = 6
			_forma(cristal, Vector3(0, 1.3, 0), Color(0.45, 0.5, 1.0), true)
			var luz := OmniLight3D.new()
			luz.light_color = Color(0.5, 0.55, 1.0)
			luz.omni_range = 4.0
			luz.position.y = 1.3
			add_child(luz)
			if fantasma:
				luz.visible = false


func _criar_colisao() -> void:
	var tamanho := Vector3(1.0, 1.0, 1.0)
	match tipo:
		"totem": tamanho = Vector3(0.9, 1.9, 0.9)
		"cama": tamanho = Vector3(1.0, 0.45, 1.8)
		"fogueira": tamanho = Vector3(1.0, 0.4, 1.0)
		"altar": tamanho = Vector3(1.2, 1.5, 1.2)
	var forma := BoxShape3D.new()
	forma.size = tamanho
	var colisao := CollisionShape3D.new()
	colisao.shape = forma
	colisao.position.y = tamanho.y / 2.0
	add_child(colisao)


func _forma(malha: Mesh, posicao: Vector3, cor: Color, brilha := false) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	if brilha and not fantasma:
		mat.emission_enabled = true
		mat.emission = cor
		mat.emission_energy_multiplier = 2.0
	if fantasma:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materiais.append(mat)
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = mat
	m.position = posicao
	if fantasma:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _cilindro(raio_topo: float, raio_base: float, altura: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = raio_topo
	c.bottom_radius = raio_base
	c.height = altura
	return c


func _esfera(raio: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = raio
	s.height = raio * 2.0
	return s


func _caixa(tamanho: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = tamanho
	return b
