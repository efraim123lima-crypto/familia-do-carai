# =====================================================================
# ArvoreGenealogica.gd  —  Tela da árvore da família (Módulo 10)
# ---------------------------------------------------------------------
# Vai no nó "ArvoreGenealogica" (CanvasLayer) da cena do mundo.
# Tab abre/fecha (Esc também fecha). O jogo pausa enquanto está aberta.
#
# Como a árvore é montada:
#   - Linha 0: os fundadores (Mãe e Pai)
#   - Linha 1: os filhos deles (geração 1)
#   - Linha 2: os netos (geração 2), embaixo dos pais deles... e assim por diante
#   - Quem tem par aparece colado com ele, ligado por uma linha rosa
#   - Linhas cinzas ligam cada casal aos seus filhos
#   - A borda de cada cartão tem a cor da RARIDADE do dom
#   - Passe o mouse num cartão para ver todos os detalhes
# =====================================================================
extends CanvasLayer

const LARGURA := 210.0      # tamanho de cada cartão
const ALTURA := 112.0
const ESPACO_X := 28.0      # espaço entre famílias na mesma linha
const ESPACO_PAR := 12.0    # espaço entre os dois de um casal
const ESPACO_Y := 80.0      # espaço entre gerações
const MARGEM := 30.0

const COR_LINHA_FILHOS := Color(0.75, 0.75, 0.8, 0.8)
const COR_LINHA_CASAL := Color(1.0, 0.5, 0.7, 0.9)

var _fundo: ColorRect
var _resumo: Label
var _tela: Control          # área onde os cartões ficam (dentro da rolagem)
var _linhas: Array = []     # cada item: [ponto_a, ponto_b, cor]


func _ready() -> void:
	add_to_group("arvore_genealogica")
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS   # funciona com o jogo pausado
	_montar_tela()
	_fundo.hide()


func esta_aberta() -> bool:
	return _fundo.visible


# _input roda ANTES dos outros scripts, então o Tab não vaza para o jogo
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_TAB:
		if esta_aberta():
			fechar()
		elif not get_tree().paused:   # não abre por cima da construção
			abrir()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and esta_aberta():
		fechar()
		get_viewport().set_input_as_handled()


func abrir() -> void:
	_construir_arvore()
	_fundo.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func fechar() -> void:
	_fundo.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------------
