# =====================================================================
# HudDebug.gd  —  Tela de teste (temporária) dos Módulos 1 e 2
# ---------------------------------------------------------------------
# Vai no nó "HudDebug" (CanvasLayer). Precisa de um filho Label chamado "Texto".
# Teclas de teste:
#   G -> a mãe engravida
#   T -> alterna velocidade do tempo (1x / 60x / 300x)
#   P -> pausa / continua o tempo
#   N -> pula 1 hora
#   K -> pula 1 dia inteiro
# =====================================================================
extends CanvasLayer

@onready var texto: Label = $Texto

var _velocidades: Array[float] = [1.0, 60.0, 300.0]
var _indice_velocidade: int = 0
var _mira: Label            # o "+" no meio da tela (primeira pessoa)
var _aviso_interacao: Label # ex.: "[E] Interagir com a mãe"
var _flash_dano: ColorRect  # tela fica vermelha quando o pai apanha
var _ultima_vida_pai := -1.0
var _barra_chefe: ProgressBar   # vida da Sombra Anciã (Módulo 11)
var _nome_chefe: Label
var _fase_chefe: Label      # "FASE 1 — Caçadora das Sombras" / "FASE 2 — Fúria Lunar"


func _ready() -> void:
	_criar_barra_do_chefe()
	add_child(Bussola.new())   # Módulo 14: direção da Toca, do Bosque e das Terras Sombrias
	_criar_barra_recursos()
	# Camada vermelha por cima de tudo, invisível até o pai levar dano
	_flash_dano = ColorRect.new()
	_flash_dano.color = Color(0.8, 0.0, 0.0, 0.0)
	_flash_dano.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_dano.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_dano)

	# Exemplo de como OUTRO script escuta os avisos dos autoloads:
	TimeManager.dia_passou.connect(func(d): print("[Tempo] Começou o Dia ", d))
	TimeManager.periodo_mudou.connect(func(per): print("[Tempo] Agora é ", per))
	_mira = _criar_texto_central("+", 0.0, 28)
	_aviso_interacao = _criar_texto_central("", 40.0, 22)
	# Mais larga e com 2 linhas: numa construção aparece também "[R] Melhorar  [V] Mover  [X] Demolir"
	_aviso_interacao.offset_left = -700.0
	_aviso_interacao.offset_right = 700.0
	_aviso_interacao.offset_bottom = 40.0 + 45.0


## Barra de recursos com ícones (canto inferior esquerdo). Atualiza quando o estoque muda.
var _barra_recursos: HBoxContainer

func _criar_barra_recursos() -> void:
	var fundo := PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.05, 0.06, 0.07, 0.6)
	estilo.set_corner_radius_all(10)
	estilo.content_margin_left = 10
	estilo.content_margin_right = 12
	estilo.content_margin_top = 4
	estilo.content_margin_bottom = 4
	fundo.add_theme_stylebox_override("panel", estilo)
	fundo.anchor_top = 1.0
	fundo.anchor_bottom = 1.0
	fundo.offset_left = 16.0
	fundo.offset_top = -64.0
	fundo.offset_bottom = -14.0
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fundo)
	_barra_recursos = HBoxContainer.new()
	_barra_recursos.add_theme_constant_override("separation", 16)
	fundo.add_child(_barra_recursos)
	FamiliaManager.estoque_mudou.connect(func(_e): _atualizar_barra_recursos())
	FamiliaManager.construcao_adicionada.connect(func(_d): _atualizar_barra_recursos())
	FamiliaManager.construcao_mudou.connect(func(_d): _atualizar_barra_recursos())
	_atualizar_barra_recursos()


func _atualizar_barra_recursos() -> void:
	for filho in _barra_recursos.get_children():
		filho.queue_free()
	for id in Catalogo.RECURSOS:
		var qtd := str(FamiliaManager.estoque.get(id, 0))
		if id == "fruta":
			qtd += "/%d" % FamiliaManager.limite_comida()
		_barra_recursos.add_child(Icones.item(id, qtd, 38))


