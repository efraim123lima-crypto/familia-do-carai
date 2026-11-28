# =====================================================================
# GuardaRoupa.gd  —  Tela para trocar as roupas em tempo real
# ---------------------------------------------------------------------
# Vai no nó "GuardaRoupa" (CanvasLayer) da cena do mundo.
# A tela é montada por código no _ready (não precisa criar os botões à mão).
#
# Como abre: o pai mira na mãe ou num filhote e aperta R.
#   -> o jogo PAUSA (o tempo e os personagens param)
#   -> aparece um painel à direita com um menu para cada slot
#   -> ao escolher, a roupa troca NA HORA no personagem à sua frente
#   -> Esc ou "Fechar" volta ao jogo
#
# Qualquer personagem com get_roupas() e get_nome_vestivel() pode ser vestido.
# =====================================================================
extends CanvasLayer

var _alvo = null                 # quem está sendo vestido agora
var _painel: PanelContainer
var _titulo: Label
var _seletores := {}             # slot -> OptionButton (o menu daquele slot)


func _ready() -> void:
	add_to_group("guarda_roupa")
	layer = 10                                   # fica por cima do HUD
	process_mode = Node.PROCESS_MODE_ALWAYS      # continua funcionando com o jogo pausado
	_montar_tela()
	_painel.hide()


## Abre a tela para vestir "alvo" (a mãe ou um filhote).
func abrir(alvo) -> void:
	_alvo = alvo
	_titulo.text = "Guarda-roupa: " + alvo.get_nome_vestivel()
	var roupas: Dictionary = alvo.get_roupas()

	# Deixa cada menu mostrando a peça que ele está usando agora
	for slot in _seletores:
		var menu: OptionButton = _seletores[slot]
		var vestindo: String = roupas.get(slot, "")
		for i in menu.item_count:
			if menu.get_item_metadata(i) == vestindo:
				menu.select(i)   # select() NÃO dispara o aviso, então nada muda sem querer

	_painel.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func fechar() -> void:
	_painel.hide()
	_alvo = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func esta_aberto() -> bool:
	return _painel.visible


func _unhandled_input(event: InputEvent) -> void:
	if esta_aberto() and event.is_action_pressed("ui_cancel"):
		fechar()
		get_viewport().set_input_as_handled()


# Chamado quando o jogador escolhe uma opção num dos menus
func _on_escolheu(indice: int, slot: String) -> void:
	if _alvo == null:
		return
	var menu: OptionButton = _seletores[slot]
	var roupa_id: String = menu.get_item_metadata(indice)
	FamiliaManager.vestir(_alvo.get_roupas(), slot, roupa_id)


# ---------------------------------------------------------------------
# Montagem da tela por código
# ---------------------------------------------------------------------
func _montar_tela() -> void:
	# Painel preso no lado direito, no meio da altura
	_painel = PanelContainer.new()
	_painel.anchor_left = 1.0
	_painel.anchor_right = 1.0
	_painel.anchor_top = 0.5
	_painel.anchor_bottom = 0.5
	_painel.offset_left = -400.0
	_painel.offset_right = -20.0
	_painel.offset_top = -160.0
	_painel.offset_bottom = 160.0
	add_child(_painel)

	var margem := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margem.add_theme_constant_override(lado, 16)
	_painel.add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 12)
	margem.add_child(coluna)

	_titulo = Label.new()
	_titulo.add_theme_font_size_override("font_size", 22)
	coluna.add_child(_titulo)

	# Uma linha para cada slot: "Cabeça  [menu]"
	for slot in Catalogo.SLOTS_ROUPA:
		var linha := HBoxContainer.new()
		var nome_slot := Label.new()
		nome_slot.text = Catalogo.SLOTS_ROUPA[slot]
		nome_slot.custom_minimum_size.x = 90
		linha.add_child(nome_slot)

		var menu := OptionButton.new()
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		menu.add_item("(nada)")
		menu.set_item_metadata(0, "")
		for id in Catalogo.ROUPAS:
			if Catalogo.ROUPAS[id]["slot"] == slot:
				menu.add_item(Catalogo.ROUPAS[id]["nome"])
				menu.set_item_metadata(menu.item_count - 1, id)
		# .bind(slot) = quando o menu avisar, também nos diga QUAL slot era
		menu.item_selected.connect(_on_escolheu.bind(slot))
		linha.add_child(menu)

		coluna.add_child(linha)
		_seletores[slot] = menu

	var botao_fechar := Button.new()
	botao_fechar.text = "Fechar (Esc)"
	botao_fechar.pressed.connect(fechar)
	coluna.add_child(botao_fechar)
