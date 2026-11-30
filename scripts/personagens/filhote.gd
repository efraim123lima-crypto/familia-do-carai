# =====================================================================
# Filhote.gd  —  O boneco 3D de um filhote (provisório, feito de formas)
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "filhote.tscn" (grupo "familia"). Ele lê a ficha
# (DadosFilhote) para pintar o pelo, definir o tamanho e escrever o nome.
#
# Comportamento:
#   - segue a MÃE (padrão) ou o PAI (aperte E mirando nele para alternar)
#   - tem Vida; se chegar a 0, desmaia e volta para perto da mãe
#   - quando o dom desperta, usa sozinho os dons de combate/suporte:
#       Invocar Guardiões -> minions que atacam Sombras
#       Fogo de Raposa    -> bolinhas de fogo
#       Toque Curativo    -> cura a família por perto
#       Invocar Coletores -> minions que colhem recursos e trazem para o estoque
#       Faro Místico      -> recursos (e Sombras, se adolescente) brilham
#
# Quando você tiver um modelo .glb da raposa, é só trocar os nós
# Corpo/Cabeca/Orelhas/Cauda por ele. A lógica continua a mesma.
# =====================================================================
extends Node3D

## Tamanho do boneco em cada fase (o modelo é o mesmo; só a escala muda).
@export var escala_infantil: float = 0.65
@export var escala_adolescente: float = 0.85
@export var escala_adulto: float = 1.0
## Altura do modelo .glb na fase adulta (escala 1), em metros.
@export var altura_adulta: float = 1.6
## Vida em cada fase.
@export var vida_infantil: float = 40.0
@export var vida_adolescente: float = 70.0
@export var vida_adulto: float = 100.0
## Até que distância do "líder" (mãe ou pai) ele passeia.
@export var raio_passeio: float = 5.0
@export var raio_passeio_com_pai: float = 2.5
@export var velocidade: float = 1.2

var dados: DadosFilhote
var _modelo: Node3D = null
var _fisica: FisicaSecundaria = null
var _caminho_atual := ""
## Modelo das filhas (o mesmo em todas as fases; só o tamanho muda).
@export_file("*.glb") var modelo_menina: String = "res://assets/modelos/femeas/filho_crianca.glb"
var centro_passeio := Vector3.ZERO
var seguindo_pai := false
var _alvo := Vector3.ZERO
var _espera := 0.0
var _mae: Node3D = null
var _pai: Node3D = null
var _recarga_dom := 0.0
var _fala := ""            # frase temporária na plaquinha (Módulo 9)
var _tempo_fala := 0.0
var _relogio_placa := 0.0  # atualiza a placa 1 vez por segundo (ex.: % da gravidez)
# Módulo 15 — treino
var _relogio_treino := 0.0
var _andou := 0.0          # metros andados desde o último ponto de Agilidade
var _treinando := false    # está perto de um Boneco de Treino (de dia)
var _vida_antes := -1.0
## Quanto a cor da variação (Vermelha, Ártica...) tinge a textura do modelo .glb (0 a 1).
@export_range(0.0, 1.0, 0.05) var forca_tom_pelo: float = 0.55

@onready var placa: Label3D = $Placa
@onready var vida: Vida = $Vida
@onready var partes_com_pelo: Array[MeshInstance3D] = [$Corpo, $Cabeca, $OrelhaE, $OrelhaD, $Cauda]


## Chamado por quem cria o filhote, ANTES de colocá-lo na cena.
func configurar(ficha: DadosFilhote, centro: Vector3) -> void:
	dados = ficha
	centro_passeio = centro


func _ready() -> void:
	add_to_group("filhote_boneco")   # para os netos acharem a mãe deles, e os pares acharem o casal
	# Um material só para este filhote, com a cor do pelo dele
	var material := StandardMaterial3D.new()
	material.albedo_color = dados.cor_pelo
	for parte in partes_com_pelo:
		parte.material_override = material

	FamiliaManager.dom_despertou.connect(_on_dom_despertou)
	FamiliaManager.filhote_cresceu.connect(_on_filhote_cresceu)
	FamiliaManager.atributo_subiu.connect(_on_atributo_subiu)          # Módulo 15
	FamiliaManager.inimigo_derrotado.connect(_on_inimigo_derrotado)

	# Vida (Módulo 5)
	vida.mudar_maximo(_vida_maxima())
	vida.curar(vida.maximo)
	vida.mudou.connect(_on_vida_mudou)
	vida.mudou.connect(func(_a, _m): _atualizar_placa())
	vida.acabou.connect(_desmaiar)

	scale = Vector3.ONE * _escala_da_fase()
	_montar_modelo_3d()
	_atualizar_placa()
	_escolher_novo_alvo()