## Barra de vida da chefe, no topo e no meio da tela (escondida se não houver chefe).
func _criar_barra_do_chefe() -> void:
	_nome_chefe = Label.new()
	_nome_chefe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nome_chefe.add_theme_font_size_override("font_size", 22)
	_nome_chefe.add_theme_color_override("font_outline_color", Color.BLACK)
	_nome_chefe.add_theme_constant_override("outline_size", 6)
	_nome_chefe.anchor_left = 0.5
	_nome_chefe.anchor_right = 0.5
	_nome_chefe.offset_left = -300.0
	_nome_chefe.offset_right = 300.0
	_nome_chefe.offset_top = 36.0
	_nome_chefe.offset_bottom = 64.0
	_nome_chefe.visible = false
	add_child(_nome_chefe)

	_fase_chefe = Label.new()
	_fase_chefe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fase_chefe.add_theme_font_size_override("font_size", 18)
	_fase_chefe.add_theme_color_override("font_outline_color", Color.BLACK)
	_fase_chefe.add_theme_constant_override("outline_size", 6)
	_fase_chefe.anchor_left = 0.5
	_fase_chefe.anchor_right = 0.5
	_fase_chefe.offset_left = -300.0
	_fase_chefe.offset_right = 300.0
	_fase_chefe.offset_top = 10.0
	_fase_chefe.offset_bottom = 34.0
	_fase_chefe.visible = false
	add_child(_fase_chefe)

	_barra_chefe = ProgressBar.new()
	_barra_chefe.anchor_left = 0.5
	_barra_chefe.anchor_right = 0.5
	_barra_chefe.offset_left = -250.0
	_barra_chefe.offset_right = 250.0
	_barra_chefe.offset_top = 68.0
	_barra_chefe.offset_bottom = 88.0
	_barra_chefe.show_percentage = false
	var cheio := StyleBoxFlat.new()
	cheio.bg_color = Color(0.7, 0.1, 0.4)
	_barra_chefe.add_theme_stylebox_override("fill", cheio)
	_barra_chefe.visible = false
	add_child(_barra_chefe)


func _atualizar_barra_do_chefe() -> void:
	var chefe = get_tree().get_first_node_in_group("chefe")
	var tem_chefe: bool = chefe != null
	_barra_chefe.visible = tem_chefe
	_nome_chefe.visible = tem_chefe
	_fase_chefe.visible = tem_chefe
	if not tem_chefe:
		return
	var vida_chefe: Vida = chefe.get_node("Vida")
	_barra_chefe.max_value = vida_chefe.maximo
	_barra_chefe.value = vida_chefe.atual
	_nome_chefe.text = "Sombra Anciã  %s" % vida_chefe.texto()
	_nome_chefe.modulate = Color(1.0, 0.6, 1.0) if chefe.em_furia else Color(0.9, 0.75, 1.0)
	var fase: int = chefe.get("fase") if chefe.get("fase") != null else (2 if chefe.em_furia else 1)
	_fase_chefe.text = "FASE 2 — FÚRIA LUNAR" if fase == 2 else "FASE 1 — Caçadora das Sombras"
	_fase_chefe.modulate = Color(1.0, 0.45, 1.0) if fase == 2 else Color(0.75, 0.7, 1.0)
	if chefe.get("invulneravel"):
		_fase_chefe.text = "A Sombra Anciã uiva para a Lua..."
	var cheio := _barra_chefe.get_theme_stylebox("fill") as StyleBoxFlat
	if cheio:
		cheio.bg_color = Color(0.75, 0.2, 0.95) if fase == 2 else Color(0.7, 0.1, 0.4)


## Cria um texto centralizado na tela (deslocamento_y: quanto abaixo do centro).
func _criar_texto_central(conteudo: String, deslocamento_y: float, tamanho: int) -> Label:
	var rotulo := Label.new()
	rotulo.text = conteudo
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rotulo.add_theme_font_size_override("font_size", tamanho)
	rotulo.add_theme_color_override("font_outline_color", Color.BLACK)
	rotulo.add_theme_constant_override("outline_size", 6)
	# Âncoras no centro da tela; a caixa de texto tem 600 x 40 em volta desse ponto
	rotulo.anchor_left = 0.5
	rotulo.anchor_right = 0.5
	rotulo.anchor_top = 0.5
	rotulo.anchor_bottom = 0.5
	rotulo.offset_left = -300.0
	rotulo.offset_right = 300.0
	rotulo.offset_top = deslocamento_y - 20.0
	rotulo.offset_bottom = deslocamento_y + 20.0
	add_child(rotulo)
	return rotulo


