# =====================================================================
# MenuPausa.gd  —  Menu de pausa (tecla Esc) dentro do mundo (Módulo 13)
# ---------------------------------------------------------------------
# Vai no nó "MenuPausa" (CanvasLayer) da cena do mundo.
#   Esc -> abre/fecha (só quando nenhum outro menu estiver aberto)
#   Continuar · Salvar · Opções · Voltar ao menu (salva) · Sair do jogo (salva)
# =====================================================================
extends CanvasLayer

var _fundo: ColorRect
var _painel: PanelContainer
var _aviso: Label


func _ready() -> void:
	add_to_group("menu_pausa")
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS   # precisa funcionar com o jogo pausado
	_montar_tela()
	_fundo.hide()


func esta_aberto() -> bool:
	return _fundo.visible


# _input vem antes dos outros scripts: assim o Esc abre a pausa em vez de só soltar o mouse
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if esta_aberto():
		if _painel.visible:   # (se as Opções estiverem abertas, use o botão Voltar delas)
			fechar()
			get_viewport().set_input_as_handled()
		return
	if get_tree().paused:
		return   # outro menu (guarda-roupa, construção, árvore) está aberto: ele cuida do Esc
	var construcao = get_tree().get_first_node_in_group("menu_construcao")
	if construcao and construcao.esta_posicionando():
		return   # Esc cancela a construção, não abre a pausa
	abrir()
	get_viewport().set_input_as_handled()


func abrir() -> void:
	_aviso.text = ""
	_painel.show()
	_fundo.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func fechar() -> void:
	_fundo.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_salvar() -> void:
	if SaveManager.salvar("manual"):
		_aviso.text = "Jogo salvo! " + TimeManager.get_texto_relogio()


func _on_opcoes() -> void:
	_painel.hide()
	var tela := TelaOpcoes.new()
	tela.fechou.connect(func(): _painel.show())
	_fundo.add_child(tela)


func _on_sair() -> void:
	SaveManager.salvar("ao sair")
	get_tree().quit()


func _montar_tela() -> void:
	_fundo = ColorRect.new()
	_fundo.color = Color(0, 0, 0, 0.6)
	_fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fundo)

	_painel = PanelContainer.new()
	_painel.anchor_left = 0.5
	_painel.anchor_right = 0.5
	_painel.anchor_top = 0.5
	_painel.anchor_bottom = 0.5
	_painel.offset_left = -190.0
	_painel.offset_right = 190.0
	_painel.offset_top = -200.0
	_painel.offset_bottom = 200.0
	_fundo.add_child(_painel)

	var margem := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margem.add_theme_constant_override(lado, 20)
	_painel.add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 10)
	margem.add_child(coluna)

	var titulo := Label.new()
	titulo.text = "Pausado"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 30)
	coluna.add_child(titulo)

	_botao(coluna, "Continuar", fechar)
	_botao(coluna, "Salvar", _on_salvar)
	_botao(coluna, "Opções", _on_opcoes)
	_botao(coluna, "Voltar ao menu (salva)", func(): SaveManager.voltar_ao_menu())
	_botao(coluna, "Sair do jogo (salva)", _on_sair)

	_aviso = Label.new()
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.modulate = Color(0.6, 1.0, 0.6)
	coluna.add_child(_aviso)


func _botao(destino: Control, texto: String, ao_clicar: Callable) -> void:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func(): SomManager.tocar("ui", -6.0))
	b.pressed.connect(ao_clicar)
	destino.add_child(b)
