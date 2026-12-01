# =====================================================================
# MenuConstrucao.gd  —  Menu de construção + posicionamento (Módulo 8)
# ---------------------------------------------------------------------
# Vai no nó "MenuConstrucao" (CanvasLayer) da cena do mundo.
#
# Passo a passo do jogador:
#   1) aperta B  -> o jogo pausa e abre a lista do que dá para construir
#   2) clica numa construção (só fica clicável se tiver recursos)
#   3) o jogo volta e aparece um "fantasma" transparente onde o pai olha
#        verde = pode construir aqui | vermelho = não pode
#        rodinha do mouse = girar
#   4) clique esquerdo = construir (gasta os recursos)
#      clique direito, Esc ou B = cancelar
#
# Módulo 14 — mirando numa construção que já existe:
#   R = melhorar (paga o próximo nível)
#   V = mover (o mesmo fantasma, sem custo)
#   X = demolir (aperte X de novo em 3 s para confirmar; volta metade do gasto)
# =====================================================================
extends CanvasLayer

const CENA_CONSTRUCAO := preload("res://cenas/mundo/construcao.tscn")
const DISTANCIA_MAXIMA := 8.0       # até onde a mira alcança para construir
const ESPACO_MINIMO := 1.8          # distância mínima entre construções

var _painel: PanelContainer
var _lista: VBoxContainer
var _aviso: Label                   # texto embaixo da mira durante o posicionamento

var _tipo_escolhido := ""           # "" = não está posicionando nada
var _movendo_id := 0                # > 0 = está MOVENDO a construção com este id
var _demolir_id := 0                # construção esperando o 2º X
var _demolir_ate := 0               # até quando (ms) o 2º X vale
var _fantasma: Node3D = null
var _giro := 0.0
var _posicao_valida := false


func _ready() -> void:
	add_to_group("menu_construcao")
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # o menu funciona com o jogo pausado
	_montar_tela()
	_painel.hide()


func esta_aberto() -> bool:
	return _painel.visible


func esta_posicionando() -> bool:
	return _tipo_escolhido != ""


## Abre/fecha o menu (o pai chama isto ao apertar B).
func alternar() -> void:
	if esta_posicionando():
		_cancelar()
	elif esta_aberto():
		_fechar_menu()
	else:
		_abrir_menu()


# ---------------------------------------------------------------------
# Menu
# ---------------------------------------------------------------------
func _abrir_menu() -> void:
	_preencher_lista()
	_painel.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _fechar_menu() -> void:
	_painel.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _preencher_lista() -> void:
	for filho in _lista.get_children():
		filho.queue_free()

	for tipo in Catalogo.CONSTRUCOES:
		var info: Dictionary = Catalogo.CONSTRUCOES[tipo]
		var feitas := FamiliaManager.contar_construcoes(tipo)
		var linha := HBoxContainer.new()
		linha.add_theme_constant_override("separation", 12)
		var botao := Button.new()
		botao.text = "%s   (%d/%d)" % [info["nome"], feitas, info["limite"]]
		botao.alignment = HORIZONTAL_ALIGNMENT_LEFT
		botao.custom_minimum_size = Vector2(250, 0)
		botao.tooltip_text = _texto_custo(info["custo"])
		botao.disabled = feitas >= info["limite"] or not FamiliaManager.pode_pagar(info["custo"])
		botao.pressed.connect(_escolher.bind(tipo))
		linha.add_child(botao)
		linha.add_child(Icones.linha(info["custo"], 26))   # custo com ícones (vermelho = falta)
		_lista.add_child(linha)

		var descricao := Label.new()
		descricao.text = "     " + info["descricao"]
		descricao.add_theme_font_size_override("font_size", 14)
		descricao.modulate = Color(0.8, 0.8, 0.8)
		descricao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lista.add_child(descricao)

	var estoque_titulo := Label.new()
	estoque_titulo.text = "
Seu estoque:"
	_lista.add_child(estoque_titulo)
	var estoque := HBoxContainer.new()
	estoque.add_theme_constant_override("separation", 14)
	for id in Catalogo.RECURSOS:
		var qtd := str(FamiliaManager.estoque.get(id, 0))
		if id == "fruta":
			qtd += "/%d" % FamiliaManager.limite_comida()
		estoque.add_child(Icones.item(id, qtd, 30))
	_lista.add_child(estoque)


