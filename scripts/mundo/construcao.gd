# =====================================================================
# Construcao.gd  —  Uma construção da família (Módulo 8)
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "construcao.tscn" (StaticBody3D).
# Escolha o "tipo" e o visual/efeito é montado por código:
#   totem    -> aumenta a Área Segura (o zona.gd conta quantos totens existem)
#   cama     -> à noite cura quem está perto; E = dormir até 06:00
#   fogueira -> luz + protege 5 m em volta das Sombras (grupo "protecao")
#   altar    -> mais chance de dons raros (o FamiliaManager confere se existe)
#   boneco   -> de dia, filhotes perto treinam Força e Agilidade (Módulo 15)
#
# "fantasma = true" é a versão transparente que aparece enquanto você
# escolhe onde construir: sem colisão e sem efeito.
#
# Módulo 14: cada construção tem NÍVEL (1 a 3). Os valores de cada nível
# ficam em Catalogo.NIVEIS_CONSTRUCAO; a cada nível ela fica um pouco
# maior e ganha detalhes. Mirando nela: R melhora, V move, X demole.
# =====================================================================
extends StaticBody3D

@export_enum("totem", "cama", "fogueira", "altar", "boneco", "toca", "totem_espiritual", "celeiro") var tipo: String = "totem"
var fantasma: bool = false
## Os dados salvos desta construção: {"id", "tipo", "nivel", "x", "z", "giro"}.
var dados: Dictionary = {}
var nivel: int = 1

## Modelo do Boneco de Treino (espantalho) e a altura dele em metros.
const MODELO_BONECO := preload("res://assets/modelos/construcoes/boneco_treino.glb")
const ALTURA_BONECO := 1.7

var _materiais: Array[StandardMaterial3D] = []
var _visuais: Array[Node] = []      # tudo que _montar_visual criou (para refazer ao subir de nível)
var _colisao: CollisionShape3D = null
var _raiz_visual: Node3D = null
var _luz: OmniLight3D = null
var _relogio_cura := 0.0


func _ready() -> void:
	nivel = int(dados.get("nivel", nivel))
	_montar_visual()
	if fantasma:
		return
	add_to_group("construcao")
	add_to_group("navegacao")   # Módulo 16: a malha de navegação contorna as construções
	if tipo == "fogueira":
		add_to_group("protecao")   # as Sombras respeitam o grupo "protecao"
	_criar_colisao()


## Os valores do nível atual (cura, raio, bonus_area, sorte...).
func _info() -> Dictionary:
	var niveis: Array = Catalogo.NIVEIS_CONSTRUCAO.get(tipo, [])
	return niveis[clampi(nivel, 1, niveis.size()) - 1] if not niveis.is_empty() else {}


func get_id() -> int:
	return int(dados.get("id", 0))


## O FamiliaManager mudou os dados (subiu de nível ou foi movida): atualiza.
func atualizar(novos: Dictionary) -> void:
	dados = novos
	global_position = Vector3(float(dados["x"]), 0.0, float(dados["z"]))
	rotation.y = float(dados.get("giro", 0.0))
	var novo_nivel := int(dados.get("nivel", 1))
	if novo_nivel != nivel:
		nivel = novo_nivel
		for no in _visuais:
			if is_instance_valid(no):
				remove_child(no)   # sai da cena já (o novo visual pode usar o nome "Visual")
				no.queue_free()
		_visuais.clear()
		_luz = null
		_montar_visual()
		if _colisao:
			remove_child(_colisao)
			_colisao.queue_free()
			_criar_colisao()


func _process(delta: float) -> void:
	if fantasma:
		return
	match tipo:
		"fogueira":
			# Fogo "tremendo"
			if _luz:
				_luz.light_energy = 2.5 + sin(Time.get_ticks_msec() / 90.0) * 0.4 + randf() * 0.2
		"cama":
			# À noite, 1 vez por segundo cura quem está perto (mais nos níveis altos)
			_relogio_cura += delta
			if _relogio_cura >= 1.0 and TimeManager.eh_noite():
				_relogio_cura = 0.0
				var info := _info()
				for no in get_tree().get_nodes_in_group("familia"):
					var membro := no as Node3D
					if membro and membro.global_position.distance_to(global_position) < float(info.get("raio", 3.0)):
						var v := membro.get_node_or_null("Vida") as Vida
						if v and v.esta_ferido():
							v.curar(float(info.get("cura", 3.0)) * FamiliaManager.mult_descanso())
		"toca":
			# A qualquer hora, 1 vez por segundo cura quem está perto da toca
			_relogio_cura += delta
			if _relogio_cura >= 1.0:
				_relogio_cura = 0.0
				var info := _info()
				for no in get_tree().get_nodes_in_group("familia"):
					var membro := no as Node3D
					if membro and membro.global_position.distance_to(global_position) < float(info.get("raio", 5.0)):
						var v := membro.get_node_or_null("Vida") as Vida
						if v and v.esta_ferido():
							v.curar(float(info.get("cura", 1.0)))