func _process(delta: float) -> void:
	var recarga_antes := _recarga_dom
	_usar_dom(delta)
	if recarga_antes <= 0.0 and _recarga_dom >= 1.0:
		FamiliaManager.treinar(dados, "magia", 3.0)   # usou o dom: treina Magia
	_treinar_no_boneco(delta)

	# Frase temporária e atualização da placa (1 vez por segundo)
	_tempo_fala -= delta
	_relogio_placa += delta
	if _relogio_placa >= 1.0:
		_relogio_placa = 0.0
		_atualizar_placa()

	# --- Seguir o líder: a mãe (padrão) ou o pai ---
	var lider := _get_lider()
	var raio := raio_passeio_com_pai if seguindo_pai else raio_passeio
	var correndo_ate_lider := false
	if lider:
		var ate_lider := global_position - lider.global_position
		ate_lider.y = 0.0
		if ate_lider.length() > raio * 1.5:
			correndo_ate_lider = true
			_espera = 0.0
			# alvo = um ponto a 1,5 m do líder, do lado em que o filhote está
			_alvo = lider.global_position + ate_lider.normalized() * 1.5

	# Parado um pouquinho? Espera o tempo acabar.
	if _espera > 0.0:
		_espera -= delta
		return

	var direcao := _alvo - global_position
	direcao.y = 0.0
	if direcao.length() < 0.1:
		_espera = randf_range(1.0, 3.0)
		_escolher_novo_alvo()
		return

	# Anda em direção ao alvo e vira o corpo para ele (a frente é o -Z)
	var vel_atual := velocidade * dados.get_mult_velocidade() * (3.5 if correndo_ate_lider else 1.0)
	var passo := minf(vel_atual * delta, direcao.length())
	global_position += direcao.normalized() * passo
	# Agilidade: 1 ponto de XP a cada 4 m andados
	_andou += passo
	if _andou >= 4.0:
		_andou -= 4.0
		FamiliaManager.treinar(dados, "agilidade", 1.0)
	var angulo_desejado := atan2(-direcao.x, -direcao.z)
	rotation.y = lerp_angle(rotation.y, angulo_desejado, 8.0 * delta)


func _get_lider() -> Node3D:
	if _mae == null:
		_mae = get_tree().get_first_node_in_group("mae") as Node3D
	if _pai == null:
		_pai = get_tree().get_first_node_in_group("pai") as Node3D
	if seguindo_pai and _pai:
		return _pai
	# Módulo 9: o par que veio de fora segue o seu casal; os netos seguem a mãe deles
	if dados.de_fora and dados.parceiro != "":
		var casal := _achar_boneco(dados.parceiro)
		if casal:
			return casal
	if dados.mae_nome != "":
		var mae_dele := _achar_boneco(dados.mae_nome)
		if mae_dele:
			return mae_dele
	return _mae


## Acha o boneco 3D de um membro da família pelo nome.
func _achar_boneco(nome: String) -> Node3D:
	for no in get_tree().get_nodes_in_group("filhote_boneco"):
		var ficha = no.get("dados")
		if ficha and ficha.nome == nome:
			return no as Node3D
	return null


func _escolher_novo_alvo() -> void:
	var angulo := randf() * TAU
	var raio := raio_passeio_com_pai if seguindo_pai else raio_passeio
	var distancia := randf() * raio
	# Passeia em volta do líder; se não houver ninguém, em volta da toca
	var lider := _get_lider()
	var centro := lider.global_position if lider else centro_passeio
	_alvo = centro + Vector3(cos(angulo), 0.0, sin(angulo)) * distancia
	# Módulo 15: de dia, às vezes vai treinar num Boneco de Treino perto da família
	if not seguindo_pai and not TimeManager.eh_noite() and randf() < 0.45:
		var boneco := _boneco_perto(centro, 15.0)
		if boneco:
			var r: float = boneco.call("get_treino")["raio"] * 0.6
			var a := randf() * TAU
			_alvo = boneco.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.8, r)


