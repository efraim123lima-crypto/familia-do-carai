# =====================================================================
# TelaOpcoes.gd  —  Painel de opções (Módulo 13)
# ---------------------------------------------------------------------
# Usado pelo menu inicial E pelo menu de pausa. Criado por código:
#   var tela := TelaOpcoes.new()
#   tela.fechou.connect(minha_funcao)
#   add_child(tela)
# Cada mudança já vale na hora; ao clicar em "Voltar" as opções são salvas.
# =====================================================================
class_name TelaOpcoes
extends PanelContainer

signal fechou()

var _texto_musica: Label
var _texto_efeitos: Label
var _texto_sensibilidade: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # funciona no menu de pausa
	# Centralizado na tela, 480 x 420
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -240.0
	offset_right = 240.0
	offset_top = -210.0
	offset_bottom = 210.0

	var margem := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margem.add_theme_constant_override(lado, 20)
	add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 12)
	margem.add_child(coluna)

	var titulo := Label.new()
	titulo.text = "Opções"
	titulo.add_theme_font_size_override("font_size", 26)
	coluna.add_child(titulo)

	_texto_musica = _linha_com_controle(coluna, "Música", 0, 100, 1, Opcoes.volume_musica, _on_musica)
	_texto_efeitos = _linha_com_controle(coluna, "Efeitos", 0, 100, 1, Opcoes.volume_efeitos, _on_efeitos)
	_texto_sensibilidade = _linha_com_controle(coluna, "Mouse", 1, 10, 0.5, Opcoes.sensibilidade_nivel, _on_sensibilidade)
	_atualizar_textos()

	var tela_cheia := CheckBox.new()
	tela_cheia.text = "Tela cheia"
	tela_cheia.button_pressed = Opcoes.tela_cheia
	tela_cheia.toggled.connect(_on_tela_cheia)
	coluna.add_child(tela_cheia)

	var hud := CheckBox.new()
	hud.text = "Mostrar ajuda de teclas no HUD (atalho: F1)"
	hud.button_pressed = Opcoes.mostrar_hud_teste
	hud.toggled.connect(func(ligado): Opcoes.mostrar_hud_teste = ligado)
	coluna.add_child(hud)

	var voltar := Button.new()
	voltar.text = "Voltar"
	voltar.custom_minimum_size.y = 40
	voltar.pressed.connect(_on_voltar)
	coluna.add_child(voltar)
	voltar.grab_focus.call_deferred()


## Cria "Nome  [=====o-----]" e devolve o Label onde aparece o valor.
func _linha_com_controle(destino: Control, nome: String, minimo: float, maximo: float, passo: float, valor: float, ao_mudar: Callable) -> Label:
	var titulo := Label.new()
	titulo.text = nome
	destino.add_child(titulo)

	var linha := HBoxContainer.new()
	var barra := HSlider.new()
	barra.min_value = minimo
	barra.max_value = maximo
	barra.step = passo
	barra.value = valor
	barra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barra.value_changed.connect(ao_mudar)
	linha.add_child(barra)
	var texto_valor := Label.new()
	texto_valor.custom_minimum_size.x = 60
	texto_valor.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	linha.add_child(texto_valor)
	destino.add_child(linha)
	return texto_valor


func _on_musica(valor: float) -> void:
	Opcoes.volume_musica = valor
	Opcoes.aplicar()
	_atualizar_textos()


func _on_efeitos(valor: float) -> void:
	Opcoes.volume_efeitos = valor
	Opcoes.aplicar()
	_atualizar_textos()
	SomManager.tocar("coleta")   # para ouvir como ficou


func _on_sensibilidade(valor: float) -> void:
	Opcoes.sensibilidade_nivel = valor
	_atualizar_textos()


func _on_tela_cheia(ligado: bool) -> void:
	Opcoes.tela_cheia = ligado
	Opcoes.aplicar()


func _atualizar_textos() -> void:
	_texto_musica.text = "%d%%" % int(Opcoes.volume_musica)
	_texto_efeitos.text = "%d%%" % int(Opcoes.volume_efeitos)
	_texto_sensibilidade.text = "%.1f" % Opcoes.sensibilidade_nivel


func _on_voltar() -> void:
	Opcoes.salvar()
	fechou.emit()
	queue_free()
