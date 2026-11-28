# =====================================================================
# Vestimenta.gd  —  Monta as roupas 3D em cima de um personagem
# ---------------------------------------------------------------------
# Não vai em nenhum nó. Por ter "class_name Vestimenta", qualquer script
# pode chamar:   Vestimenta.aplicar(personagem, roupas, tamanho)
#
# Como funciona:
#   - O personagem tem 3 "pontos" (nós Marker3D) com estes nomes:
#       PontoCabeca, PontoPescoco, PontoCorpo
#   - Para cada slot, apagamos a peça antiga do ponto e montamos a nova
#     com formas simples (cilindros, caixas, anéis), na cor do catálogo.
#   - "tamanho" ajusta a roupa ao corpo (mãe = 1.0, filhote = 0.9).
#     O filhote já é encolhido pela fase dele, e a roupa encolhe junto.
#
# Quando você tiver roupas modeladas (.glb), troque o _construir() por um
# load() da cena da roupa. O resto do sistema continua igual.
# =====================================================================
class_name Vestimenta
extends RefCounted

const PONTOS := {"cabeca": "PontoCabeca", "pescoco": "PontoPescoco", "corpo": "PontoCorpo"}


## Veste o personagem com as roupas do dicionário {slot: id_da_roupa}.
static func aplicar(personagem: Node, roupas: Dictionary, tamanho: float = 1.0) -> void:
	for slot in PONTOS:
		var ponto := personagem.find_child(PONTOS[slot], true, false) as Node3D
		if ponto == null:
			continue

		# Tira a roupa antiga deste ponto
		for peca_antiga in ponto.get_children():
			ponto.remove_child(peca_antiga)
			peca_antiga.queue_free()

		# Coloca a nova (se houver)
		var id: String = roupas.get(slot, "")
		if id == "" or not Catalogo.ROUPAS.has(id):
			continue
		var info: Dictionary = Catalogo.ROUPAS[id]
		var peca := _construir(info["forma"], info["cor"])
		peca.scale = Vector3.ONE * tamanho
		ponto.add_child(peca)


# ---------------------------------------------------------------------
# Moldes das roupas (medidas pensadas para a mãe; o "tamanho" ajusta)
# Lembrete: a FRENTE do personagem é o -Z, as costas são o +Z.
# ---------------------------------------------------------------------
static func _construir(forma: String, cor: Color) -> Node3D:
	var peca := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor

	match forma:
		"chapeu":   # aba larga + copa
			_adicionar(peca, _cilindro(0.32, 0.32, 0.03), Vector3(0, 0.18, 0), mat)
			_adicionar(peca, _cilindro(0.16, 0.19, 0.20), Vector3(0, 0.28, 0), mat)

		"laco":     # duas "asas" e um nó no meio, do lado direito da cabeça
			var centro := Vector3(0.14, 0.17, -0.05)
			_adicionar(peca, _caixa(Vector3(0.10, 0.07, 0.04)), centro + Vector3(-0.05, 0, 0), mat, Vector3(0, 0, 0.45))
			_adicionar(peca, _caixa(Vector3(0.10, 0.07, 0.04)), centro + Vector3(0.05, 0, 0), mat, Vector3(0, 0, -0.45))
			_adicionar(peca, _esfera(0.03), centro, mat)

		"coroa":    # anel de folhas + florzinhas
			_adicionar(peca, _anel(0.17, 0.21), Vector3(0, 0.17, 0), mat)
			var mat_flor := StandardMaterial3D.new()
			mat_flor.albedo_color = Color(1.0, 0.75, 0.85)
			for i in 6:
				var angulo := i * TAU / 6.0
				_adicionar(peca, _esfera(0.035), Vector3(cos(angulo) * 0.19, 0.2, sin(angulo) * 0.19), mat_flor)

		"lenco":    # anel no pescoço + triângulo na frente
			_adicionar(peca, _anel(0.18, 0.24), Vector3.ZERO, mat)
			var triangulo := PrismMesh.new()
			triangulo.size = Vector3(0.22, 0.18, 0.03)
			_adicionar(peca, triangulo, Vector3(0, -0.1, -0.21), mat, Vector3(0, 0, PI))

		"cachecol": # anel grosso + uma ponta pendurada na frente
			_adicionar(peca, _anel(0.16, 0.27), Vector3.ZERO, mat)
			_adicionar(peca, _caixa(Vector3(0.08, 0.35, 0.04)), Vector3(0.1, -0.2, -0.22), mat)

		"vestido":  # saia em forma de cone
			_adicionar(peca, _cilindro(0.29, 0.42, 0.55), Vector3(0, -0.18, 0), mat)

		"colete":   # "tubo" no peito
			_adicionar(peca, _cilindro(0.29, 0.31, 0.40), Vector3(0, 0.2, 0), mat)

		"capa":     # placa fina nas costas, um pouco inclinada
			_adicionar(peca, _caixa(Vector3(0.55, 0.85, 0.03)), Vector3(0, 0.05, 0.3), mat, Vector3(-0.15, 0, 0))

	return peca


# ---------- ajudantes para criar formas ----------

static func _adicionar(destino: Node3D, malha: Mesh, posicao: Vector3, mat: Material, rotacao := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = mat
	m.position = posicao
	m.rotation = rotacao
	destino.add_child(m)


static func _cilindro(raio_topo: float, raio_base: float, altura: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = raio_topo
	c.bottom_radius = raio_base
	c.height = altura
	return c


static func _caixa(tamanho: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = tamanho
	return b


static func _esfera(raio: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = raio
	s.height = raio * 2.0
	return s


static func _anel(raio_dentro: float, raio_fora: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = raio_dentro
	t.outer_radius = raio_fora
	return t