func _escala_da_fase() -> float:
	match dados.fase:
		DadosFilhote.Fase.INFANTIL: return escala_infantil
		DadosFilhote.Fase.ADOLESCENTE: return escala_adolescente
	return escala_adulto


## Vida máxima: a da fase + o bônus da Força treinada (Módulo 15).
func _vida_maxima() -> float:
	return _vida_da_fase() * dados.get_mult_vida()


# ---------------------------------------------------------------------
# Treino (Módulo 15)
# ---------------------------------------------------------------------

## O Boneco de Treino mais perto de "ponto" (até "alcance" metros), ou null.
func _boneco_perto(ponto: Vector3, alcance: float) -> Node3D:
	var melhor: Node3D = null
	var menor := alcance
	for no in get_tree().get_nodes_in_group("construcao"):
		if no.get("tipo") == "boneco":
			var d := (no as Node3D).global_position.distance_to(ponto)
			if d < menor:
				menor = d
				melhor = no
	return melhor


## De dia, perto de um Boneco de Treino: ganha Força e Agilidade a cada segundo.
func _treinar_no_boneco(delta: float) -> void:
	_relogio_treino += delta
	if _relogio_treino < 1.0:
		return
	var segundos := _relogio_treino
	_relogio_treino = 0.0
	var estava := _treinando
	_treinando = false
	if TimeManager.eh_noite():
		if estava: _atualizar_placa()
		return
	var boneco := _boneco_perto(global_position, 10.0)
	if boneco:
		var t: Dictionary = boneco.call("get_treino")
		if global_position.distance_to(boneco.global_position) < float(t["raio"]):
			_treinando = true
			FamiliaManager.treinar(dados, "forca", float(t["treino"]) * segundos)
			FamiliaManager.treinar(dados, "agilidade", float(t["treino"]) * segundos)
	if estava != _treinando:
		_atualizar_placa()


## Uma Sombra foi derrotada perto: quem estava por perto ganha Força.
func _on_inimigo_derrotado(posicao: Vector3) -> void:
	if global_position.distance_to(posicao) < 8.0:
		FamiliaManager.treinar(dados, "forca", 6.0)


## Levou um golpe e continua de pé: um pouquinho de Força.
func _on_vida_mudou(atual: float, _maximo: float) -> void:
	if _vida_antes >= 0.0 and atual < _vida_antes and atual > 0.0:
		FamiliaManager.treinar(dados, "forca", 1.0)
	_vida_antes = atual


func _on_atributo_subiu(f: DadosFilhote, atributo: String, _valor: int) -> void:
	if f != dados:
		return
	_falar({"forca": "Fiquei mais forte!", "agilidade": "Estou mais rápido(a)!", "magia": "Meu dom ficou mais forte!"}[atributo])
	if atributo == "forca":
		var cheia := vida.atual >= vida.maximo
		vida.mudar_maximo(_vida_maxima())
		if cheia:
			vida.curar(vida.maximo)
	_atualizar_placa()


func _vida_da_fase() -> float:
	match dados.fase:
		DadosFilhote.Fase.INFANTIL: return vida_infantil
		DadosFilhote.Fase.ADOLESCENTE: return vida_adolescente
	return vida_adulto


func _atualizar_placa() -> void:
	var linhas: Array[String] = [dados.nome, "%s · %s" % [dados.variacao, dados.get_nome_fase()]]
	if _tempo_fala > 0.0:
		linhas.push_front("\"%s\"" % _fala)
	if dados.dom_desperto:
		linhas.append("Dom: " + dados.get_nome_dom_completo())
		placa.modulate = dados.get_cor_raridade()   # a cor da placa mostra a raridade
		_atualizar_aura()
	if dados.parceiro != "":
		linhas.append("Par: " + dados.parceiro)
	if dados.esta_gravida():
		linhas.append("Grávida %d%%" % int(dados.get_progresso_gravidez()))
	if seguindo_pai:
		linhas.append("(com o pai)")
	if _treinando:
		linhas.append("Treinando...")
	if vida and vida.esta_ferido():
		linhas.append("Vida " + vida.texto())
	placa.text = "\n".join(linhas)
	# A plaquinha não deve encolher junto com o filhote
	placa.scale = Vector3.ONE / scale.x