func _texto_custo(custo: Dictionary) -> String:
	var partes: Array[String] = []
	for id in custo:
		partes.append("%d %s" % [custo[id], Catalogo.RECURSOS[id]["nome"]])
	return ", ".join(partes)


func _escolher(tipo: String) -> void:
	_fechar_menu()
	_tipo_escolhido = tipo
	_movendo_id = 0
	_giro = 0.0
	_criar_fantasma(tipo, 1)


func _criar_fantasma(tipo: String, nivel: int) -> void:
	_fantasma = CENA_CONSTRUCAO.instantiate() as Node3D
	_fantasma.set("tipo", tipo)
	_fantasma.set("nivel", nivel)
	_fantasma.set("fantasma", true)
	get_tree().current_scene.add_child(_fantasma)


# ---------------------------------------------------------------------
# Obras numa construção existente (Módulo 14) — o pai chama estas
# ---------------------------------------------------------------------
func melhorar(alvo: Node) -> void:
	var id: int = alvo.call("get_id")
	FamiliaManager.avisar(FamiliaManager.melhorar_construcao(id))


func mover(alvo: Node) -> void:
	if esta_posicionando() or esta_aberto():
		return
	var dados := FamiliaManager.get_construcao(alvo.call("get_id"))
	if dados.is_empty():
		return
	_tipo_escolhido = dados["tipo"]
	_movendo_id = int(dados["id"])
	_giro = float(dados.get("giro", 0.0))
	_criar_fantasma(_tipo_escolhido, int(dados.get("nivel", 1)))


func demolir(alvo: Node) -> void:
	var id: int = alvo.call("get_id")
	var dados := FamiliaManager.get_construcao(id)
	if dados.is_empty():
		return
	if _demolir_id == id and Time.get_ticks_msec() <= _demolir_ate:
		_demolir_id = 0
		FamiliaManager.avisar(FamiliaManager.demolir_construcao(id))
		return
	_demolir_id = id
	_demolir_ate = Time.get_ticks_msec() + 3000
	var nome: String = FamiliaManager.info_nivel(dados).get("titulo", dados["tipo"])
	FamiliaManager.avisar("Demolir %s? Aperte X de novo para confirmar (volta metade do que gastou)." % nome)


# ---------------------------------------------------------------------
# Posicionamento
# ---------------------------------------------------------------------
func _physics_process(_delta: float) -> void:
	_aviso.visible = esta_posicionando()
	if not esta_posicionando() or get_tree().paused:
		return
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	if pai == null:
		return
	var camera := pai.get_node("Cabeca/Camera3D") as Camera3D

	# Um "raio" sai da câmera para frente e vê onde bate no chão
	var origem := camera.global_position
	var fim := origem - camera.global_basis.z * DISTANCIA_MAXIMA
	var consulta := PhysicsRayQueryParameters3D.create(origem, fim)
	consulta.exclude = [(pai as CollisionObject3D).get_rid()]
	var acerto := pai.get_world_3d().direct_space_state.intersect_ray(consulta)

	var ponto: Vector3
	if acerto.is_empty():
		# Olhando para o céu: coloca 4 m à frente do pai
		ponto = pai.global_position - pai.global_basis.z * 4.0
	else:
		ponto = acerto["position"]
	ponto.y = 0.0

	_fantasma.global_position = ponto
	_fantasma.rotation.y = _giro
	var motivo := _motivo_invalido(ponto)
	_posicao_valida = motivo == ""
	_fantasma.call("pintar_fantasma", _posicao_valida)
	var nome: String = Catalogo.CONSTRUCOES[_tipo_escolhido]["nome"]
	var verbo := "colocar" if _movendo_id > 0 else "construir"
	_aviso.text = ("[Clique] %s %s aqui   [Rodinha] girar   [Botão direito/Esc] cancelar" % [verbo, nome]) if _posicao_valida else ("Não dá para %s aqui: %s" % [verbo, motivo])