## Usado pelas Sombras (grupo "protecao"): true se o ponto está perto da fogueira.
func contem(ponto: Vector3) -> bool:
	return Vector2(ponto.x - global_position.x, ponto.z - global_position.z).length() < float(_info().get("raio", 5.0))


# ---------------------------------------------------------------------
# Interação com o pai (E)
# ---------------------------------------------------------------------
func get_texto_interacao() -> String:
	var info := _info()
	var titulo := "%s (nível %d)" % [info.get("titulo", tipo), nivel]
	match tipo:
		"cama":
			var casais := " · cabe %d casais" % int(info.get("casais", 1)) if int(info.get("casais", 1)) > 1 else ""
			return ("Dormir até de manhã — " + titulo + casais) if _pode_dormir() else (titulo + casais + ": só dá para dormir das 18h às 5h")
		"totem":
			return "%s · Área Segura +%s m" % [titulo, str(info.get("bonus_area", 2.0))]
		"fogueira":
			return "%s · espanta Sombras a %d m" % [titulo, int(info.get("raio", 5.0))]
		"altar":
			return "%s · %d sorteio(s) de sorte nos dons" % [titulo, int(info.get("sorte", 1))]
		"boneco":
			var n := contar_treinando()
			var quem := (" · %d treinando agora" % n) if n > 0 else (" · treinos só de dia" if TimeManager.eh_noite() else " · filhotes perto treinam")
			return "%s · Força e Agilidade +%s/s a %d m%s" % [titulo, str(info.get("treino", 0.6)), int(info.get("raio", 4.0)), quem]
		"toca":
			return "%s · descanso %sx · cura %s/s a %d m" % [titulo, str(info.get("descanso", 2.0)), str(info.get("cura", 1.0)), int(info.get("raio", 5.0))]
		"totem_espiritual":
			return "%s · dano mágico +%d%%" % [titulo, int(round((float(info.get("magia", 1.25)) - 1.0) * 100.0))]
		"celeiro":
			return "%s · estoque de comida %d/%d" % [titulo, int(FamiliaManager.estoque.get("fruta", 0)), FamiliaManager.limite_comida()]
	return titulo


## Boneco de Treino: {"treino": XP por segundo, "raio": metros}.
func get_treino() -> Dictionary:
	var info := _info()
	return {"treino": float(info.get("treino", 0.6)), "raio": float(info.get("raio", 4.0))}


## Quantos filhotes estão perto o bastante para treinar (só conta de dia).
func contar_treinando() -> int:
	if tipo != "boneco" or TimeManager.eh_noite():
		return 0
	var raio := float(_info().get("raio", 4.0))
	var n := 0
	for no in get_tree().get_nodes_in_group("filhote_boneco"):
		if (no as Node3D).global_position.distance_to(global_position) < raio:
			n += 1
	return n