# ---------------------------------------------------------------------
# Interação com o pai (tecla E): vir junto / ficar com a mãe
# ---------------------------------------------------------------------
func get_texto_interacao() -> String:
	if seguindo_pai:
		return "Mandar %s ficar com a mãe" % dados.nome
	return "Chamar %s para vir junto" % dados.nome


func interagir() -> void:
	seguindo_pai = not seguindo_pai
	_espera = 0.0
	_escolher_novo_alvo()
	_atualizar_placa()


# ---------------------------------------------------------------------
# Família (tecla H, Módulo 9): formar casal / pedir filhote
# ---------------------------------------------------------------------
func get_texto_familia() -> String:
	if not dados.eh_adulto():
		return ""
	if dados.parceiro == "":
		return "Chamar um par para %s" % dados.nome
	var femea := FamiliaManager.get_femea_do_casal(dados)
	if femea and femea.esta_gravida():
		return ""
	return "Pedir um filhote a %s e %s" % [dados.nome, dados.parceiro]


func formar_familia() -> void:
	var msg := ""
	if dados.parceiro == "":
		msg = FamiliaManager.chamar_parceiro(dados)
	else:
		msg = FamiliaManager.pedir_filhote(dados)
	FamiliaManager.avisar(msg)
	_falar("Oba!" if not msg.begins_with("Cada") and not msg.contains("cheia") else "Hmm...")


func _falar(frase: String) -> void:
	_fala = frase
	_tempo_fala = 3.0
	_atualizar_placa()