# Montagem da árvore
# ---------------------------------------------------------------------
func _construir_arvore() -> void:
	for filho in _tela.get_children():
		filho.queue_free()
	_linhas.clear()
	_resumo.text = _texto_resumo()

	# 1) Separa em linhas (gerações). Cada linha tem "unidades": 1 membro ou um casal.
	#    Cada cartão é um dicionário: {"id": nome, "ficha": DadosFilhote} ou {"id": "__mae", "fundador": "mae"}
	var geracoes: Array = []
	geracoes.append([[{"id": "__mae", "fundador": "mae"}, {"id": "__pai", "fundador": "pai"}]])

	var maior_geracao := 0
	for f in FamiliaManager.filhotes:
		maior_geracao = maxi(maior_geracao, f.geracao)

	var colocados := {}
	for g in range(1, maior_geracao + 1):
		var fila: Array = []
		# Filhos de cada unidade da linha de cima, na mesma ordem (assim ficam embaixo dos pais)
		for unidade in geracoes[g - 1]:
			var nomes_pais: Array = unidade.map(func(c): return c["id"])
			for f in _filhos_de(nomes_pais, g):
				fila.append(_unidade_de(f))
				colocados[f.nome] = true
		# Quem sobrou (não achamos os pais): vai no fim da linha
		for f in FamiliaManager.filhotes:
			if f.geracao == g and not f.de_fora and not colocados.has(f.nome):
				fila.append(_unidade_de(f))
				colocados[f.nome] = true
		geracoes.append(fila)

	# 2) Calcula a largura de cada linha para centralizar
	var larguras: Array[float] = []
	var largura_max := 0.0
	for fila in geracoes:
		var w := 0.0
		for unidade in fila:
			w += unidade.size() * LARGURA + (unidade.size() - 1) * ESPACO_PAR
		w += maxf(fila.size() - 1, 0) * ESPACO_X
		larguras.append(w)
		largura_max = maxf(largura_max, w)

	# 3) Cria os cartões nas posições certas
	var retangulos := {}   # id -> Rect2 (onde o cartão ficou)
	for i in geracoes.size():
		var x := MARGEM + (largura_max - larguras[i]) / 2.0
		var y := MARGEM + i * (ALTURA + ESPACO_Y)
		for unidade in geracoes[i]:
			for j in unidade.size():
				var rect := Rect2(x, y, LARGURA, ALTURA)
				var cartao := _criar_cartao(unidade[j])
				cartao.position = rect.position
				cartao.size = rect.size
				_tela.add_child(cartao)
				retangulos[unidade[j]["id"]] = rect
				x += LARGURA
				if j < unidade.size() - 1:
					x += ESPACO_PAR
			# Linha rosa entre os dois do casal
			if unidade.size() == 2:
				var a: Rect2 = retangulos[unidade[0]["id"]]
				var b: Rect2 = retangulos[unidade[1]["id"]]
				_linhas.append([Vector2(a.end.x, a.get_center().y), Vector2(b.position.x, b.get_center().y), COR_LINHA_CASAL])
			x += ESPACO_X

	# 4) Linhas dos pais para os filhos (em "degrau": desce, anda de lado, desce)
	for i in range(1, geracoes.size()):
		for unidade in geracoes[i]:
			var f: DadosFilhote = unidade[0]["ficha"]
			var ids_pais: Array = ["__mae", "__pai"] if f.geracao == 1 else [f.mae_nome, f.pai_nome]
			var rects_pais: Array = ids_pais.filter(func(id): return retangulos.has(id)).map(func(id): return retangulos[id])
			if rects_pais.is_empty():
				continue
			var filho_rect: Rect2 = retangulos[f.nome]
			var origem: Vector2
			if rects_pais.size() == 2:
				# Sai do meio da linha rosa do casal
				origem = Vector2((rects_pais[0].get_center().x + rects_pais[1].get_center().x) / 2.0, rects_pais[0].get_center().y)
			else:
				origem = Vector2(rects_pais[0].get_center().x, rects_pais[0].end.y)
			var y_meio: float = rects_pais[0].end.y + ESPACO_Y / 2.0
			var destino := Vector2(filho_rect.get_center().x, filho_rect.position.y)
			_linhas.append([origem, Vector2(origem.x, y_meio), COR_LINHA_FILHOS])
			_linhas.append([Vector2(origem.x, y_meio), Vector2(destino.x, y_meio), COR_LINHA_FILHOS])
			_linhas.append([Vector2(destino.x, y_meio), destino, COR_LINHA_FILHOS])

	_tela.custom_minimum_size = Vector2(largura_max + MARGEM * 2.0, geracoes.size() * (ALTURA + ESPACO_Y) + MARGEM)
	_tela.queue_redraw()   # pede para desenhar as linhas de novo


## Filhos de uma unidade (casal) da geração anterior, do mais velho para o mais novo.
func _filhos_de(nomes_pais: Array, geracao: int) -> Array:
	var lista: Array = []
	for f in FamiliaManager.filhotes:
		if f.de_fora or f.geracao != geracao:
			continue   # pares vindos de fora não são "filhos" de ninguém aqui
		var eh_filho := false
		if geracao == 1:
			eh_filho = f.mae_nome == "" and nomes_pais.has("__mae")
		else:
			eh_filho = nomes_pais.has(f.mae_nome) or nomes_pais.has(f.pai_nome)
		if eh_filho:
			lista.append(f)
	lista.sort_custom(func(a, b): return a.minuto_nascimento < b.minuto_nascimento)
	return lista


