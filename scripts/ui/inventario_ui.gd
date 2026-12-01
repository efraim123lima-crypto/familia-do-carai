# =====================================================================
# InventarioUI.gd  —  Hotbar (8 slots) + janela de Mochila e Fabricação
# ---------------------------------------------------------------------
# Criado pelo HudDebug. Mostra o autoload Inventario:
#   HOTBAR (embaixo, no meio): teclas 1 a 8 ou rodinha do mouse escolhem
#     o item da mão. O nome do item escolhido aparece em cima.
#   [I] MOCHILA: 32 slots (clique em um e depois em outro para trocar de
#     lugar) e, ao lado, a lista de FABRICAÇÃO (receitas do Catalogo.ITENS).
# =====================================================================
class_name InventarioUI
extends Control

const LADO := 62.0

var _hotbar: HBoxContainer
var _nome_item: Label
var _janela: PanelContainer
var _grade: GridContainer
var _receitas: VBoxContainer
var _aviso: Label
var _slot_pego := -1          # slot escolhido para trocar (-1 = nenhum)
var _cache_icones := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # ocupa a tela toda
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_montar_hotbar()
	_montar_janela()
	Inventario.mudou.connect(_atualizar)
	Inventario.selecao_mudou.connect(func(_i): _atualizar())
	FamiliaManager.estoque_mudou.connect(func(_e): _atualizar())
	_atualizar()


func esta_aberta() -> bool:
	return _janela.visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_I:
			_alternar()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and esta_aberta():
			_alternar()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_8:
			Inventario.selecionar(event.physical_keycode - KEY_1)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not esta_aberta() \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			Inventario.selecionar(Inventario.selecionado - 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			Inventario.selecionar(Inventario.selecionado + 1)


func _alternar() -> void:
	_janela.visible = not _janela.visible
	_slot_pego = -1
	_aviso.text = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _janela.visible else Input.MOUSE_MODE_CAPTURED
	_atualizar()


# ---------------------------------------------------------------------
# Montagem
# ---------------------------------------------------------------------
func _montar_hotbar() -> void:
	var caixa := VBoxContainer.new()
	caixa.anchor_left = 0.5
	caixa.anchor_right = 0.5
	caixa.anchor_top = 1.0
	caixa.anchor_bottom = 1.0
	caixa.offset_left = -(LADO + 6.0) * 4.0
	caixa.offset_right = (LADO + 6.0) * 4.0
	caixa.offset_top = -LADO - 52.0
	caixa.offset_bottom = -12.0
	caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caixa)
	_nome_item = Label.new()
	_nome_item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nome_item.add_theme_font_size_override("font_size", 18)
	_nome_item.add_theme_color_override("font_outline_color", Color.BLACK)
	_nome_item.add_theme_constant_override("outline_size", 6)
	caixa.add_child(_nome_item)
	_hotbar = HBoxContainer.new()
	_hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
	_hotbar.add_theme_constant_override("separation", 6)
	caixa.add_child(_hotbar)


func _montar_janela() -> void:
	_janela = PanelContainer.new()
	_janela.anchor_left = 0.5
	_janela.anchor_right = 0.5
	_janela.anchor_top = 0.5
	_janela.anchor_bottom = 0.5
	_janela.offset_left = -560.0
	_janela.offset_right = 560.0
	_janela.offset_top = -300.0
	_janela.offset_bottom = 270.0
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.07, 0.08, 0.1, 0.93)
	estilo.set_corner_radius_all(12)
	estilo.set_content_margin_all(16)
	_janela.add_theme_stylebox_override("panel", estilo)
	_janela.visible = false
	add_child(_janela)

	var colunas := HBoxContainer.new()
	colunas.add_theme_constant_override("separation", 22)
	_janela.add_child(colunas)

	var esquerda := VBoxContainer.new()
	colunas.add_child(esquerda)
	esquerda.add_child(_titulo("Mochila  (clique em dois slots para trocar)"))
	_grade = GridContainer.new()
	_grade.columns = 8
	_grade.add_theme_constant_override("h_separation", 6)
	_grade.add_theme_constant_override("v_separation", 6)
	esquerda.add_child(_grade)
	var dica := Label.new()
	dica.text = "A 1ª fileira é a HOTBAR (teclas 1 a 8).\nA mochila é o estoque da família: o que os filhos\nlevam para a toca também aparece aqui."
	dica.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	esquerda.add_child(dica)
	_aviso = Label.new()
	_aviso.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	esquerda.add_child(_aviso)

	var direita := VBoxContainer.new()
	direita.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	colunas.add_child(direita)
	direita.add_child(_titulo("Fabricar"))
	var rolagem := ScrollContainer.new()
	rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rolagem.custom_minimum_size = Vector2(0, 470)
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	direita.add_child(rolagem)
	_receitas = VBoxContainer.new()
	_receitas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_receitas.add_theme_constant_override("separation", 8)
	rolagem.add_child(_receitas)