# ---------------------------------------------------------------------
# Dons em ação (Módulo 5)
# ---------------------------------------------------------------------
func _usar_dom(delta: float) -> void:
	_recarga_dom -= delta
	if not dados.dom_desperto or _recarga_dom > 0.0:
		return
	# "adolescente" aqui quer dizer "fase forte": vale para adolescentes E adultos
	var adolescente := dados.fase != DadosFilhote.Fase.INFANTIL

	# --- Raridade: Comum 1.0x ... Mítico 3.0x ---
	var poder := dados.get_poder_dom()            # multiplica dano e cura
	var extra := dados.get_minions_extra()         # minions a mais (Guardiões e Coletores)
	var alcance := 1.0 + (poder - 1.0) * 0.3       # alcance cresce um pouco
	var rapidez := 1.0 / (1.0 + (poder - 1.0) * 0.5)   # recarga fica mais curta

	match dados.dom_id:
		"guardioes":
			if Guardiao.hostil_mais_perto(get_tree(), global_position, 8.0 * alcance) == null:
				return
			var quantidade := (2 if adolescente else 1) + extra
			for i in quantidade:
				var g := Guardiao.new()
				g.dono = self
				g.dano = (7.0 if adolescente else 4.0) * poder
				get_tree().current_scene.add_child(g)
				g.global_position = global_position + Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.5, 0.5))
			print("[Dom] %s invocou %d guardião(ões)!" % [dados.nome, quantidade])
			SomManager.tocar_em("magia", global_position)
			_recarga_dom = 25.0 * rapidez

		"fogo":
			var alvo := Guardiao.hostil_mais_perto(get_tree(), global_position, (9.0 if adolescente else 6.0) * alcance)
			if alvo == null:
				return
			var chama := ChamaRaposa.new()
			chama.alvo = alvo
			chama.dano = (12.0 if adolescente else 6.0) * poder
			get_tree().current_scene.add_child(chama)
			chama.global_position = global_position + Vector3(0, 0.6, 0)
			SomManager.tocar_em("magia", global_position, -6.0)
			_recarga_dom = (1.5 if adolescente else 2.5) * rapidez

		"cura":
			var raio_cura := (6.0 if adolescente else 4.0) * alcance
			var curou := false
			for no in get_tree().get_nodes_in_group("familia"):
				var membro := no as Node3D
				if membro == null or membro.global_position.distance_to(global_position) > raio_cura:
					continue
				var v := membro.get_node_or_null("Vida") as Vida
				if v and v.esta_ferido():
					v.curar((10.0 if adolescente else 5.0) * poder)
					curou = true
			_recarga_dom = 3.0 * rapidez if curou else 0.5

		# --- Módulo 6: dons de coleta e exploração ---
		"coletores":
			# Infantil: só frutinhas. Adolescente: qualquer recurso.
			var fontes := _fontes_perto(10.0 * alcance, "fruta" if not adolescente else "")
			if fontes.is_empty():
				_recarga_dom = 2.0
				return
			var quantidade := (3 if adolescente else 1) + extra
			for i in quantidade:
				var c := Coletor.new()
				c.dono = self
				c.fonte = fontes[i % fontes.size()]   # espalha os minions pelas fontes
				get_tree().current_scene.add_child(c)
				c.global_position = global_position + Vector3(0, 1.0, 0)
			print("[Dom] %s invocou %d coletor(es)!" % [dados.nome, quantidade])
			SomManager.tocar_em("magia", global_position)
			_recarga_dom = (12.0 if adolescente else 20.0) * rapidez

		"farejar":
			# Faz as fontes por perto brilharem; adolescente também revela as Sombras.
			var raio_faro := (14.0 if adolescente else 8.0) * alcance
			for fonte in _fontes_perto(raio_faro, ""):
				fonte.call("revelar", 1.0)
			if adolescente:
				for no in get_tree().get_nodes_in_group("hostil"):
					var h := no as Node3D
					if h and h.global_position.distance_to(global_position) < raio_faro:
						h.call("revelar", 1.0)
			_recarga_dom = 0.5

		# --- Módulo 8: dons novos ---
		"escudo":
			# Escudo para todos da família por perto (inclusive ele mesmo)
			var raio_escudo := (5.0 if adolescente else 3.5) * alcance
			var valor := (20.0 if adolescente else 10.0) * poder
			for membro in _familia_perto(raio_escudo):
				(membro.get_node("Vida") as Vida).dar_escudo(valor)
			SomManager.tocar_em("dom", global_position, -6.0)
			_recarga_dom = 12.0 * rapidez

		"raio":
			var alvo := Guardiao.hostil_mais_perto(get_tree(), global_position, (14.0 if adolescente else 10.0) * alcance)
			if alvo == null:
				return
			alvo.call("receber_ataque", (30.0 if adolescente else 15.0) * poder, global_position)
			_desenhar_raio(alvo.global_position)
			SomManager.tocar_em("trovao", alvo.global_position, 4.0)
			_recarga_dom = (4.0 if adolescente else 6.0) * rapidez

		"raizes":
			var raio_raizes := (9.0 if adolescente else 6.0) * alcance
			var segundos := (4.0 if adolescente else 2.5) * poder
			var prendeu := false
			for no in get_tree().get_nodes_in_group("hostil"):
				var h := no as Node3D
				if h and h.global_position.distance_to(global_position) < raio_raizes:
					h.call("prender", segundos)
					prendeu = true
			_recarga_dom = 6.0 * rapidez if prendeu else 0.5

		"luz_lunar":
			# Só funciona à noite: o filhote brilha e queima Sombras por perto
			var luz := _get_luz_lunar()
			luz.visible = TimeManager.eh_noite()
			luz.omni_range = (9.0 if adolescente else 6.0) * alcance
			if TimeManager.eh_noite():
				for no in get_tree().get_nodes_in_group("hostil"):
					var h := no as Node3D
					if h and h.global_position.distance_to(global_position) < luz.omni_range:
						h.call("receber_ataque", (6.0 if adolescente else 3.0) * poder, global_position)
			_recarga_dom = 1.0

		"fartura":
			var quantas := 2 if adolescente else 1
			var rebrotou := 0
			for no in get_tree().get_nodes_in_group("fonte_recurso"):
				var f := no as Node3D
				if rebrotou >= quantas:
					break
				if f and f.call("esta_vazia") and f.global_position.distance_to(global_position) < (12.0 if adolescente else 8.0) * alcance:
					f.call("rebrotar")
					rebrotou += 1
			if rebrotou > 0:
				print("[Dom] %s fez %d fonte(s) rebrotar!" % [dados.nome, rebrotou])
				SomManager.tocar_em("dom", global_position, -4.0)
				_recarga_dom = (18.0 if adolescente else 30.0) * rapidez
			else:
				_recarga_dom = 3.0