## Linha extra do HUD quando o pai mira aqui: o que dá para fazer com a obra.
func get_texto_obras() -> String:
	var partes: Array[String] = []
	var custo := FamiliaManager.custo_melhoria(dados)
	if custo.is_empty():
		partes.append("Nível máximo")
	else:
		var proximo: Dictionary = Catalogo.NIVEIS_CONSTRUCAO[tipo][nivel]
		var itens: Array[String] = []
		for r in custo:
			itens.append("%d %s" % [custo[r], Catalogo.RECURSOS[r]["nome"]])
		var falta := "" if FamiliaManager.pode_pagar(custo) else " — faltam recursos"
		partes.append("[R] Melhorar para %s (%s)%s" % [proximo["titulo"], ", ".join(itens), falta])
	partes.append("[V] Mover")
	partes.append("[X] Demolir")
	return "     ".join(partes)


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
	# Tudo vai dentro de um nó que cresce 12% a cada nível
	var base := Node3D.new()
	base.name = "Visual"
	base.scale = Vector3.ONE * _escala()
	add_child(base)
	_visuais.append(base)
	_raiz_visual = base
	var info := _info()
	match tipo:
		"totem":
			var pedra := Color(0.5, 0.5, 0.55)
			_forma(_cilindro(0.35, 0.45, 0.5), Vector3(0, 0.25, 0), pedra)
			_forma(_cilindro(0.28, 0.35, 0.5), Vector3(0, 0.75, 0), pedra.lightened(0.1))
			_forma(_cilindro(0.2, 0.28, 0.5), Vector3(0, 1.25, 0), pedra)
			_forma(_esfera(0.22), Vector3(0, 1.7, 0), Color(0.4, 1.0, 0.5), true)
			if nivel >= 2:   # anel dourado no meio
				_forma(_anel(0.36, 0.05), Vector3(0, 1.0, 0), Color(1.0, 0.8, 0.3), true)
			if nivel >= 3:   # segundo cristal flutuando em cima
				_forma(_esfera(0.14), Vector3(0, 2.1, 0), Color(0.6, 1.0, 0.8), true)
		"cama":
			var largura := 1.8 if nivel >= 2 else 1.0   # Cama Dupla
			_forma(_caixa(Vector3(largura, 0.2, 1.8)), Vector3(0, 0.1, 0), Color(0.45, 0.3, 0.15))
			_forma(_caixa(Vector3(largura - 0.1, 0.15, 1.7)), Vector3(0, 0.27, 0), Color(0.35, 0.6, 0.25))
			if nivel >= 2:
				for lado in [-0.42, 0.42]:
					_forma(_caixa(Vector3(0.6, 0.15, 0.3)), Vector3(lado, 0.4, 0.7), Color(0.85, 0.8, 0.6))
			else:
				_forma(_caixa(Vector3(0.6, 0.15, 0.3)), Vector3(0, 0.4, 0.7), Color(0.85, 0.8, 0.6))
			if nivel >= 3:   # dossel de folhas
				for cx in [-largura / 2.0 + 0.05, largura / 2.0 - 0.05]:
					for cz in [-0.85, 0.85]:
						_forma(_cilindro(0.04, 0.04, 1.4), Vector3(cx, 0.7, cz), Color(0.45, 0.3, 0.15))
				_forma(_caixa(Vector3(largura + 0.2, 0.08, 2.0)), Vector3(0, 1.42, 0), Color(0.3, 0.55, 0.2))
		"fogueira":
			var pedras := 6 if nivel == 1 else 9
			var raio_pedras := 0.45 if nivel == 1 else 0.6
			for i in pedras:
				var a := i * TAU / pedras
				_forma(_esfera(0.15), Vector3(cos(a) * raio_pedras, 0.08, sin(a) * raio_pedras), Color(0.45, 0.45, 0.48))
			_forma(_cilindro(0.0, 0.25, 0.6), Vector3(0, 0.35, 0), Color(1.0, 0.5, 0.1), true)
			_forma(_cilindro(0.0, 0.15, 0.45), Vector3(0.1, 0.3, 0.05), Color(1.0, 0.85, 0.2), true)
			if nivel >= 3:
				_forma(_cilindro(0.0, 0.18, 0.55), Vector3(-0.12, 0.32, -0.08), Color(1.0, 0.35, 0.1), true)
				_forma(_cilindro(0.0, 0.12, 0.4), Vector3(0.05, 0.28, -0.15), Color(0.5, 0.7, 1.0), true)
			_luz = OmniLight3D.new()
			_luz.light_color = Color(1.0, 0.6, 0.25)
			_luz.omni_range = float(info.get("luz", 7.0))
			_luz.light_energy = 2.5
			_luz.position.y = 0.8
			add_child(_luz)
			_visuais.append(_luz)
		"altar":
			_forma(_caixa(Vector3(1.2, 0.3, 1.2)), Vector3(0, 0.15, 0), Color(0.45, 0.45, 0.5))
			_forma(_caixa(Vector3(0.7, 0.6, 0.7)), Vector3(0, 0.6, 0), Color(0.55, 0.55, 0.6))
			var cristal := _cilindro(0.0, 0.2, 0.8)
			cristal.radial_segments = 6
			_forma(cristal, Vector3(0, 1.3, 0), Color(0.45, 0.5, 1.0), true)
			var cantos := [] if nivel == 1 else ([Vector3(0.45, 0, 0.45), Vector3(-0.45, 0, -0.45)] if nivel == 2 else [Vector3(0.45, 0, 0.45), Vector3(-0.45, 0, -0.45), Vector3(0.45, 0, -0.45), Vector3(-0.45, 0, 0.45)])
			for canto in cantos:
				var c2 := _cilindro(0.0, 0.1, 0.45)
				c2.radial_segments = 6
				_forma(c2, canto + Vector3(0, 0.52, 0), Color(0.55, 0.6, 1.0), true)
			if nivel >= 3:
				_forma(_anel(0.5, 0.04), Vector3(0, 1.9, 0), Color(0.7, 0.75, 1.0), true)
			var luz := OmniLight3D.new()
			luz.light_color = Color(0.5, 0.55, 1.0)
			luz.omni_range = 4.0 + nivel
			luz.position.y = 1.3
			add_child(luz)
			_visuais.append(luz)
			if fantasma:
				luz.visible = false
		"toca":
			# Toca: monte de terra com entrada escura, coberta de folhas
			var terra := Color(0.42, 0.3, 0.18)
			_forma(_esfera(1.2), Vector3(0, 0.3, 0), terra)
			_forma(_esfera(0.55), Vector3(0, 0.35, 0.85), Color(0.08, 0.05, 0.03))   # entrada
			_forma(_esfera(1.0), Vector3(0, 0.85, -0.15), Color(0.3, 0.5, 0.22))     # folhas por cima
			if nivel >= 2:   # lanternas de cada lado da entrada
				for lado in [-0.9, 0.9]:
					_forma(_cilindro(0.04, 0.04, 0.9), Vector3(lado, 0.45, 1.0), Color(0.45, 0.3, 0.15))
					_forma(_esfera(0.11), Vector3(lado, 0.95, 1.0), Color(1.0, 0.75, 0.35), true)
			if nivel >= 3:   # flores e pedras em volta
				for i in 7:
					var a := i * TAU / 7.0
					_forma(_esfera(0.12), Vector3(cos(a) * 1.5, 0.08, sin(a) * 1.5), Color(0.55, 0.55, 0.58))
					_forma(_esfera(0.07), Vector3(cos(a + 0.4) * 1.4, 0.15, sin(a + 0.4) * 1.4), Color(1.0, 0.5, 0.7), true)
		"totem_espiritual":
			var madeira := Color(0.35, 0.22, 0.12)
			_forma(_cilindro(0.22, 0.3, 2.2), Vector3(0, 1.1, 0), madeira)
			_forma(_caixa(Vector3(0.9, 0.12, 0.25)), Vector3(0, 1.7, 0), madeira)   # braços
			_forma(_cilindro(0.0, 0.12, 0.35), Vector3(-0.35, 2.05, 0), madeira, false, Vector3(0, 0, 20))   # orelhas
			_forma(_cilindro(0.0, 0.12, 0.35), Vector3(0.35, 2.05, 0), madeira, false, Vector3(0, 0, -20))
			_forma(_esfera(0.13), Vector3(0, 2.3, 0), Color(0.45, 0.75, 1.0), true)   # chama azul no topo
			if nivel >= 2:
				for lado in [-0.45, 0.45]:
					_forma(_esfera(0.08), Vector3(lado, 1.85, 0), Color(1.0, 0.7, 0.25), true)
			if nivel >= 3:
				_forma(_anel(0.5, 0.04), Vector3(0, 2.3, 0), Color(0.7, 0.5, 1.0), true)
			var luz_t := OmniLight3D.new()
			luz_t.light_color = Color(0.5, 0.7, 1.0)
			luz_t.omni_range = 3.5 + nivel
			luz_t.position.y = 2.3
			add_child(luz_t)
			_visuais.append(luz_t)
			if fantasma:
				luz_t.visible = false
		"celeiro":
			var madeira := Color(0.55, 0.3, 0.18)
			var largura := 2.0 + 0.4 * (nivel - 1)
			_forma(_caixa(Vector3(largura, 1.4, 1.8)), Vector3(0, 0.7, 0), madeira)
			_forma(_caixa(Vector3(largura + 0.2, 0.15, 1.1)), Vector3(0, 1.62, 0.45), Color(0.45, 0.2, 0.12), false, Vector3(30, 0, 0))
			_forma(_caixa(Vector3(largura + 0.2, 0.15, 1.1)), Vector3(0, 1.62, -0.45), Color(0.45, 0.2, 0.12), false, Vector3(-30, 0, 0))
			_forma(_caixa(Vector3(0.7, 1.0, 0.05)), Vector3(0, 0.5, 0.91), Color(0.85, 0.8, 0.7))   # porta
			for i in nivel:   # cestos de frutinhas na frente
				_forma(_cilindro(0.22, 0.18, 0.3), Vector3(-largura / 2.0 + 0.35 + i * 0.5, 0.15, 1.2), Color(0.6, 0.45, 0.25))
				_forma(_esfera(0.18), Vector3(-largura / 2.0 + 0.35 + i * 0.5, 0.33, 1.2), Color(0.85, 0.15, 0.2))
		"boneco":
			# Espantalho (modelo .glb), ~1,7 m de altura; a base fica no chão
			var madeira := Color(0.5, 0.33, 0.17)
			var modelo := (MODELO_BONECO.instantiate() as Node3D)
			modelo.scale = Vector3.ONE * ALTURA_BONECO / 0.98
			_raiz_visual.add_child(modelo)
			if fantasma:
				_pintar_modelo_fantasma(modelo)
			if nivel >= 2:   # alvo vermelho e branco no peito
				_forma(_cilindro(0.17, 0.17, 0.03), Vector3(0, 1.08, 0.3), Color(0.9, 0.9, 0.9), false, Vector3(90, 0, 0))
				_forma(_cilindro(0.1, 0.1, 0.035), Vector3(0, 1.08, 0.31), Color(0.85, 0.15, 0.1), false, Vector3(90, 0, 0))
			if nivel >= 3:   # cerca de campo de treino em volta
				for i in 8:
					var a := i * TAU / 8.0
					_forma(_cilindro(0.04, 0.04, 0.5), Vector3(cos(a) * 1.1, 0.25, sin(a) * 1.1), madeira)
				_forma(_anel(1.1, 0.03), Vector3(0, 0.42, 0), madeira)


