# =====================================================================
# FonteRecurso.gd  —  Algo no mundo de onde se coleta recurso
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "fonte_recurso.tscn" (StaticBody3D, grupo
# "fonte_recurso"). Escolha o "tipo" e o visual é montado por código:
#   fruta   -> arbusto com frutinhas vermelhas
#   graveto -> árvore seca com galhos
#   pedra   -> rocha cinza
#   cristal -> cristais azuis brilhantes (só na Área Perigosa!)
#
# Cada fonte tem "cargas". O pai coleta 1 por vez apertando E.
# Quando esvazia, volta a crescer depois de algumas HORAS DE JOGO
# e, de qualquer jeito, renasce cheia a cada NOVO DIA (meia-noite).
# =====================================================================
extends StaticBody3D

@export_enum("fruta", "graveto", "pedra", "cristal", "areia") var tipo: String = "fruta"
@export var cargas_max: int = 3
@export var horas_para_crescer: int = 6

var cargas: int = 0
var _minuto_esvaziou := 0
var _revelado := 0.0          # segundos que ainda fica "brilhando" (dom Faro Místico)
var _partes_colhiveis: Node3D # frutinhas / galhos / cristais (somem ao esvaziar)
var _farol: Label3D           # estrela que aparece com o Faro Místico


func _ready() -> void:
	add_to_group("fonte_recurso")
	cargas = cargas_max
	_montar_visual()
	TimeManager.hora_passou.connect(_on_hora_passou)
	TimeManager.dia_passou.connect(func(_dia): rebrotar())   # Módulo 14: tudo renasce a cada novo dia


func _process(delta: float) -> void:
	if _revelado > 0.0:
		_revelado -= delta
		_farol.visible = cargas > 0
		_farol.position.y = 2.2 + sin(Time.get_ticks_msec() / 200.0) * 0.1
	else:
		_farol.visible = false


# ---------------------------------------------------------------------
# Usado pelo pai, pelos minions Coletores e pelo dom Faro Místico
# ---------------------------------------------------------------------

func tem_recurso() -> bool:
	return cargas > 0


## Tira até "quantidade" cargas e devolve quantas conseguiu tirar.
func colher(quantidade: int = 1) -> int:
	var tirado := mini(quantidade, cargas)
	cargas -= tirado
	if tirado > 0 and cargas == 0:
		_minuto_esvaziou = TimeManager.get_minuto_absoluto()
		_partes_colhiveis.visible = false
	return tirado


func esta_vazia() -> bool:
	return cargas == 0


## Enche a fonte na hora (dom Bênção da Fartura).
func rebrotar() -> void:
	cargas = cargas_max
	_partes_colhiveis.visible = true


## Faz a fonte brilhar por alguns segundos (dom Faro Místico).
func revelar(segundos: float) -> void:
	_revelado = maxf(_revelado, segundos)


func get_texto_interacao() -> String:
	var info: Dictionary = Catalogo.RECURSOS[tipo]
	if cargas > 0:
		return "Coletar %s (%d)" % [info["nome"], cargas]
	return "%s vazio — volta em %dh" % [info["fonte"], _horas_que_faltam()]


func interagir() -> void:
	# Módulo 14: com a ferramenta certa na mão, sai o dobro
	var quanto := 2 if ferramenta_serve(Inventario.item_selecionado()) else 1
	var tirado := colher(quanto)
	if tirado > 0:
		FamiliaManager.adicionar_recurso(tipo, tirado)


## Machado serve para madeira; Picareta para pedra e cristal.
func ferramenta_serve(item: String) -> bool:
	match item:
		"machado":
			return tipo == "graveto"
		"picareta":
			return tipo in ["pedra", "cristal"]
	return false


# ---------------------------------------------------------------------
# Rebrota com o tempo do jogo
# ---------------------------------------------------------------------

func _on_hora_passou(_dia: int, _hora: int) -> void:
	if cargas == 0 and _horas_que_faltam() <= 0:
		cargas = cargas_max
		_partes_colhiveis.visible = true


@warning_ignore("integer_division")
func _horas_que_faltam() -> int:
	@warning_ignore("integer_division")
	var passaram := (TimeManager.get_minuto_absoluto() - _minuto_esvaziou) / 60
	return maxi(horas_para_crescer - passaram, 0)


# ---------------------------------------------------------------------
# Visual e colisão (formas simples, troque por modelos .glb depois)
# ---------------------------------------------------------------------

func _montar_visual() -> void:
	_partes_colhiveis = Node3D.new()
	add_child(_partes_colhiveis)
	var tamanho_colisao := Vector3(1.2, 1.0, 1.2)

	match tipo:
		"areia":
			var areia := _mat(Color(0.86, 0.76, 0.5))
			_forma(self, _esfera(0.7), Vector3(0, 0.0, 0), areia, Vector3(1.3, 0.55, 1.1))
			for i in 3:
				var a := i * TAU / 3.0 + 0.3
				_forma(_partes_colhiveis, _esfera(0.25), Vector3(cos(a) * 0.5, 0.25, sin(a) * 0.5), areia, Vector3(1, 0.6, 1))
			tamanho_colisao = Vector3(1.4, 0.5, 1.2)

		"fruta":
			var folha := _mat(Color(0.2, 0.5, 0.2))
			_forma(self, _esfera(0.6), Vector3(0, 0.5, 0), folha, Vector3(1, 0.8, 1))
			var vermelho := _mat(Color(0.9, 0.1, 0.15))
			for i in 6:
				var a := i * TAU / 6.0
				_forma(_partes_colhiveis, _esfera(0.07), Vector3(cos(a) * 0.55, 0.55 + (i % 2) * 0.15, sin(a) * 0.55), vermelho)

		"graveto":
			var madeira := _mat(Color(0.4, 0.28, 0.16))
			_forma(self, _cilindro(0.1, 0.15, 1.8), Vector3(0, 0.9, 0), madeira)
			for i in 3:
				var a := i * TAU / 3.0
				_forma(_partes_colhiveis, _cilindro(0.03, 0.04, 0.7), Vector3(cos(a) * 0.25, 1.6, sin(a) * 0.25), madeira,
					Vector3.ONE, Vector3(sin(a) * 0.8, 0, -cos(a) * 0.8))
			tamanho_colisao = Vector3(0.4, 1.8, 0.4)

		"pedra":
			var cinza := _mat(Color(0.5, 0.5, 0.52))
			_forma(self, _esfera(0.5), Vector3(0, 0.3, 0), cinza, Vector3(1.3, 0.7, 1.0))
			for i in 3:
				var a := i * TAU / 3.0 + 0.5
				_forma(_partes_colhiveis, _caixa(0.18), Vector3(cos(a) * 0.75, 0.09, sin(a) * 0.75), cinza)
			tamanho_colisao = Vector3(1.3, 0.7, 1.0)

		"cristal":
			_forma(self, _esfera(0.35), Vector3(0, 0.1, 0), _mat(Color(0.3, 0.3, 0.35)), Vector3(1.2, 0.4, 1.2))
			var azul := _mat(Color(0.4, 0.7, 1.0))
			azul.emission_enabled = true
			azul.emission = Color(0.3, 0.6, 1.0)
			azul.emission_energy_multiplier = 2.0
			for i in 3:
				var a := i * TAU / 3.0
				var cristal := _cilindro(0.0, 0.12, 0.9)
				cristal.radial_segments = 6
				_forma(_partes_colhiveis, cristal, Vector3(cos(a) * 0.15, 0.5, sin(a) * 0.15), azul,
					Vector3.ONE, Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3))
			var luz := OmniLight3D.new()
			luz.light_color = Color(0.4, 0.7, 1.0)
			luz.omni_range = 3.0
			luz.position.y = 0.6
			_partes_colhiveis.add_child(luz)

	# Colisão (para o pai não atravessar e para a mira acertar)
	var caixa_colisao := BoxShape3D.new()
	caixa_colisao.size = tamanho_colisao
	var colisao := CollisionShape3D.new()
	colisao.shape = caixa_colisao
	colisao.position.y = tamanho_colisao.y / 2.0
	add_child(colisao)

	# Estrela do Faro Místico (aparece por cima de tudo, até atrás de paredes)
	_farol = Label3D.new()
	_farol.text = "*"
	_farol.font_size = 160
	_farol.outline_size = 16
	_farol.modulate = Color(1.0, 0.9, 0.3)
	_farol.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_farol.no_depth_test = true
	_farol.visible = false
	add_child(_farol)


# ---------- ajudantes ----------

func _forma(destino: Node3D, malha: Mesh, posicao: Vector3, mat: Material, escala := Vector3.ONE, rotacao := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = mat
	m.position = posicao
	m.scale = escala
	m.rotation = rotacao
	destino.add_child(m)


func _mat(cor: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	return m


func _esfera(raio: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = raio
	s.height = raio * 2.0
	return s


func _cilindro(raio_topo: float, raio_base: float, altura: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = raio_topo
	c.bottom_radius = raio_base
	c.height = altura
	return c


func _caixa(lado: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3.ONE * lado
	return b