## Membros da família (com Vida) a até "raio" metros deste filhote.
func _familia_perto(raio: float) -> Array[Node3D]:
	var lista: Array[Node3D] = []
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro and membro.get_node_or_null("Vida") and membro.global_position.distance_to(global_position) < raio:
			lista.append(membro)
	return lista


## Raio Celeste: uma coluna de luz que aparece por um instante em cima do alvo.
func _desenhar_raio(onde: Vector3) -> void:
	var coluna := CylinderMesh.new()
	coluna.top_radius = 0.08
	coluna.bottom_radius = 0.15
	coluna.height = 14.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.9, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.7, 0.85, 1.0)
	mat.emission_energy_multiplier = 6.0
	var raio_visual := MeshInstance3D.new()
	raio_visual.mesh = coluna
	raio_visual.material_override = mat
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.7, 0.85, 1.0)
	flash.light_energy = 6.0
	flash.omni_range = 6.0
	flash.position.y = -6.0
	raio_visual.add_child(flash)
	get_tree().current_scene.add_child(raio_visual)
	raio_visual.global_position = onde + Vector3(0, 7.0, 0)
	get_tree().create_timer(0.15).timeout.connect(raio_visual.queue_free)


## Luz da Lua: uma luz azulada presa no filhote (criada na primeira vez).
func _get_luz_lunar() -> OmniLight3D:
	var luz := get_node_or_null("LuzLunar") as OmniLight3D
	if luz == null:
		luz = OmniLight3D.new()
		luz.name = "LuzLunar"
		luz.light_color = Color(0.6, 0.7, 1.0)
		luz.light_energy = 2.0
		luz.position.y = 1.0
		add_child(luz)
	return luz


## Lendário e Mítico ganham uma aura de luz da cor da raridade.
func _atualizar_aura() -> void:
	var aura := get_node_or_null("Aura") as OmniLight3D
	var tem_aura := dados.dom_raridade in ["lendario", "mitico"]
	if not tem_aura:
		if aura:
			aura.queue_free()
		return
	if aura == null:
		aura = OmniLight3D.new()
		aura.name = "Aura"
		aura.position.y = 0.8
		add_child(aura)
	aura.light_color = dados.get_cor_raridade()
	aura.omni_range = 2.5
	aura.light_energy = 2.0 if dados.dom_raridade == "mitico" else 1.0


## Fontes de recurso com carga a até "raio" metros. tipo "" = qualquer tipo.
func _fontes_perto(raio: float, tipo: String) -> Array[Node3D]:
	var achadas: Array[Node3D] = []
	for no in get_tree().get_nodes_in_group("fonte_recurso"):
		var f := no as Node3D
		if f == null or f.global_position.distance_to(global_position) > raio:
			continue
		if not f.call("tem_recurso"):
			continue
		if tipo != "" and f.get("tipo") != tipo:
			continue
		achadas.append(f)
	return achadas


## Vida chegou a 0: desmaia e acorda perto da mãe, com metade da vida.
func _desmaiar() -> void:
	print("[Combate] %s desmaiou e voltou para perto da mãe." % dados.nome)
	seguindo_pai = false
	var mae := _get_lider()
	if mae:
		global_position = mae.global_position + Vector3(1, 0, 0)
		global_position.y = 0.0
	vida.curar(vida.maximo * 0.5)
	_escolher_novo_alvo()


func _on_dom_despertou(f: DadosFilhote) -> void:
	if f != dados:
		return   # o aviso é de outro filhote
	_atualizar_placa()
	# Pequeno "pulo" de alegria
	var tween := create_tween()
	tween.tween_property(self, "position:y", 0.6, 0.15)
	tween.tween_property(self, "position:y", 0.0, 0.25)