func _titulo(texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", 20)
	return l


# ---------------------------------------------------------------------
# Atualização
# ---------------------------------------------------------------------
func _atualizar() -> void:
	if _hotbar == null:
		return
	for f in _hotbar.get_children():
		f.queue_free()
	for i in Inventario.HOTBAR:
		_hotbar.add_child(_slot(i, i == Inventario.selecionado, false))
	var na_mao := Inventario.item_selecionado()
	_nome_item.text = _texto_na_mao(na_mao)
	if not esta_aberta():
		return
	for f in _grade.get_children():
		f.queue_free()
	for i in Inventario.TOTAL:
		_grade.add_child(_slot(i, i == _slot_pego, true))
	for f in _receitas.get_children():
		f.queue_free()
	for id in Catalogo.ITENS:
		_receitas.add_child(_linha_receita(id))


func _texto_na_mao(id: String) -> String:
	if id == "":
		return "Mãos vazias"
	var info := Catalogo.info_item(id)
	match info.get("tipo", ""):
		"bloco", "construcao":
			return "%s  —  [Clique] colocar   [Botão direito] quebrar bloco" % Catalogo.nome_item(id)
		"ferramenta":
			return "%s  —  [Clique] usar   [E] coletar mais rápido" % Catalogo.nome_item(id)
	return Catalogo.nome_item(id)


func _slot(i: int, destacado: bool, clicavel: bool) -> Control:
	var id: String = Inventario.slots[i]
	var fundo: Control
	if clicavel:
		fundo = Button.new()
	else:
		fundo = Panel.new()
	fundo.custom_minimum_size = Vector2(LADO, LADO)
	fundo.mouse_filter = Control.MOUSE_FILTER_STOP if clicavel else Control.MOUSE_FILTER_IGNORE
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.12, 0.13, 0.16, 0.85)
	estilo.set_corner_radius_all(8)
	estilo.set_border_width_all(3 if destacado else 1)
	estilo.border_color = Color(1.0, 0.85, 0.3) if destacado else Color(0.4, 0.42, 0.48)
	if clicavel:
		for nome in ["normal", "hover", "pressed", "focus"]:
			fundo.add_theme_stylebox_override(nome, estilo)
		(fundo as Button).pressed.connect(_clicou_slot.bind(i))
	else:
		fundo.add_theme_stylebox_override("panel", estilo)
	if id != "":
		fundo.tooltip_text = Catalogo.nome_item(id)
		var tex := _icone(id)
		if tex:
			var img := TextureRect.new()
			img.texture = tex
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			img.set_anchors_preset(Control.PRESET_FULL_RECT)
			img.offset_left = 7
			img.offset_top = 7
			img.offset_right = -7
			img.offset_bottom = -7
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fundo.add_child(img)
		else:
			var letra := Label.new()
			letra.text = Catalogo.nome_item(id).substr(0, 4)
			letra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			letra.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			letra.set_anchors_preset(Control.PRESET_FULL_RECT)
			letra.add_theme_color_override("font_color", Catalogo.info_item(id).get("cor", Color.WHITE))
			letra.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fundo.add_child(letra)
		var qtd := Label.new()
		var n := Inventario.quantidade(id)
		qtd.text = ("%d/%d" % [n, FamiliaManager.limite_comida()]) if id == "fruta" else str(n)
		qtd.add_theme_font_size_override("font_size", 15)
		qtd.add_theme_color_override("font_outline_color", Color.BLACK)
		qtd.add_theme_constant_override("outline_size", 5)
		qtd.anchor_left = 1.0
		qtd.anchor_right = 1.0
		qtd.anchor_top = 1.0
		qtd.anchor_bottom = 1.0
		qtd.offset_left = -50
		qtd.offset_right = -4
		qtd.offset_top = -22
		qtd.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qtd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fundo.add_child(qtd)
	if i < Inventario.HOTBAR:
		var tecla := Label.new()
		tecla.text = str(i + 1)
		tecla.add_theme_font_size_override("font_size", 12)
		tecla.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8, 0.8))
		tecla.position = Vector2(5, 1)
		tecla.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fundo.add_child(tecla)
	return fundo


func _icone(id: String) -> Texture2D:
	if _cache_icones.has(id):
		return _cache_icones[id]
	var tex: Texture2D = Icones.textura(id)
	if tex == null:
		var caminho: String = Catalogo.info_item(id).get("textura", "")
		if caminho != "" and ResourceLoader.exists(caminho):
			tex = load(caminho)
	_cache_icones[id] = tex
	return tex


func _clicou_slot(i: int) -> void:
	if _slot_pego < 0:
		_slot_pego = i
	else:
		Inventario.trocar(_slot_pego, i)
		_slot_pego = -1
	_atualizar()


func _linha_receita(id: String) -> Control:
	var info := Catalogo.info_item(id)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 10)
	var textos := VBoxContainer.new()
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nome := Label.new()
	nome.text = "%s  (faz %d)   — tem %d" % [info["nome"], int(info.get("faz", 1)), Inventario.quantidade(id)]
	textos.add_child(nome)
	textos.add_child(Icones.linha(info["receita"], 24))
	if info.has("descricao"):
		var d := Label.new()
		d.text = info["descricao"]
		d.add_theme_font_size_override("font_size", 13)
		d.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		textos.add_child(d)
	linha.add_child(textos)
	var botao := Button.new()
	botao.text = "Fabricar"
	botao.disabled = not FamiliaManager.pode_pagar(info["receita"])
	botao.pressed.connect(func():
		_aviso.text = FamiliaManager.fabricar(id)
		var som := get_node_or_null("/root/SomManager")
		if som:
			som.call("tocar", "construir")
		_atualizar())
	linha.add_child(botao)
	return linha