## Fantasma de posicionamento: troca o material do modelo por um transparente
## (verde/vermelho, pintado por pintar_fantasma).
func _pintar_modelo_fantasma(raiz: Node) -> void:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materiais.append(mat)
	for no in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _escala() -> float:
	return 1.0 + 0.12 * (nivel - 1)


func _criar_colisao() -> void:
	var tamanho := Vector3(1.0, 1.0, 1.0)
	match tipo:
		"totem": tamanho = Vector3(0.9, 1.9, 0.9)
		"cama": tamanho = Vector3(1.8 if nivel >= 2 else 1.0, 0.45, 1.8)
		"fogueira": tamanho = Vector3(1.0, 0.4, 1.0)
		"altar": tamanho = Vector3(1.2, 1.5, 1.2)
		"boneco": tamanho = Vector3(0.6, ALTURA_BONECO, 0.6)
		"toca": tamanho = Vector3(2.2, 1.2, 2.2)
		"totem_espiritual": tamanho = Vector3(0.7, 2.4, 0.7)
		"celeiro": tamanho = Vector3(2.0 + 0.4 * (nivel - 1), 1.8, 1.8)
	tamanho *= _escala()
	var forma := BoxShape3D.new()
	forma.size = tamanho
	_colisao = CollisionShape3D.new()
	_colisao.shape = forma
	_colisao.position.y = tamanho.y / 2.0
	add_child(_colisao)


func _forma(malha: Mesh, posicao: Vector3, cor: Color, brilha := false, giro_graus := Vector3.ZERO) -> void:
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
	m.rotation_degrees = giro_graus
	if fantasma:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(_raiz_visual if _raiz_visual else self).add_child(m)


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


func _anel(raio: float, espessura: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = raio - espessura
	t.outer_radius = raio + espessura
	return t


func _caixa(tamanho: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = tamanho
	return b
