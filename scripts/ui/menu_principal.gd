# =====================================================================
# MenuPrincipal.gd  —  A primeira tela do jogo (Módulo 13)
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "menu_principal.tscn" (um Control).
# Toda a tela é montada por código no _ready.
#   Continuar  -> carrega o jogo salvo (só aparece ativo se existir save)
#   Novo Jogo  -> começa do zero (pede confirmação se já houver save)
#   Opções     -> volume, mouse, tela cheia...
#   Sair       -> fecha o jogo
# =====================================================================
extends Control

## Mude aqui o nome que aparece na tela inicial.
const TITULO := "Família Raposa"
const SUBTITULO := "uma família de raposas, dons mágicos e noites de lua cheia"

var _botoes: VBoxContainer
var _confirmar_novo: ConfirmationDialog


func _ready() -> void:
	add_to_group("menu_principal")   # o SomManager toca a música calma aqui
	TimeManager.pausado = true       # o tempo do jogo não passa no menu
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_montar_tela()


func _montar_tela() -> void:
	# Fundo: degradê de noite (azul escuro em cima, roxo embaixo)
	var degrade := Gradient.new()
	degrade.set_color(0, Color(0.04, 0.05, 0.16))
	degrade.set_color(1, Color(0.25, 0.1, 0.3))
	var textura := GradientTexture2D.new()
	textura.gradient = degrade
	textura.fill_from = Vector2(0, 0)
	textura.fill_to = Vector2(0, 1)
	var fundo := TextureRect.new()
	fundo.texture = textura
	fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fundo.stretch_mode = TextureRect.STRETCH_SCALE
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fundo)

	# Uma "lua cheia" no canto (um círculo feito com um painel arredondado)
	var lua := Panel.new()
	var estilo_lua := StyleBoxFlat.new()
	estilo_lua.bg_color = Color(0.95, 0.95, 0.85)
	estilo_lua.set_corner_radius_all(70)
	estilo_lua.shadow_color = Color(0.9, 0.9, 1.0, 0.35)
	estilo_lua.shadow_size = 40
	lua.add_theme_stylebox_override("panel", estilo_lua)
	lua.anchor_left = 1.0
	lua.anchor_right = 1.0
	lua.offset_left = -240.0
	lua.offset_right = -100.0
	lua.offset_top = 80.0
	lua.offset_bottom = 220.0
	add_child(lua)

	# Coluna central: título + botões
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 14)
	centro.add_child(coluna)

	var titulo := Label.new()
	titulo.text = TITULO
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 64)
	titulo.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
	titulo.add_theme_color_override("font_outline_color", Color(0.15, 0.05, 0.1))
	titulo.add_theme_constant_override("outline_size", 12)
	coluna.add_child(titulo)

	var subtitulo := Label.new()
	subtitulo.text = SUBTITULO
	subtitulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitulo.add_theme_font_size_override("font_size", 18)
	subtitulo.modulate = Color(0.85, 0.85, 1.0)
	coluna.add_child(subtitulo)

	var espaco := Control.new()
	espaco.custom_minimum_size.y = 30
	coluna.add_child(espaco)

	_botoes = VBoxContainer.new()
	_botoes.add_theme_constant_override("separation", 10)
	coluna.add_child(_botoes)

	# Continuar (com o resumo do save, ex.: "Dia 5 · 4 membro(s) na família")
	var resumo := SaveManager.get_resumo_save()
	var continuar := _criar_botao("Continuar" + ("   (" + resumo + ")" if resumo != "" else ""), _on_continuar)
	continuar.disabled = not SaveManager.tem_save()
	_criar_botao("Novo Jogo", _on_novo_jogo)
	_criar_botao("Opções", _on_opcoes)
	_criar_botao("Sair", func(): get_tree().quit())
	if not continuar.disabled:
		continuar.grab_focus.call_deferred()

	# Janela de confirmação do Novo Jogo
	_confirmar_novo = ConfirmationDialog.new()
	_confirmar_novo.title = "Novo Jogo"
	_confirmar_novo.dialog_text = "Começar um jogo novo?\nO jogo salvo (%s) será APAGADO." % resumo
	_confirmar_novo.ok_button_text = "Sim, começar do zero"
	_confirmar_novo.cancel_button_text = "Cancelar"
	_confirmar_novo.confirmed.connect(func(): SaveManager.novo_jogo(true))
	add_child(_confirmar_novo)

	var rodape := Label.new()
	rodape.text = "Feito com Godot  ·  Módulo 13"
	rodape.modulate = Color(1, 1, 1, 0.5)
	rodape.anchor_top = 1.0
	rodape.anchor_bottom = 1.0
	rodape.offset_left = 16.0
	rodape.offset_top = -36.0
	add_child(rodape)


func _criar_botao(texto: String, ao_clicar: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(360, 50)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func(): SomManager.tocar("ui", -6.0))
	b.pressed.connect(ao_clicar)
	_botoes.add_child(b)
	return b


func _on_continuar() -> void:
	SaveManager.carregar()


func _on_novo_jogo() -> void:
	if SaveManager.tem_save():
		_confirmar_novo.popup_centered()
	else:
		SaveManager.novo_jogo(false)


func _on_opcoes() -> void:
	_botoes.visible = false
	var tela := TelaOpcoes.new()
	tela.fechou.connect(func(): _botoes.visible = true)
	add_child(tela)