func _process(delta: float) -> void:
	# Aviso de interação: pergunta ao pai o que está na mira dele
	var pai = get_tree().get_first_node_in_group("pai")
	_aviso_interacao.text = pai.get_texto_interacao() if pai else ""

	var linhas: Array[String] = []
	_atualizar_barra_do_chefe()

	# ===== ESSENCIAL (sempre visível): Dia, Vida, Estoque, Gravidez, Família =====
	linhas.append(TimeManager.get_texto_relogio())

	if pai:
		var vida_pai: Vida = pai.get_node("Vida")
		linhas.append("Vida: " + vida_pai.texto())
		# Flash vermelho ao levar dano e "X" na mira ao acertar (continuam funcionando)
		if _ultima_vida_pai >= 0.0 and vida_pai.atual < _ultima_vida_pai:
			_flash_dano.color.a = 0.35
		_ultima_vida_pai = vida_pai.atual
		var acertou: bool = pai.tempo_desde_acerto < 0.15
		_mira.text = "X" if acertou else "+"
		_mira.modulate = Color(1, 0.3, 0.3) if acertou else Color.WHITE
	_flash_dano.color.a = move_toward(_flash_dano.color.a, 0.0, delta * 1.2)


	var gravidezes: Array[String] = []
	if GravidezManager.gravida:
		gravidezes.append("Mãe %d%% (faltam %s)" % [int(GravidezManager.get_progresso()), GravidezManager.get_tempo_restante_texto()])
	for f in FamiliaManager.filhotes:
		if f.esta_gravida():
			gravidezes.append("%s %d%%" % [f.nome, int(f.get_progresso_gravidez())])
	linhas.append("Gravidez: " + (", ".join(gravidezes) if not gravidezes.is_empty() else "nenhuma"))

	linhas.append("Família: %d de %d · %d casal(is)" % [
		FamiliaManager.filhotes.size(), FamiliaManager.limite_familia, FamiliaManager.contar_casais()])

	# ===== AJUDA (tecla F1): detalhes + lista de teclas =====
	if Opcoes.mostrar_hud_teste:
		linhas.append("")
		if TimeManager.eh_noite_de_lua_cheia():
			linhas.append("*** NOITE DE LUA CHEIA ***")
		else:
			linhas.append("Próxima lua cheia: Dia %d" % TimeManager.get_proxima_lua_cheia())
		if pai:
			linhas.append("Área: " + _nome_da_area(pai.global_position))
		var mae = get_tree().get_first_node_in_group("mae")
		if mae:
			linhas.append("Vida da mãe: " + (mae.get_node("Vida") as Vida).texto())
		var aviso_pausa := "  [PAUSADO]" if TimeManager.pausado else ""
		linhas.append("Velocidade do tempo: %dx%s   ·   Camas: %d" % [int(TimeManager.velocidade), aviso_pausa, FamiliaManager.contar_construcoes("cama")])
		linhas.append("")
		linhas.append("[G] engravidar  [T] velocidade  [P] pausar  [N] +1 hora  [K] +1 dia")
		linhas.append("[WASD] andar  [Shift] correr  [Espaço] pular  [Mouse] olhar  [E] interagir  [Q] chamar  [Esc] pausa")
		linhas.append("[Clique] golpear  [F] comer frutinha   —   mire num filhote e aperte [E] para levá-lo junto")
		linhas.append("[O] salvar  [L] carregar   (salva sozinho toda meia-noite)   [Tab] árvore genealógica")
		linhas.append("[B] construir   [R/V/X] mirando numa construção: melhorar / mover / demolir   [Y] +5 de cada recurso (só para testes)   [H] num filho adulto: formar casal / pedir filhote")
		linhas.append("[U] chamar a Sombra Anciã agora (só para testes)   [M] música liga/desliga  (tocando: %s)" % SomManager.get_faixa_atual())
		linhas.append("[F1] esconder esta ajuda")
	else:
		linhas.append("[F1] ajuda")
	var aviso_save := SaveManager.get_mensagem()
	if aviso_save != "":
		linhas.append("")
		linhas.append(">>> " + aviso_save)
	var aviso_familia := FamiliaManager.get_aviso()
	if aviso_familia != "":
		linhas.append("")
		linhas.append(">>> " + aviso_familia)
	texto.text = "\n".join(linhas)


## "Segura", "Perigosa" ou "Selvagem" (fora das duas).
func _nome_da_area(ponto: Vector3) -> String:
	for z in get_tree().get_nodes_in_group("zona_segura"):
		if z.call("contem", ponto):
			return "Segura"
	for z in get_tree().get_nodes_in_group("zona_perigosa"):
		if z.call("contem", ponto):
			return "PERIGOSA" + (" (noite: mais criaturas!)" if TimeManager.eh_noite() else "")
	return "Selvagem"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_G:
				GravidezManager.engravidar()
			KEY_T:
				_indice_velocidade = (_indice_velocidade + 1) % _velocidades.size()
				TimeManager.velocidade = _velocidades[_indice_velocidade]
			KEY_P:
				if TimeManager.pausado:
					TimeManager.continuar()
				else:
					TimeManager.pausar()
			KEY_N:
				TimeManager.avancar_minutos(60)
			KEY_K:
				TimeManager.avancar_minutos(TimeManager.MINUTOS_POR_DIA)
			KEY_F1:
				# Mostra/esconde a ajuda (lista de teclas) e guarda a escolha nas Opções
				Opcoes.mostrar_hud_teste = not Opcoes.mostrar_hud_teste
				Opcoes.salvar()
			KEY_U:
				# Atalho de teste: chama a Sombra Anciã agora (sem esperar a lua cheia)
				var evento = get_tree().get_first_node_in_group("evento_lua_cheia")
				if evento:
					evento.invocar()
			KEY_Y:
				# Atalho de teste: +5 de cada recurso (para testar as construções rápido)
				for id in Catalogo.RECURSOS:
					FamiliaManager.adicionar_recurso(id, 5)