## Qual .glb usar:
##   - Filhas: sempre o modelo da menina (modelo_menina), em todas as fases;
##     ao crescer só muda o tamanho.
##   - Filhos: o .glb sorteado de machos/ no nascimento (dados.modelo),
##     o mesmo em todas as fases.
func _caminho_modelo_da_fase() -> String:
	if dados.sexo != "macho":
		# Filhas: só o modelo fixo da menina (nunca sorteio de pasta)
		return modelo_menina if CatalogoModelos.existe(modelo_menina) else ""
	if not CatalogoModelos.existe(dados.modelo):
		dados.modelo = CatalogoModelos.sortear(dados.sexo)   # save antigo ou arquivo removido
	return dados.modelo


## Coloca o .glb da fase em pé, virado para a frente, com a altura de adulto
## igual a "altura_adulta" e a sola dos pés em y = 0. Como o filhote inteiro
## é que muda de escala ao crescer, os pés continuam no chão.
## Também liga a física (FisicaSecundaria: animação + molas) sozinha.
func _montar_modelo_3d() -> void:
	var caminho := _caminho_modelo_da_fase()
	if caminho == "":
		return   # sem modelo: fica o boneco de formas simples
	var cena := load(caminho) as PackedScene
	if cena == null:
		push_warning("Filhote: não consegui abrir o modelo %s" % caminho)
		return
	_caminho_atual = caminho
	_modelo = cena.instantiate() as Node3D
	_modelo.name = "Modelo"
	add_child(_modelo)

	# Mede o modelo (sem escala) e ajusta: altura de adulto, pés no chão, centrado
	var caixa := _medir_modelo(_modelo)
	var altura := maxf(caixa.size.y, 0.001)
	var base := Basis(Vector3.UP, PI) * (altura_adulta / altura)   # os modelos olham para +Z
	var ponto_base := Vector3(caixa.get_center().x, caixa.position.y, caixa.get_center().z)
	_modelo.transform = Transform3D(base, -(base * ponto_base))

	# Física: animação procedural + SpringBoneSimulator3D nos ossos que o modelo tiver
	_fisica = FisicaSecundaria.new()
	_fisica.name = "Fisica"
	_fisica.modelo = _modelo
	_fisica.tipo_personagem = "crianca"   # filhotes nunca usam a região "seios"
	add_child(_fisica)
	_fisica.definir_tom(dados.cor_pelo, forca_tom_pelo)

	var adaptador := get_node_or_null("AdaptadorModelo")
	if adaptador:
		var lista: Array[Node3D] = [_modelo]
		adaptador.definir_modelos(lista)


## Tira o modelo e a física atuais e monta os da fase nova.
func _trocar_modelo_3d() -> void:
	for no in [_modelo, _fisica]:
		if no and is_instance_valid(no):
			remove_child(no)
			no.queue_free()
	_modelo = null
	_fisica = null
	_montar_modelo_3d()


## Caixa (AABB) de todas as malhas do modelo, no espaço do próprio modelo.
func _medir_modelo(raiz: Node3D) -> AABB:
	var caixa := AABB()
	var primeira := true
	var inversa := raiz.global_transform.affine_inverse()
	for no in raiz.find_children("*", "MeshInstance3D", true, false):
		var malha := no as MeshInstance3D
		if malha.mesh == null:
			continue
		var c := (inversa * malha.global_transform) * malha.get_aabb()
		caixa = c if primeira else caixa.merge(c)
		primeira = false
	return caixa


func _on_filhote_cresceu(f: DadosFilhote) -> void:
	if f != dados:
		return
	# Filha que vira adolescente troca a menina pela adolescente;
	# depois disso (e nos filhos) só o tamanho muda.
	if _caminho_modelo_da_fase() != _caminho_atual:
		_trocar_modelo_3d()
	vida.mudar_maximo(_vida_maxima())   # adolescente ou adulto (+ Força treinada)
	# Cresce devagar em 1,5 segundo
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * _escala_da_fase(), 1.5)
	tween.tween_callback(_atualizar_placa)