## Um membro, ou ele + o par (casal fica junto).
func _unidade_de(f: DadosFilhote) -> Array:
	var unidade: Array = [{"id": f.nome, "ficha": f}]
	if f.parceiro != "":
		var par := FamiliaManager.get_por_nome(f.parceiro)
		if par:
			unidade.append({"id": par.nome, "ficha": par})
	return unidade


# Chamado pelo Godot quando _tela precisa ser desenhada
func _desenhar_linhas() -> void:
	for l in _linhas:
		_tela.draw_line(l[0], l[1], l[2], 2.0, true)


# ---------------------------------------------------------------------
# Cartões
# ---------------------------------------------------------------------
func _criar_cartao(c: Dictionary) -> Control:
	var titulo := ""
	var cor_pelo := Color.WHITE
	var cor_borda := Color(0.45, 0.45, 0.5)
	var linhas: Array[String] = []
	var dica := ""

	if c.has("fundador"):
		cor_borda = Color(1.0, 0.85, 0.4)   # fundadores: dourado
		if c["fundador"] == "mae":
			titulo = "Mãe"
			var info: Dictionary = Catalogo.VARIACOES.get(FamiliaManager.variacao_mae, {})
			cor_pelo = info.get("cor", Color(0.85, 0.4, 0.15))
			linhas.append(FamiliaManager.variacao_mae + " · Fundadora")
			if GravidezManager.gravida:
				linhas.append("Grávida %d%%" % int(GravidezManager.get_progresso()))
			dica = "A mãe raposa, fundadora da família."
		else:
			titulo = "Pai (você)"
			cor_pelo = Color(0.6, 0.45, 0.3)
			linhas.append("Fundador")
			dica = "Você! O pai raposa, fundador da família."
	else:
		var f: DadosFilhote = c["ficha"]
		titulo = "%s (%s)" % [f.nome, "F" if f.sexo == "fêmea" else "M"]
		cor_pelo = f.cor_pelo
		linhas.append("%s · %s · G%d" % [f.variacao, f.get_nome_fase(), f.geracao])
		linhas.append("Idade: " + f.get_idade_texto())
		if f.dom_desperto:
			linhas.append(f.get_nome_dom_completo())
			cor_borda = f.get_cor_raridade()
		else:
			linhas.append("Dom adormecido (%s)" % f.get_nome_raridade())
		if f.esta_gravida():
			linhas.append("Grávida %d%%" % int(f.get_progresso_gravidez()))
		elif f.de_fora:
			linhas.append("Veio de outra toca")
		dica = _texto_detalhes(f)

	# Caixa com borda colorida e cantos arredondados
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.12, 0.13, 0.19)
	estilo.border_color = cor_borda
	estilo.set_border_width_all(3)
	estilo.set_corner_radius_all(8)
	estilo.set_content_margin_all(8)
	var painel := PanelContainer.new()
	painel.add_theme_stylebox_override("panel", estilo)
	painel.tooltip_text = dica   # aparece ao parar o mouse em cima

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 1)
	coluna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painel.add_child(coluna)

	# Primeira linha: quadradinho com a cor do pelo + nome
	var topo := HBoxContainer.new()
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var amostra := ColorRect.new()
	amostra.color = cor_pelo
	amostra.custom_minimum_size = Vector2(14, 14)
	amostra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amostra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topo.add_child(amostra)
	topo.add_child(_rotulo(titulo, 16, cor_borda))
	coluna.add_child(topo)

	for texto in linhas:
		coluna.add_child(_rotulo(texto, 12, Color(0.85, 0.85, 0.9)))
	return painel