## "" se pode construir no ponto; senão, o motivo.
func _motivo_invalido(ponto: Vector3) -> String:
	var info: Dictionary = Catalogo.CONSTRUCOES[_tipo_escolhido]
	if info["so_area_segura"]:
		var dentro := false
		for z in get_tree().get_nodes_in_group("zona_segura"):
			if z.call("contem", ponto):
				dentro = true
		if not dentro:
			return "só dentro da Área Segura"
	for no in get_tree().get_nodes_in_group("construcao"):
		if _movendo_id > 0 and no.call("get_id") == _movendo_id:
			continue   # a própria construção que está sendo movida
		if (no as Node3D).global_position.distance_to(ponto) < ESPACO_MINIMO:
			return "muito perto de outra construção"
	for no in get_tree().get_nodes_in_group("fonte_recurso"):
		if (no as Node3D).global_position.distance_to(ponto) < 1.5:
			return "em cima de uma fonte de recurso"
	if _movendo_id == 0 and not FamiliaManager.pode_pagar(info["custo"]):
		return "faltam recursos"
	return ""


func _input(event: InputEvent) -> void:
	if not esta_posicionando() or get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_confirmar()
			MOUSE_BUTTON_RIGHT:
				_cancelar()
			MOUSE_BUTTON_WHEEL_UP:
				_giro += deg_to_rad(15.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_giro -= deg_to_rad(15.0)
		get_viewport().set_input_as_handled()   # o pai não "golpeia" ao clicar
	elif event.is_action_pressed("ui_cancel"):
		_cancelar()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# Esc também fecha o menu de lista
	if not esta_aberto():
		return
	var apertou_b: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B
	if event.is_action_pressed("ui_cancel") or apertou_b:
		_fechar_menu()
		get_viewport().set_input_as_handled()


func _confirmar() -> void:
	if not _posicao_valida:
		return
	if _movendo_id > 0:
		FamiliaManager.mover_construcao(_movendo_id, _fantasma.global_position, _giro)
	else:
		var info: Dictionary = Catalogo.CONSTRUCOES[_tipo_escolhido]
		if FamiliaManager.pagar(info["custo"]):
			FamiliaManager.construir(_tipo_escolhido, _fantasma.global_position, _giro)
	_cancelar()


func _cancelar() -> void:
	if is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null
	_tipo_escolhido = ""
	_movendo_id = 0


# ---------------------------------------------------------------------
# Montagem da tela por código
# ---------------------------------------------------------------------
func _montar_tela() -> void:
	_painel = PanelContainer.new()
	_painel.anchor_left = 0.5
	_painel.anchor_right = 0.5
	_painel.anchor_top = 0.5
	_painel.anchor_bottom = 0.5
	_painel.offset_left = -360.0
	_painel.offset_right = 360.0
	_painel.offset_top = -290.0
	_painel.offset_bottom = 290.0
	add_child(_painel)

	var margem := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margem.add_theme_constant_override(lado, 16)
	_painel.add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 8)
	margem.add_child(coluna)

	var titulo := Label.new()
	titulo.text = "Construir"
	titulo.add_theme_font_size_override("font_size", 24)
	coluna.add_child(titulo)

	var rolagem := ScrollContainer.new()   # Módulo 14: mais construções -> rola
	rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	coluna.add_child(rolagem)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 4)
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rolagem.add_child(_lista)

	var fechar := Button.new()
	fechar.text = "Fechar (Esc ou B)"
	fechar.pressed.connect(_fechar_menu)
	coluna.add_child(fechar)

	# Aviso embaixo da mira (aparece só durante o posicionamento)
	_aviso = Label.new()
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 20)
	_aviso.add_theme_color_override("font_outline_color", Color.BLACK)
	_aviso.add_theme_constant_override("outline_size", 6)
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.anchor_top = 0.5
	_aviso.anchor_bottom = 0.5
	_aviso.offset_left = -400.0
	_aviso.offset_right = 400.0
	_aviso.offset_top = 70.0
	_aviso.offset_bottom = 110.0
	_aviso.visible = false
	add_child(_aviso)