func _rotulo(texto: String, tamanho: int, cor: Color) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	l.clip_text = true   # texto comprido é cortado, sem estourar o cartão
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Tudo sobre um membro (aparece ao passar o mouse).
func _texto_detalhes(f: DadosFilhote) -> String:
	var t: Array[String] = []
	t.append("%s — %s, %s" % [f.nome, f.sexo, f.variacao])
	t.append("Geração %d · %s · %s de idade" % [f.geracao, f.get_nome_fase(), f.get_idade_texto()])
	if f.de_fora:
		t.append("Veio de outra toca para formar casal")
	elif f.mae_nome != "":
		t.append("Filho(a) de %s e %s" % [f.mae_nome, f.pai_nome])
	else:
		t.append("Filho(a) da Mãe e do Pai")
	if f.parceiro != "":
		t.append("Par: " + f.parceiro)
	if f.dom_desperto:
		t.append("Dom: %s — %s" % [f.get_nome_dom_completo(), f.get_efeito_dom()])
	else:
		t.append("Dom adormecido: [%s] %s" % [f.get_nome_raridade(), f.get_nome_dom()])
	# Módulo 15: atributo + quanto da barra de treino já encheu
	var atributos: Array[String] = []
	for atrib in DadosFilhote.ATRIBUTOS:
		var valor: int = f.get(atrib)
		var barra := "máx." if valor >= DadosFilhote.ATRIBUTO_MAX else "%d%%" % int(f.progresso_xp(atrib) * 100.0)
		atributos.append("%s %d (%s)" % [DadosFilhote.NOME_ATRIBUTO[atrib], valor, barra])
	t.append(" · ".join(atributos))
	t.append("Bônus: vida +%d%% · velocidade +%d%% · poder do dom +%d%%" % [int((f.get_mult_vida() - 1.0) * 100.0), int((f.get_mult_velocidade() - 1.0) * 100.0), int((f.get_mult_magia() - 1.0) * 100.0)])
	return "\n".join(t)


## Linha de resumo no topo: totais e quantos dons de cada raridade.
func _texto_resumo() -> String:
	var maior_geracao := 0
	var por_raridade := {}
	for r in Catalogo.RARIDADES:
		por_raridade[r] = 0
	for f in FamiliaManager.filhotes:
		maior_geracao = maxi(maior_geracao, f.geracao)
		por_raridade[f.dom_raridade] = por_raridade.get(f.dom_raridade, 0) + 1
	var partes: Array[String] = []
	for r in Catalogo.RARIDADES:
		partes.append("%s %d" % [Catalogo.RARIDADES[r]["nome"], por_raridade[r]])
	return "%d membros · %d geração(ões) · %d casal(is)      Dons: %s" % [
		FamiliaManager.filhotes.size() + 2, maior_geracao, FamiliaManager.contar_casais() + 1, "  ·  ".join(partes)]


# ---------------------------------------------------------------------
# Esqueleto da tela (feito uma vez só, no _ready)
# ---------------------------------------------------------------------
func _montar_tela() -> void:
	_fundo = ColorRect.new()
	_fundo.color = Color(0.04, 0.05, 0.09, 0.95)
	_fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fundo)

	var margem := MarginContainer.new()
	margem.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margem.add_theme_constant_override(lado, 24)
	_fundo.add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 8)
	margem.add_child(coluna)

	var titulo := Label.new()
	titulo.text = "Árvore Genealógica da Família        [Tab] ou [Esc] para fechar  ·  passe o mouse num cartão para ver detalhes"
	titulo.add_theme_font_size_override("font_size", 22)
	coluna.add_child(titulo)

	_resumo = Label.new()
	_resumo.add_theme_font_size_override("font_size", 15)
	_resumo.modulate = Color(0.8, 0.85, 1.0)
	coluna.add_child(_resumo)

	# Rolagem: se a família ficar enorme, dá para arrastar/rolar
	var rolagem := ScrollContainer.new()
	rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coluna.add_child(rolagem)

	_tela = Control.new()
	_tela.draw.connect(_desenhar_linhas)
	rolagem.add_child(_tela)
